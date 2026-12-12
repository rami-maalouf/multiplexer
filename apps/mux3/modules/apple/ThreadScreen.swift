import SwiftUI
import MatrixCore
import UniformTypeIdentifiers

private struct TranscriptPosition: Equatable {
    let atEnd: Bool
    let height: CGFloat
}

struct ThreadScreen: View {
    @ObservedObject var thread: Conversation
    @ObservedObject var model: Messenger
    var back: () -> Void
    var switchRoom: (String) -> Void
    let copyText: (String) -> Void
    @AppStorage("accent") private var accent = Accent.blue
    @AppStorage("receipts") private var receipts = false
    @State private var typing = false
    @State private var pasted: [NSItemProvider] = []
    @State private var deleting: ChatLine?
    @State private var copyingPhoto: ChatLine?
    @State private var info = false
    @State private var voice = false
    @State private var searching = false
    @State private var scheduling = false
    @State private var link: MessageLink?
    @State private var reacting: ChatLine?
    @State private var match: String?
    @State private var atBottom = true
    @State private var viewportHeight: CGFloat = 0
    @State private var reported: String?
    @State private var forward: ChatLine?
    @State private var pendingForward: Chat?
    @State private var selected: ChatLine?
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(spacing: 0) {
            header
            if let choices = thread.chat.destinations {
                DestinationTabs(choices: choices, room: thread.room, switchRoom: switchRoom)
                    .disabled(thread.sending || thread.editing != nil)
            }
            if model.phase == .offline { OfflineNotice(model: model) }
            if let notice = thread.notice {
                InlineWarning(text: notice) {
                    thread.notice = nil
                    thread.requestRefresh()
                }
            }
            transcript
                .overlay(alignment: .top) {
                    if copyingPhoto != nil {
                        Label("Copying photo…", systemImage: "doc.on.doc")
                            .font(.subheadline).padding(.horizontal, 14).padding(.vertical, 9)
                            .background(.regularMaterial, in: Capsule()).padding(.top, 8)
                            .allowsHitTesting(false)
                    }
                }
            if let date = thread.scheduledFor {
                Label("Scheduled for " + date.formatted(), systemImage: "clock.badge.checkmark")
                    .font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .accessibilityIdentifier("scheduled-confirmation")
            }
            composer.layoutPriority(1)
        }
        .tint(accent.color)
        .onAppear { thread.start() }
        .task(id: copyingPhoto?.id) {
            if let photo = copyingPhoto { await copyPhoto(photo) }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            copyingPhoto = nil
        }
        .task(id: model.scheduling) {
            guard model.scheduling, let account = model.account else { thread.canSchedule = false; return }
            thread.canSchedule = (try? await account.canSendLater(roomId: thread.room)) == true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            thread.persist()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            thread.requestRefresh()
            markRead()
        }
        .onChange(of: thread.loading) { _, loading in
            if !loading { markRead() }
        }
        .task(id: thread.draft) {
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            if !thread.loading { thread.persist() }
        }
        .sheet(isPresented: $searching, onDismiss: {
            if let match { self.match = nil; thread.seek(match) }
        }) {
            SearchScreen(model: model, thread: thread) { _, event in
                match = event
                searching = false
            }
        }
        .task(id: thread.scheduledFor) {
            guard thread.scheduledFor != nil else { return }
            do { try await Task.sleep(for: .seconds(4)) } catch { return }
            thread.scheduledFor = nil
        }
        .task(id: thread.highlight) {
            guard thread.highlight != nil else { return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            withAnimation { thread.highlight = nil }
        }
        .environment(\.openURL, OpenURLAction { url in
            guard let page = MessageLink(url) else { return .discarded }
            typing = false
            UIApplication.shared.open(url, options: [.universalLinksOnly: true]) { opened in
                if !opened, model.active === thread { link = page }
            }
            return .handled
        })
        .sheet(item: $link) { page in LinkBrowser(link: page).ignoresSafeArea() }
        .sheet(item: $reacting) { item in
            ReactionPicker { key in Task { await thread.react(item, key: key) } }
        }
        .sheet(isPresented: $scheduling) { SendLaterScreen(thread: thread) }
        .sheet(isPresented: $voice) { VoiceNoteScreen(thread: thread) }
        .sheet(isPresented: $info) { ChatDetailsSheet(thread: thread, model: model, copyText: copyText) }
        .sheet(item: $forward) { line in
            NewChat(model: model, forwarding: true) { chat in selected = line; pendingForward = chat; forward = nil }
        }
        .confirmationDialog("Forward to \(pendingForward?.destination ?? "chat")?", isPresented: Binding(
            get: { pendingForward != nil }, set: { if !$0 { pendingForward = nil } }), titleVisibility: .visible,
            presenting: pendingForward) { chat in
                Button("Forward") {
                    if let selected { Task { await thread.forward(selected, to: chat) } }
                }
        }
        .confirmationDialog("Delete this message for everyone?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible,
            presenting: deleting) { line in
                Button("Delete message", role: .destructive) { Task { await thread.remove(line) } }
        }
    }

    private var header: some View {
        let chat = model.chat(for: thread.room) ?? thread.chat
        return HStack(spacing: 8) {
            CircleAction(icon: "chevron.left", label: "Back") { typing = false; back() }
            Button { info = true } label: {
                HStack(spacing: 10) {
                    if !type.isAccessibilitySize { Avatar(chat: chat, size: 40, account: model.account) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(chat.name).font(.headline)
                            .lineLimit(type.isAccessibilitySize && !typing ? 2 : 1).minimumScaleFactor(0.75)
                        if !type.isAccessibilitySize {
                            Text(chat.network.capitalized).foregroundStyle(.secondary).font(.caption)
                        }
                    }
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Chat info, " + chat.name)
            CircleAction(icon: "magnifyingglass", label: "Search messages") { typing = false; searching = true }
        }
        .padding(.horizontal, 14).padding(.vertical, 7)
        .background(.bar)
    }

    private var transcript: some View {
        let lastOwn = thread.lines.last(where: \.own)?.id
        let shown = thread.lines
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 7) {
                    if thread.hasOlder {
                        Button(thread.paging ? "Loading…" : "Load earlier messages") { Task { await thread.older() } }
                            .disabled(thread.paging).font(.subheadline).padding(6)
                    }
                    ForEach(Array(shown.enumerated()), id: \.element.id) { i, item in
                        let previous = i > 0 ? shown[i - 1] : nil
                        let dateBreak = previous.map { item.date.timeIntervalSince($0.date) > 1800 || !Calendar.current.isDate($0.date, inSameDayAs: item.date) } ?? true
                        VStack(spacing: 5) {
                            if dateBreak {
                                Text(item.date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption.weight(.medium)).foregroundStyle(.secondary).padding(.vertical, 6)
                            }
                            if item.id == thread.firstUnread {
                                Text("New messages").font(.caption.weight(.medium)).foregroundStyle(accent.color)
                            }
                            let showSender = !thread.chat.direct && !item.own && (previous?.sender != item.sender || dateBreak)
                            if item.waitingForKey == true {
                                lockedMessage(item, showSender: showSender)
                            } else {
                                bubble(item, showSender: showSender, last: item.id == lastOwn)
                            }
                        }
                        .background(thread.highlight == item.id ? accent.color.opacity(0.19) : .clear, in: RoundedRectangle(cornerRadius: 12))
                        .id(item.id)
                    }
                    Color.clear.frame(height: 1).id("latest")
                        .onGeometryChange(for: TranscriptPosition.self) { marker in
                            guard let bounds = marker.bounds(of: .scrollView) else { return TranscriptPosition(atEnd: false, height: 0) }
                            let gap = marker.frame(in: .scrollView).maxY - bounds.height
                            return TranscriptPosition(atEnd: gap <= 32, height: bounds.height)
                        } action: { position in
                            guard position.height > 0 else { return }
                            let follow = viewportHeight > position.height && atBottom && thread.jump == nil
                            viewportHeight = position.height
                            let wasAtBottom = atBottom
                            atBottom = position.atEnd || follow
                            if follow { DispatchQueue.main.async { proxy.scrollTo("latest", anchor: .bottom) } }
                            if atBottom && !wasAtBottom { markRead() }
                        }
                }
                .padding(.horizontal, 14).padding(.top, 10)
            }
            .chatAnchor()
            .scrollDismissesKeyboard(.interactively)
            .overlay {
                if shown.isEmpty {
                    if thread.loading { ProgressView() }
                    else {
                        ContentUnavailableView(model.phase == .offline ? "No saved messages here" : "No messages yet",
                                               systemImage: "bubble.left")
                    }
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if !atBottom && !shown.isEmpty {
                    CircleAction(icon: "arrow.down", label: "Latest messages") {
                        withAnimation { proxy.scrollTo("latest", anchor: .bottom) }
                    }.padding()
                }
            }
            .onChange(of: thread.jump, initial: true) { _, value in
                if let value {
                    DispatchQueue.main.async { proxy.scrollTo(value, anchor: thread.highlight == value ? .center : .top); thread.jump = nil }
                }
            }
            .onChange(of: thread.lines.last?.id) { old, _ in
                if thread.jump == nil && !thread.paging && (old == nil || atBottom || thread.lines.last?.own == true) {
                    DispatchQueue.main.async { proxy.scrollTo("latest", anchor: .bottom) }
                    if atBottom { markRead() }
                }
            }
        }
    }

    private func markRead() {
        guard receipts, atBottom, UIApplication.shared.applicationState == .active,
              let account = model.account, model.active === thread, !thread.loading, !thread.paging,
              !info, !searching, !voice, !scheduling, link == nil, reacting == nil, forward == nil, thread.highlight == nil,
              let last = thread.lines.last, reported != last.id else { return }
        reported = last.id
        Task {
            do { try await account.markRead(roomId: thread.room) }
            catch { if reported == last.id { reported = nil } }
        }
    }

    private func lockedMessage(_ item: ChatLine, showSender: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if showSender { Text(item.sender).font(.caption.weight(.medium)) }
            Label("Waiting for encryption keys", systemImage: "lock")
                .font(.subheadline)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: item.own ? .trailing : .leading)
    }

    private func bubble(_ item: ChatLine, showSender: Bool, last: Bool) -> some View {
        HStack {
            if item.own { Spacer(minLength: type.isAccessibilitySize ? 12 : 54) }
            VStack(alignment: item.own ? .trailing : .leading, spacing: 4) {
                if showSender { Text(item.sender).font(.caption.weight(.medium)).foregroundStyle(.secondary) }
                VStack(alignment: .leading, spacing: 6) {
                    if let quote = item.quote {
                        Button {
                            thread.seek(quote.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(quote.author).bold()
                                Text(quote.text).lineLimit(2)
                            }
                            .font(.subheadline).padding(.vertical, 4).padding(.horizontal, 9)
                            .background(.primary.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                        }.buttonStyle(.plain)
                    }
                    if item.attachment != nil {
                        MessageMedia(line: item, room: thread.room, account: model.account)
                        if let progress = item.uploadProgress {
                            ProgressView(value: progress).tint(item.own ? Color.white : accent.color).frame(maxWidth: 185)
                        }
                    }
                    if !item.text.isEmpty { MessageText(text: item.text, own: item.own) }
                    if item.text.isEmpty && item.attachment == nil { Text(item.deleted == true ? "Message deleted" : "Message unavailable").italic() }
                }
                .foregroundStyle(item.own ? Color.white : .primary)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(item.own ? accent.bubble : Color(uiColor: .systemGray5), in: RoundedRectangle(cornerRadius: 20))
                .contextMenu {
                    if item.deleted != true {
                        if item.attachment == .photo && (item.localFile != nil || model.account != nil) {
                            Button("Copy Photo", systemImage: "photo.on.rectangle") { copyingPhoto = item }
                        }
                        if !item.text.isEmpty {
                            Button(item.attachment == nil ? "Copy" : "Copy Caption", systemImage: "doc.on.doc") {
                                copyingPhoto = nil
                                copyText(item.text)
                            }
                        }
                        if model.phase != .offline { onlineActions(item) }
                    }
                }
                .modifier(ReplyGesture(enabled: model.phase != .offline && item.deleted != true && !thread.sending) { quote(item) })
                if !item.reactions.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(item.reactions) { reaction in
                            Button {
                                Task { await thread.react(item, key: reaction.id) }
                            } label: {
                                Text(reaction.id + (reaction.count > 1 ? " \(reaction.count)" : ""))
                                    .font(.caption).padding(.horizontal, 7).padding(.vertical, 4)
                                    .background(reaction.mine ? accent.color.opacity(0.2) : Color(uiColor: .secondarySystemFill), in: Capsule())
                            }.buttonStyle(.plain)
                        }
                    }
                }
                if item.status == "Failed" {
                    Button("Failed to send. Retry") { Task { await thread.retry(item) } }.font(.caption).tint(.red)
                } else if item.edited || (item.own && last && !model.isSample) || item.status == "Sending" {
                    Text([item.edited ? "Edited" : "", item.status].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if !item.own { Spacer(minLength: type.isAccessibilitySize ? 12 : 54) }
        }
    }

    private func copyPhoto(_ item: ChatLine) async {
        defer { if !Task.isCancelled && copyingPhoto?.id == item.id { copyingPhoto = nil } }
        do {
            let url: URL
            if let local = item.localFile {
                url = local
            } else if let account = model.account {
                url = try await account.imageFile(roomId: thread.room, messageId: item.id, full: true, directory: mediaFolder(account))
            } else { return }
            let png = try await ClipboardPhoto.png(from: url)
            guard !Task.isCancelled, copyingPhoto?.id == item.id, UIApplication.shared.applicationState == .active else { return }
            UIPasteboard.general.setData(png, forPasteboardType: UTType.png.identifier)
        } catch {
            if !Task.isCancelled { thread.notice = "Couldn’t copy the photo. Try again." }
        }
    }

    private func quote(_ item: ChatLine) {
        if thread.editing != nil { thread.cancelEdit() }
        thread.draft.quote = item.quoteValue
        typing = true
    }

    @ViewBuilder private func onlineActions(_ item: ChatLine) -> some View {
        Button("Reply", systemImage: "arrowshape.turn.up.left") { quote(item) }
        Menu("React", systemImage: "face.smiling") {
            ForEach([("Love", "heart", "\u{2764}\u{FE0F}"), ("Like", "hand.thumbsup", "\u{1F44D}"),
                     ("Laugh", "face.smiling", "\u{1F602}"), ("Celebrate", "party.popper", "\u{1F389}")], id: \.0) { name, icon, key in
                Button(name, systemImage: icon) { Task { await thread.react(item, key: key) } }
            }
            Button("More reactions", systemImage: "plus.circle") { reacting = item }
        }
        let bookmark = SavedLine(room: thread.room, line: item)
        let saved = model.saved.contains { $0.id == bookmark.id }
        Button(saved ? "Remove bookmark" : "Save message", systemImage: saved ? "bookmark.slash" : "bookmark") {
            Task {
                do { try await model.bookmark(bookmark) }
                catch { thread.notice = "Couldn’t update saved messages." }
            }
        }
        Button("Forward", systemImage: "arrowshape.turn.up.right") { forward = item }
        if item.editable {
            Button("Edit", systemImage: "pencil") { thread.beginEdit(item); typing = true }
        }
        if item.own {
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = item }
        }
    }

    private var composer: some View {
        VStack(spacing: 8) {
            if thread.editing != nil || thread.draft.quote != nil {
                HStack {
                    Image(systemName: thread.editing == nil ? "arrowshape.turn.up.left" : "pencil")
                    VStack(alignment: .leading) {
                        let author = thread.draft.quote?.author ?? ""
                        let action = thread.editing == nil ? "Replying to " + author : "Editing message"
                        Text(action).bold().lineLimit(1)
                        if !type.isAccessibilitySize || !typing {
                            Text(thread.editing?.text ?? thread.draft.quote?.text ?? "").lineLimit(1)
                        }
                    }.font(.subheadline)
                    Spacer()
                    Button {
                        if thread.editing != nil { thread.cancelEdit() } else { thread.draft.quote = nil }
                    } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 20)).frame(width: 44, height: 44) }.accessibilityLabel("Cancel")
                }.padding(.horizontal, 4)
            }
            HStack(alignment: .bottom, spacing: 8) {
                AttachmentPicker(thread: thread, pasted: $pasted)
                HStack(alignment: .bottom, spacing: 9) {
                    if !type.isAccessibilitySize {
                        NetworkMark(network: thread.chat.network, size: 22).padding(.vertical, 10)
                    }
                    ComposerField(text: $thread.draft.text, focused: $typing,
                                  maxLines: type.isAccessibilitySize ? 2 : 6,
                                  pasteAttachment: thread.editing == nil && !thread.sending && model.phase != .offline
                                      ? { pasted.append($0) } : nil)
                        .overlay(alignment: .topLeading) {
                            if thread.draft.text.isEmpty {
                                Text("Message").foregroundStyle(Color(uiColor: .placeholderText)).lineLimit(1)
                                    .allowsHitTesting(false).accessibilityHidden(true)
                            }
                        }
                        .padding(.vertical, 10)
                        .background { Color.clear.contentShape(Rectangle()).onTapGesture { typing = true } }
                    if thread.editing == nil && !thread.draft.canSend {
                        Button { typing = false; voice = true } label: {
                            Image(systemName: "mic.fill").font(.system(size: 21)).frame(width: 44, height: 44)
                        }.disabled(thread.sending || model.phase == .offline).accessibilityLabel("Voice message")
                    } else {
                        Button { Task { await thread.send() } } label: {
                            Image(systemName: thread.editing == nil ? "arrow.up.circle.fill" : "checkmark.circle.fill")
                                .font(.system(size: 34, weight: .medium)).frame(width: 44, height: 44)
                        }
                        .contextMenu {
                            if thread.canSchedule && thread.editing == nil && thread.draft.canSend {
                                Button("Send later", systemImage: "clock") { typing = false; scheduling = true }
                            }
                        }
                        .disabled(!thread.draft.canSend || thread.sending || model.phase == .offline).accessibilityLabel("Send")
                    }
                }
                .padding(.leading, 12).padding(.trailing, 1)
                .background(Color(uiColor: .secondarySystemFill), in: RoundedRectangle(cornerRadius: 23))
            }
        }.padding(.horizontal, 12).padding(.vertical, 7)
    }
}

struct ChatDetailsSheet: View {
    @ObservedObject var thread: Conversation
    @ObservedObject var model: Messenger
    let copyText: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var members: [ChatMember] = []
    @State private var details: ChatInfo?
    var body: some View {
        let chat = model.chat(for: thread.room) ?? thread.chat
        NavigationStack {
            List {
                VStack(spacing: 12) {
                    if let account = model.account, let picture = details?.pictureUrl, !picture.isEmpty {
                        ProfilePhoto(account: account, name: chat.name, url: picture)
                    } else {
                        Avatar(chat: chat, size: 94, account: model.account)
                    }
                    Text(chat.name).font(.title2.bold())
                    Text(chat.network.capitalized).foregroundStyle(.secondary)
                    if let topic = details?.topic, !topic.isEmpty { Text(topic) }
                }.frame(maxWidth: .infinity).listRowBackground(Color.clear)
                Section {
                    Button(chat.muted ? "Unmute" : "Mute", systemImage: chat.muted ? "bell" : "bell.slash") {
                        Task { await model.change(chat, chat.muted ? .unmute : .mute) }
                    }
                    Button(chat.pinned ? "Unpin" : "Pin", systemImage: "pin") {
                        Task { await model.change(chat, chat.pinned ? .unpin : .pin) }
                    }
                }
                if model.phase != .offline {
                    Section {
                        NavigationLink { MediaGallery(thread: thread) } label: {
                            Label("Photos and videos", systemImage: "photo.on.rectangle")
                        }
                        if let info = details {
                            NavigationLink { RoomOptions(model: model, details: $details, info: info) } label: {
                                Label("Chat options", systemImage: "slider.horizontal.3")
                            }
                        }
                        NavigationLink { AddToSpace(model: model, chat: chat.opening(thread.room)) } label: {
                            Label("Add to a space", systemImage: "person.3")
                        }
                        NavigationLink { ManageLabels(model: model, targets: [chat]) } label: {
                            Label("Labels", systemImage: "tag")
                        }
                        NavigationLink { ReminderScreen(model: model, chat: chat) } label: {
                            Label(chat.reminder?.formatted() ?? "Remind me", systemImage: "clock")
                        }
                    }
                }
                if !members.isEmpty {
                    Section("Members") {
                        ForEach(members, id: \.userId) { member in
                            NavigationLink {
                                VStack(spacing: 14) {
                                    if let account = model.account, !member.pictureUrl.isEmpty {
                                        ProfilePhoto(account: account, name: member.name, url: member.pictureUrl, size: 124)
                                    }
                                    Text(member.name).font(.title2.bold())
                                    Text(member.userId).textSelection(.enabled).foregroundStyle(.secondary)
                                    Button("Copy Matrix ID", systemImage: "doc.on.doc") {
                                        copyText(member.userId)
                                    }.buttonStyle(.bordered)
                                }
                                .multilineTextAlignment(.center).padding()
                                .navigationTitle(member.isOwn ? "Your profile" : "Member")
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(member.name)
                                    if member.name != member.userId {
                                        Text(member.userId).font(.footnote).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Chat info").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .task {
                details = try? await model.account?.chatInfo(roomId: thread.room)
                members = (try? await model.account?.chatMembers(roomId: thread.room)) ?? []
            }
        }
    }
}
