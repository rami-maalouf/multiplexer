import Foundation
import Combine
import MatrixCore

@MainActor
final class Messenger: ObservableObject {
    enum Phase: Equatable {
        case restoring, signedOut, signingIn, sample, connected, unavailable
    }
    @Published private(set) var phase: Phase = .restoring
    @Published var chats: [Chat] = []
    @Published var saved: [SavedLine] = []
    @Published var loading = false
    @Published var notice: String?
    @Published var filter = ChatFilter.all
    @Published var box = Mailbox.inbox
    @Published var network = ""
    @Published var search = ""
    @Published var refreshing = false
    @Published var signingOut = false
    @Published var target: String?
    let session = MatrixSession()
    private(set) var account: MatrixAccount?
    var sample: SampleInbox?
    @Published var drafts: [String: ComposerDraft] = [:]
    private var routes: [String: Chat] = [:]
    private var startup: Task<Void, Never>?
    private var update: Task<Void, Never>?
    private var refreshAgain = false
    weak var active: Conversation?
    var isSample: Bool { phase == .sample }
    var visible: [Chat] {
        chats.filter { $0.matches(filter, box: box, network: network, query: search) }
    }

    func start() {
        guard startup == nil else { return }
        startup = Task { [weak self] in await self?.restore() }
    }

    func restore() async {
        phase = .restoring
        do {
            if let account = try await session.restore() {
                guard !Task.isCancelled else { return }
                connect(account)
            } else {
                phase = .signedOut
            }
        } catch {
            phase = .unavailable
        }
    }

    func signIn(server: String, user: String, password: String) async {
        guard phase == .signedOut else { return }
        phase = .signingIn
        notice = nil
        do {
            let account = try await session.login(server: server, user: user, password: password)
            connect(account)
        } catch {
            phase = .signedOut
            switch error as? SignInError {
            case .wrongPassword?: notice = "Check the username and password and try again."
            case .serverNotFound?: notice = "Couldn’t reach this homeserver. Check the address."
            case .serverNotSupported?: notice = "This server doesn’t support sliding sync."
            case .rateLimited?: notice = "Too many attempts. Wait a moment and try again."
            default: notice = "Couldn’t sign in. Check your connection and server settings."
            }
        }
    }

    func preview() {
        guard phase == .signedOut else { return }
        notice = nil
        sample = SampleInbox()
        chats = sample?.chats ?? []
        phase = .sample
    }

    private func connect(_ account: MatrixAccount) {
        self.account = account
        phase = .connected
        account.onChange { [weak self, weak account] change in
            Task { @MainActor in
                guard let self, let account, self.account === account else { return }
                switch change {
                case .rooms: self.requestRefresh()
                case .room(let room):
                    if self.active?.chat.room == room { self.active?.requestRefresh() }
                    self.requestRefresh()
                case .bookmarks: await self.loadBookmarks()
                default: break
                }
            }
        }
        requestRefresh()
    }

    func requestRefresh() {
        guard account != nil else { return }
        guard update == nil else { refreshAgain = true; return }
        update = Task { [weak self] in
            guard let self else { return }
            repeat {
                self.refreshAgain = false
                await self.refresh()
                try? await Task.sleep(for: .milliseconds(250))
            } while self.refreshAgain && !Task.isCancelled
            self.update = nil
        }
    }

    func refresh() async {
        guard let account, !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        do {
            let inbox = try await account.scopedInbox()
            guard account === self.account, !Task.isCancelled else { return }
            let visible = inbox.chats.filter { $0.list != nil }
            let pinned = inbox.pinned.filter { $0.isInInbox }
            let ids = Set(pinned.map(\.id))
            chats = (pinned + visible.filter { !ids.contains($0.id) }).map(Chat.init)
            notice = nil
        } catch {
            guard account === self.account, !Task.isCancelled else { return }
            notice = "Couldn’t sync the inbox. Pull down to retry."
        }
    }

    func select(_ list: Mailbox) {
        box = list
        filter = .all
        network = ""
        search = ""
    }

    // keep server identifiers and private room names out of the route and host logs.
    func path(for chat: Chat, event: String? = nil) -> String {
        let token = UUID().uuidString
        routes = [token: chat]
        target = event
        return "/chat/" + token
    }

    func resolve(_ token: String) -> Chat? { routes[token] }

    func change(_ chat: Chat, _ action: MatrixAccount.ChatChange) async {
        if let account {
            do {
                try await account.change(roomId: chat.id, action)
                requestRefresh()
            } catch {
                notice = "Couldn’t update the chat. Try again."
            }
            return
        }
        guard isSample, let index = chats.firstIndex(where: { $0.id == chat.id }) else { return }
        switch action {
        case .read: chats[index].count = 0; chats[index].marked = false
        case .unread: chats[index].marked = true
        case .mute: chats[index].muted = true
        case .unmute: chats[index].muted = false
        case .archive: chats[index].box = .archive
        case .lowPriority: chats[index].box = .low
        case .inbox, .unarchive: chats[index].box = .inbox
        case .pin: chats[index].pinned = true
        case .unpin: chats[index].pinned = false
        case .delete: chats.remove(at: index)
        }
    }

    func loadBookmarks() async {
        guard let account else { saved = sample?.saved ?? []; return }
        let records = await account.bookmarks()
        guard self.account === account else { return }
        saved = records.map { record in
            let line = ChatLine(id: record.eventId, sender: record.isOwn ? "You" : record.senderName,
                                text: record.body, date: Date(timeIntervalSince1970: Double(record.timestamp) / 1000),
                                own: record.isOwn, event: record.eventId, fileName: record.fileName)
            return SavedLine(room: record.roomId, line: line)
        }
    }

    func bookmark(_ item: SavedLine) async throws {
        let removing = saved.contains { $0.id == item.id }
        if let account {
            if removing { try await account.removeBookmark(roomId: item.room, eventId: item.line.event) }
            else { _ = try await account.bookmark(roomId: item.room, messageId: item.line.id) }
        } else if isSample {
            if removing { sample?.saved.removeAll { $0.id == item.id } }
            else { sample?.saved.insert(item, at: 0) }
        }
        await loadBookmarks()
    }

    func signOut() async -> Bool {
        guard !signingOut else { return false }
        signingOut = true
        defer { signingOut = false }
        if let account {
            do { try await session.logout(account) }
            catch { notice = "Couldn’t sign out. Check your connection and retry."; return false }
        }
        stop()
        routes = [:]
        drafts = [:]
        sample = nil
        saved = []
        chats = []
        target = nil
        notice = nil
        select(.inbox)
        phase = .signedOut
        return true
    }

    func stop() {
        startup?.cancel()
        update?.cancel()
        active?.close()
        account?.onChange { _ in }
        account = nil
    }
}
