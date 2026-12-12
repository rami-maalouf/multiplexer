import SwiftUI
import MatrixCore

struct WelcomeScreen: View {
    @ObservedObject var model: Messenger
    @State private var login = false
    @ScaledMetric private var mark: CGFloat = 96
    var body: some View {
        GeometryReader { frame in
            ScrollView {
                VStack(spacing: 24) {
                    Spacer(minLength: 32)
                    Image(uiImage: UIImage(named: "MuxMark.png") ?? UIImage()).resizable().scaledToFit()
                        .frame(width: min(122, mark)).clipShape(RoundedRectangle(cornerRadius: min(122, mark) * 0.23))
                        .accessibilityHidden(true)
                    VStack(spacing: 9) {
                        Text("Mux").font(.largeTitle.bold())
                        Text("All your chats in one inbox.").font(.title3).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 14) {
                        ForEach(["whatsapp", "signal", "instagram", "telegram", "matrix"], id: \.self) { name in
                            NetworkMark(network: name, size: 30)
                        }
                    }
                    Spacer(minLength: 48)
                    VStack(spacing: 12) {
                        Button { login = true } label: {
                            Text("Sign in with Matrix").fontWeight(.semibold).frame(maxWidth: .infinity, minHeight: 34)
                        }
                        .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.large)
                        Button("Explore sample inbox") { model.preview() }
                            .fontWeight(.medium).frame(minHeight: 44)
                        Text("Exact 3 experiment").font(.footnote).foregroundStyle(.secondary)
                    }
                    .padding(.bottom, 16)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: 430, minHeight: frame.size.height)
                .padding(.horizontal, 26).frame(maxWidth: .infinity)
            }
        }
        .sheet(isPresented: $login) { LoginSheet(model: model) }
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
    @AppStorage("accent") private var accent = Accent.blue
    @AppStorage("receipts") private var receipts = false
    @State private var confirm = false
    @Environment(\.dynamicTypeSize) private var type
    @State private var profile: OwnProfile?
    @State private var security: RecoveryStatus?
    @State private var key = ""
    @State private var recoveryProblem = false
    @State private var restoring = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                CircleAction(icon: "chevron.left", label: "Back", action: back)
                Spacer()
                Text("Settings").font(.headline)
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }.padding(.horizontal).padding(.vertical, 6)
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
                        VStack(alignment: .leading, spacing: 3) {
                            Text(model.isSample ? "Sample inbox" : profile?.displayName ?? "Matrix").font(.headline)
                            Text(model.isSample ? "Changes stay in this preview." : profile?.userId ?? "Signed in")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }.padding(.vertical, 4)
                }
                Section("Appearance") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 36))], spacing: 10) {
                        ForEach(Accent.allCases, id: \.self) { value in
                            Button { accent = value } label: {
                                Circle().fill(value.color).frame(width: 34, height: 34)
                                    .overlay { if accent == value { Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)).foregroundStyle(.white) } }
                                    .frame(minHeight: 44)
                            }
                            .buttonStyle(.plain).accessibilityLabel(value.rawValue)
                            .accessibilityAddTraits(value == accent ? .isSelected : [])
                        }
                    }
                }
                if let account = model.account {
                    Section {
                        Toggle("Use names from Contacts", isOn: Binding(
                            get: { model.contactNames },
                            set: { model.updateContacts($0) }
                        )).disabled(model.updatingContacts || model.signingOut)
                    } footer: {
                        Text(model.contactsNote ?? "Match phone numbers to chats on this iPhone. Your address book stays on this device.")
                    }
                    Section("Privacy") {
                        Toggle("Send read receipts", isOn: $receipts)
                        if let security { LabeledContent("Key backup", value: security.rawValue.capitalized) }
                        if security == .incomplete {
                            SecureField("Recovery key", text: $key).textInputAutocapitalization(.never)
                            Button(restoring ? "Restoring…" : "Restore message keys") {
                                restoring = true
                                let secret = key
                                key = ""
                                Task {
                                    do {
                                        try await account.recover(recoveryKey: secret)
                                        security = await account.recoveryStatus()
                                        recoveryProblem = false
                                    } catch { recoveryProblem = true }
                                    restoring = false
                                }
                            }.disabled(restoring || key.isEmpty)
                            if recoveryProblem { Text("Couldn’t restore the keys.").foregroundStyle(.red) }
                        }
                    }
                }
                Section {
                    LabeledContent("Framework", value: "Exact 3")
                    LabeledContent("Matrix SDK", value: String(MatrixCore.sdkCommit().prefix(8)))
                }
                Section {
                    Button(model.isSample ? "Leave sample inbox" : "Sign out", role: .destructive) {
                        confirm = true
                    }.disabled(model.signingOut || model.updatingContacts || restoring)
                    if let notice = model.notice { Text(notice).foregroundStyle(.secondary) }
                }
            }
        }
        .tint(accent.color)
        .confirmationDialog(model.isSample ? "Discard sample changes?" : "Sign out of Mux?", isPresented: $confirm, titleVisibility: .visible) {
            Button(model.isSample ? "Leave preview" : "Sign out", role: .destructive) {
                Task { if await model.signOut() { back() } }
            }
        }
        .task {
            profile = try? await model.account?.ownProfile()
            security = await model.account?.recoveryStatus()
        }
    }
}
