import SwiftUI

struct ReplyGesture: ViewModifier {
    let enabled: Bool
    let reply: () -> Void
    @GestureState(resetTransaction: Transaction(animation: .easeOut(duration: 0.16))) private var offset: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let threshold: CGFloat = 56

    func body(content: Content) -> some View {
        if enabled {
            content
                .offset(x: reduceMotion ? 0 : offset)
                .background(alignment: .leading) {
                    Image(systemName: "arrowshape.turn.up.left.fill")
                        .foregroundStyle(.tint)
                        .opacity(min(offset / threshold, 1))
                        .scaleEffect(offset >= threshold ? 1.1 : 0.85)
                        .offset(x: reduceMotion ? -12 : 7)
                        .accessibilityHidden(true)
                }
                .sensoryFeedback(.selection, trigger: offset >= threshold) { _, crossed in crossed }
                .simultaneousGesture(DragGesture(minimumDistance: 18, coordinateSpace: .global)
                    .updating($offset) { drag, offset, _ in offset = min(distance(drag), 72) }
                    .onEnded { drag in if distance(drag) >= threshold { reply() } })
                .accessibilityAction(named: "Reply", reply)
        } else { content }
    }

    private func distance(_ drag: DragGesture.Value) -> CGFloat {
        // leave the edge to the route and upward motion to the transcript.
        guard drag.startLocation.x >= 32, drag.translation.width > 1.6 * abs(drag.translation.height) else { return 0 }
        return drag.translation.width
    }
}

struct MessageText: View {
    let text: String
    let own: Bool
    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    var body: some View {
        Text(links).fixedSize(horizontal: false, vertical: true)
            .tint(own ? .white : .accentColor)
    }

    private var links: AttributedString {
        var result = AttributedString(text)
        let range = NSRange(text.startIndex..., in: text)
        for link in Self.detector?.matches(in: text, range: range) ?? [] {
            guard let url = link.url, let scheme = url.scheme?.lowercased(),
                  scheme == "https" || scheme == "http", url.host != nil,
                  let match = Range(link.range, in: result) else { continue }
            result[match].link = url
            result[match].underlineStyle = .single
        }
        return result
    }
}

struct ReactionPicker: View {
    let select: (String) -> Void
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    private struct Entry: Identifiable, Decodable {
        let id: String
        let name: String
        let keywords: String
    }

    private struct Category: Identifiable, Decodable {
        let id: String
        let name: String
        var entries: [Entry]
    }

    private static let categories: [Category] = {
        guard let file = Bundle.main.url(forResource: "Reactions", withExtension: "json"),
              let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode([Category].self, from: data)) ?? []
    }()

    private var groups: [Category] {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return Self.categories }
        return Self.categories.compactMap { group in
            var copy = group
            copy.entries = group.entries.filter { entry in
                words.allSatisfy { word in entry.id == word || entry.keywords.contains(word) }
            }
            return copy.entries.isEmpty ? nil : copy
        }
    }

    var body: some View {
        let choices = groups
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 4)], spacing: 4) {
                    ForEach(choices) { group in
                        Section {
                            ForEach(group.entries) { entry in
                                Button { select(entry.id); dismiss() } label: {
                                    Text(entry.id).font(.system(size: 31)).frame(minWidth: 44, minHeight: 44)
                                }.accessibilityLabel(entry.name)
                            }
                        } header: {
                            Text(group.name).font(.headline).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                        }
                    }
                }.padding(.horizontal, 18)
            }
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("React").navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Find a reaction")
            .autocorrectionDisabled()
            .overlay { if choices.isEmpty { ContentUnavailableView.search(text: query) } }
            .toolbar { Button("Cancel") { dismiss() } }
        }
    }
}
