import Combine
import Foundation
import MatrixCore

@MainActor
final class Conversation: ObservableObject {
    let messenger: Messenger
    let chat: Chat
    @Published var lines: [ChatLine] = []
    @Published var draft = ComposerDraft()
    @Published var editing: ChatLine?
    @Published var loading = false
    @Published var paging = false
    @Published var hasOlder = false
    @Published var sending = false
    @Published var canSchedule = false
    @Published var scheduledFor: Date?
    @Published var notice: String?
    @Published var firstUnread: String?
    @Published var jump: String?
    @Published var highlight: String?
    private var limit = 40
    private var active = false
    private var changes: Task<Void, Never>?
    private var dirty = false
    private var oldDraft = ComposerDraft()
    private var opening: Task<Void, Never>?
    private var account: MatrixAccount? { messenger.account }
    var room: String { chat.room }

    init(_ messenger: Messenger, _ chat: Chat) {
        self.messenger = messenger
        self.chat = chat
        lines = messenger.sample?.messages[chat.room] ?? messenger.cachedLines[chat.room] ?? []
        draft = messenger.drafts[chat.room] ?? ComposerDraft()
    }

    func start() {
        guard !active else { return }
        active = true
        messenger.active = self
        draft = messenger.drafts[room] ?? ComposerDraft()
        let event = messenger.target
        messenger.target = nil
        if messenger.isSample {
            lines = messenger.sample?.messages[room] ?? []
            if let event { reveal(event) }
            Task { await messenger.change(chat, .read) }
            return
        }
        if account == nil, let event { reveal(event) }
        resume(event: event)
    }

    func seek(_ event: String) {
        if lines.contains(where: { $0.id == event || $0.event == event }) || account == nil {
            reveal(event)
        } else { resume(event: event) }
    }

    private func reveal(_ event: String) {
        guard let id = lines.first(where: { $0.id == event || $0.event == event })?.id else {
            notice = "This message is outside the available history."
            return
        }
        highlight = id
        jump = id
    }

    func resume(event: String? = nil) {
        guard active, let account, !loading else { return }
        loading = true
        opening = Task {
            defer { loading = false; if dirty { requestRefresh() } }
            do {
                if let event {
                    _ = try await account.showMessage(roomId: room, eventId: event, limit: 1000)
                }
                let page = try await account.opening(roomId: room, limit: limit, early: false)
                guard active, !Task.isCancelled else { return }
                lines = page.messages.map(ChatLine.init)
                firstUnread = page.firstUnread
                hasOlder = !page.atStart
                if let event { reveal(event) }
                if let saved = try? await account.draft(roomId: room), active, draft == ComposerDraft(),
                   messenger.drafts[room] == nil {
                    draft = ComposerDraft(text: saved.text, quote: saved.reply.map {
                        Quote(id: $0.messageId, author: $0.isOwn ? "You" : $0.senderName, text: $0.body)
                    })
                }
                persist()
            } catch {
                if active { notice = "Couldn’t open the conversation. Try again." }
            }
        }
        Task { await messenger.loadBookmarks() }
    }

    func requestRefresh() {
        guard active, account != nil else { return }
        guard changes == nil, !paging, !loading else { dirty = true; return }
        changes = Task { [weak self] in
            guard let self else { return }
            repeat {
                dirty = false
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled, active else { break }
                await refresh()
            } while dirty
            changes = nil
        }
    }

    func refresh() async {
        guard let account, active else { return }
        do {
            var items = try await account.messages(roomId: room, limit: limit)
            // a burst can reset the live timeline to a single event. ask the
            // sdk to page back over the gap before replacing the visible rows.
            if items.count < lines.count && !paging {
                let page = try await account.opening(roomId: room, limit: max(limit, lines.count), early: false)
                items = page.messages
                hasOlder = !page.atStart
            }
            guard active, !Task.isCancelled else { return }
            lines = items.map(ChatLine.init)
            persist()
        } catch {
            if active { notice = "Couldn’t refresh messages." }
        }
    }

    func older() async {
        guard let account, hasOlder, !paging else { return }
        paging = true
        let anchor = lines.first?.id
        defer {
            paging = false
            if dirty { requestRefresh() }
        }
        do {
            try await account.loadOlder(roomId: room, count: 30)
            limit += 30
            await refresh()
            hasOlder = try await !account.isAtStart(roomId: room)
            jump = anchor
        } catch {
            notice = "Couldn’t load older messages."
        }
    }

    func persist() {
        guard let cache = messenger.cache, !messenger.isSample else { return }
        let draft = editing == nil ? draft : oldDraft
        let room = room
        let recent = Array(lines.suffix(60))
        messenger.cachedLines[room] = recent
        Task {
            do { try await cache.save(room: room, lines: recent, draft: draft) }
            catch { notice = "Couldn’t save the offline conversation." }
        }
    }

    func close() {
        guard active else { return }
        active = false
        changes?.cancel()
        opening?.cancel()
        if messenger.active === self { messenger.active = nil }
        let saved = editing == nil ? draft : oldDraft
        messenger.drafts[room] = saved
        persist()
        guard let account else { return }
        let id = room
        Task { [weak messenger] in
            if !sending {
                try? await account.saveDraft(roomId: id, text: saved.text, replyTo: saved.quote?.id)
            }
            if messenger?.active?.room != id { account.closeMessages(roomId: id) }
        }
    }

    func beginEdit(_ item: ChatLine) {
        guard !sending else { return }
        if editing == nil { oldDraft = draft }
        editing = item
        draft = ComposerDraft(text: item.text)
    }

    func cancelEdit() {
        editing = nil
        draft = oldDraft
    }

    func send() async {
        guard !sending, draft.canSend else { return }
        let outgoing = draft
        let edit = editing
        sending = true
        defer { sending = false }
        do {
            if let account {
                if let edit {
                    try await account.edit(roomId: room, messageId: edit.id, text: outgoing.text)
                } else {
                    _ = try await account.send(roomId: room, text: outgoing.text, replyTo: outgoing.quote?.id,
                                               presentationId: UUID().uuidString)
                }
                requestRefresh()
            } else if messenger.isSample {
                if let edit, let i = lines.firstIndex(where: { $0.id == edit.id }) {
                    lines[i].text = outgoing.text
                    lines[i].edited = true
                    saveSample()
                } else {
                    appendSample(text: outgoing.text, quote: outgoing.quote)
                }
            } else { return }
            if edit != nil { cancelEdit() }
            else if draft == outgoing { draft = ComposerDraft() }
            messenger.drafts[room] = draft
            persist()
        } catch {
            notice = "Couldn’t send. Your text is still here."
        }
    }

    func appendSample(text: String, quote: Quote?, file: URL? = nil, kind: ChatLine.Media? = nil) {
        let id = UUID().uuidString
        lines.append(ChatLine(id: id, sender: "You", text: text, date: .now, own: true, status: "Sample",
                              event: id, editable: file == nil, quote: quote, attachment: kind, localFile: file,
                              fileName: kind == .file ? file?.lastPathComponent ?? "" : ""))
        saveSample()
    }

    func saveSample() {
        guard messenger.isSample else { return }
        messenger.sample?.messages[room] = lines
        if let latest = lines.last, let i = messenger.chats.firstIndex(where: { $0.id == chat.id }) {
            var updated = messenger.chats.remove(at: i)
            updated.preview = latest.summary
            updated.own = latest.own
            updated.date = latest.date
            messenger.chats.insert(updated, at: 0)
        }
    }

    func react(_ line: ChatLine, key: String) async {
        do {
            if let account {
                try await account.toggleReaction(roomId: room, messageId: line.id, key: key)
                requestRefresh()
            } else if messenger.isSample, let i = lines.firstIndex(where: { $0.id == line.id }) {
                if let j = lines[i].reactions.firstIndex(where: { $0.id == key }) {
                    lines[i].reactions.remove(at: j)
                } else {
                    lines[i].reactions.append(Reaction(id: key, count: 1, mine: true))
                }
                saveSample()
            }
        } catch { notice = "Couldn’t update the reaction." }
    }

    func remove(_ line: ChatLine) async {
        guard line.own else { return }
        do {
            if let account {
                try await account.delete(roomId: room, messageId: line.id)
                requestRefresh()
            } else if messenger.isSample {
                lines.removeAll { $0.id == line.id }
                saveSample()
            }
        } catch { notice = "Couldn’t delete this message." }
    }
}

extension Conversation {
    func retry(_ line: ChatLine) async {
        do {
            try await account?.retry(roomId: room, messageId: line.id)
            requestRefresh()
        } catch { notice = "Couldn’t retry. Check your connection." }
    }

    func forward(_ line: ChatLine, to chat: Chat) async {
        if let account {
            do { try await account.forward(roomId: room, messageId: line.id, to: chat.room) }
            catch { notice = "Couldn’t forward the message." }
        } else if messenger.isSample {
            let destination = chat.room == room ? self : Conversation(messenger, chat)
            destination.lines = messenger.sample?.messages[chat.room] ?? []
            destination.appendSample(text: line.text, quote: nil, file: line.localFile, kind: line.attachment)
        }
    }
}
