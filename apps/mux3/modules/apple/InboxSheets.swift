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
                if model.phase != .offline {
                    CommunityFilters(model: model) { dismiss() }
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
    @State private var contacts: [ConversationContact] = []
    @State private var searching = false
    @State private var busy = false
    @State private var error: String?
    @State private var recipient: String?
    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var composing: Bool { !forwarding && model.account != nil }
    private var recent: [Chat] {
        model.chats.flatMap(\.expanded).filter {
            term.isEmpty || $0.name.localizedStandardContains(term) || $0.destination.localizedStandardContains(term)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if composing {
                    Section {
                        if accounts.contains(where: { $0.id != "matrix" }) {
                            Picker("Account", selection: $network) {
                                Text("Matrix").tag("matrix")
                                ForEach(accounts.filter { $0.id != "matrix" }, id: \.id) { Text($0.name).tag($0.id) }
                            }
                        }
                        if term.isEmpty {
                            NavigationLink { NewRoom(model: model, open: open) } label: {
                                Label("New private group", systemImage: "person.2.badge.plus")
                            }
                        } else if contacts.isEmpty && !searching && (network != "matrix" || term.hasPrefix("@")) {
                            Button { recipient = term } label: {
                                Label("Start chat with " + term, systemImage: "plus.message")
                            }
                        }
                        if busy || searching { ProgressView() }
                        if let error { Text(error).foregroundStyle(.red) }
                    } header: {
                        if term.isEmpty { Text("New conversation") }
                    }
                    if !contacts.isEmpty {
                        Section("Contacts") {
                            ForEach(contacts, id: \.id) { contact in
                                Button { recipient = contact.identifier } label: {
                                    HStack(spacing: 12) {
                                        NetworkMark(network: contact.network, size: 28)
                                        VStack(alignment: .leading) {
                                            Text(contact.name)
                                            if contact.name != contact.identifier {
                                                Text(contact.identifier).font(.footnote).foregroundStyle(.secondary)
                                            }
                                        }
                                    }
                                }.buttonStyle(.plain)
                            }
                        }
                    } else if !term.isEmpty && !searching && error == nil && network == "matrix" && !term.hasPrefix("@") {
                        Text("No directory matches. You can also enter a full Matrix ID.").foregroundStyle(.secondary)
                    }
                }
                let matches = recent
                Section {
                    ForEach(matches, id: \.room) { chat in
                        Button { open(chat) } label: {
                            HStack(spacing: 12) {
                                Avatar(chat: chat, size: 42, account: model.account)
                                VStack(alignment: .leading) {
                                    Text(chat.destination)
                                    Text(chat.network.capitalized).font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                        }.buttonStyle(.plain)
                    }
                } header: {
                    if !matches.isEmpty { Text("Recent") }
                }
                if matches.isEmpty && !composing { ContentUnavailableView.search(text: term) }
            }
            .disabled(busy)
            .navigationTitle(forwarding ? "Forward to" : "New chat").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel") { dismiss() }.disabled(busy) }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: composing ? "Name or full user ID" : "Search chats")
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            .interactiveDismissDisabled(busy)
            .task {
                if composing { accounts = (try? await model.account?.conversationAccounts().items) ?? [] }
            }
            .task(id: [network, term]) { await search() }
            .confirmationDialog("Start a chat with \(recipient ?? "")?", isPresented: Binding(
                get: { recipient != nil }, set: { if !$0 { recipient = nil } }), titleVisibility: .visible, presenting: recipient) { id in
                Button("Start chat") { Task { await start(id) } }
            }
        }
    }

    private func search() async {
        contacts = []
        error = nil
        searching = false
        guard composing, let account = model.account, !term.isEmpty else { return }
        searching = true
        defer { if !Task.isCancelled { searching = false } }
        do {
            try await Task.sleep(for: .milliseconds(330))
            let result = try await account.conversationContacts(accountId: network, query: term)
            guard !Task.isCancelled else { return }
            contacts = result.items
            if !result.problem.isEmpty { error = result.problem }
        } catch {
            if !Task.isCancelled { self.error = "Couldn’t search contacts. You can still enter a full ID." }
        }
    }

    private func start(_ id: String) async {
        guard let account = model.account, !busy else { return }
        busy = true
        defer { busy = false }
        let selected = network
        do {
            let room = try await account.startConversation(accountId: selected, identifier: id)
            guard account === model.account else { return }
            model.requestRefresh()
            open(model.chat(for: room) ?? Chat(id: room, name: id,
                network: accounts.first { $0.id == selected }?.network ?? "matrix", preview: "", date: .now))
        } catch { self.error = "Couldn’t start a chat. Check the address and your homeserver." }
    }
}
