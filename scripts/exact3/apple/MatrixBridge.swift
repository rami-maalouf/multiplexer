import ExactAppModules
import Foundation
import UIKit
import struct ExactModules.CallContext

// each exact session gets its own matrix instance for both the views and the data provider.
typealias MatrixModule = Matrix

struct ExactNativeRefusal: Error, LocalizedError, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
    var errorDescription: String? { description }
}

extension ExactModuleContext {
    // use the test-account write restrictions throughout the development build.
    var agent: Bool { true }
    var data: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0] }
    var cache: URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0] }
    var temporary: URL { FileManager.default.temporaryDirectory }
}

// the worker gets a fresh realm for each invocation. the matrix instance is the
// common owner of reads and sends, including sends whose sdk echo is still due.
@MainActor
final class DeliveryState {
    private struct Send {
        let token: UInt64
        let room: String
        let id: String
        let echo: [String: Any]
    }
    private var pending: [Send] = []
    private var visits: [String: (room: String, ticket: String)] = [:]
    private(set) var store = ""
    private var user = ""
    private(set) var generation = UUID()

    func session(_ value: [String: Any]) {
        let next = value["store"] as? String ?? ""
        let owner = value["userId"] as? String ?? ""
        if store == next && user == owner { return }
        generation = UUID()
        store = next
        user = owner
        pending.removeAll()
        visits.removeAll()
    }

    private func echoes(in room: String) -> [[String: Any]] {
        pending.compactMap { $0.room == room ? $0.echo : nil }
    }

    func read(_ request: [String: Any], token: UInt64) throws -> [String: Any] {
        guard let screen = request["screen"] as? String, ["inbox", "thread", "peek"].contains(screen),
              let room = request["roomId"] as? String else { throw ExactNativeRefusal("invalid screen") }
        let opening = visits[screen]?.room != room
        let ticket = String(token)
        visits[screen] = (room, ticket)
        return ["store": store, "opening": opening, "ticket": ticket, "pending": echoes(in: room)]
    }

    func current(_ request: [String: Any]) -> Bool {
        visits.values.contains { $0.room == request["roomId"] as? String && $0.ticket == request["ticket"] as? String }
    }

    func start(_ request: [String: Any], token: UInt64) throws {
        guard !store.isEmpty, let room = request["roomId"] as? String, !room.isEmpty,
              let id = request["presentationId"] as? String, !id.isEmpty,
              let echo = request["echo"] as? [String: Any], let args = echo["args"] as? [Any], args.count == 6,
              args[0] as? String == room, args[3] as? String == id, args[4] as? String == user,
              !pending.contains(where: { $0.room == room && $0.id == id })
        else { throw ExactNativeRefusal("invalid or duplicate send for this session") }
        pending.append(Send(token: token, room: room, id: id, echo: echo))
    }

    func failed(_ token: UInt64) {
        pending.removeAll { $0.token == token }
    }

    func merge(_ answer: [String: Any], room: String) -> [String: Any] {
        let messages = answer["messages"] as? [[String: Any]] ?? []
        let visible = Set(messages.compactMap { $0["presentationId"] as? String })
        pending.removeAll { $0.room == room && visible.contains($0.id) }
        var result = answer
        result["pending"] = echoes(in: room)
        return result
    }
}

extension Matrix {
    func ask(context: CallContext, args: LocalMatrix_AskArgs) async throws -> String {
        guard let request = try JSONSerialization.jsonObject(with: Data(args.request.utf8)) as? [String: Any],
              let op = request["op"] as? String else { throw ExactNativeRefusal("invalid request") }
        try Task.checkCancellation()
        func encode(_ answer: [String: Any]) throws -> String {
            String(decoding: try JSONSerialization.data(withJSONObject: answer), as: UTF8.self)
        }
        switch op {
        case "yield":
            await Task.yield()
            return "null"
        case "session":
            let value = try call(request)
            delivery.session(value)
            return try encode(value)
        case "readContext":
            return try encode(delivery.read(request, token: context.requestId))
        case "sendOrigin", "composerSurface", "dropBatch", "keptLinkPreviews":
            return try encode(call(request))
        case "readFile", "writeFile", "atomicWriteFile", "mkdir", "rm", "stat", "copyFile", "compressImage":
            let json = args.request
            return try await Task.detached(priority: .userInitiated) { try AttachmentFiles.perform(json) }.value
        default:
            if op == "saveSnapshot" && !delivery.current(request) { return "{}" }
            let reading = op == "messages" || op == "rooms"
            if reading && request["store"] as? String != delivery.store { throw ExactNativeRefusal("session changed") }
            let generation = delivery.generation
            let sending = op == "send" || op == "sendVoice"
            if sending {
                try delivery.start(request, token: context.requestId)
                notify("thread")
            }
            defer { if sending { notify("thread") } }
            return try await withCheckedThrowingContinuation { done in
                later(request, reply: ExactReply { [delivery] result in
                    do {
                        var answer = try result.get()
                        if (reading || sending) && generation != delivery.generation { throw ExactNativeRefusal("session changed") }
                        if op == "signOut" || (op == "signIn" && answer["ok"] as? Bool == true) {
                            delivery.session([:])
                        } else if op == "messages" {
                            answer = delivery.merge(answer, room: request["roomId"] as? String ?? "")
                        } else if sending && answer["ok"] as? Bool == false {
                            delivery.failed(context.requestId)
                        }
                        done.resume(returning: try encode(answer))
                    } catch {
                        if sending { delivery.failed(context.requestId) }
                        done.resume(throwing: error)
                    }
                })
            }
        }
    }

    // publish the whole set of counters. a frame coalescing a profile change with a
    // new message must still refresh the thread even if only the last value is observed.
    private var current: MatrixRevisions {
        func revision(_ key: String) -> Double { revisions[key] ?? 0 }
        return MatrixRevisions(rooms: revision("rooms"), thread: revision("thread"), typing: revision("typing"),
                               info: revision("info"), search: revision("search"), contacts: revision("contacts"),
                               conversationContacts: revision("conversationContacts"), profile: revision("profile"),
                               scheduled: revision("scheduled"), bookmarks: revision("bookmarks"), links: revision("links"))
    }

    func updates(context: CallContext) -> AsyncStream<MatrixRevisions> {
        let (stream, sink) = AsyncStream.makeStream(of: MatrixRevisions.self, bufferingPolicy: .bufferingNewest(1))
        let id = context.requestId
        subscriptions[id] = sink
        sink.yield(current)
        sink.onTermination = { [weak self] _ in
            Task { @MainActor in self?.subscriptions[id] = nil }
        }
        return stream
    }

    func notify(_ topic: String) {
        let name = topic.prefix { $0 != ":" }
        revisions[String(name), default: 0] += 1
        let value = current
        for sink in subscriptions.values { sink.yield(value) }
    }
}
