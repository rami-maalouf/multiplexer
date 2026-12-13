import MatrixCore
import SwiftUI

private struct Match: Identifiable {
    let chat: Chat
    let event: String
    let author: String
    let preview: String
    let date: Date
    var id: String { chat.room + "/" + event }

    init(chat: Chat, line: ChatLine) {
        self.chat = chat
        event = line.event.isEmpty ? line.id : line.event
        author = line.sender
        preview = line.summary
        date = line.date
    }

    init(_ found: FoundMessage) {
        chat = Chat(found.chat)
        event = found.eventId
        author = found.isOwn ? "You" : found.senderName
        preview = found.body.isEmpty ? found.file?.name ?? found.kind.rawValue.capitalized : found.body
        date = Date(timeIntervalSince1970: Double(found.timestamp) / 1000)
    }
}

private struct SearchQuery: Equatable {
    var text = ""
    var kind: SearchKind?
    var retry = 0
    var words: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    func includes(_ line: ChatLine) -> Bool {
        guard line.deleted != true, words.isEmpty || line.summary.localizedStandardContains(words)
            || line.fileName.localizedStandardContains(words) else { return false }
        switch kind {
        case .images: return line.attachment == .photo
        case .videos: return line.attachment == .video
        case .files: return line.attachment == .file
        case .audio: return line.attachment == .audio
        case .links: return ["http://", "https://", "www."].contains { line.text.localizedCaseInsensitiveContains($0) }
        case nil: return true
        }
    }
}

struct SearchScreen: View {
    @ObservedObject var model: Messenger
    var thread: Conversation? = nil
    var open: (Chat, String?) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @State private var query = SearchQuery()
    @State private var chats: [Chat] = []
    @State private var matches: [Match] = []
    @State private var loading = false
    @State private var failed = false
    @AppStorage("accent") private var accent = Accent.blue

    private var empty: Bool { !loading && chats.isEmpty && matches.isEmpty }
    private var inlineHint: Bool { type.isAccessibilitySize || model.phase == .offline || failed }
    private var initial: Bool { query.words.isEmpty && query.kind == nil }

    var body: some View {
        NavigationStack {
            VStack(spacing: 6) {
                SearchField(text: $query.text, placeholder: thread == nil ? "Chats and messages" : "Search messages")
                    .padding(.horizontal)
                ScrollView(.horizontal) {
                    HStack {
                        filter(nil)
                        ForEach(SearchKind.allCases.filter { thread != nil || $0 != .audio }, id: \.self) { filter($0) }
                    }.padding(.horizontal)
                }.scrollIndicators(.hidden)
                List {
                    if model.phase == .offline {
                        Text(type.isAccessibilitySize ? "Saved chats only" : "Searching chats saved on this device")
                            .font(.footnote).foregroundStyle(.secondary).listRowSeparator(.hidden)
                    }
                    if failed {
                        InlineWarning(text: "Couldn’t search the message index. Showing local matches.") { query.retry += 1 }
                            .listRowInsets(EdgeInsets())
                    }
                    if empty && inlineHint {
                        Text(initial ? "Type a word or choose a filter." : "No matches")
                            .foregroundStyle(.secondary).listRowSeparator(.hidden)
                    }
                    if !chats.isEmpty {
                        Section(query.words.isEmpty ? "Recent" : "Chats") {
                            ForEach(chats) { chat in
                                Button { open(chat, nil) } label: {
                                    HStack(spacing: 14) {
                                        Avatar(chat: chat, size: 40, account: model.account)
                                        Text(chat.name).font(.headline).foregroundStyle(.primary)
                                    }
                                }
                            }
                        }
                    }
                    if !matches.isEmpty {
                        Section {
                            ForEach(matches) { result in
                                Button { open(model.chat(for: result.chat.room) ?? result.chat, result.event) } label: {
                                    messageLabel(result)
                                }
                            }
                        } header: {
                            if !type.isAccessibilitySize || !chats.isEmpty { Text("Messages") }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollDismissesKeyboard(.immediately)
                .overlay {
                    if loading { ProgressView().padding().background(.regularMaterial, in: Circle()) }
                    else if empty && !inlineHint {
                        if initial {
                            ContentUnavailableView("Search this chat", systemImage: "magnifyingglass",
                                description: Text("Type a word or choose a kind of attachment."))
                        } else {
                            ContentUnavailableView("No matches", systemImage: "magnifyingglass",
                                description: Text("Try another word or filter."))
                        }
                    }
                }
            }
            .navigationTitle(thread?.chat.name ?? "Search").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .task(id: query) { await run(query) }
        }
    }

    private func messageLabel(_ result: Match) -> some View {
        let name = Text(thread == nil ? result.chat.name : result.author).font(.headline)
        let date = Text(result.date, style: .date).font(.caption).foregroundStyle(.secondary)
        let preview = Text(result.preview).lineLimit(3)
        return VStack(alignment: .leading, spacing: 5) {
            if type.isAccessibilitySize {
                preview
                name
                date
            } else {
                HStack {
                    name.lineLimit(1)
                    Spacer()
                    date
                }
                preview
            }
        }
        .foregroundStyle(.primary)
        .padding(.vertical, 4)
    }

    private func filter(_ kind: SearchKind?) -> some View {
        let selected = query.kind == kind
        return Button {
            query.kind = kind
        } label: {
            Text(kind == .images ? "Photos" : kind?.rawValue.capitalized ?? "All")
                .font(.subheadline.weight(.medium)).padding(.horizontal, 14).frame(minWidth: 44, minHeight: 44)
                .foregroundStyle(selected ? Color.white : .primary)
                .background(selected ? accent.bubble : Color(uiColor: .secondarySystemFill), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func run(_ request: SearchQuery) async {
        failed = false
        let rooms = thread.map { [$0.chat] } ?? model.chats.flatMap(\.expanded)
        chats = thread == nil && request.kind == nil ? Array(model.chats.filter { chat in
            request.words.isEmpty || [chat.name, chat.network, chat.preview].contains { $0.localizedStandardContains(request.words) }
        }.prefix(40)) : []
        matches = []
        loading = false
        guard !request.words.isEmpty || request.kind != nil else { return }
        var local: [Match] = []
        for chat in rooms {
            let lines = thread?.lines ?? model.sample?.messages[chat.room] ?? model.cachedLines[chat.room] ?? []
            local += lines.filter(request.includes).map { Match(chat: chat, line: $0) }
        }
        matches = Array(local.sorted { $0.date > $1.date }.prefix(60))
        guard let account = model.account else { return }
        do {
            try await Task.sleep(for: .milliseconds(280))
            loading = matches.isEmpty && chats.isEmpty
            let remote: [FoundMessage]
            var named: [Chat] = []
            if let kind = request.kind {
                if let thread { remote = try await account.chatKind(kind, request.words, roomId: thread.room) }
                else { remote = try await account.search(kind: kind, request.words) }
            } else {
                let result = try await account.search(request.words, in: thread?.room)
                remote = result.messages + result.links
                named = result.chats.map(Chat.init)
            }
            try Task.checkCancellation()
            guard model.account === account, query == request else { return }
            var known = Set(chats.map(\.id))
            chats += named.filter { known.insert($0.id).inserted }
            var seen = Set<String>()
            matches = (remote.map(Match.init) + matches).filter { seen.insert($0.id).inserted }.sorted { $0.date > $1.date }
            loading = false
        } catch {
            guard !Task.isCancelled, query == request else { return }
            loading = false
            failed = true
        }
    }
}
