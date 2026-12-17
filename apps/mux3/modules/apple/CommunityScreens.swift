import MatrixCore
import SwiftUI

extension Messenger {
    func loadCommunities() async throws {
        guard let account else { return }
        let spaces = try await account.communities()
        guard self.account === account, !Task.isCancelled else { return }
        communities = spaces.map { InboxLabel(id: $0.id, name: $0.name, members: $0.rooms) }
    }

    func createSpace(name: String) async throws {
        let id: String
        if let account {
            id = try await account.createSpace(name: name)
            guard self.account === account else { return }
        } else if isSample {
            id = UUID().uuidString
        } else { throw CancellationError() }
        // the new space can precede the next graph refresh.
        if !communities.contains(where: { $0.id == id }) {
            communities.append(InboxLabel(id: id, name: name, members: []))
            communities.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }

    func add(_ chat: Chat, to space: InboxLabel) async throws {
        if let account {
            try await account.addToSpace(roomId: chat.room, spaceId: space.id)
            guard self.account === account else { return }
        } else if !isSample { throw CancellationError() }
        if let i = communities.firstIndex(where: { $0.id == space.id }) {
            communities[i].members.insert(chat.room)
        }
        requestRefresh()
    }
}

struct CommunityFilters: View {
    @ObservedObject var model: Messenger
    let close: () -> Void
    @State private var failed = false

    var body: some View {
        Section("Communities") {
            ForEach(model.communities) { space in
                Button {
                    model.select(.inbox, custom: .community(space.id))
                    close()
                } label: {
                    HStack {
                        Label(space.name, systemImage: "person.3")
                        Spacer()
                        if model.customList == .community(space.id) { Image(systemName: "checkmark") }
                        let count = model.chats.filter { $0.box == .inbox && space.includes($0) && $0.unread && !$0.muted }.count
                        if count > 0 { Text(String(count)).foregroundStyle(.secondary).accessibilityLabel("\(count) unread") }
                    }
                }
            }
            if failed { InlineWarning(text: "Couldn’t refresh communities.") { Task { await load() } } }
            NavigationLink { NewSpace(model: model) } label: {
                Label("New space", systemImage: "plus.circle")
            }
        }
        .task { await load() }
    }

    private func load() async {
        do { try await model.loadCommunities(); failed = false }
        catch { failed = true }
    }
}

private struct NewSpace: View {
    @ObservedObject var model: Messenger
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var busy = false
    @State private var failed = false

    var body: some View {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        Form {
            Section {
                TextField("Space name", text: $name)
            } footer: {
                Text("A private Matrix space groups chats together. Open a chat’s info to add it to the space.")
            }
            if failed { Text("Couldn’t create this space. Check your connection.").foregroundStyle(.red) }
        }
        .navigationTitle("New space").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Create") {
                busy = true
                Task {
                    defer { busy = false }
                    do { try await model.createSpace(name: title); dismiss() }
                    catch { failed = true }
                }
            }.disabled(busy || title.isEmpty)
        }
        .disabled(busy)
        .interactiveDismissDisabled(busy)
        .navigationBarBackButtonHidden(busy)
    }
}

struct AddToSpace: View {
    @ObservedObject var model: Messenger
    let chat: Chat
    @State private var available: [InboxLabel] = []
    @State private var busy = true
    @State private var error: String?
    @State private var selected: InboxLabel?

    var body: some View {
        List {
            if let error { InlineWarning(text: error) { Task { await load() } } }
            Section {
                ForEach(available) { space in
                    let member = space.members.contains(chat.room)
                    Button { selected = space } label: {
                        HStack {
                            Label(space.name, systemImage: "person.3")
                            Spacer()
                            if member { Image(systemName: "checkmark").accessibilityLabel("Already added") }
                        }
                    }.disabled(member)
                }
            } footer: {
                if !busy && error == nil {
                    Text(available.isEmpty ? "Create a space in Inboxes or ask a space admin for permission to add chats." :
                        "Members of a space can see which chats it contains.")
                }
            }
        }
        .overlay { if busy { ProgressView() } }
        .disabled(busy)
        .navigationTitle("Add to a space").navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .confirmationDialog("Add \(chat.destination) to \(selected?.name ?? "space")?", isPresented: Binding(
            get: { selected != nil }, set: { if !$0 { selected = nil } }), titleVisibility: .visible, presenting: selected) { space in
            Button("Add chat") { Task { await add(space) } }
        } message: { _ in Text("The chat will be listed for the members of this space.") }
    }

    private func load() async {
        busy = true
        defer { busy = false }
        do {
            if let account = model.account {
                available = try await account.editableCommunities(for: chat.room).map {
                    InboxLabel(id: $0.id, name: $0.name, members: $0.rooms)
                }
            } else { available = model.communities }
            error = nil
        } catch { self.error = "Couldn’t load editable spaces." }
    }

    private func add(_ space: InboxLabel) async {
        busy = true
        defer { busy = false }
        do {
            try await model.add(chat, to: space)
            if let i = available.firstIndex(where: { $0.id == space.id }) { available[i].members.insert(chat.room) }
            error = nil
        } catch { self.error = "Couldn’t update this space." }
    }
}
