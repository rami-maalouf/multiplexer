import MatrixCore
import SwiftUI

struct SendLaterScreen: View {
    @ObservedObject var thread: Conversation
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date().addingTimeInterval(3600)
    @State private var problem = false

    var body: some View {
        NavigationStack {
            Form {
                Section(thread.chat.name) {
                    if let quote = thread.draft.quote {
                        Label(quote.text, systemImage: "arrowshape.turn.up.left").lineLimit(2).foregroundStyle(.secondary)
                    }
                    Text(thread.draft.text)
                }
                Section {
                    DatePicker("Send at", selection: $date, in: Date()...)
                } footer: {
                    Text("This server holds the message and sends it even if Mux is closed. Review it under Scheduled messages in the inbox menu.")
                }
                if problem { Text("Couldn’t schedule the message. Check the date and server settings.").foregroundStyle(.red) }
            }
            .disabled(thread.sending)
            .navigationTitle("Send later").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(thread.sending) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Schedule") { schedule() }.disabled(!thread.draft.canSend || thread.sending || date <= .now)
                }
            }
        }
        .interactiveDismissDisabled(thread.sending)
    }

    private func schedule() {
        guard let account = thread.messenger.account, thread.canSchedule, !thread.sending, thread.editing == nil else { return }
        let message = thread.draft
        thread.sending = true
        Task {
            defer { thread.sending = false }
            do {
                guard await ServerFeatures.supportsScheduling(try account.savedSession().homeserverUrl) else {
                    thread.canSchedule = false
                    problem = true
                    return
                }
                try await account.sendLater(roomId: thread.room, text: message.text, replyTo: message.quote?.id, at: date)
                if thread.draft == message { thread.draft = ComposerDraft() }
                thread.messenger.drafts[thread.room] = thread.draft
                thread.persist()
                try? await account.saveDraft(roomId: thread.room, text: thread.draft.text, replyTo: thread.draft.quote?.id)
                thread.messenger.scheduledRevision += 1
                thread.scheduledFor = date
                dismiss()
            } catch { problem = true }
        }
    }
}

struct ScheduledScreen: View {
    @ObservedObject var model: Messenger
    @Environment(\.dismiss) private var dismiss
    @State private var pending: [ScheduledMessage] = []
    @State private var selected: ScheduledMessage?
    @State private var rescheduling = false
    @State private var confirming = false
    @State private var time = Date()
    @State private var busy = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            List {
                if failed { InlineWarning(text: "Couldn’t update scheduled messages.") { Task { await reload() } } }
                ForEach(pending, id: \.id) { message in
                    let date = Date(timeIntervalSince1970: Double(message.sendAt) / 1000)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(model.chats.first { $0.room == message.roomId }?.name ?? "Conversation").font(.headline)
                        Text(message.body)
                        Text(date.formatted()).font(.footnote).foregroundStyle(.secondary)
                        HStack {
                            Button("Change time") {
                                selected = message
                                time = max(.now, date)
                                rescheduling = true
                            }
                            Spacer()
                            Button("Options", systemImage: "ellipsis.circle") { selected = message; confirming = true }
                        }.buttonStyle(.borderless)
                    }.padding(.vertical, 6)
                }
            }
            .overlay {
                if busy { ProgressView() }
                else if pending.isEmpty && !failed {
                    ContentUnavailableView("No scheduled messages", systemImage: "clock",
                        description: Text("In a supported chat, write a message and use Attach to send it later."))
                }
            }
            .disabled(busy)
            .navigationTitle("Scheduled messages").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .refreshable { await reload() }
            .task(id: model.scheduledRevision) { await reload() }
            .confirmationDialog("Change this scheduled message?", isPresented: $confirming,
                                titleVisibility: .visible, presenting: selected) { message in
                Button("Send now") { change { try await $0.sendScheduledNow(id: message.id) } }
                Button("Cancel message", role: .destructive) { change { try await $0.cancelScheduled(id: message.id) } }
            } message: { message in Text(message.body) }
            .sheet(isPresented: $rescheduling) {
                NavigationStack {
                    Form { DatePicker("Send at", selection: $time, in: Date()...) }
                        .navigationTitle("Change time").navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { rescheduling = false } }
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Save") {
                                    guard let selected else { return }
                                    rescheduling = false
                                    change { _ = try await $0.reschedule(id: selected.id, at: time) }
                                }.disabled(time <= .now)
                            }
                        }
                }.presentationDetents([.medium, .large])
            }
        }
    }

    private func change(_ operation: @escaping (MatrixAccount) async throws -> Void) {
        guard !busy, let account = model.account else { return }
        busy = true
        Task {
            do {
                try await operation(account)
                await reload()
            } catch { failed = true; busy = false }
        }
    }

    private func reload() async {
        busy = true
        defer { busy = false }
        do { pending = try await model.account?.scheduledMessages() ?? []; failed = false }
        catch { failed = true }
    }
}
