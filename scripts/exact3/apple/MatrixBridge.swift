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

// the native host no longer publishes the session view through the context. bind to the
// conversation's own window so the send origin includes the native keyboard translation.
final class ConversationAnchor: ExactNativeInstance {
    private let anchor = UIView()
    override var view: UIView { anchor }
    init(_ module: Matrix, _ events: ExactNativeEvents) {
        super.init(events: events)
        anchor.isUserInteractionEnabled = false
        module.composerAnchor = anchor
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
        case "sendOrigin", "composerSurface", "dropBatch", "session", "keptLinkPreviews":
            return try encode(call(request))
        case "readFile", "writeFile", "atomicWriteFile", "mkdir", "rm", "stat", "copyFile", "compressImage":
            let json = args.request
            return try await Task.detached(priority: .userInitiated) { try AttachmentFiles.perform(json) }.value
        default:
            let sending = op == "send" || op == "sendVoice"
            if sending { notify("thread") }
            defer { if sending { notify("thread") } }
            return try await withCheckedThrowingContinuation { done in
                later(request, reply: ExactReply { result in
                    do { done.resume(returning: try encode(result.get())) }
                    catch { done.resume(throwing: error) }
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
