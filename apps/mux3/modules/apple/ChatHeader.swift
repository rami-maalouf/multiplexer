import SwiftUI

// the avatar and title stay centered as the unread count changes or a reply opens.
struct ChatHeader: View {
    let chat: Chat
    @ObservedObject var model: Messenger
    let back: () -> Void
    let info: () -> Void
    let search: () -> Void
    let closeReplies: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorScheme) private var scheme
    @ScaledMetric(relativeTo: .headline) private var titleSize: CGFloat = 17

    private var labelSize: CGFloat { type.isAccessibilitySize ? 20 : 17 }

    var body: some View {
        let unread = model.chats.lazy.filter {
            $0.id != chat.id && $0.box == .inbox && $0.unread && !$0.muted
        }.count
        let count = unread > 999 ? "999+" : String(unread)
        let side: CGFloat = closeReplies != nil || unread == 0 ? 44 : 48 + CGFloat(count.count) * labelSize * 0.66
        ZStack(alignment: .top) {
            Button(action: info) {
                VStack(spacing: -4) {
                    Avatar(chat: chat, size: 44, account: model.account, showsAllNetworks: false)
                        .zIndex(1)
                    Text(chat.name)
                        .font(.system(size: min(titleSize, 22), weight: .semibold))
                        .lineLimit(type.isAccessibilitySize ? 2 : 1)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14).padding(.vertical, 6)
                        .frame(minWidth: 44, minHeight: 44)
                        .muxGlass()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Chat info, " + chat.name)
            .accessibilityIdentifier("chat-title")
            .padding(.horizontal, side + 8)
            HStack(spacing: 0) {
                if let closeReplies {
                    Spacer()
                    CircleAction(icon: "xmark", label: "Close replies", action: closeReplies)
                        .accessibilityIdentifier("cancel-reply")
                } else {
                    Button(action: back) {
                        HStack(spacing: 8) {
                            Image(systemName: "chevron.backward").fontWeight(.medium)
                            if unread > 0 { Text(count) }
                        }
                        .font(.system(size: labelSize))
                        .padding(.horizontal, 14)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Capsule())
                        .muxGlass()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Back")
                    .accessibilityValue(unread == 0 ? "" : "\(unread) unread " + (unread == 1 ? "chat" : "chats"))
                    .accessibilityIdentifier("back")
                    Spacer()
                    actions
                }
            }
        }
        .padding(.horizontal, 16)
        .background { edge.padding(.top, -62).padding(.bottom, -40).allowsHitTesting(false) }
    }

    private var actions: some View {
        Menu {
            if model.phase != .offline {
                Button(chat.pinned ? "Unpin" : "Pin", systemImage: chat.pinned ? "pin.slash" : "pin") {
                    Task { await model.change(chat, chat.pinned ? .unpin : .pin) }
                }
                Button("Mark as Unread", systemImage: "envelope.badge") {
                    back()
                    Task { await model.change(chat, .unread) }
                }
                Button(chat.muted ? "Unmute" : "Mute", systemImage: chat.muted ? "bell" : "bell.slash") {
                    Task { await model.change(chat, chat.muted ? .unmute : .mute) }
                }
                Divider()
            }
            Button("Search messages", systemImage: "magnifyingglass", action: search)
            Button("Chat info", systemImage: "info.circle", action: info)
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: labelSize, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
                .muxGlass(in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("More")
        .accessibilityIdentifier("chat-more")
    }

    // fade over the status bar and transcript with the same edge tint as the original.
    private var edge: some View {
        ZStack {
            if !solid {
                Rectangle().fill(.ultraThinMaterial).opacity(0.85)
            }
            Color(uiColor: .systemBackground).opacity(solid ? 1 : (scheme == .dark ? 0.6 : 0.55))
        }
        .mask {
            LinearGradient(stops: [
                .init(color: .black, location: solid ? 0.4 : 0.3),
                .init(color: .black.opacity(0.9), location: 0.44),
                .init(color: .black.opacity(0.5), location: 0.65),
                .init(color: .black.opacity(0.1), location: 0.86),
                .init(color: .clear, location: 1),
            ], startPoint: .top, endPoint: .bottom)
        }
    }
}
