import MatrixCore
import SwiftUI

// each tab owns a different timeline, draft and reply target. a pending send
// always retains its original conversation, even if the route is dismissed.
@MainActor
final class ThreadRoute: ObservableObject {
    @Published private(set) var thread: Conversation?
    private let token: String

    init(model: Messenger, token: String) {
        self.token = token
        resume(in: model)
    }

    func resume(in model: Messenger) {
        guard thread == nil, let chat = model.resolve(token) else { return }
        model.rememberRoute(token, chat: chat)
        thread = Conversation(model, chat)
    }

    func select(_ room: String) {
        guard let thread, !thread.sending, thread.editing == nil, room != thread.room, thread.chat.rooms.contains(room) else { return }
        thread.close()
        let chat = thread.chat.opening(room)
        thread.messenger.rememberRoute(token, chat: chat)
        self.thread = Conversation(thread.messenger, chat)
    }
}

struct RoutedThread: View {
    @ObservedObject var route: ThreadRoute
    @ObservedObject var model: Messenger
    let back: () -> Void
    let copyText: (String) -> Void
    var body: some View {
        if let thread = route.thread {
            ThreadScreen(thread: thread, model: model, back: back, switchRoom: route.select, copyText: copyText)
                .id(thread.room)
        } else {
            ProgressView("Opening chat…")
                .task(id: model.phase) {
                    guard model.phase != .restoring else { return }
                    route.resume(in: model)
                    if route.thread == nil { back() }
                }
        }
    }
}

struct DestinationTabs: View {
    let choices: [Destination]
    let room: String
    let switchRoom: (String) -> Void
    @AppStorage("accent") private var accent = Accent.blue

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(choices) { item in
                        let current = item.id == room
                        let repeated = choices.filter { $0.network == item.network }.count > 1
                        Button { switchRoom(item.id) } label: {
                            HStack {
                                NetworkMark(network: item.network, size: 21)
                                Text(repeated ? item.name : item.network.capitalized).lineLimit(1)
                            }
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(current ? Color.white : .primary)
                            .padding(.horizontal, 14).frame(minHeight: 40)
                            .background(current ? accent.bubble : Color(uiColor: .secondarySystemFill), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(current ? .isSelected : [])
                        .id(item.id)
                    }
                }.padding(.horizontal, 14).padding(.vertical, 6)
            }
            .scrollIndicators(.hidden)
            .onAppear { proxy.scrollTo(room, anchor: .center) }
        }
    }
}

struct MergeScreen: View {
    @ObservedObject var model: Messenger
    let chats: [Chat]
    var merged: () -> Void
    @State private var name = ""
    @State private var selected = ""
    @State private var busy = false
    @State private var failed = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Chat name", text: $name)
                } footer: {
                    Text("Each chat keeps its own history and recipients. Choose a tab before you send.")
                }
                Section {
                    ForEach(chats) { chat in
                        Button { selected = chat.id } label: {
                            HStack {
                                Avatar(chat: chat, size: 40, account: model.account)
                                VStack(alignment: .leading) {
                                    Text(chat.name)
                                    Text(chat.network.capitalized).font(.footnote).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if chat.id == selected { Image(systemName: "checkmark").foregroundStyle(.tint) }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(chat.id == selected ? .isSelected : [])
                    }
                } header: {
                    Text("Default chat")
                } footer: {
                    Text("New replies open on the network they came from. Otherwise this chat opens first.")
                }
                if failed { Text("Couldn’t merge the chats. Try again.").foregroundStyle(.red) }
            }
            .disabled(busy)
            .navigationTitle("Merge chats").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(busy) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Merge") {
                        busy = true
                        Task {
                            defer { busy = false }
                            do { try await model.merge(chats, name: name, preferred: selected); merged() }
                            catch { failed = true }
                        }
                    }.disabled(busy || selected.isEmpty || chats.count < 2 || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                name = chats.first?.name ?? ""
                selected = chats.first?.id ?? ""
            }
        }
        .interactiveDismissDisabled(busy)
    }
}

extension Messenger {
    func merge(_ selected: [Chat], name: String, preferred: String) async throws {
        let ids = selected.map(\.id)
        guard ids.count >= 2, ids.contains(preferred), selected.allSatisfy({ $0.destinations == nil }) else {
            throw MatrixCoreError.mergeNeedsTwo
        }
        if let account {
            try await account.merge(rooms: ids, name: name, defaultRoom: preferred)
            await refresh()
            requestRefresh()
        } else if isSample, let lead = selected.first {
            let id = UUID().uuidString
            sampleMerges[id] = selected
            let combined = Chat(id: id, name: name, network: lead.network, preview: lead.preview,
                                date: lead.date, own: lead.own, count: selected.reduce(0) { $0 + $1.count },
                                pinned: selected.contains(where: \.pinned), opens: preferred,
                                destinations: selected.map { Destination(id: $0.id, name: $0.name, network: $0.network) })
            chats.removeAll { ids.contains($0.id) }
            chats.insert(combined.opening(preferred), at: 0)
        }
    }

    func unmerge(_ chat: Chat) async {
        if let account {
            do { try await account.unmerge(chat.id); requestRefresh() }
            catch { notice = "Couldn’t separate the chats." }
        } else if let rooms = sampleMerges.removeValue(forKey: chat.id) {
            chats.removeAll { $0.id == chat.id }
            chats += rooms.map { original in
                var updated = original
                if let last = sample?.messages[original.id]?.last {
                    updated.preview = last.summary
                    updated.own = last.own
                    updated.date = last.date
                }
                return updated
            }
            chats.sort { $0.date > $1.date }
        }
    }
}
