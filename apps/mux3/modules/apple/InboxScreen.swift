import MatrixCore
import SwiftUI

struct InboxScreen: View {
    @ObservedObject var model: Messenger
    var open: (String) -> Void
    @AppStorage("accent") private var accent = Accent.blue
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.displayScale) private var displayScale
    @State private var forgetting = false
    @State private var sheet: InboxSheet?
    @State private var pending: String?
    @State private var deleting: Chat?
    @State private var selection: Set<String> = []
    @State private var selecting = false
    @State private var batch = false
    @State private var sampleQuery = ""
    @FocusState private var searching: Bool
    @ScaledMetric(relativeTo: .subheadline) private var previewHeight: CGFloat = 39

    enum InboxSheet: String, Identifiable {
        case compose, saved, filters, search, labels, scheduled, merge
        var id: String { rawValue }
    }

    var body: some View {
        Group {
            switch model.phase {
            case .restoring: ProgressView("Opening Mux…")
            case .signedOut, .signingIn: WelcomeScreen(model: model)
            case .unavailable:
                ContentUnavailableView {
                    Label("Session unavailable", systemImage: "lock")
                } description: {
                    Text("Your saved session couldn’t be opened. It hasn’t been replaced.")
                } actions: {
                    Button("Retry") { Task { await model.restore() } }
                    Button("Forget on this device", role: .destructive) { forgetting = true }.disabled(model.reconnecting)
                    if let notice = model.notice { Text(notice) }
                }
            case .sample, .connected, .offline: inbox
            }
        }
        .tint(accent.color)
        .onChange(of: model.phase, initial: true) { _, phase in
            guard phase == .offline || phase == .connected, let path = model.takeLaunchPath() else { return }
            open(path)
        }
        .onChange(of: model.detailOwner == nil ? model.reminderDestination?.id : nil, initial: true) { _, id in
            guard id != nil, let chat = model.reminderDestination else { return }
            model.openedReminder = nil
            let path = model.path(for: chat)
            if sheet == nil { open(path) }
            else { pending = path; sheet = nil }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            model.refreshPermissions()
            model.syncReminders(force: true)
            model.requestRefresh()
            model.active?.requestRefresh()
        }
        .alert("Forget this session?", isPresented: $forgetting) {
            Button("Forget local session", role: .destructive) { Task { await model.forgetUnavailableSession() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the local session, message keys and drafts. It leaves the server session active. Make sure you have a recovery key.")
        }
    }

    private var sampleHome: Bool {
        model.isSample && !selecting && model.customList == nil && model.box == .inbox &&
            model.network.isEmpty && model.filter == .all
    }

    private var inbox: some View {
        Group {
            if sampleHome {
                NavigationStack {
                    conversations
                        .navigationTitle(type.isAccessibilitySize ? "Try Mux" : "Sample Inbox")
                        .navigationBarTitleDisplayMode(.large)
                        .toolbarTitleMenu {
                            Button("New chat", systemImage: "square.and.pencil") { sheet = .compose }
                            Button("Search messages", systemImage: "magnifyingglass") { sheet = .search }
                            Menu("Filter", systemImage: "line.3.horizontal.decrease") { filterPicker }
                            inboxOptions
                        }
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("Done") {
                                    sampleQuery = ""
                                    Task { _ = await model.signOut() }
                                }
                                .tint(.primary)
                                .disabled(model.signingOut)
                                .accessibilityIdentifier("leave-sample")
                            }
                        }
                }
            } else {
                VStack(spacing: 0) {
                    header
                    conversations
                    if selecting { selectionBar } else { bottomBar }
                }
            }
        }
        .sheet(item: $sheet, onDismiss: {
            if let pending { self.pending = nil; open(pending) }
        }) { item in
            switch item {
            case .merge:
                MergeScreen(model: model, chats: chosen) {
                    selecting = false
                    selection = []
                    sheet = nil
                }
            case .scheduled: ScheduledScreen(model: model)
            case .labels:
                NavigationStack {
                    ManageLabels(model: model, targets: model.chats.filter { selection.contains($0.id) })
                        .toolbar { Button("Done") { sheet = nil } }
                }
            case .filters: FilterSheet(model: model).presentationDetents([.medium, .large])
            case .saved: SavedScreen(model: model) { chat, event in
                pending = model.path(for: chat, event: event)
                sheet = nil
            }
            case .search: SearchScreen(model: model) { chat, event in
                pending = model.path(for: chat, event: event)
                sheet = nil
            }
            case .compose: NewChat(model: model) { chat in
                pending = model.path(for: chat)
                sheet = nil
            }
            }
        }
        .confirmationDialog("Remove this chat from your inbox on all devices?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible, presenting: deleting) { chat in
                Button("Delete chat", role: .destructive) { Task { await model.change(chat, .delete) } }
        } message: { _ in Text("It stays on the original network.") }
    }

    private func matches(_ chat: Chat, _ query: String) -> Bool {
        if query.isEmpty || [chat.name, chat.preview, chat.network].contains(where: { $0.localizedStandardContains(query) }) {
            return true
        }
        return chat.rooms.contains { room in
            model.sample?.messages[room]?.contains(where: { $0.summary.localizedStandardContains(query) }) == true
        }
    }

    @ViewBuilder private var conversations: some View {
        let query = sampleHome ? sampleQuery.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        let visible = model.visible
        let showPins = query.isEmpty && !type.isAccessibilitySize && model.customList == nil && model.box == .inbox && model.filter == .all && !selecting
        let pinned = showPins ? visible.filter(\.pinned) : []
        let rows = visible.filter { (!showPins || !$0.pinned) && matches($0, query) }
        if model.phase == .offline { OfflineNotice(model: model) }
        if let notice = model.notice { InlineWarning(text: notice, retry: model.requestRefresh) }
        if visible.isEmpty {
            if model.refreshing && model.chats.isEmpty {
                ProgressView("Syncing chats…").frame(maxHeight: .infinity)
            } else {
                empty
            }
        } else {
            List {
                if sampleHome {
                    sampleSearch(hint: query.isEmpty)
                    if !query.isEmpty && rows.isEmpty {
                        VStack(spacing: 12) {
                            Text("No Chats Found").font(.headline)
                            Button("Clear Search") { sampleQuery = "" }.buttonStyle(.bordered)
                        }
                        .padding(24).frame(maxWidth: .infinity)
                        .listRowSeparator(.hidden)
                    }
                }
                if !pinned.isEmpty { pinnedGrid(pinned) }
                ForEach(rows) { chat in chatButton(chat) }
            }
            .listStyle(.plain)
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await model.refresh() }
        }
    }

    private func sampleSearch(hint: Bool) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color(uiColor: .secondaryLabel)).accessibilityHidden(true)
                TextField(type.isAccessibilitySize ? "Search" : "Search chats and messages", text: $sampleQuery)
                    .focused($searching).submitLabel(.search).autocorrectionDisabled()
                    .frame(minWidth: 0, minHeight: 44)
                    .accessibilityLabel("Search sample inbox")
                    .accessibilityIdentifier("sample-search")
                if !sampleQuery.isEmpty {
                    Button { sampleQuery = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("Clear Search")
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .padding(.leading, 14).padding(.trailing, sampleQuery.isEmpty ? 14 : 0)
            .muxGlass(interactive: false)
            if hint {
                Text("Try a reply. Only you can see it. Done clears it.")
                    .font(.footnote).foregroundStyle(Color(uiColor: .secondaryLabel)).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 8).padding(.bottom, 12)
        .overlay(alignment: .top) {
            Color(uiColor: .separator).frame(height: 1 / displayScale)
        }
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        .listRowSeparator(.hidden)
    }

    private func pinnedGrid(_ pinned: [Chat]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 3), spacing: 16) {
            ForEach(pinned) { chat in
                Button { openChat(chat) } label: {
                    VStack(spacing: 6) {
                        Avatar(chat: chat, size: 80, account: model.account, showsNetwork: false)
                            .overlay(alignment: .topLeading) {
                                if chat.unread {
                                    Circle().fill(accent.bubble).frame(width: 12, height: 12)
                                        .padding(3).background(Color(uiColor: .systemBackground), in: Circle())
                                        .offset(y: 2)
                                }
                            }
                        Text(chat.name).font(.subheadline).foregroundStyle(Color(uiColor: .secondaryLabel))
                            .multilineTextAlignment(.center).lineLimit(2)
                    }
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu { if model.phase != .offline { actions(chat) } }
                .accessibilityLabel(chat.name + (chat.unread ? ", unread" : ""))
            }
        }
        .listRowInsets(EdgeInsets(top: 12, leading: 8, bottom: 20, trailing: 8))
        .listRowSeparator(.hidden)
    }

    private func openChat(_ chat: Chat) {
        searching = false
        open(model.path(for: chat, fromInbox: true))
    }

    private var filterPicker: some View {
        Picker("Filter", selection: $model.filter) {
            ForEach(ChatFilter.allCases) { option in Text(option.rawValue).tag(option) }
        }
    }

    @ViewBuilder private var inboxOptions: some View {
        Button("Choose inbox", systemImage: "tray.2") { sheet = .filters }
        if model.phase != .offline {
            Button("Saved messages", systemImage: "bookmark") { sheet = .saved }
            if model.scheduling {
                Button("Scheduled messages", systemImage: "clock") { sheet = .scheduled }
            }
            Button("Select chats", systemImage: "checkmark.circle") { selecting = true }
        }
        Button("Settings", systemImage: "gearshape") { open("/settings") }
    }

    private var header: some View {
        HStack(spacing: 10) {
            if selecting {
                Button("Done") { selecting = false; selection = [] }.lineLimit(1).minimumScaleFactor(0.6)
                Spacer()
                Text(type.isAccessibilitySize ? "\(selection.count)" : "\(selection.count) selected").font(.headline).lineLimit(1)
                Spacer()
                Button("Merge") { sheet = .merge }.lineLimit(1).minimumScaleFactor(0.6)
                    .disabled(selection.count < 2 || chosen.contains { $0.destinations != nil })
            } else {
                Menu { inboxOptions } label: {
                    HStack(spacing: 6) {
                        Text(model.listTitle)
                            .font(.largeTitle.bold()).lineLimit(1).minimumScaleFactor(0.62)
                        Image(systemName: "chevron.down.circle.fill")
                            .symbolRenderingMode(.hierarchical).font(.system(size: 21)).foregroundStyle(.secondary)
                    }.foregroundStyle(.primary)
                }
                .tint(.primary)
                .accessibilityLabel("Inbox menu")
                Spacer()
                if model.isSample && !type.isAccessibilitySize {
                    Text("Sample").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        .padding(.horizontal, 9).padding(.vertical, 5).background(.thinMaterial, in: Capsule())
                }
                if model.phase != .offline { CircleAction(icon: "square.and.pencil", label: "New chat") { sheet = .compose } }
            }
        }
        .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 6)
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            Menu {
                filterPicker
            } label: {
                Image(systemName: model.filter == .all ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(model.filter == .all ? Color.primary : accent.color)
                    .frame(width: 48, height: 48).muxGlass(in: Circle())
            }.accessibilityLabel("Filter")
            Spacer(minLength: 0)
            Button { sheet = .filters } label: {
                HStack(spacing: 8) {
                    Image(systemName: model.box == .archive ? "archivebox.fill" : "tray.fill").font(.system(size: 20))
                    if !type.isAccessibilitySize {
                        Text(model.filter == .all ? model.listTitle : model.filter.rawValue)
                            .lineLimit(1).minimumScaleFactor(0.75)
                    }
                }
                .font(.headline).frame(minWidth: type.isAccessibilitySize ? 42 : 110, minHeight: 48)
                .padding(.horizontal, 16).muxGlass()
            }.buttonStyle(.plain).accessibilityLabel("Choose inbox").accessibilityValue(model.listTitle)
            Spacer(minLength: 0)
            CircleAction(icon: "magnifyingglass", label: "Search chats") { sheet = .search }
        }
        .padding(.horizontal, 20).padding(.vertical, 8)
    }

    private var chosen: [Chat] { model.chats.filter { selection.contains($0.id) } }

    private var selectionBar: some View {
        HStack {
            Button("Labels", systemImage: "tag") { sheet = .labels }.labelStyle(.iconOnly)
            Spacer()
            Button("Mark read", systemImage: "envelope.open") { apply(.read) }
            Spacer()
            Button("Mute", systemImage: "bell.slash") { apply(.mute) }
            Spacer()
            Button(model.box == .archive ? "Unarchive" : "Archive", systemImage: "archivebox") { apply(model.box == .archive ? .unarchive : .archive) }
        }
        .labelStyle(.iconOnly).font(.system(size: 22))
        .disabled(selection.isEmpty || batch).padding(.horizontal, 25).frame(minHeight: 54)
    }

    private func apply(_ action: MatrixAccount.ChatChange) {
        let chosen = self.chosen
        batch = true
        Task {
            for chat in chosen { await model.change(chat, action) }
            selection = []
            selecting = false
            batch = false
        }
    }

    private var empty: some View {
        ContentUnavailableView {
            Label("No chats here", systemImage: "tray")
        } description: {
            if case .community = model.customList, model.filter == .all {
                Text("Open a chat in your inbox and choose Add to a space in Chat info.")
            } else if model.filter != .all {
                Text("Try a different filter.")
            } else {
                Text("New conversations will appear here.")
            }
        } actions: {
            if model.filter != .all || !model.network.isEmpty || model.box != .inbox || model.customList != nil {
                Button("Show all chats") { model.select(.inbox) }
            } else if model.phase != .offline {
                Button("Start a chat") { sheet = .compose }
            }
        }
    }

    @ViewBuilder private func preview(_ chat: Chat) -> some View {
        if let draft = chat.rooms.compactMap({ model.drafts[$0] }).first(where: \.canSend) {
            (Text("Draft: ").foregroundColor(.red) + Text(draft.text)).lineLimit(2)
        } else if let receipt = chat.previewReceipt(latest: model.sample?.messages[chat.room]?.last) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                let bare = chat.network == "whatsapp" && receipt == .sent
                Image(systemName: bare ? "checkmark" : receipt == .seen ? "checkmark.circle.fill" : "checkmark.circle")
                    .font(.caption).scaleEffect(bare ? 0.8 : 1).accessibilityLabel(receipt.rawValue.capitalized)
                Text(chat.preview).lineLimit(2)
            }
        } else {
            Text((chat.own && !chat.preview.isEmpty ? "You: " : "") + chat.preview).lineLimit(2)
        }
    }

    private func chatButton(_ chat: Chat) -> some View {
        Button {
            if selecting {
                if !selection.insert(chat.id).inserted { selection.remove(chat.id) }
            } else { openChat(chat) }
        } label: {
            HStack(spacing: 12) {
                if selecting {
                    Image(systemName: selection.contains(chat.id) ? "checkmark.circle.fill" : "circle").foregroundStyle(accent.color)
                }
                if !type.isAccessibilitySize { Avatar(chat: chat, account: model.account) }
                VStack(alignment: .leading, spacing: 2) {
                    if type.isAccessibilitySize {
                        HStack {
                            NetworkMark(network: chat.network, size: 25)
                            if chat.pinned { Image(systemName: "pin.fill").font(.system(size: 19)).accessibilityLabel("Pinned") }
                            if chat.muted { Image(systemName: "bell.slash.fill").font(.system(size: 18)) }
                            Spacer()
                            UnreadBadge(chat: chat, accent: accent)
                        }
                        Text(chat.name).font(.headline).fixedSize(horizontal: false, vertical: true)
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(chat.name).font(.headline.weight(chat.unread && !chat.muted ? .bold : .semibold)).lineLimit(1)
                            if chat.destinations != nil {
                                Image(systemName: "square.stack.fill").font(.caption2).foregroundStyle(.secondary)
                                    .accessibilityLabel("Merged chats")
                            }
                            if let date = chat.reminder {
                                Image(systemName: "clock.fill").font(.caption).foregroundStyle(date <= .now ? Color.orange : .secondary)
                                    .accessibilityLabel("Reminder " + date.formatted())
                            }
                            if chat.muted { Image(systemName: "bell.slash.fill").font(.caption2).foregroundStyle(.secondary) }
                            Spacer(minLength: 0)
                            if chat.date.timeIntervalSince1970 > 0 {
                                Text(chat.date, format: Calendar.current.isDateInToday(chat.date) ? .dateTime.hour().minute() : .dateTime.month(.abbreviated).day())
                                    .font(.footnote).foregroundStyle(Color(uiColor: .secondaryLabel))
                            }
                        }
                    }
                    if model.customList == .reminders, let reminder = chat.reminder {
                        Text(reminder.formatted()).font(.caption).foregroundStyle(reminder <= .now ? Color.orange : .secondary)
                    }
                    HStack(alignment: .top) {
                        preview(chat)
                        Spacer(minLength: 0)
                        if !type.isAccessibilitySize { UnreadBadge(chat: chat, accent: accent) }
                    }
                    .foregroundStyle(Color(uiColor: .secondaryLabel)).font(.subheadline)
                    .frame(minHeight: previewHeight, alignment: .top)
                }
            }
            .frame(minHeight: 60).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // include the native list separator in the ten-point lower inset.
        .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10 - 1 / displayScale, trailing: 16))
        .alignmentGuide(.listRowSeparatorLeading) { _ in type.isAccessibilitySize ? 0 : 60 }
        .contextMenu { if model.phase != .offline { actions(chat) } }
        .swipeActions(edge: .leading) { if model.phase != .offline { mark(chat) } }
        .swipeActions(edge: .trailing) { if model.phase != .offline { archive(chat); mute(chat) } }
    }

    @ViewBuilder private func actions(_ chat: Chat) -> some View {
        Button(chat.pinned ? "Unpin" : "Pin", systemImage: chat.pinned ? "pin.slash" : "pin") {
            Task { await model.change(chat, chat.pinned ? .unpin : .pin) }
        }
        if chat.destinations != nil {
            Button("Separate chats", systemImage: "rectangle.split.2x1") { Task { await model.unmerge(chat) } }
        }
        mark(chat)
        mute(chat)
        Button(chat.box == .low ? "Move to Inbox" : "Low Priority", systemImage: "arrow.down.circle") {
            Task { await model.change(chat, chat.box == .low ? .inbox : .lowPriority) }
        }
        archive(chat)
        Button("Delete chat", systemImage: "trash", role: .destructive) { deleting = chat }
    }

    private func mark(_ chat: Chat) -> some View {
        Button(chat.unread ? "Mark read" : "Mark unread", systemImage: chat.unread ? "envelope.open" : "envelope.badge") {
            Task { await model.change(chat, chat.unread ? .read : .unread) }
        }.tint(.blue)
    }
    private func archive(_ chat: Chat) -> some View {
        Button(chat.box == .archive ? "Unarchive" : "Archive", systemImage: "archivebox") {
            Task { await model.change(chat, chat.box == .archive ? .unarchive : .archive) }
        }.tint(.indigo)
    }
    private func mute(_ chat: Chat) -> some View {
        Button(chat.muted ? "Unmute" : "Mute", systemImage: chat.muted ? "bell" : "bell.slash") {
            Task { await model.change(chat, chat.muted ? .unmute : .mute) }
        }.tint(.orange)
    }
}

struct UnreadBadge: View {
    var chat: Chat
    var accent: Accent
    var body: some View {
        if chat.unread {
            Text(chat.count == 0 ? "" : chat.count > 99 ? "99+" : String(chat.count))
                .font(.footnote.weight(.medium)).foregroundStyle(.white).padding(.horizontal, 5)
                .frame(minWidth: chat.count == 0 ? 12 : 24, minHeight: chat.count == 0 ? 12 : 21)
                .background(chat.muted ? Color.gray : accent.bubble, in: Capsule())
                .accessibilityLabel(chat.count > 0 ? "\(chat.count) unread" : "Unread")
        }
    }
}
