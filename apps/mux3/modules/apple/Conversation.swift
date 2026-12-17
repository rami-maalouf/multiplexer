import Combine
import Foundation
import MatrixCore

@MainActor
final class Conversation: ObservableObject {
    let messenger: Messenger
    let chat: Chat
    private(set) var direct = true
    @Published var lines: [ChatLine] = [] {
        didSet {
            transcript = nil
            direct = chat.isDirect(with: lines)
            if !pending.isEmpty {
                let arrived = Set(lines.map(\.presentationID))
                pending.removeAll { arrived.contains($0.presentationID) }
            }
        }
    }
    @Published private(set) var peerTyping = false
    @Published private var pending: [ChatLine] = [] { didSet { transcript = nil } }
    @Published private var delaying: String? { didSet { transcript = nil } }
    private var transcript: ChatTranscript? { didSet { mainRows = nil; focusedRows = nil } }
    private var mainRows: [ChatLine]?
    private var focusedRows: (target: String, rows: [ChatLine])?
    private var receiptDelay: Task<Void, Never>?
    private var typingUpdates: Task<Void, Never>?
    @Published var draft = ComposerDraft()
    @Published var focusedReplyID: String?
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
        direct = chat.isDirect(with: lines)
        draft = messenger.drafts[chat.room] ?? ComposerDraft()
    }

    func rows(focusedOn target: String? = nil) -> [ChatLine] {
        // neither typing in the composer nor playing audio changes the reply graph.
        if target == nil, let mainRows { return mainRows }
        if let focusedRows, focusedRows.target == target { return focusedRows.rows }
        let snapshot = transcript ?? ChatTranscript(lines, pending: pending)
        if transcript == nil { transcript = snapshot }
        let rows = snapshot.rows(direct: direct, focusedOn: target, delaying: delaying)
        if let target { focusedRows = (target, rows) } else { mainRows = rows }
        return rows
    }

    // keep speculative rows outside the offline cache. a real echo replaces its row
    // by the queue identity even if another identical message arrived in the meantime.
    private func enqueue(_ line: ChatLine) {
        pending.append(line)
        receiptDelay?.cancel()
        delaying = line.presentationID
        receiptDelay = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(1300)) } catch { return }
            self?.delaying = nil
        }
    }

    private func observeTyping(_ account: MatrixAccount) {
        guard typingUpdates == nil else { return }
        let room = room
        typingUpdates = Task { [weak self] in
            defer {
                if !Task.isCancelled {
                    self?.peerTyping = false
                    self?.typingUpdates = nil
                }
            }
            guard let updates = try? await account.typingUpdates(roomId: room) else { return }
            for await value in updates {
                guard !Task.isCancelled, let self, active, self.account === account else { return }
                if peerTyping != value { peerTyping = value }
            }
        }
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
        if rows().contains(where: { $0.id == event || $0.event == event }) || account == nil {
            reveal(event)
        } else { resume(event: event) }
    }

    // loading a parent for the focused exchange must not reposition the main transcript.
    func loadOriginal(_ event: String) async -> Bool {
        guard !event.isEmpty else { return false }
        if lines.contains(where: { $0.event == event || $0.id == event }) { return true }
        guard active, let account, !paging else { return false }
        if loading { await opening?.value }
        guard active, self.account === account, !Task.isCancelled, !paging else { return false }
        paging = true
        defer {
            paging = false
            if dirty { requestRefresh() }
        }
        guard let _ = try? await account.showMessage(roomId: room, eventId: event, limit: 1000),
              active, !Task.isCancelled, self.account === account else { return false }
        await refresh()
        return lines.contains { $0.event == event }
    }

    private func reveal(_ event: String) {
        guard let id = rows().first(where: { $0.id == event || $0.event == event })?.id else {
            notice = "This message is outside the available history."
            return
        }
        highlight = id
        jump = id
    }

    func resume(event: String? = nil) {
        guard active, let account, !loading else { return }
        observeTyping(account)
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
                    draft = ComposerDraft(text: saved.text, quote: saved.reply.flatMap { reply in
                        if let source = lines.first(where: { $0.id == reply.messageId || $0.event == reply.messageId }) {
                            return source.hiddenContent ? nil : source.quoteValue
                        }
                        return Quote(id: reply.messageId, author: reply.isOwn ? "You" : reply.senderName,
                                     text: reply.body, isOwn: reply.isOwn)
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
        let saved = editing == nil ? draft : oldDraft
        messenger.remember { $0.remember(room: room, lines: lines, draft: saved) }
    }

    func close() {
        guard active else { return }
        active = false
        focusedReplyID = nil
        typingUpdates?.cancel()
        typingUpdates = nil
        peerTyping = false
        receiptDelay?.cancel()
        delaying = nil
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

    func send(keepingReply: Bool = false, presentationID: String = UUID().uuidString) async {
        guard !sending, draft.canSend else { return }
        let outgoing = draft
        let edit = editing
        let cleared = ComposerDraft(quote: keepingReply ? outgoing.quote : nil)
        sending = true
        defer { sending = false }
        do {
            if let account {
                if let edit {
                    try await account.edit(roomId: room, messageId: edit.id, text: outgoing.text)
                } else {
                    enqueue(ChatLine(id: presentationID, sender: "You", text: outgoing.text, date: .now,
                                     own: true, status: "Sending", quote: outgoing.quote))
                    draft = cleared
                    _ = try await account.send(roomId: room, text: outgoing.text, replyTo: outgoing.quote?.id,
                                               presentationId: presentationID)
                }
                requestRefresh()
            } else if messenger.isSample {
                if let edit, let i = lines.firstIndex(where: { $0.id == edit.id }) {
                    lines[i].text = outgoing.text
                    lines[i].edited = true
                    saveSample()
                } else {
                    appendSample(text: outgoing.text, quote: outgoing.quote, id: presentationID)
                    draft = cleared
                }
            } else { return }
            if edit != nil { cancelEdit() }
            messenger.drafts[room] = draft
            persist()
        } catch {
            if edit != nil {
                notice = "Couldn’t save the edit. Try again."
            } else if let i = pending.firstIndex(where: { $0.presentationID == presentationID }) {
                // a failed enqueue has no sdk item to retry. preserve a newer draft, if any.
                if draft == cleared {
                    pending.remove(at: i)
                    draft = outgoing
                    notice = "Couldn’t send. Your text is still here."
                } else {
                    pending[i].status = "Failed"
                }
            }
        }
    }

    func sendVoice(_ note: VoiceNote, using account: MatrixAccount) async throws {
        let id = UUID().uuidString
        let target = draft.quote
        enqueue(ChatLine(id: id, sender: "You", text: "", date: .now, own: true, status: "Sending",
                         quote: target, attachment: .audio, fileName: "Voice message", waveform: note.waveform))
        do {
            _ = try await account.sendVoice(roomId: room, note: note, replyTo: target?.id, presentationId: id)
            requestRefresh()
        } catch {
            pending.removeAll { $0.presentationID == id }
            throw error
        }
    }

    func appendSample(text: String, quote: Quote?, file: URL? = nil, kind: ChatLine.Media? = nil,
                      id: String = UUID().uuidString, waveform: [Double]? = nil) {
        lines.append(ChatLine(id: id, sender: "You", text: text, date: .now, own: true, status: "Delivered",
                              event: id, editable: file == nil, quote: quote, attachment: kind, localFile: file,
                              fileName: kind == .file ? file?.lastPathComponent ?? "" : kind == .audio ? "Voice message" : "",
                              waveform: waveform))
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
                if line.status == "Failed" {
                    if let i = pending.firstIndex(where: { $0.id == line.id }) {
                        if pending[i].status == "Failed" { pending.remove(at: i) }
                        return
                    }
                    try await account.discard(roomId: room, messageId: line.id)
                } else {
                    try await account.delete(roomId: room, messageId: line.id)
                }
                requestRefresh()
            } else if messenger.isSample {
                lines.removeAll { $0.id == line.id }
                for i in lines.indices where lines[i].quote?.id == line.quoteValue.id {
                    lines[i].quote = nil
                }
                saveSample()
            }
        } catch { notice = "Couldn’t delete this message." }
    }
}

extension Conversation {
    func retry(_ line: ChatLine) async {
        guard let account, line.status == "Failed" else { return }
        do {
            if let i = pending.firstIndex(where: { $0.id == line.id }) {
                guard pending[i].status == "Failed" else { return }
                let item = pending[i]
                pending[i].status = "Sending"
                _ = try await account.send(roomId: room, text: item.text, replyTo: item.quote?.id,
                                           presentationId: item.presentationID)
            } else {
                try await account.retry(roomId: room, messageId: line.id)
            }
            requestRefresh()
        } catch {
            if let i = pending.firstIndex(where: { $0.id == line.id }) { pending[i].status = "Failed" }
            notice = "Couldn’t retry. Check your connection."
        }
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
