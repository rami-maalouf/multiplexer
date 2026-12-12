import CryptoKit
import Foundation

// a bounded view of recent conversations for cold starts without a network.
// the sdk remains authoritative. a cached page never enqueues a network action.
struct RecentChats: Codable, Equatable {
    var inbox: [Chat] = []
    var history: [String: [ChatLine]] = [:]
    var drafts: [String: ComposerDraft] = [:]
    private var recency: [String] = []

    mutating func remember(inbox chats: [Chat]) {
        inbox = Array(chats.prefix(300))
        let valid = Set(inbox.flatMap(\.rooms))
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
    private var recent = RecentChats()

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
        recent = loaded
        return loaded
    }

    func save(inbox: [Chat]) throws {
        guard !invalidated, Array(inbox.prefix(300)) != recent.inbox else { return }
        var next = recent
        next.remember(inbox: inbox)
        try write(next)
    }

    func save(room: String, lines: [ChatLine], draft: ComposerDraft) throws {
        guard !invalidated else { return }
        var next = recent
        next.remember(room: room, lines: lines, draft: draft)
        if next != recent { try write(next) }
    }

    private func write(_ next: RecentChats) throws {
        let data = try JSONEncoder().encode(next)
        let box = try AES.GCM.seal(data, using: key, authenticating: context)
        guard let sealed = box.combined else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try sealed.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        recent = next
    }

    func erase() {
        invalidated = true
        recent = RecentChats()
        try? FileManager.default.removeItem(at: file)
    }
}
