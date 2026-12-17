import MatrixCore
import SwiftUI

extension Messenger {
    func loadLabels() async throws {
        guard let account else { return }
        let available = try await account.labels()
        guard account === self.account else { return }
        labels = available.map { InboxLabel(id: $0.id, name: $0.name, members: Set($0.roomIds)) }
        if case .label(let id) = customList, !labels.contains(where: { $0.id == id }) { select(.inbox) }
    }

    func nameLabel(_ label: InboxLabel?, _ name: String) async throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw LabelError.emptyName }
        guard !labels.contains(where: { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame && $0.id != label?.id })
        else { throw LabelError.duplicateName }
        if let account {
            if let label { try await account.renameLabel(id: label.id, name: name) }
            else { _ = try await account.createLabel(name: name) }
            try await loadLabels()
        } else if isSample {
            if let label, let i = labels.firstIndex(where: { $0.id == label.id }) { labels[i].name = name }
            else { labels.append(InboxLabel(id: UUID().uuidString, name: name, members: [])) }
        }
    }

    func deleteLabel(_ label: InboxLabel) async throws {
        if let account { try await account.deleteLabel(id: label.id) }
        labels.removeAll { $0.id == label.id }
        if customList == .label(label.id) { select(.inbox) }
    }

    func assign(_ label: InboxLabel, to chats: [Chat]) async throws {
        let include = !chats.allSatisfy(label.includes)
        if let account {
            try await account.setLabel(id: label.id, roomIds: chats.map(\.id), included: include)
            try await loadLabels()
        } else if isSample, let index = labels.firstIndex(where: { $0.id == label.id }) {
            if include { labels[index].members.formUnion(chats.map(\.id)) }
            else { labels[index].members.subtract(chats.map(\.id)) }
        }
    }

    func remind(_ chat: Chat, at date: Date?) async throws {
        if let account {
            if let date { try await account.setReminder(roomId: chat.room, at: date) }
            else { for room in chat.rooms { try await account.clearReminder(roomId: room) } }
            requestRefresh()
        }
        if let i = chats.firstIndex(where: { $0.id == chat.id }) { chats[i].reminder = date }
        syncReminders()
    }
}

struct ManageLabels: View {
    @ObservedObject var model: Messenger
    var targets: [Chat] = []
    @State private var name = ""
    @State private var editing: InboxLabel?
    @State private var deleting: InboxLabel?
    @State private var naming = false
    @State private var busy = false
    @State private var issue: String?

    var body: some View {
        List {
            if let issue { InlineWarning(text: issue) { perform { try await model.loadLabels() } } }
            Section {
                ForEach(model.labels) { label in
                    HStack {
                        let included = !targets.isEmpty && targets.allSatisfy(label.includes)
                        let mixed = !included && targets.contains(where: label.includes)
                        Button {
                            if targets.isEmpty { rename(label) }
                            else { perform { try await model.assign(label, to: targets) } }
                        } label: {
                            HStack {
                                Image(systemName: targets.isEmpty ? "tag" : included ? "checkmark.circle.fill" : mixed ? "minus.circle" : "circle")
                                    .foregroundStyle(.tint)
                                Text(label.name)
                                Spacer()
                                Text(String(model.chats.filter(label.includes).count)).foregroundStyle(.secondary)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        .accessibilityValue(included ? "Selected" : mixed ? "Some selected" : "")
                        Menu {
                            Button("Rename", systemImage: "pencil") { rename(label) }
                            Button("Delete label", systemImage: "trash", role: .destructive) { deleting = label }
                        } label: { Image(systemName: "ellipsis.circle").frame(width: 44, height: 44) }
                        .menuStyle(.button).buttonStyle(.borderless).accessibilityLabel("Edit " + label.name)
                    }
                }
                Button("New label", systemImage: "plus") { rename(nil) }
            } footer: {
                Text(targets.isEmpty ? "Open a chat’s info to add it to a label." : "Tap a label to add or remove the selected chats. Only you see your labels.")
            }
        }
        .navigationTitle("Labels").navigationBarTitleDisplayMode(.inline)
        .disabled(busy)
        .overlay { if busy { ProgressView() } }
        .task { do { try await model.loadLabels() } catch { issue = "Couldn’t load labels." } }
        .alert(editing == nil ? "New label" : "Rename label", isPresented: $naming) {
            TextField("Label name", text: $name)
            Button("Save") {
                let label = editing, value = name
                perform { try await model.nameLabel(label, value) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete this label? Its chats will stay where they are.", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible, presenting: deleting) { label in
                Button("Delete label", role: .destructive) { perform { try await model.deleteLabel(label) } }
        }
    }

    private func rename(_ label: InboxLabel?) {
        editing = label
        name = label?.name ?? ""
        naming = true
    }

    private func perform(_ update: @escaping () async throws -> Void) {
        guard !busy else { return }
        busy = true
        issue = nil
        Task {
            defer { busy = false }
            do { try await update() }
            catch let error as LabelError { issue = error.localizedDescription }
            catch { issue = "Couldn’t update your labels." }
        }
    }
}

struct ReminderScreen: View {
    @ObservedObject var model: Messenger
    let chat: Chat
    @Environment(\.dismiss) private var dismiss
    @State private var when = Date().addingTimeInterval(3600)
    @State private var busy = false
    @State private var error = false
    @State private var noAlerts = false

    var body: some View {
        Form {
            Section {
                DatePicker("Remind me", selection: $when, in: Date()...)
                Button(chat.reminder == nil ? "Set reminder" : "Update reminder") { save(when) }
                if chat.reminder != nil { Button("Remove reminder", role: .destructive) { save(nil) } }
            } footer: {
                Text(model.isSample ? "This sample reminder stays in Mux until you reply." :
                    "Find this chat in Reminders until you reply. Allow notifications for a private alert on this iPhone.")
            }
            if busy { ProgressView() }
            if error { Text("Couldn’t change the reminder. Try again.").foregroundStyle(.red) }
        }
        .disabled(busy)
        .navigationTitle("Remind me").navigationBarTitleDisplayMode(.inline)
        .alert("Reminder saved in Mux", isPresented: $noAlerts) {
            Button("Open Settings") {
                dismiss()
                openMuxSettings(notifications: true)
            }
            Button("Not now", role: .cancel) { dismiss() }
        } message: {
            Text("Notifications are off. Allow them in Settings for alerts on this iPhone.")
        }
        .onAppear { if let date = chat.reminder, date > .now { when = date } }
    }

    private func save(_ date: Date?) {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await model.remind(chat, at: date)
                if date != nil && model.account != nil {
                    guard await model.alerts.authorize() else { noAlerts = true; return }
                    model.syncReminders(force: true)
                }
                dismiss()
            } catch { self.error = true }
        }
    }
}

struct RequestList: View {
    @ObservedObject var model: Messenger
    @State private var requests: [ChatRequest] = []
    @State private var busy = true
    @State private var failed = false
    @State private var declining: ChatRequest?

    var body: some View {
        List(requests, id: \.id) { item in
            VStack(alignment: .leading, spacing: 10) {
                Text(item.name).font(.headline)
                Text(item.inviterName.isEmpty ? item.inviterId : item.inviterName).foregroundStyle(.secondary)
                HStack {
                    Button("Accept") { Task { await answer(item, accept: true) } }.buttonStyle(.borderedProminent)
                    Button("Decline", role: .destructive) { declining = item }.buttonStyle(.bordered)
                }
            }.padding(.vertical, 6)
        }
        .navigationTitle("Requests").navigationBarTitleDisplayMode(.inline)
        .disabled(busy)
        .refreshable { await reload() }
        .overlay {
            if busy { ProgressView() }
            else if failed { InlineWarning(text: "Couldn’t update requests.") { Task { await reload() } } }
            else if requests.isEmpty { ContentUnavailableView("No chat requests", systemImage: "tray") }
        }
        .task { await reload() }
        .confirmationDialog("Decline this request?", isPresented: Binding(
            get: { declining != nil }, set: { if !$0 { declining = nil } }), titleVisibility: .visible, presenting: declining) { request in
                Button("Decline", role: .destructive) { Task { await answer(request, accept: false) } }
        }
    }

    private func answer(_ request: ChatRequest, accept: Bool) async {
        guard let account = model.account, !busy else { return }
        busy = true
        do {
            if accept { try await account.accept(request: request.id) }
            else { try await account.decline(request: request.id) }
            model.requestRefresh()
            await reload()
        } catch { failed = true; busy = false }
    }

    private func reload() async {
        busy = true
        defer { busy = false }
        do { requests = try await model.account?.requests() ?? []; failed = false }
        catch { failed = true }
    }
}
