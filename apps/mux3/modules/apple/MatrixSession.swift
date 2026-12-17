import Foundation
import MatrixCore

struct MatrixSession {
    // never share a service, app group or database with the installed app.
    let keychain = SessionKeychain(service: "com.ramimaalouf.multiplexer.exact3.session",
                                    slot: Bundle.main.bundleIdentifier ?? "mux3")
    let stores = SessionStore(dataDirectory: URL.applicationSupportDirectory, groupContainer: nil, agent: true)

    var storage: SessionStorage {
        SessionStorage(load: { try? keychain.read()?.session }, save: { session in
            guard var stored = try? keychain.read(), stored.session.deviceId == session.deviceId,
                  stored.session.userId == session.userId else { return }
            stored.session = session
            try? keychain.write(stored)
        })
    }

    func restore() async throws -> MatrixAccount? {
        guard let stored = try keychain.read() else { return nil }
        guard case let .available(resolved, directory) = try stores.prepare(stored, persist: keychain.write)
        else { throw SessionProblem.unavailable }
        return try await MatrixAccount.restore(resolved.session, storeDirectory: directory,
                                               searchIndexKey: resolved.searchKey, sessionStorage: storage)
    }

    func login(server: String, user: String, password: String) async throws -> MatrixAccount {
        let id = UUID().uuidString
        guard try keychain.read() == nil, let directory = stores.directory(store: id, location: .data)
        else { throw SessionProblem.unavailable }
        var retained = false
        defer { if !retained { try? FileManager.default.removeItem(at: directory) } }
        let key = SearchIndex.newKey()
        let account = try await MatrixAccount.signIn(homeserver: server, user: user, password: password,
            deviceName: "Mux Exact 3", storeDirectory: directory, searchIndexKey: key, sessionStorage: storage)
        do {
            try keychain.write(StoredSession(session: try account.savedSession(), store: id,
                                             searchKey: key, storeLocation: .data))
            retained = true
            return account
        } catch {
            try? await account.signOut()
            throw error
        }
    }

    func logout(_ account: MatrixAccount) async throws {
        try await account.signOut()
        try forgetLocalSession()
    }

    func forgetLocalSession() throws {
        let stored = try keychain.read()
        try keychain.delete()
        if let stored, UUID(uuidString: stored.store) != nil,
           let directory = stores.directory(store: stored.store, location: .data) {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    enum SessionProblem: Error { case unavailable }
}

extension Chat {
    init(_ room: RoomSummary) {
        let groupSender = !room.isOneToOne && !room.lastIsOwn && !room.lastSenderName.isEmpty &&
            room.lastSenderName != room.name && !room.lastMessage.isEmpty
        let preview = groupSender ? room.lastSenderName + ": " + room.lastMessage : room.lastMessage
        self.init(id: room.id, name: room.name, network: room.network, preview: preview,
                  date: Date(timeIntervalSince1970: Double(room.lastTimestamp) / 1000),
                  own: room.lastIsOwn, receipt: Receipt(rawValue: room.lastStatus),
                  count: room.unreadCount, marked: room.isMarkedUnread,
                  muted: room.isMuted, pinned: room.isPinned, direct: room.isOneToOne,
                  box: room.isArchived ? .archive : room.isLowPriority ? .low : .inbox,
                  avatarKey: room.avatarName, opens: room.opens,
                  reminder: room.reminderAt.map { Date(timeIntervalSince1970: Double($0) / 1000) },
                  destinations: room.mergeRooms.isEmpty ? nil : room.mergeRooms.map { Destination(id: $0.id, name: $0.network.capitalized, network: $0.network) })
    }
}

extension ChatLine {
    init(_ item: Message) {
        let state: String
        switch item.sendState {
        case .failed: state = "Failed"
        case .sending: state = "Sending"
        case .sent: state = !item.readBy.isEmpty ? "Read" : item.isDelivered ? "Delivered" : "Sent"
        }
        self.init(id: item.id, sender: item.isOwn ? "You" : item.senderName,
                  text: item.body,
                  date: Date(timeIntervalSince1970: Double(item.timestamp) / 1000), own: item.isOwn,
                  status: item.isOwn ? state : "", event: item.eventId,
                  editable: item.isEditable, edited: item.isEdited,
                  quote: item.reply.map { Quote(id: $0.eventId, author: $0.isOwn ? "You" : $0.senderName,
                                                text: $0.body, isOwn: $0.isOwn) },
                  reactions: item.reactions.map { Reaction(id: $0.key, count: $0.count, mine: $0.isMine) },
                  attachment: item.image != nil ? .photo : item.video != nil ? .video : item.audio != nil ? .audio : item.file != nil ? .file : nil,
                  fileName: item.file?.name ?? (item.audio?.isVoice == true ? "Voice message" : ""),
                  deleted: item.isDeleted, waitingForKey: item.waitingForKey,
                  uploadProgress: item.uploadProgress, waveform: item.audio?.waveform,
                  echoID: item.presentationId.isEmpty ? nil : item.presentationId,
                  senderID: item.sender.isEmpty ? nil : item.sender,
                  senderPicture: item.senderPicture.isEmpty ? nil : item.senderPicture,
                  readAt: item.readBy.compactMap(\.timestamp).max().flatMap { $0 > 0 ? Date(timeIntervalSince1970: Double($0) / 1000) : nil },
                  readerNames: item.readBy.isEmpty ? nil : item.readBy.map(\.name))
    }
}
