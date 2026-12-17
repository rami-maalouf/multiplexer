import Contacts
import Foundation
import UIKit
import Combine
import MatrixCore

@MainActor
final class Messenger: ObservableObject {
    enum Phase: Equatable {
        case restoring, signedOut, signingIn, sample, connected, offline, unavailable
    }
    @Published private(set) var phase: Phase = .restoring
    @Published var chats: [Chat] = []
    @Published var saved: [SavedLine] = []
    @Published var reconnecting = false
    private var cache: OfflineStore?
    private var recent = RecentChats()
    private var revision = 0
    var cachedLines: [String: [ChatLine]] { recent.history }
    @Published var notice: String?
    @Published var labels: [InboxLabel] = []
    @Published var communities: [InboxLabel] = []
    @Published var customList: CustomList?
    @Published var filter = ChatFilter.all
    @Published var box = Mailbox.inbox
    @Published var network = ""
    @Published var refreshing = false
    @Published var signingOut = false
    @Published private(set) var keyBackup: RecoveryStatus?
    @Published private(set) var restoringKeys = false
    @Published var scheduling = false
    @Published var scheduledRevision = 0
    @Published var target: String?
    let session = MatrixSession()
    let alerts = ReminderAlerts()
    private let contacts = PhoneContacts()
    @Published private(set) var contactNames = false
    @Published private(set) var contactAccess: CNAuthorizationStatus = .notDetermined
    var contactsBlocked: Bool { contactAccess == .denied || contactAccess == .restricted }
    @Published private(set) var contactsNote: String?
    @Published private(set) var updatingContacts = false
    private var contactsTask: Task<Void, Never>?
    private var reminderScope: String?
    @Published var openedReminder: String?
    @Published var detailOwner: ObjectIdentifier?

    var reminderDestination: Chat? {
        guard !signingOut, let id = openedReminder, let scope = reminderScope else { return nil }
        return chats.first { ReminderPlan.id(scope: scope, chat: $0.id) == id }
    }

    func syncReminders(force: Bool = false) {
        guard account != nil, let scope = reminderScope else { return }
        alerts.update(ReminderPlan(scope: scope, chats: chats), force: force)
    }
    private(set) var account: MatrixAccount?
    private(set) var accountID: String?
    var sample: SampleInbox?
    var sampleMerges: [String: [Chat]] = [:]
    @Published var drafts: [String: ComposerDraft] = [:]
    private var routes: [String: Chat] = [:]
    private var launchToken: String?
    private var startup: Task<Void, Never>?
    private var update: Task<Void, Never>?
    private var refreshAgain = false
    weak var active: Conversation?
    var isSample: Bool { phase == .sample }
    var listTitle: String {
        switch customList {
        case .reminders: return "Reminders"
        case .community(let id): return communities.first { $0.id == id }?.name ?? "Community"
        case .label(let id): return labels.first { $0.id == id }?.name ?? "Label"
        case nil: return network.isEmpty ? box.rawValue : network.capitalized
        }
    }

    var visible: [Chat] {
        let filtered = chats.filter { $0.matches(filter, box: customList == nil ? box : $0.box, network: network, query: "") }
        switch customList {
        case .reminders:
            return filtered.filter { $0.reminder != nil }.sorted { ($0.reminder ?? .distantFuture) < ($1.reminder ?? .distantFuture) }
        case .community(let id):
            guard let space = communities.first(where: { $0.id == id }) else { return [] }
            return filtered.filter { $0.box == .inbox && space.includes($0) }
        case .label(let id):
            guard let label = labels.first(where: { $0.id == id }) else { return [] }
            return filtered.filter(label.includes)
        case nil:
            return filtered
        }
    }

    func start() {
        guard startup == nil else { return }
        alerts.start { [weak self] id in
            guard let self else { return }
            if let room = self.active?.chat.id, let scope = self.reminderScope,
               ReminderPlan.id(scope: scope, chat: room) == id { return }
            self.openedReminder = id
        }
        try? FileManager.default.removeItem(at: AttachmentDraft.staging)
        startup = Task { [weak self] in await self?.restore() }
    }

    private func openCache() async {
        guard cache == nil, let stored = try? session.keychain.read(),
              let cache = OfflineStore(directory: URL.cachesDirectory.appending(path: "mux3-recent"),
                                       store: stored.store, secret: stored.searchKey) else { return }
        self.cache = cache
        reminderScope = stored.store
        let snapshot = await cache.read()
        guard self.cache === cache, !Task.isCancelled else { return }
        accountID = stored.session.userId
        recent = snapshot
        if phase == .restoring, detailOwner == nil, openedReminder == nil {
            launchToken = snapshot.resumeToken
        }
        drafts = snapshot.drafts
        chats = snapshot.inbox
        if !chats.isEmpty { phase = .offline }
    }

    func remember(_ change: (inout RecentChats) -> Void) {
        guard let cache else { return }
        var next = recent
        change(&next)
        guard recent != next else { return }
        recent = next
        revision += 1
        Task { [revision] in
            do { try await cache.save(next, revision: revision) }
            catch {
                if self.cache === cache { notice = "Couldn’t save the offline inbox." }
            }
        }
    }

    func restore() async {
        guard !reconnecting, account == nil, !isSample else { return }
        reconnecting = true
        defer { reconnecting = false }
        if chats.isEmpty { phase = .restoring }
        await openCache()
        do {
            if let account = try await session.restore() {
                guard !Task.isCancelled else { return }
                connect(account)
            } else {
                phase = .signedOut
            }
        } catch {
            phase = chats.isEmpty ? .unavailable : .offline
        }
    }

    func signIn(server: String, user: String, password: String) async {
        guard phase == .signedOut else { return }
        phase = .signingIn
        notice = nil
        do {
            let account = try await session.login(server: server, user: user, password: password)
            await openCache()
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
        do { sample = try SampleInbox() }
        catch {
            notice = "Couldn’t open the sample inbox. Reinstall this build to restore its sample conversations."
            return
        }
        chats = sample?.chats ?? []
        communities = [InboxLabel(id: "outdoors", name: "Outdoors",
                                  members: Set(chats.filter { ["Weekend hikes", "Cycling club"].contains($0.name) }.map(\.id)))]
        phase = .sample
    }

    private func connect(_ account: MatrixAccount) {
        self.account = account
        accountID = try? account.userId
        phase = .connected
        contacts.changed = { [weak self] in self?.updateContacts() }
        updateContacts()
        Task {
            guard let address = try? account.savedSession().homeserverUrl else { return }
            let supported = await ServerFeatures.supportsScheduling(address)
            if self.account === account { scheduling = supported }
        }
        active?.resume()
        account.onChange { [weak self, weak account] change in
            Task { @MainActor in
                guard let self, let account, self.account === account else { return }
                switch change {
                case .rooms: self.requestRefresh()
                case .room(let room):
                    if self.active?.chat.room == room { self.active?.requestRefresh() }
                    self.requestRefresh()
                case .bookmarks: await self.loadBookmarks()
                case .scheduled: self.scheduledRevision += 1
                default: break
                }
            }
        }
        requestRefresh()
    }

    func refreshPermissions() {
        if contactNames || contactsNote != nil || contactAccess != CNContactStore.authorizationStatus(for: .contacts) {
            contacts.invalidate()
        }
    }

    func updateContacts(_ enabled: Bool? = nil) {
        guard let account else { return }
        let previous = contactsTask
        updatingContacts = true
        contactsTask = Task {
            await previous?.value
            guard self.account === account, !Task.isCancelled else { return }
            contactsNote = nil
            do { try await contacts.update(enabled) }
            catch { contactsNote = "Couldn’t load contacts. Check access in Settings." }
            guard self.account === account, !Task.isCancelled else { return }
            contacts.apply(account)
            let state = contacts.record
            contactNames = state["on"] as? Bool == true
            contactAccess = CNContactStore.authorizationStatus(for: .contacts)
            if contactsBlocked && enabled != false {
                contactsNote = contactAccess == .restricted
                    ? "Contact access is restricted on this iPhone."
                    : "Allow contact access in Settings, then turn on Use names from Contacts."
            } else if contactNames && state["limited"] as? Bool == true {
                contactsNote = "Using only the contacts you selected."
            }
            updatingContacts = false
        }
    }

    func requestRefresh() {
        if phase == .offline {
            Task { await restore() }
            return
        }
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
        if phase == .offline { await restore(); return }
        guard let account, !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        do {
            let inbox = try await account.scopedInbox()
            guard account === self.account, !Task.isCancelled else { return }
            let visible = inbox.chats.filter { $0.list != nil }
            let pinned = inbox.pinned.filter { $0.isInInbox }
            let ids = Set(pinned.map(\.id))
            let names = Dictionary(inbox.chats.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
            chats = (pinned + visible.filter { !ids.contains($0.id) }).map { summary in
                var chat = Chat(summary)
                if let destinations = chat.destinations {
                    chat.destinations = destinations.map { Destination(id: $0.id, name: names[$0.id] ?? $0.name, network: $0.network) }
                    chat = chat.opening(chat.room)
                }
                return chat
            }
            if case .label = customList { try? await loadLabels() }
            if case .community = customList {
                let spaces = await account.communities(among: inbox.chats)
                guard account === self.account, !Task.isCancelled else { return }
                communities = spaces.map { InboxLabel(id: $0.id, name: $0.name, members: $0.rooms) }
            }
            guard self.account === account, !Task.isCancelled else { return }
            notice = nil
            let present = Set(chats.flatMap(\.rooms))
            drafts = drafts.filter { present.contains($0.key) }
            // the local phone book must never become part of the offline snapshot.
            let originalNames = Dictionary((inbox.chats + pinned).compactMap { room in
                room.nameBeforeContacts.map { (room.id, $0) }
            }, uniquingKeysWith: { first, _ in first })
            remember { $0.remember(inbox: chats, originalNames: originalNames) }
            syncReminders()
        } catch {
            guard account === self.account, !Task.isCancelled else { return }
            notice = "Couldn’t sync the inbox. Pull down to retry."
        }
    }

    func select(_ list: Mailbox, custom: CustomList? = nil) {
        box = list
        customList = custom
        filter = .all
        network = ""
    }

    // keep server identifiers and private room names out of the route and host logs.
    func path(for chat: Chat, event: String? = nil, fromInbox: Bool = false) -> String {
        let token = UUID().uuidString
        var destination = chat
        if let merged = self.chat(for: chat.room), chat.destinations == nil { destination = merged }
        if fromInbox, !network.isEmpty, destination.network != network,
           let tab = destination.destinations?.first(where: { $0.network == network }) {
            destination = destination.opening(tab.id)
        }
        if fromInbox, case .community(let id) = customList,
           let space = communities.first(where: { $0.id == id }), !space.members.contains(destination.room),
           let room = destination.rooms.first(where: space.members.contains) {
            destination = destination.opening(room)
        }
        routes = [token: destination]
        target = event
        return "/chat/" + token
    }

    // ios may not supply a saved scene. never push over a restored detail or a reminder.
    func takeLaunchPath() -> String? {
        defer { launchToken = nil }
        guard let token = launchToken, token == recent.resumeToken,
              detailOwner == nil, openedReminder == nil else { return nil }
        return "/chat/" + token
    }

    func rememberRoute(_ token: String, chat: Chat) {
        routes = [token: chat]
        remember { $0.remember(token: token, room: chat.room) }
    }

    func dismissRoute(_ token: String) {
        routes[token] = nil
        remember { $0.dismiss(token) }
    }

    func chat(for room: String) -> Chat? {
        chats.first { $0.rooms.contains(room) }?.opening(room)
    }

    func resolve(_ token: String) -> Chat? { routes[token] ?? recent.resolve(token) }

    func change(_ chat: Chat, _ action: MatrixAccount.ChatChange) async {
        guard phase != .offline else { return }
        if let account {
            do {
                let rooms = await account.roomsOf(chat.id)
                if rooms.count == 1 { try await account.change(roomId: rooms[0], action) }
                else { try await account.change(roomIds: rooms, action) }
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

    func checkKeyBackup() async {
        guard let account, !signingOut, !restoringKeys else { return }
        let status = await account.recoveryStatus()
        if !Task.isCancelled, self.account === account, !restoringKeys { keyBackup = status }
    }

    // settings can be replaced by a reminder while the sdk is restoring the backup.
    func restoreMessageKeys(_ key: String, for account: MatrixAccount) async throws {
        guard self.account === account, !signingOut, !restoringKeys, keyBackup == .incomplete,
              !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw CancellationError() }
        restoringKeys = true
        defer { restoringKeys = false }
        try await account.recover(recoveryKey: key)
        let status = await account.recoveryStatus()
        guard self.account === account else { throw CancellationError() }
        keyBackup = status
    }

    func signOut() async -> Bool {
        guard !signingOut, !restoringKeys, !updatingContacts,
              isSample || (phase == .connected && account != nil) else { return false }
        signingOut = true
        defer { signingOut = false }
        if let account {
            do { try await session.logout(account) }
            catch { notice = "Couldn’t sign out. Check your connection and retry."; return false }
        }
        await reset()
        return true
    }

    func forgetUnavailableSession() async {
        guard account == nil, !reconnecting, phase == .unavailable else { return }
        do { try session.forgetLocalSession(); await reset() }
        catch { notice = "Couldn’t remove this session." }
    }

    private func reset() async {
        UserDefaults.standard.removeObject(forKey: "receipts")
        try? FileManager.default.removeItem(at: URL.cachesDirectory.appending(path: "mux3-media"))
        try? FileManager.default.removeItem(at: AttachmentDraft.staging)
        stop()
        await contactsTask?.value
        contactsTask = nil
        try? await contacts.update(false)
        contactNames = false
        contactAccess = .notDetermined
        updatingContacts = false
        contactsNote = nil
        openedReminder = nil
        reminderScope = nil
        await alerts.clear()
        await cache?.erase()
        cache = nil
        recent = RecentChats()
        launchToken = nil
        routes = [:]
        labels = []
        communities = []
        drafts = [:]
        sample = nil
        sampleMerges = [:]
        saved = []
        chats = []
        target = nil
        notice = nil
        select(.inbox)
        phase = .signedOut
    }

    func stop() {
        contacts.changed = nil
        contactsTask?.cancel()
        startup?.cancel()
        update?.cancel()
        active?.close()
        account?.onChange { _ in }
        account = nil
        accountID = nil
        keyBackup = nil
        scheduling = false
        scheduledRevision = 0
    }
}
