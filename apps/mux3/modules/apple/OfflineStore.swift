import CryptoKit
import Foundation

// a bounded view of recent conversations for cold starts without a network.
// the sdk remains authoritative. a cached page never enqueues a network action.
struct RecentChats: Codable, Equatable {
    var inbox: [Chat] = []
    var history: [String: [ChatLine]] = [:]
    var drafts: [String: ComposerDraft] = [:]
    private var recency: [String] = []
    private struct Route: Codable, Equatable {
        let token: String
        let room: String
        // older caches kept a mapping even after back. only resume a known open chat.
        let presented: Bool?
    }
    private var route: Route?

    var resumeToken: String? {
        guard let route, route.presented == true, resolve(route.token) != nil else { return nil }
        return route.token
    }

    mutating func remember(token: String, room: String) {
        route = inbox.contains { $0.rooms.contains(room) } ? Route(token: token, room: room, presented: true) : nil
    }

    mutating func dismiss(_ token: String) {
        if route?.token == token { route = nil }
    }

    func resolve(_ token: String) -> Chat? {
        guard let route, !token.isEmpty, route.token == token else { return nil }
        return inbox.first { $0.rooms.contains(route.room) }?.opening(route.room)
    }

    mutating func remember(inbox chats: [Chat], originalNames: [String: String] = [:]) {
        inbox = chats.prefix(300).map { chat in
            var stored = chat
            stored.name = originalNames[chat.id] ?? chat.name
            stored.destinations = chat.destinations?.map { tab in
                Destination(id: tab.id, name: originalNames[tab.id] ?? tab.name, network: tab.network)
            }
            return stored
        }
        let valid = Set(inbox.flatMap(\.rooms))
        if let route, !valid.contains(route.room) { self.route = nil }
        history = history.filter { valid.contains($0.key) }
        drafts = drafts.filter { valid.contains($0.key) }
        recency.removeAll { !valid.contains($0) }
    }

    mutating func remember(room: String, lines: [ChatLine], draft: ComposerDraft) {
        guard inbox.contains(where: { $0.rooms.contains(room) }) else { return }
        history[room] = Array(lines.suffix(60))
        drafts[room] = draft == ComposerDraft() ? nil : draft
        recency.removeAll { $0 == room }
        recency.insert(room, at: 0)
        while recency.count > 16 { history[recency.removeLast()] = nil }
    }
}

actor OfflineStore {
    private let file: URL
    private let key: SymmetricKey
    private let context: Data
    private var invalidated = false
    private var revision = 0

    init?(directory: URL, store: String, secret: String?) {
        guard UUID(uuidString: store) != nil, let secret, !secret.isEmpty else { return nil }
        file = directory.appendingPathComponent(store + ".sealed")
        context = Data(("mux3/recent/v1/" + store).utf8)
        key = HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: Data(secret.utf8)),
                                     info: context, outputByteCount: 32)
    }

    func read() -> RecentChats {
        guard !invalidated, let sealed = try? Data(contentsOf: file),
              let box = try? AES.GCM.SealedBox(combined: sealed),
              let json = try? AES.GCM.open(box, using: key, authenticating: context),
              let loaded = try? JSONDecoder().decode(RecentChats.self, from: json) else { return RecentChats() }
        return loaded
    }

    // backgrounding, editing and timeline changes may submit writes out of order.
    func save(_ next: RecentChats, revision: Int) throws {
        guard !invalidated, revision > self.revision else { return }
        let data = try JSONEncoder().encode(next)
        let box = try AES.GCM.seal(data, using: key, authenticating: context)
        guard let sealed = box.combined else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try sealed.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        self.revision = revision
    }

    func erase() {
        invalidated = true
        try? FileManager.default.removeItem(at: file)
    }
}
