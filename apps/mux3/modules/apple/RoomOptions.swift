import MatrixCore
import SwiftUI

struct NewRoom: View {
    @ObservedObject var model: Messenger
    var open: (Chat) -> Void
    @State private var name = ""
    @State private var busy = false
    @State private var error = false

    var body: some View {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        Form {
            Section {
                TextField("Group name", text: $name)
            } footer: {
                Text("This creates a private, encrypted Matrix room. Invite people from Chat info.")
            }
            if error { Text("Couldn’t create the group. Check your inbox before trying again.").foregroundStyle(.red) }
            if busy { ProgressView("Creating group…") }
        }
        .disabled(busy)
        .navigationTitle("New group").navigationBarTitleDisplayMode(.inline)
        .interactiveDismissDisabled(busy)
        .navigationBarBackButtonHidden(busy)
        .toolbar {
            Button("Create") {
                guard let account = model.account else { return }
                busy = true
                Task {
                    defer { busy = false }
                    do {
                        let id = try await account.createRoom(name: title, encrypted: true)
                        guard model.account === account else { return }
                        model.requestRefresh()
                        open(Chat(id: id, name: title, network: "matrix", preview: "", date: .now, direct: false))
                    } catch { self.error = true }
                }
            }.disabled(title.isEmpty || busy)
        }
    }
}

struct RoomOptions: View {
    @ObservedObject var model: Messenger
    @Binding var details: ChatInfo?
    let info: ChatInfo
    @State private var name: String?
    @State private var inviting = false
    @State private var user = ""
    @State private var problem: String?
    @State private var busy = false
    @State private var invited: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let nickname = name ?? info.customName
        let trimmed = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = user.trimmingCharacters(in: .whitespacesAndNewlines)
        Form {
            Section {
                TextField(info.roomName, text: Binding(get: { nickname }, set: { name = $0 }))
                    .accessibilityLabel("Custom name")
                Button("Save name") {
                    update { account in
                        try await account.setCustomName(roomId: info.id, name: trimmed)
                        var copy = info
                        copy.customName = trimmed
                        copy.name = trimmed.isEmpty ? info.roomName : trimmed
                        details = copy
                        model.requestRefresh()
                        dismiss()
                    }
                }.disabled(trimmed == info.customName)
            } header: {
                Text("Name for me")
            } footer: {
                Text("Only your account sees this name. Clear it to use the original name.")
            }
            if !info.isOneToOne, info.canRename || info.canChangePicture, let account = model.account {
                Section("Everyone") {
                    NavigationLink {
                        GroupEditor(account: account, info: info) { updated in
                            details = updated
                            model.requestRefresh()
                        }
                    } label: {
                        Label("Edit group", systemImage: "pencil")
                    }
                }
            }
            if info.canInvite {
                Section("Invite someone") {
                    TextField("@user:server", text: $user)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .onChange(of: user) { _, value in if !value.isEmpty { invited = nil } }
                    Button("Invite") { inviting = true }.disabled(!target.hasPrefix("@") || !target.contains(":"))
                    if let invited { Label("Invited " + invited, systemImage: "checkmark.circle") }
                }
            }
            if let problem { Text(problem).foregroundStyle(.red) }
            if busy { ProgressView() }
        }
        .disabled(busy)
        .interactiveDismissDisabled(busy)
        .navigationBarBackButtonHidden(busy)
        .navigationTitle("Chat options").navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Invite \(target) to \(info.roomName)?", isPresented: $inviting, titleVisibility: .visible) {
            Button("Send invitation") {
                update { account in
                    try await account.invite(roomId: info.id, userId: target)
                    user = ""
                    invited = target
                }
            }
        }
    }

    private func update(_ work: @escaping (MatrixAccount) async throws -> Void) {
        guard let account = model.account, !busy else { return }
        busy = true
        problem = nil
        Task {
            defer { busy = false }
            do { try await work(account) }
            catch { problem = "Couldn’t update this chat. Check the details and try again." }
        }
    }
}
