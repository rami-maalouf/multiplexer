import SwiftUI
import MatrixCore

struct FilterSheet: View {
    @ObservedObject var model: Messenger
    @Environment(\.dismiss) private var dismiss
    @State private var labelsFailed = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Mailbox.allCases) { box in
                        Button {
                            model.select(box)
                            dismiss()
                        } label: {
                            HStack {
                                Label(box.rawValue, systemImage: box == .inbox ? "tray" : box == .low ? "arrow.down.circle" : "archivebox")
                                Spacer()
                                if model.network.isEmpty && model.customList == nil && model.box == box { Image(systemName: "checkmark") }
                                Text(String(model.chats.filter { $0.box == box }.count)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section {
                    Button {
                        model.select(.inbox, custom: .reminders)
                        dismiss()
                    } label: {
                        HStack {
                            Label("Reminders", systemImage: "clock")
                            Spacer()
                            if model.customList == .reminders { Image(systemName: "checkmark") }
                            Text(String(model.chats.filter { $0.reminder != nil }.count)).foregroundStyle(.secondary)
                        }
                    }
                    if model.account != nil {
                        NavigationLink { RequestList(model: model) } label: {
                            Label("Requests", systemImage: "envelope.open")
                        }
                    }
                }
                if model.phase != .offline {
                    Section("Labels") {
                        ForEach(model.labels) { label in
                            Button {
                                model.select(.inbox, custom: .label(label.id))
                                dismiss()
                            } label: {
                                HStack {
                                    Label(label.name, systemImage: "tag")
                                    Spacer()
                                    if model.customList == .label(label.id) { Image(systemName: "checkmark") }
                                    Text(String(model.chats.filter(label.includes).count)).foregroundStyle(.secondary)
                                }
                            }
                        }
                        if labelsFailed { Text("Couldn’t load labels.").foregroundStyle(.secondary) }
                        NavigationLink { ManageLabels(model: model) } label: {
                            Label("Manage labels", systemImage: "tag.circle")
                        }
                    }
                }
                Section("Networks") {
                    ForEach(Set(model.chats.flatMap(\.networks)).sorted(), id: \.self) { name in
                        Button {
                            model.select(.inbox)
                            model.network = name
                            dismiss()
                        } label: {
                            HStack {
                                NetworkMark(network: name, size: 26)
                                Text(name.capitalized)
                                Spacer()
                                if model.network == name { Image(systemName: "checkmark") }
                                Text(String(model.chats.filter { $0.box == .inbox && $0.networks.contains(name) }.count))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .buttonStyle(.plain)
            .task {
                do { try await model.loadLabels(); labelsFailed = false }
                catch { labelsFailed = true }
            }
            .navigationTitle("Inboxes").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}

struct SavedScreen: View {
    @ObservedObject var model: Messenger
    var open: (Chat, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var error = false
    var body: some View {
        NavigationStack {
            List(model.saved) { item in
                let chat = model.chat(for: item.room)
                Button { if let chat { open(chat, item.line.event) } } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(chat?.name ?? item.line.sender).font(.headline)
                        Text(item.line.summary)
                        Text(item.line.date.formatted()).font(.caption).foregroundStyle(.secondary)
                    }
                }.buttonStyle(.plain).disabled(chat == nil)
                .swipeActions {
                    Button("Remove", role: .destructive) {
                        Task { do { try await model.bookmark(item) } catch { self.error = true } }
                    }
                }
            }
            .overlay {
                if model.saved.isEmpty {
                    ContentUnavailableView("No saved messages", systemImage: "bookmark",
                        description: Text("Touch and hold a message to save it here."))
                }
            }
            .navigationTitle("Saved messages").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .task { await model.loadBookmarks() }
            .alert("Couldn’t remove the bookmark", isPresented: $error) {}
        }
    }
}

struct NewChat: View {
    @ObservedObject var model: Messenger
    var forwarding = false
    var open: (Chat) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var network = "matrix"
    @State private var accounts: [ConversationAccount] = []
    @State private var busy = false
    @State private var problem = false
    @State private var confirm = false
    var body: some View {
        NavigationStack {
            List {
                if !model.isSample && !forwarding {
                    Section("New conversation") {
                        if accounts.contains(where: { $0.id != "matrix" }) {
                            Picker("Account", selection: $network) {
                                Text("Matrix").tag("matrix")
                                ForEach(accounts.filter { $0.id != "matrix" }, id: \.id) { Text($0.name).tag($0.id) }
                            }
                        }
                        Button { confirm = true } label: {
                            if busy { ProgressView() }
                            else { Label("Start chat", systemImage: "plus.message") }
                        }.disabled(query.isEmpty || busy)
                        if problem { Text("Couldn’t start a chat. Check the address and try again.").foregroundStyle(.red) }
                    }
                }
                Section("Recent") {
                    ForEach(model.chats.flatMap(\.expanded).filter { query.isEmpty || $0.name.localizedStandardContains(query) || $0.destination.localizedStandardContains(query) }, id: \.room) { chat in
                        Button { open(chat) } label: {
                            HStack(spacing: 12) {
                                Avatar(chat: chat, size: 42, account: model.account)
                                Text(chat.destinations == nil ? chat.name : chat.name + " · " + chat.destination)
                            }
                        }.buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle(forwarding ? "Forward to" : "New chat").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel") { dismiss() }.disabled(busy) }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: model.isSample || forwarding ? "Search chats" : "Name or full user ID")
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            .interactiveDismissDisabled(busy)
            .task { if !forwarding { accounts = (try? await model.account?.conversationAccounts().items) ?? [] } }
            .confirmationDialog("Start a chat with \(query)?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Start chat") { Task { await start() } }
            }
        }
    }

    private func start() async {
        guard let account = model.account else { return }
        busy = true
        defer { busy = false }
        let recipient = query.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let room = try await account.startConversation(accountId: network, identifier: recipient)
            model.requestRefresh()
            let chat = model.chats.first { $0.room == room } ?? Chat(id: room, name: recipient,
                network: accounts.first { $0.id == network }?.network ?? "matrix", preview: "", date: .now)
            open(chat)
        } catch { problem = true }
    }
}
