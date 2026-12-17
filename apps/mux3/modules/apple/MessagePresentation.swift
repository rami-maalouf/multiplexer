import SwiftUI

extension Color {
    static let incomingBubble = Color(uiColor: UIColor { traits in
        if traits.userInterfaceStyle == .dark { return UIColor(red: 38/255, green: 38/255, blue: 41/255, alpha: 1) }
        return UIColor(red: 233/255, green: 233/255, blue: 235/255, alpha: 1)
    })
}

extension ChatLine {
    // a joined emoji, a flag or a keycap is one character. plain digits stay text.
    var largeEmoji: Bool {
        guard attachment == nil, !hiddenContent, !text.isEmpty else { return false }
        var count = 0
        for character in text where !character.isWhitespace {
            count += 1
            let scalars = character.unicodeScalars
            guard count <= 3, let first = scalars.first, first.properties.isEmoji,
                  !scalars.contains("\u{fe0e}"),
                  first.properties.isEmojiPresentation || scalars.contains("\u{fe0f}") || scalars.contains("\u{20e3}") else { return false }
        }
        return count > 0
    }
}

// keep the tail inside the bubble's width, just as in the main app.
private struct MessageTail: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: .zero)
        path.addLine(to: CGPoint(x: 26, y: 0))
        path.addArc(center: CGPoint(x: 6, y: 0), radius: 20,
                    startAngle: .zero, endAngle: .degrees(48.6), clockwise: false)
        path.addCurve(to: CGPoint(x: 16, y: 20.4), control1: CGPoint(x: 17.6, y: 16.4),
                      control2: CGPoint(x: 16, y: 18))
        path.addCurve(to: CGPoint(x: 18.2, y: 25.7), control1: CGPoint(x: 16, y: 23.4),
                      control2: CGPoint(x: 18.6, y: 25))
        path.addQuadCurve(to: CGPoint(x: 16, y: 26.5), control: CGPoint(x: 18, y: 27))
        path.addCurve(to: CGPoint(x: 4, y: 20), control1: CGPoint(x: 12, y: 25.3),
                      control2: CGPoint(x: 7, y: 20))
        path.addLine(to: CGPoint(x: 0, y: 20))
        path.closeSubpath()
        return path
    }
}

struct MessageFill: View {
    let own: Bool
    let tail: Bool
    let color: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 20, style: .circular)
            .fill(color)
            .overlay(alignment: own ? .bottomTrailing : .bottomLeading) {
                if tail {
                    MessageTail().fill(color).frame(width: 26, height: 26.65)
                        .scaleEffect(x: own ? 1 : -1, y: 1).offset(y: 6.65)
                }
            }
    }
}

struct ReplyReference: View {
    let quote: Quote
    let group: Bool
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 2) {
                if group { Text(quote.author).fontWeight(.semibold) }
                Text(quote.text.isEmpty ? "Original message" : quote.text).lineLimit(2)
            }
            .font(.caption2)
            .multilineTextAlignment(.leading)
            .foregroundStyle(.secondary)
            .padding(.vertical, 5).padding(.horizontal, 11)
            .overlay { RoundedRectangle(cornerRadius: 17).strokeBorder(Color(uiColor: .separator)) }
            .overlay(alignment: quote.own ? .bottomTrailing : .bottomLeading) {
                let tail = Path { path in
                    path.move(to: CGPoint(x: 14, y: 3))
                    path.addCurve(to: CGPoint(x: 3, y: 7), control1: CGPoint(x: 9, y: 3), control2: CGPoint(x: 8, y: 7))
                    path.addCurve(to: CGPoint(x: 3, y: 1), control1: CGPoint(x: 5, y: 4), control2: CGPoint(x: 5, y: 3))
                }
                tail.fill(Color(uiColor: .systemBackground))
                    .overlay { tail.stroke(Color(uiColor: .separator), lineWidth: 1) }
                    .frame(width: 16, height: 8)
                    .scaleEffect(x: quote.own ? -1 : 1, y: 1)
                    .offset(x: quote.own ? -2 : 2, y: 5)
            }
            // expand the hit target without subtracting space from a wrapped reference.
            .padding(.bottom, 8).frame(minHeight: 32, alignment: .top)
            .contentShape(Rectangle().inset(by: -6))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the original message and its replies")
        .padding(quote.own ? .leading : .trailing, 54)
        .frame(maxWidth: .infinity, alignment: quote.own ? .trailing : .leading)
    }
}

struct ReplyConnector: View {
    let own: Bool

    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 2, y: 2))
            path.addCurve(to: CGPoint(x: 23, y: 23), control1: CGPoint(x: 2, y: 15), control2: CGPoint(x: 10, y: 23))
            path.addLine(to: CGPoint(x: 34, y: 23))
        }
        .stroke(Color(uiColor: .systemFill), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        .frame(width: 36, height: 26)
        .scaleEffect(x: own ? -1 : 1, y: 1)
        .accessibilityHidden(true)
    }
}

struct ReceiptText: View {
    let line: ChatLine
    let direct: Bool
    let scope: Namespace.ID
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private enum Marker { case read, delivered }

    private var caption: Text {
        if direct && line.receipt.hasPrefix("Read ") {
            return Text("Read").fontWeight(.semibold) + Text(String(line.receipt.dropFirst(4)))
        }
        return Text(line.receipt).fontWeight(direct ? .semibold : .regular)
    }

    var body: some View {
        Group {
            if direct && !reduceMotion && line.status != "Sending" {
                caption.matchedGeometryEffect(id: line.status == "Read" ? Marker.read : Marker.delivered,
                                            in: scope, properties: .position)
            } else { caption }
        }
        .font(.caption).foregroundStyle(.secondary)
        .multilineTextAlignment(line.own ? .trailing : .leading)
        .padding(line.own ? .trailing : .leading, direct ? 20 : 6)
        .id(line.receipt)
        .transition(reduceMotion ? .identity :
            .asymmetric(insertion: .opacity.combined(with: .offset(y: -6))
                .animation(.timingCurve(0.22, 0.72, 0.25, 1, duration: 0.245).delay(0.085)),
                removal: .opacity.combined(with: .offset(y: 6)).animation(.easeOut(duration: 0.125))))
    }
}

struct TypingIndicator: View {
    let incoming: Namespace.ID
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let fill = MessageFill(own: false, tail: true, color: .incomingBubble)

    var body: some View {
        Group {
            if reduceMotion {
                dots(nil)
            } else {
                PhaseAnimator([0, 1, 2]) { phase in dots(phase) } animation: { _ in .easeInOut(duration: 0.28) }
            }
        }
        .padding(14)
        .background {
            if reduceMotion { fill }
            else { fill.matchedGeometryEffect(id: "typing", in: incoming, anchor: .bottomLeading) }
        }
        .padding(.bottom, 7).frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore).accessibilityLabel("Typing")
    }

    private func dots(_ phase: Int?) -> some View {
        HStack(spacing: 4) {
            ForEach(0 ..< 3) { dot in
                Circle().fill(.secondary).frame(width: 7, height: 7)
                    .opacity(phase == nil || dot == phase ? 1 : 0.38)
            }
        }
    }
}
