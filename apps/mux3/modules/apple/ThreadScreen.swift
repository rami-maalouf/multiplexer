import SwiftUI
import MatrixCore
import UniformTypeIdentifiers

private struct TranscriptPosition: Equatable {
    var atEnd = true
    var obscured = false
    var height: CGFloat = 0
    var contentHeight: CGFloat = 0
}

private extension View {
    @ViewBuilder func followLatest(_ pinned: Bool) -> some View {
        if #available(iOS 18.0, *) {
            defaultScrollAnchor(pinned ? .bottom : nil, for: .sizeChanges)
        } else { self }
    }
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
    @State private var bubbleInset: CGFloat = 0
    @State private var replies = TranscriptPosition()
    @State private var pinnedOwnID: String?
    @State private var loadingOriginal = false
    @State private var nextSend = UUID().uuidString
    @State private var departing: String?
    @State private var typingAfter: String?
    @Namespace private var incoming
    @Namespace private var selection
    @Namespace private var related
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private var sendMotion: Animation? { reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.05) }
    @State private var pasted: [NSItemProvider] = []
    @State private var deleting: ChatLine?
    @State private var copyingPhoto: ChatLine?
    @State private var info = false
    @State private var voice = false
    @State private var previousVoice: String?
    @ScaledMetric(relativeTo: .body) private var emojiSize: CGFloat = 47
    @State private var searching = false
    @State private var scheduling = false
    @State private var link: MessageLink?
    @State private var reacting: ChatLine?
    @State private var match: String?
    @State private var timeline = TranscriptPosition()
    @State private var reported: String?
    @State private var forward: ChatLine?
    @State private var pendingForward: Chat?
    @State private var selected: ChatLine?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.verticalSizeClass) private var heightClass

    private func conversation(_ all: [ChatLine]) -> some View {
        VStack(spacing: 0) {
            if thread.focusedReplyID == nil, let choices = thread.chat.destinations {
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
            messages(all)
                .zIndex(1)
                .onGeometryChange(for: CGFloat.self) { max(0, $0.size.width - 24) * 0.2 } action: { bubbleInset = $0 }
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
    }

    var body: some View {
        let all = thread.rows()
        return GeometryReader { bounds in
            // build 18 lets the toolbar use 16 points of the home indicator band.
            // use the full inset when the keyboard occupies the bottom edge.
            let bottom = bounds.safeAreaInsets.bottom
            let tuck = heightClass != .compact && (24...50).contains(bottom)
            conversation(all).padding(.bottom, tuck ? -16 : 0)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            ChatHeader(chat: model.chat(for: thread.room) ?? thread.chat, model: model,
                       back: { typing = false; back() }, info: { info = true },
                       search: { typing = false; searching = true },
                       closeReplies: thread.focusedReplyID == nil ? nil : closeReplies)
        }
        .tint(accent.color)
        .animation(thread.loading || thread.paging ? nil : sendMotion, value: all.last?.presentationID)
        .task(id: departing) {
            guard let departing else { return }
            do { try await Task.sleep(for: .milliseconds(240)) } catch { return }
            guard departing == self.departing else { return }
            withAnimation(.easeOut(duration: 0.14)) { self.departing = nil }
        }
        .onAppear { thread.start() }
        .onChange(of: thread.draft.quote?.id) { _, target in
            if target == nil && thread.focusedReplyID != nil { closeReplies() }
        }
        .onChange(of: thread.focusedReplyID) { _, target in
            if target == nil { markRead() }
        }
        .task(id: thread.peerTyping) {
            if thread.peerTyping {
                typingAfter = latestIncoming
            } else if typingAfter != nil {
                // typing often stops just before the message reaches the timeline.
                do { try await Task.sleep(for: .milliseconds(240)) } catch { return }
                typingAfter = nil
            }
        }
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
        .sheet(isPresented: $voice, onDismiss: {
            withAnimation(sendMotion) { previousVoice = nil }
        }) { VoiceNoteScreen(thread: thread) }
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
        .confirmationDialog(deleting?.status == "Failed" ? "Discard this unsent message?" : "Delete this message for everyone?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible,
            presenting: deleting) { line in
                Button("Delete message", role: .destructive) { Task { await thread.remove(line) } }
        }
    }

    private func messages(_ all: [ChatLine]) -> some View {
        let focused = thread.focusedReplyID != nil
        // the recorder covers both transcripts. let the new waveform enter once it's visible.
        let held = previousVoice.flatMap { before -> String? in
            let latest = all.last(where: { $0.own && $0.attachment == .audio })?.presentationID
            return latest != before ? latest : nil
        }
        return ZStack(alignment: .bottom) {
            transcript(all, focused: false, holding: held)
                .allowsHitTesting(!focused)
                .accessibilityHidden(focused)
            if let target = thread.focusedReplyID {
                Rectangle().fill(.thinMaterial)
                    .overlay(Color(uiColor: .systemBackground).opacity(reduceTransparency ? 1 : 0.35))
                    .ignoresSafeArea(.container, edges: .vertical)
                    .padding(.bottom, -300)
                    .onTapGesture(perform: closeReplies)
                    .accessibilityHidden(true)
                transcript(thread.rows(focusedOn: target), focused: true, holding: held)
                    .accessibilityAction(.escape, closeReplies)
            }
        }
    }

    private var latestIncoming: String { thread.lines.last(where: { !$0.own })?.presentationID ?? "" }

    private func transcript(_ rows: [ChatLine], focused: Bool, holding: String?) -> some View {
        let shown = holding.map { id in rows.filter { $0.presentationID != id } } ?? rows
        let space = focused ? "reply-content" : "chat-content"
        let pinned = focused ? replies.atEnd : timeline.atEnd
        let dots = !focused && typingAfter == latestIncoming
        let selected = focused ? shown.first(where: isTarget)?.presentationID : nil
        let missing = focused ? missingOriginal(shown) : nil
        let jump = focused ? nil : thread.jump
        let tail = shown.last
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    if let missing {
                        originalNotice(missing)
                    } else if !focused && thread.hasOlder {
                        Button(thread.paging ? "Loading…" : "Load earlier messages") { Task { await thread.older() } }
                            .disabled(thread.paging).font(.subheadline).padding(6)
                    }
                    ForEach(Array(shown.enumerated()), id: \.element.presentationID) { i, item in
                        let previous = i > 0 ? shown[i - 1] : nil
                        let next = i + 1 < shown.count ? shown[i + 1] : nil
                        messageRow(item, previous: previous, next: next, focused: focused)
                            .id(item.presentationID)
                            .transition(rowTransition(item, entering: i == shown.count - 1))
                    }
                    if dots {
                        TypingIndicator(incoming: incoming).transition(reduceMotion ? .identity : .opacity)
                    }
                    Color.clear.frame(height: 1).id("latest")
                        .onGeometryChange(for: TranscriptPosition.self) { marker in
                            guard let bounds = marker.bounds(of: .scrollView),
                                  let content = marker.bounds(of: .named(space)) else { return TranscriptPosition() }
                            let gap = marker.frame(in: .scrollView).maxY - bounds.height
                            return TranscriptPosition(atEnd: gap <= 32, obscured: gap > 1,
                                                      height: bounds.height, contentHeight: content.height)
                        } action: { position in
                            updatePosition(position, focused: focused, proxy: proxy)
                        }
                }
                .padding(.horizontal, 12).padding(.top, 10)
                .frame(minHeight: focused ? replies.height : nil, alignment: .bottom)
                .coordinateSpace(name: space)
                .background {
                    if focused {
                        Color.clear.contentShape(Rectangle()).onTapGesture(perform: closeReplies)
                    }
                }
                .animation(sendMotion, value: dots)
                .transaction(value: tail?.presentationID) { transaction in
                    guard !thread.loading, !thread.paging else { return }
                    transaction.animation = sendMotion
                    // scrollviewreader can resolve the end marker against the previous row's frame
                    // while the outgoing row is entering. check the final layout in this transaction.
                    guard let tail, tail.own, jump == nil else { return }
                    transaction.addAnimationCompletion {
                        guard focused == (thread.focusedReplyID != nil), thread.jump == nil,
                              thread.rows(focusedOn: thread.focusedReplyID).last?.presentationID == tail.presentationID,
                              (focused ? replies : timeline).obscured else { return }
                        withAnimation(sendMotion) { proxy.scrollTo("latest", anchor: .bottom) }
                    }
                }
                .animation(reduceMotion ? nil : .timingCurve(0.32, 0.32, 0.21, 1, duration: 0.315),
                           value: shown.last(where: { $0.own && $0.status == "Read" })?.presentationID)
            }
            .chatAnchor()
            .scrollClipDisabled(departing != nil)
            .followLatest(pinned && jump == nil && thread.highlight == nil && !thread.paging)
            .scrollDismissesKeyboard(.interactively)
            .overlay {
                if shown.isEmpty && !focused {
                    if thread.loading { ProgressView() }
                    else {
                        ContentUnavailableView(model.phase == .offline ? "No saved messages here" : "No messages yet",
                                               systemImage: "bubble.left")
                    }
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if !pinned && !shown.isEmpty {
                    CircleAction(icon: "arrow.down", label: "Latest messages") {
                        withAnimation(sendMotion) { proxy.scrollTo("latest", anchor: .bottom) }
                    }.padding()
                }
            }
            .onChange(of: jump, initial: true) { _, value in
                guard let value, let row = shown.first(where: { $0.id == value }) else { return }
                DispatchQueue.main.async {
                    guard thread.jump == value else { return }
                    let center = thread.highlight == value
                    withAnimation(center ? sendMotion : nil) {
                        proxy.scrollTo(row.presentationID, anchor: center ? .center : .top)
                    } completion: {
                        if thread.jump == value { thread.jump = nil }
                    }
                }
            }
            .onChange(of: selected, initial: true) { _, id in
                if let id { DispatchQueue.main.async { proxy.scrollTo(id) } }
            }
            .onChange(of: thread.focusedReplyID) { _, target in
                guard !focused, target == nil, let before = pinnedOwnID else { return }
                pinnedOwnID = nil
                // the hidden scroll view may have been resized by the keyboard. only
                // follow a send if we entered from the end and didn't tap a jump target.
                guard thread.jump == nil, thread.highlight == nil,
                      let latest = shown.last(where: \.own), latest.presentationID != before else { return }
                timeline.atEnd = true
                DispatchQueue.main.async {
                    guard thread.jump == nil, thread.highlight == nil, thread.focusedReplyID == nil else { return }
                    withAnimation(sendMotion) { proxy.scrollTo("latest", anchor: .bottom) }
                }
            }
            .onChange(of: tail?.presentationID) { old, _ in
                if !focused && thread.focusedReplyID != nil && pinnedOwnID == nil { return }
                guard jump == nil, !thread.paging, old == nil || pinned || tail?.own == true else { return }
                // wait for the new row and the shorter composer to have their final frames.
                DispatchQueue.main.async {
                    withAnimation(old == nil || thread.loading ? nil : sendMotion) { proxy.scrollTo("latest", anchor: .bottom) }
                }
                if !focused && pinned { markRead() }
            }
            .onChange(of: dots) { _, visible in
                if visible && pinned { withAnimation(sendMotion) { proxy.scrollTo("latest", anchor: .bottom) } }
            }
        }
    }

    private func updatePosition(_ position: TranscriptPosition, focused: Bool, proxy: ScrollViewProxy) {
        guard position.height > 0 else { return }
        let previous = focused ? replies : timeline
        // a receipt can add a line after the send has already reached the bottom.
        // follow layout changes only, never scroll back against a drag through history.
        let resized = previous.height != position.height || previous.contentHeight != position.contentHeight
        let follow = previous.height > 0 && previous.atEnd && resized && position.obscured
            && !thread.paging && (focused || (thread.jump == nil && thread.highlight == nil))
        var current = position
        current.atEnd = position.atEnd || follow
        if focused { replies = current }
        else {
            timeline = current
            if current.atEnd && !previous.atEnd { markRead() }
        }
        if follow {
            DispatchQueue.main.async {
                guard focused || (thread.jump == nil && thread.highlight == nil) else { return }
                proxy.scrollTo("latest", anchor: .bottom)
            }
        }
    }

    private func rowTransition(_ item: ChatLine, entering: Bool) -> AnyTransition {
        guard entering, !thread.loading, !thread.paging, !reduceMotion else { return .identity }
        // outgoing text and its background already move from the editor in this transaction.
        if item.own && item.attachment == nil { return .identity }
        let insertion: AnyTransition = item.own
            ? .offset(y: 24).combined(with: .opacity)
            : .scale(scale: 0.88, anchor: .bottomLeading).combined(with: .opacity)
        return .asymmetric(insertion: insertion, removal: .opacity)
    }

    private func missingOriginal(_ rows: [ChatLine]) -> String? {
        guard let root = rows.first?.replyRoot ?? thread.focusedReplyID, !root.isEmpty,
              !rows.contains(where: { $0.event == root || $0.presentationID == root || $0.id == root }) else { return nil }
        return root
    }

    private func originalNotice(_ id: String) -> some View {
        HStack {
            if loadingOriginal {
                ProgressView()
                Text("Loading original…")
            } else {
                Text("Original message unavailable")
                Button("Retry") { Task { await loadOriginal(id) } }
            }
        }
        .font(.subheadline).padding(.vertical, 8)
        .task(id: id) { await loadOriginal(id) }
    }

    private func loadOriginal(_ id: String) async {
        guard !loadingOriginal else { return }
        loadingOriginal = true
        defer { loadingOriginal = false }
        _ = await thread.loadOriginal(id)
    }

    private func messageRow(_ item: ChatLine, previous: ChatLine?, next: ChatLine?, focused: Bool) -> some View {
        let dateBreak = !item.continuesGroup(after: previous)
        let showSender = !thread.direct && !item.own && (!item.sameSender(as: previous) || dateBreak)
        let reference = focused ? nil : item.quote
        let indent = reference?.own == item.own && !type.isAccessibilitySize
        let tail = focused || item.readBreak || !item.sameSender(as: next) || next?.quote != nil || next?.continuesGroup(after: item) == false
        return VStack(spacing: 0) {
            if dateBreak {
                Text(Calendar.current.isDateInToday(item.date) ? "Today " + item.date.formatted(date: .omitted, time: .shortened)
                    : item.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption.weight(.medium)).foregroundStyle(.secondary).padding(.vertical, 8)
            }
            if !focused && item.id == thread.firstUnread {
                Text("New messages").font(.caption.weight(.medium)).foregroundStyle(accent.color).padding(.bottom, 6)
            }
            if let reference, !item.replyAdjacent || dateBreak || type.isAccessibilitySize {
                ReplyReference(quote: reference, group: !thread.direct) { showReplies(reference) }
            }
            if item.waitingForKey == true {
                lockedMessage(item, showSender: showSender)
            } else {
                bubble(item, showSender: showSender, focused: focused, tail: tail)
                    .padding(item.own ? .trailing : .leading, indent ? 54 : 0)
                    .overlay(alignment: reference?.own == true ? .topTrailing : .topLeading) {
                        if let reference, !type.isAccessibilitySize {
                            Button { showReplies(reference) } label: {
                                ReplyConnector(own: reference.own)
                                    .frame(width: 64, height: 44, alignment: .top)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Show replies")
                        }
                    }
            }
            let adjacent = next?.replyAdjacent == true && next?.continuesGroup(after: item) == true
            if !focused && item.replyCount > 0 && (item.replyCount > 1 || !adjacent) && !item.event.isEmpty {
                Button(item.replyCount == 1 ? "1 Reply" : "\(item.replyCount) Replies") { showReplies(item.quoteValue) }
                    .font(.caption.weight(.medium)).padding(.horizontal, 19)
                    .frame(minHeight: 44).contentShape(Rectangle()).padding(.vertical, -12).frame(maxWidth: .infinity, alignment: item.own ? .trailing : .leading)
            }
        }
        .padding(.bottom, (tail ? (focused ? 7 : 9) : 2) + (item.readBreak ? (focused ? 1 : 4) : 0))
        .background(thread.highlight == item.id ? accent.color.opacity(0.19) : .clear, in: RoundedRectangle(cornerRadius: 12))
    }

    private func markRead() {
        guard receipts, thread.focusedReplyID == nil, timeline.atEnd, UIApplication.shared.applicationState == .active,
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

    private func bubble(_ item: ChatLine, showSender: Bool, focused: Bool, tail: Bool) -> some View {
        let avatar = !thread.direct && !item.own && !focused && !type.isAccessibilitySize
        return HStack(spacing: 0) {
            if item.own { Spacer(minLength: type.isAccessibilitySize ? 12 : max(54, bubbleInset)) }
            VStack(alignment: item.own ? .trailing : .leading, spacing: 0) {
                if showSender {
                    Text(item.sender).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        .padding(.leading, 14).padding(.bottom, 4)
                }
                Group {
                    if !focused && isTarget(item) {
                        bubbleContent(item, tail: tail, focused: false).hidden()
                    } else {
                        interactiveBubble(item, focused: focused, tail: tail)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if avatar && tail { senderFace(item).offset(x: -36) }
                }
                .padding(.bottom, tail ? 6.65 : 0)
                if focused && item.attachment != nil && !item.event.isEmpty {
                    Button("Show in Chat") { reveal(item) }
                        .font(.caption).frame(minHeight: 32)
                }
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
                    }.padding(.vertical, 3).disabled(item.event.isEmpty || model.phase == .offline)
                }
                if item.status == "Failed" {
                    Button("Failed to send. Retry") { Task { await thread.retry(item) } }.font(.caption).tint(.red)
                } else {
                    if item.edited { Text("Edited").font(.caption2).foregroundStyle(.secondary).padding(.horizontal, 8) }
                    if !item.receipt.isEmpty {
                        ReceiptText(line: item, direct: thread.direct, scope: focused ? related : selection)
                            .opacity(departing == item.presentationID ? 0 : 1)
                    }
                }
            }
            .padding(.leading, avatar ? 36 : 0)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: item.receipt)
            if !item.own { Spacer(minLength: type.isAccessibilitySize ? 12 : max(54, bubbleInset)) }
        }
    }

    @ViewBuilder private func senderFace(_ item: ChatLine) -> some View {
        if let account = model.account, let url = item.senderPicture, !url.isEmpty {
            ProfilePhoto(account: account, name: item.sender, url: url, size: 28)
        } else {
            let parts = item.sender.split(separator: " ")
            Text(String(parts.prefix(2).compactMap(\.first)).uppercased())
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .background(Color(uiColor: .secondarySystemFill), in: Circle())
                .accessibilityHidden(true)
        }
    }

    private func bubbleContent(_ item: ChatLine, tail: Bool, focused: Bool) -> some View {
        let fill = item.own ? accent.bubble : Color.incomingBubble
        let large = item.largeEmoji
        return VStack(alignment: .leading, spacing: 6) {
            if item.attachment != nil {
                MessageMedia(line: item, room: thread.room, account: model.account)
                if let progress = item.uploadProgress {
                    ProgressView(value: progress).tint(item.own ? Color.white : accent.color).frame(maxWidth: 185)
                }
            }
            if !item.text.isEmpty {
                MessageText(text: item.text, own: item.own, detectLinks: !focused && !large)
                    .font(large ? .system(size: min(emojiSize, 72)) : .body)
                    .opacity(large && item.status == "Sending" ? 0.6 : 1)
            }
            if item.text.isEmpty && item.attachment == nil { Text(item.deleted == true ? "Message deleted" : "Message unavailable").italic() }
        }
        .foregroundStyle(item.own ? Color.white : .primary)
        .padding(.horizontal, large ? 2 : 14).padding(.top, large ? 0 : 8).padding(.bottom, large ? 0 : 9)
        .frame(minWidth: 44)
        .background {
            let background = MessageFill(own: item.own, tail: tail, color: large ? .clear : fill)
            if !reduceMotion && !focused && !item.own, let typingAfter,
                      typingAfter != item.presentationID, item.presentationID == latestIncoming {
                background.matchedGeometryEffect(id: "typing", in: incoming, anchor: .bottomLeading)
            } else { background }
        }
    }

    @ViewBuilder private func interactiveBubble(_ item: ChatLine, focused: Bool, tail: Bool) -> some View {
        let bubble = bubbleContent(item, tail: tail, focused: focused)
            .matchedGeometryEffect(id: item.presentationID, in: focused && !isTarget(item) ? related : selection,
                                   properties: .position, anchor: .bottomLeading)
        Group {
            if focused && item.attachment == nil && !item.event.isEmpty {
                Button { reveal(item) } label: { bubble }
                    .buttonStyle(.plain).accessibilityHint("Show in chat")
            } else {
                bubble.modifier(ReplyGesture(enabled: !focused && canReply(item)) { quote(item) })
            }
        }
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
                if model.phase != .offline && !item.event.isEmpty {
                    onlineActions(item)
                } else if item.status == "Failed" {
                    Button("Delete", systemImage: "trash", role: .destructive) { deleting = item }
                }
            }
        }
    }

    private func canReply(_ item: ChatLine) -> Bool {
        model.phase != .offline && !thread.sending && item.deleted != true && !item.event.isEmpty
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

    private func isTarget(_ item: ChatLine) -> Bool {
        guard let target = thread.focusedReplyID else { return false }
        return item.event == target || item.presentationID == target || item.id == target
    }

    private func showReplies(_ quote: Quote) {
        guard !quote.id.isEmpty, !thread.sending else { return }
        if thread.editing != nil || model.phase == .offline {
            thread.seek(quote.id)
            return
        }
        if thread.focusedReplyID == nil {
            pinnedOwnID = timeline.atEnd && thread.jump == nil && thread.highlight == nil
                ? (thread.rows().last(where: \.own)?.presentationID ?? "") : nil
        }
        withAnimation(sendMotion) {
            thread.draft.quote = quote
            thread.focusedReplyID = quote.id
            replies = TranscriptPosition()
        }
    }

    private func quote(_ item: ChatLine) {
        guard canReply(item) else { return }
        if thread.editing != nil { thread.cancelEdit() }
        showReplies(item.quoteValue)
        typing = true
    }

    private func closeReplies() {
        withAnimation(sendMotion) {
            thread.focusedReplyID = nil
            thread.draft.quote = nil
        }
    }

    private func reveal(_ item: ChatLine) {
        closeReplies()
        thread.seek(item.id)
    }

    private func send() {
        let id = nextSend
        let keep = thread.focusedReplyID != nil
        Task {
            // reserve the receipt's final space immediately, then reveal it once the
            // outgoing bubble has cleared the previous read marker.
            if thread.editing == nil && !reduceMotion { departing = id }
            nextSend = UUID().uuidString
            await thread.send(keepingReply: keep, presentationID: id)
        }
    }

    @ViewBuilder private func onlineActions(_ item: ChatLine) -> some View {
        if canReply(item) {
            Button("Reply", systemImage: "arrowshape.turn.up.left") { quote(item) }
        }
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
            if thread.editing != nil || (thread.draft.quote != nil && thread.focusedReplyID == nil) {
                HStack {
                    Image(systemName: thread.editing == nil ? "arrowshape.turn.up.left" : "pencil")
                    VStack(alignment: .leading) {
                        let author = thread.draft.quote?.author ?? ""
                        let action = thread.editing == nil ? (thread.direct ? "Replying" : "Replying to " + author) : "Editing message"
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
            composerRow
        }.padding(.horizontal, 12).padding(.vertical, 6)
    }

    private var composerRow: some View {
        let voiceOffered = thread.editing == nil && thread.draft.text.isEmpty
        let network = thread.chat.network.lowercased()
        let showNetwork = voiceOffered && network != "matrix" && !type.isAccessibilitySize
        let fieldMotion = Animation.timingCurve(0.32, 0.72, 0, 1, duration: 0.3)
        return HStack(alignment: .bottom, spacing: 8) {
            AttachmentPicker(thread: thread, pasted: $pasted)
            HStack(alignment: .bottom, spacing: 8) {
                if showNetwork {
                    NetworkMark(network: network, size: 20)
                        .padding(.bottom, 14)
                        .transition(.opacity)
                }
                messageEditor
            }
            .padding(.leading, 14)
            .padding(.trailing, voiceOffered ? 14 : 48)
            .frame(minHeight: 48)
            .background {
                if !reduceMotion && thread.draft.canSend && thread.editing == nil {
                    // one match moves the text and fill together, even if the transcript reflows.
                    Color.clear.matchedGeometryEffect(id: nextSend,
                        in: thread.focusedReplyID == nil ? selection : related,
                        properties: .position, anchor: .bottomLeading)
                }
            }
            .background { Color.clear.contentShape(Rectangle()).onTapGesture { typing = true } }
            .background {
                // native glass samples the scroll view even while a matched bubble crosses it.
                // uncover the text immediately, then restore the field as the bubble lifts.
                let shape = RoundedRectangle(cornerRadius: 24, style: .circular)
                Color.clear.muxGlass(in: shape, interactive: false)
                    .opacity(departing == nil ? 1 : 0)
                    .animation(departing == nil ? .easeOut(duration: 0.12) : nil, value: departing)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .bottomTrailing) {
                if !voiceOffered { sendControl }
            }
            .zIndex(1)
            if voiceOffered {
                Button {
                    typing = false
                    previousVoice = thread.rows().last(where: { $0.own && $0.attachment == .audio })?.presentationID ?? ""
                    voice = true
                } label: {
                    Image(systemName: "waveform").font(.system(size: 20))
                        .frame(width: 48, height: 48).contentShape(Circle())
                }
                .buttonStyle(.plain)
                .muxGlass(in: Circle())
                .disabled(thread.sending || model.phase == .offline)
                .accessibilityLabel("Voice message")
                .transition(reduceMotion ? .opacity : .scale(scale: 0.45).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : fieldMotion.delay(voiceOffered ? 0.07 : 0), value: voiceOffered)
    }

    private var messageEditor: some View {
        let network = thread.chat.network
        let name = switch network.lowercased() {
        case "whatsapp": "WhatsApp"
        case "linkedin": "LinkedIn"
        default: network.capitalized
        }
        let prompt = network.lowercased() == "matrix" || type.isAccessibilitySize ? "Message" : "Reply on " + name
        let placeholder = thread.focusedReplyID == nil ? prompt : "Reply"
        return ComposerField(text: $thread.draft.text, focused: $typing, label: placeholder,
                             maxHeight: type.isAccessibilitySize ? 240 : 140,
                             pasteAttachment: thread.editing == nil && !thread.sending && model.phase != .offline
                                 ? { pasted.append($0) } : nil)
            .overlay(alignment: .topLeading) {
                if thread.draft.text.isEmpty {
                    Text(placeholder).foregroundStyle(Color(uiColor: .placeholderText)).lineLimit(1)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
    }

    private var sendControl: some View {
        let icon = Image(systemName: thread.editing == nil ? "arrow.up" : "checkmark")
            .font(.system(size: 16, weight: .medium)).foregroundStyle(.white)
            .frame(width: 32, height: 32)
        return Button(action: send) {
            Group {
                if #available(iOS 26.0, *) {
                    icon.glassEffect(.regular.tint(accent.color).interactive(), in: Circle())
                } else {
                    icon.background(accent.color, in: Circle())
                }
            }
            .frame(width: 48, height: 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            if thread.canSchedule && thread.editing == nil && thread.draft.canSend {
                Button("Send later", systemImage: "clock") { typing = false; scheduling = true }
            }
        }
        .disabled(!thread.draft.canSend || thread.sending || model.phase == .offline)
        .accessibilityLabel(thread.editing == nil ? "Send" : "Save edit")
        .transition(reduceMotion ? .opacity : .asymmetric(
            insertion: .scale(scale: 0.5).combined(with: .opacity)
                .animation(.timingCurve(0.32, 0.72, 0, 1, duration: 0.28).delay(0.06)),
            removal: .opacity.animation(.easeIn(duration: 0.09))))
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
