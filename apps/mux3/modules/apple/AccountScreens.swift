import SwiftUI
import MatrixCore

struct WelcomeScreen: View {
    @ObservedObject var model: Messenger
    @State private var login = false
    @Environment(\.dynamicTypeSize) private var type
    @AppStorage("accent") private var accent = Accent.blue
    @ScaledMetric private var actionSize: CGFloat = 17

    var body: some View {
        let mark: CGFloat = type.isAccessibilitySize ? 84 : 96
        GeometryReader { frame in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    VStack(spacing: type.isAccessibilitySize ? 16 : 24) {
                        Image(uiImage: UIImage(named: "MuxMark.png") ?? UIImage()).resizable().scaledToFit()
                            .frame(width: mark, height: mark)
                            .clipShape(RoundedRectangle(cornerRadius: mark * 0.23, style: .circular))
                            .accessibilityHidden(true)
                        VStack(spacing: 9) {
                            Text("Mux").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                            Text("All your chats in one inbox.").font(.title3).foregroundStyle(.secondary)
                        }
                        HStack(spacing: 14) {
                            ForEach(["whatsapp", "signal", "instagram", "telegram", "matrix"], id: \.self) { name in
                                NetworkMark(network: name, size: 30)
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("WhatsApp, Signal, Instagram, Telegram, Matrix")
                    }
                    Spacer(minLength: 0)
                    VStack(spacing: 12) {
                        if !login, let notice = model.notice { InlineWarning(text: notice) }
                        Button { login = true } label: { signInLabel }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("open-login")
                        Button { model.preview() } label: {
                            Text("Explore sample inbox")
                                .font(.system(size: min(34, actionSize), weight: .medium))
                                .frame(maxWidth: .infinity, minHeight: 46)
                                .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("explore-sample")
                    }
                    .padding(.top, type.isAccessibilitySize ? 24 : 36)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 26).padding(.top, 28).padding(.bottom, 16)
                .frame(maxWidth: 448, minHeight: frame.size.height)
                .frame(maxWidth: .infinity)
            }
        }
        .sheet(isPresented: $login) { LoginSheet(model: model) }
    }

    @ViewBuilder private var signInLabel: some View {
        let title = Text("Sign in with Matrix")
            .font(.system(size: min(34, actionSize)))
            .foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 54)
            .contentShape(Capsule())
        if #available(iOS 26.0, *) {
            title.glassEffect(.regular.tint(accent.bubble).interactive(), in: Capsule())
        } else {
            title.background(accent.bubble, in: Capsule())
        }
    }
}

struct LoginSheet: View {
    @ObservedObject var model: Messenger
    @Environment(\.dismiss) var dismiss
    @State private var server = ""
    @State private var user = ""
    @State private var password = ""
    enum Field { case server, user, password }
    @FocusState private var focus: Field?
    private var busy: Bool { model.phase == .signingIn }
    private var host: String { server.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var name: String { user.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool {
        guard let url = URL(string: host.contains("://") ? host : "https://" + host),
              url.host != nil, url.user == nil, url.password == nil,
              url.scheme == "https" || (url.scheme == "http" && ["localhost", "127.0.0.1"].contains(url.host))
        else { return false }
        return !name.isEmpty && !password.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Homeserver", text: $server).textContentType(.URL).keyboardType(.URL)
                        .focused($focus, equals: .server).submitLabel(.next).onSubmit { focus = .user }
                    TextField("Username", text: $user).textContentType(.username)
                        .focused($focus, equals: .user).submitLabel(.next).onSubmit { focus = .password }
                    SecureField("Password", text: $password).textContentType(.password)
                        .focused($focus, equals: .password).submitLabel(.go).onSubmit { submit() }
                } footer: {
                    Text("Use your Matrix account and its homeserver, such as matrix.org. This build keeps its own session.")
                }
                .textInputAutocapitalization(.never).autocorrectionDisabled().disabled(busy)
                if let notice = model.notice {
                    Text(notice).foregroundStyle(.red).accessibilityIdentifier("login-error")
                }
                Section {
                    Button(action: submit) {
                        HStack {
                            Spacer()
                            if busy { ProgressView() }
                            Text(busy ? "Signing in…" : "Sign in").fontWeight(.semibold)
                            Spacer()
                        }
                    }
                    .disabled(!valid || busy)
                }
            }
            .navigationTitle("Sign in").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(busy)
                }
            }
        }
        .interactiveDismissDisabled(busy)
        .onDisappear { password = ""; model.notice = nil }
    }

    func submit() {
        guard valid, !busy else { return }
        focus = nil
        let secret = password
        password = ""
        Task { await model.signIn(server: host, user: name, password: secret) }
    }
}

struct SettingsScreen: View {
    @ObservedObject var model: Messenger
    var back: () -> Void
    var copyText: (String) -> Void
    @AppStorage("accent") private var accent = Accent.blue
    @AppStorage("receipts") private var receipts = false
    @State private var confirm = false
    @Environment(\.dynamicTypeSize) private var type
    @State private var profile: OwnProfile?
    @State private var copies = 0
    @State private var key = ""
    @FocusState private var enteringKey: Bool
    @State private var recoveryProblem: String?

    private var canRestore: Bool {
        !model.signingOut && !model.restoringKeys && !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func restore(_ account: MatrixAccount) {
        guard canRestore else { return }
        let secret = key
        enteringKey = false
        key = ""
        recoveryProblem = nil
        Task {
            do {
                try await model.restoreMessageKeys(secret, for: account)
            } catch RecoveryKeyError.wrongKey {
                recoveryProblem = "That key doesn’t match this account. Check your recovery key and try again."
            } catch is CancellationError {
                return
            } catch {
                recoveryProblem = "Couldn’t restore message keys. Check your connection and try again."
            }
        }
    }

    @ViewBuilder private var identity: some View {
        if model.isSample {
            VStack(alignment: .leading, spacing: 3) {
                Text("Sample inbox").font(.headline)
                Text("Changes stay in this preview.").font(.subheadline).foregroundStyle(.secondary)
            }
        } else if let id = model.accountID, model.phase == .connected || model.phase == .offline {
            let displayID = id.replacingOccurrences(of: ":", with: ":\u{200b}")
                .replacingOccurrences(of: ".", with: ".\u{200b}")
            Button {
                copyText(id)
                copies += 1
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(profile?.displayName ?? "Matrix").font(.headline)
                        Spacer(minLength: 0)
                        Image(systemName: "doc.on.doc").foregroundStyle(accent.color)
                            .symbolEffect(.bounce, value: copies)
                    }
                    Text(verbatim: displayID).font(.subheadline).foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Copy Matrix ID")
            .accessibilityValue(Text(verbatim: id))
            .disabled(model.signingOut)
        } else if model.phase == .signedOut || model.phase == .unavailable {
            Button(model.phase == .signedOut ? "Return to sign-in" : "Return to session recovery", action: back)
        } else {
            ProgressView()
        }
    }

    @ViewBuilder private var backupNote: some View {
        switch model.keyBackup {
        case .incomplete:
            if let recoveryProblem {
                Text(recoveryProblem).foregroundStyle(.red)
            } else if !model.restoringKeys {
                Text("To read older encrypted messages, enter the recovery key you saved in Element or another Matrix app.")
            }
        case .enabled:
            Text("This iPhone can use your backup to read older encrypted messages.")
        case .disabled:
            Text("This account has no key backup. Older encrypted messages may be unavailable on this iPhone.")
        case nil, .unknown:
            EmptyView()
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                CircleAction(icon: "chevron.left", label: "Back", action: back)
                Spacer()
                Text("Settings").font(.headline)
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }.padding(.horizontal).padding(.vertical, 6)
            if model.phase == .offline { OfflineNotice(model: model) }
            List {
                Section {
                    let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 14))
                    layout {
                        if let profile, !profile.avatarUrl.isEmpty, let account = model.account {
                            ProfilePhoto(account: account, name: profile.displayName, url: profile.avatarUrl, size: 56)
                        } else {
                            Image(uiImage: UIImage(named: "MuxMark.png") ?? UIImage()).resizable().frame(width: 56, height: 56)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                        identity
                    }.padding(.vertical, 4)
                } footer: {
                    if model.phase == .offline {
                        Text("Reconnect to change privacy settings, restore keys or sign out.")
                    }
                }
                Section("Appearance") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 4)], spacing: 6) {
                        ForEach(Accent.allCases, id: \.self) { value in
                            Button { accent = value } label: {
                                Circle().fill(value.color).frame(width: 34, height: 34)
                                    .overlay { if accent == value { Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)).foregroundStyle(.white) } }
                                    .frame(minWidth: 44, minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).accessibilityLabel(value.rawValue)
                            .accessibilityAddTraits(value == accent ? .isSelected : [])
                        }
                    }
                }
                if let account = model.account {
                    Section {
                        Toggle("Send read receipts", isOn: $receipts)
                        Toggle("Use names from Contacts", isOn: Binding(
                            get: { model.contactNames },
                            set: { model.updateContacts($0) }
                        )).disabled(model.contactsBlocked || model.updatingContacts || model.signingOut)
                        if model.contactAccess == .denied { Button("Open Settings") { openMuxSettings() } }
                    } header: {
                        Text("Privacy")
                    } footer: {
                        Text(model.contactsNote ?? "Match phone numbers to chats on this iPhone. Your address book stays on this device.")
                    }
                    Section {
                        switch model.keyBackup {
                        case .incomplete:
                            LabeledContent("Key backup", value: model.restoringKeys ? "Restoring…" : "Needs your key")
                            if !model.restoringKeys {
                                HStack(spacing: 12) {
                                    SecureField("Recovery key", text: $key)
                                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                                        .focused($enteringKey).submitLabel(.done)
                                        .onSubmit { restore(account) }
                                        .onChange(of: key) { _, value in
                                            if !value.isEmpty { recoveryProblem = nil }
                                        }
                                        .disabled(model.signingOut)
                                    Button { restore(account) } label: {
                                        Group {
                                            if type.isAccessibilitySize {
                                                Image(systemName: "key.fill")
                                            } else {
                                                Text("Restore").fontWeight(.medium)
                                            }
                                        }
                                        .frame(minWidth: 44, minHeight: 44)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel("Restore message keys")
                                    .disabled(!canRestore)
                                }
                            }
                        case .enabled:
                            LabeledContent("Key backup", value: "On")
                        case .disabled:
                            LabeledContent("Key backup", value: "Off")
                        case nil, .unknown:
                            EmptyView()
                        }
                    } footer: {
                        backupNote
                    }
                }
                if model.isSample || model.account != nil {
                    Section {
                        Button(model.isSample ? "Leave sample inbox" : "Sign out", role: .destructive) {
                            confirm = true
                        }.disabled(model.signingOut || model.updatingContacts || model.restoringKeys)
                        if let notice = model.notice { Text(notice).foregroundStyle(.secondary) }
                    } footer: {
                        Text("Exact 3 · Matrix SDK \(MatrixCore.sdkCommit().prefix(8))")
                    }
                }
            }
            .safeAreaPadding(.bottom, enteringKey ? 36 : 0)
        }
        .tint(accent.color)
        .alert(model.isSample ? "Discard sample edits?" : "Sign out of Mux?", isPresented: $confirm) {
            Button("Cancel", role: .cancel) {}
            Button(model.isSample ? "Leave" : "Sign out", role: .destructive) {
                Task { if await model.signOut() { back() } }
            }
        }
        .task(id: model.account.map(ObjectIdentifier.init)) {
            profile = nil
            guard let account = model.account, let loaded = try? await account.ownProfile(),
                  model.account === account, !Task.isCancelled else { return }
            profile = loaded
        }
        .task(id: model.account.map(ObjectIdentifier.init)) { await model.checkKeyBackup() }
        .onDisappear { key = "" }
    }
}
