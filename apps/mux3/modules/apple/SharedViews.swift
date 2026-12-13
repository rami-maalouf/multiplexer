import CryptoKit
import SwiftUI
import MatrixCore

@MainActor
func openMuxSettings(notifications: Bool = false) {
    let address = notifications ? UIApplication.openNotificationSettingsURLString : UIApplication.openSettingsURLString
    guard let url = URL(string: address) else { return }
    UIApplication.shared.open(url)
}

enum Accent: String, CaseIterable {
    case blue, indigo, teal, pink, orange, green
    var color: Color {
        switch self {
        case .blue: return .blue
        case .indigo: return .indigo
        case .teal: return .teal
        case .pink: return .pink
        case .orange: return .orange
        case .green: return .green
        }
    }

    var bubble: Color {
        switch self {
        case .blue: return Color(red: 0.04, green: 0.38, blue: 0.84)
        case .indigo: return Color(red: 0.32, green: 0.27, blue: 0.79)
        case .teal: return Color(red: 0, green: 0.42, blue: 0.45)
        case .pink: return Color(red: 0.76, green: 0.07, blue: 0.33)
        case .orange: return Color(red: 0.70, green: 0.27, blue: 0.02)
        case .green: return Color(red: 0.07, green: 0.46, blue: 0.25)
        }
    }
}

struct CircleAction: View {
    var icon: String
    var label: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 21, weight: .semibold))
                .frame(width: 44, height: 44)
                .background(.thinMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct NetworkMark: View {
    var network: String
    var size: CGFloat = 20
    var body: some View {
        Group {
            if let image = UIImage(named: network.lowercased() + ".png") {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Image(systemName: "bubble.left.fill").resizable().scaledToFit().padding(4)
                    .foregroundStyle(.white).background(.gray)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.28))
        .accessibilityHidden(true)
    }
}

struct Avatar: View {
    var chat: Chat
    var size: CGFloat = 54
    var account: MatrixAccount?
    @State private var picture: UIImage?
    var body: some View {
        let palette: [Color] = [.indigo, .teal, .orange, .purple, .pink, .blue, .green]
        let color = palette[chat.id.utf8.reduce(0) { $0 + Int($1) } % palette.count]
        ZStack {
            Circle().fill(color.gradient)
            if let picture {
                Image(uiImage: picture).resizable().scaledToFill()
            } else {
                Text(chat.initials).font(.system(size: size * 0.36, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.65)
            }
        }
        .frame(width: size, height: size).clipShape(Circle())
        .overlay(alignment: .bottomTrailing) {
            NetworkMark(network: chat.network, size: size * 0.36)
                .padding(2).background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: size * 0.14))
                .offset(x: 2, y: 2)
        }
        .accessibilityHidden(true)
        .task(id: chat.avatarKey) {
            picture = nil
            guard let account, !chat.avatarKey.isEmpty,
                  let file = try? await account.avatarFile(roomId: chat.room, directory: mediaFolder(account)),
                  !Task.isCancelled else { return }
            picture = UIImage(contentsOfFile: file.path)
        }
    }
}

func mediaFolder(_ account: MatrixAccount) throws -> URL {
    let key = SHA256.hash(data: Data(try account.userId.utf8)).map { String(format: "%02x", $0) }.joined()
    return URL.cachesDirectory.appending(path: "mux3-media/\(key)")
}

struct SearchField: View {
    @Binding var text: String
    var placeholder = "Search"
    @FocusState var focused: Bool
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 18)).foregroundStyle(.secondary)
            TextField(placeholder, text: $text).focused($focused)
                .autocorrectionDisabled().submitLabel(.search)
                .padding(.vertical, 6).padding(.trailing, text.isEmpty ? 12 : 0)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 19)).foregroundStyle(.secondary)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 12).frame(minHeight: 44)
        .background(Color(uiColor: .secondarySystemFill), in: Capsule())
        .onAppear { focused = true }
    }
}

struct InlineWarning: View {
    var text: String
    var retry: (() -> Void)?
    var body: some View {
        HStack {
            Label(text, systemImage: "exclamationmark.circle")
                .font(.subheadline).foregroundStyle(.secondary)
            Spacer()
            if let retry { Button("Retry", action: retry).font(.subheadline.weight(.semibold)) }
        }
        .padding(.vertical, 8).padding(.horizontal, 16)
    }
}

struct OfflineNotice: View {
    @ObservedObject var model: Messenger

    var body: some View {
        HStack {
            ViewThatFits(in: .horizontal) {
                Label(model.reconnecting ? "Reconnecting…" : "Offline · Saved chats", systemImage: "wifi.slash")
                    .fixedSize()
                Text(model.reconnecting ? "Reconnecting…" : "Offline")
            }
            .font(.subheadline).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            if !model.reconnecting {
                Button { model.requestRefresh() } label: {
                    Text("Retry").font(.subheadline.bold())
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .fixedSize()
            }
        }.padding(.horizontal, 16).frame(minHeight: 44)
    }
}

extension View {
    @ViewBuilder func chatAnchor() -> some View {
        if #available(iOS 18.0, *) {
            defaultScrollAnchor(.bottom, for: .initialOffset)
                .defaultScrollAnchor(.bottom, for: .alignment)
        } else {
            defaultScrollAnchor(.bottom)
        }
    }
}
