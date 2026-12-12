import Foundation

enum ChatFilter: String, CaseIterable, Identifiable {
    case all = "All", unread = "Unread", unanswered = "Unanswered", people = "DMs", groups = "Groups"
    var id: String { rawValue }
}

enum Mailbox: String, CaseIterable, Identifiable, Codable {
    case inbox = "Inbox", archive = "Archive", low = "Low Priority"
    var id: String { rawValue }
}

struct Destination: Identifiable, Equatable, Codable {
    var id: String
    var name: String
    var network: String
}

struct Chat: Identifiable, Equatable, Codable {
    let id: String
    var name: String
    var network: String
    var preview: String
    var date: Date
    var own = false
    var count = 0
    var marked = false
    var muted = false
    var pinned = false
    var direct = true
    var box: Mailbox = .inbox
    var avatarKey = ""
    var opens: String? = nil
    var reminder: Date?
    var destinations: [Destination]?
    var mergedRooms: [String]? { destinations?.map(\.id) }
    var rooms: [String] { mergedRooms ?? [room] }
    var networks: [String] { destinations?.map(\.network) ?? [network] }
    var destination: String { destinations?.first(where: { $0.id == room })?.name ?? name }

    func opening(_ id: String) -> Chat {
        guard let selected = destinations?.first(where: { $0.id == id }) else { return self }
        var copy = self
        copy.opens = selected.id
        copy.network = selected.network
        return copy
    }

    var expanded: [Chat] { rooms.map(opening) }
    var unread: Bool { count > 0 || marked }
    var room: String { opens ?? id }
    var initials: String {
        name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }

    func matches(_ filter: ChatFilter, box: Mailbox, network: String, query: String) -> Bool {
        guard self.box == box, network.isEmpty || networks.contains(network) else { return false }
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.isEmpty || [name, preview, self.network].contains(where: { $0.localizedStandardContains(text) }) else { return false }
        switch filter {
        case .all: return true
        case .unread: return unread
        case .unanswered: return !own && !preview.isEmpty
        case .people: return direct
        case .groups: return !direct
        }
    }
}

struct InboxLabel: Identifiable, Equatable {
    let id: String
    var name: String
    var members: Set<String>

    func includes(_ chat: Chat) -> Bool {
        members.contains(chat.id) || !members.isDisjoint(with: chat.mergedRooms ?? [])
    }
}

enum CustomList: Equatable {
    case label(String)
    case community(String)
    case reminders
}

struct Quote: Equatable, Codable {
    var id: String
    var author: String
    var text: String
}

struct Reaction: Equatable, Identifiable, Codable {
    var id: String
    var count: Int
    var mine: Bool
}

struct ChatLine: Identifiable, Equatable, Codable {
    var id: String
    var sender: String
    var text: String
    var date: Date
    var own: Bool
    var status = ""
    var event = ""
    var editable = false
    var edited = false
    var quote: Quote?
    var reactions: [Reaction] = []
    var attachment: Media?
    var localFile: URL?
    var fileName = ""
    var deleted: Bool?
    var waitingForKey: Bool?
    var uploadProgress: Double?
    var waveform: [Double]?
    var quoteValue: Quote { Quote(id: id, author: own ? "You" : sender, text: summary) }
    var summary: String { text.isEmpty ? (fileName.isEmpty ? attachment?.rawValue ?? "" : fileName) : text }
    enum Media: String, Codable { case photo = "Photo", file = "File", video = "Video", audio = "Audio" }
}

struct ComposerDraft: Equatable, Codable {
    var text = ""
    var quote: Quote?
    var canSend: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

struct SavedLine: Identifiable, Equatable {
    var room: String
    var line: ChatLine
    var id: String { room + "/" + (line.event.isEmpty ? line.id : line.event) }
}

struct SampleInbox {
    var chats: [Chat] = []
    var messages: [String: [ChatLine]] = [:]
    var saved: [SavedLine] = []

    init(now: Date = .now) {
        let seeds: [(String, String, String, Int)] = [
            ("Maya Chen", "signal", "See you by the ferry at six?", 2),
            ("Studio crew", "whatsapp", "Nora: I just shared the new cover.", 4),
            ("Leo Brooks", "instagram", "That last shot is my favourite.", 0),
            ("The Sunday Table", "whatsapp", "Sam: I can bring the bread.", 7),
            ("Avery Kim", "telegram", "Sent the invite for Thursday.", 0),
            ("Sofia Patel", "messenger", "I’ll be there in ten minutes", 0),
            ("Design exchange", "discord", "Jo: The prototype is ready to try.", 3),
            ("Ellis Green", "signal", "Thanks for the book recommendation!", 0),
            ("Weekend hikes", "whatsapp", "Dev: What about the east trail?", 0),
            ("Sam Rivera", "matrix", "Just got home. That was fun.", 1),
            ("Amina Ali", "linkedin", "It was great meeting you.", 0),
            ("Book club", "telegram", "Zoe: Are we still on for next week?", 0),
            ("Jamie Park", "signal", "I’ll send the rest tomorrow.", 0),
            ("Priya Singh", "whatsapp", "Coffee after the screening?", 0),
            ("Film nights", "discord", "Cam: Tickets go on sale Friday.", 0),
            ("Alex Lopez", "matrix", "Let’s catch up soon.", 0),
            ("Cycling club", "telegram", "Jules: Saturday at the usual spot.", 0),
            ("Chris Jones", "signal", "Found the photos from May!", 0)
        ]
        for (index, seed) in seeds.enumerated() {
            let (name, network, text, count) = seed
            let id = "sample-\(index)"
            let date = now.addingTimeInterval(-Double(index * index * 360 + 90))
            let group = text.contains(": ")
            let own = [4, 7, 12].contains(index)
            chats.append(Chat(id: id, name: name, network: network, preview: text, date: date,
                              own: own, count: count, muted: index == 6, pinned: index < 3, direct: !group,
                              box: index == 17 ? .archive : index == 16 ? .low : .inbox))
            let author = group ? String(text.prefix(while: { $0 != ":" })) : name
            let replies = index == 0 ? [
                "How was the ride over?", "Perfect weather. Hardly anyone on the trail.",
                "Are you free later?", "Yes! I was thinking we could go to the island.",
                "That sounds great. Want to bring dinner?", "I can pick something up on the way.",
                "I’ll bring a picnic blanket.", "And your camera if you have room!"
            ] : []
            let lines = replies + [group ? String(text.dropFirst(author.count + 2)) : text]
            messages[id] = lines.enumerated().map { i, body in
                let mine = i == lines.count - 1 ? own : i % 2 == 1
                let key = "\(id)-\(i)"
                return ChatLine(id: key, sender: mine ? "You" : author, text: body,
                                date: date.addingTimeInterval(Double(i - lines.count + 1) * 110),
                                own: mine, status: mine ? "Read" : "", event: key, editable: mine)
            }
        }
    }
}
