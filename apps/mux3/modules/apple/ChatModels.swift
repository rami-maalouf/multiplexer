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

    // a bridge can omit the dm flag even when it names the room after its only peer.
    func isDirect(with lines: [ChatLine]) -> Bool {
        direct || !lines.contains { !$0.own && $0.sender != name }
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
    var isOwn: Bool?
    var own: Bool { isOwn ?? (author == "You") }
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
    var echoID: String?
    var senderID: String?
    var senderPicture: String?
    var readAt: Date?
    var readerNames: [String]?
    // sdk actions use id, saved references use the event and the view follows the enqueue identity.
    var presentationID: String { echoID ?? (event.isEmpty ? id : event) }
    var quoteValue: Quote {
        Quote(id: event.isEmpty ? id : event, author: own ? "You" : sender, text: summary, isOwn: own)
    }
    var summary: String { text.isEmpty ? (fileName.isEmpty ? attachment?.rawValue ?? "" : fileName) : text }
    enum Media: String, Codable { case photo = "Photo", file = "File", video = "Video", audio = "Audio" }

    // only projected copies carry display state. older encrypted snapshots have none of these fields.
    struct Display: Equatable, Codable {
        var root: String
        var descendants = 0
        var adjacent = false
        var receipt = ""
        var readBreak = false
    }
    var display: Display?
    var replyRoot: String { display?.root ?? quoteValue.id }
    var replyCount: Int { display?.descendants ?? 0 }
    var replyAdjacent: Bool { display?.adjacent == true }
    var receipt: String { display?.receipt ?? "" }
    var readBreak: Bool { display?.readBreak == true }
    var hiddenContent: Bool { deleted == true || waitingForKey == true }

    func continuesGroup(after previous: ChatLine?) -> Bool {
        guard let previous else { return false }
        return date.timeIntervalSince(previous.date) <= 3600 && Calendar.current.isDate(date, inSameDayAs: previous.date)
    }

    func sameSender(as other: ChatLine?) -> Bool {
        guard let other, own == other.own else { return false }
        if own { return true }
        if let senderID, let otherID = other.senderID { return senderID == otherID }
        return sender == other.sender
    }

    var seenBy: String {
        let names = (readerNames ?? []).filter { !$0.isEmpty }
        switch names.count {
        case 0: return "Seen"
        case 1: return "Seen by " + names[0]
        case 2, 3: return "Seen by " + names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
        default: return "Seen by " + names.prefix(2).joined(separator: ", ") + " and \(names.count - 2) others"
        }
    }
}

// resolve the loaded page once per timeline change. a reply's parent can precede the
// page, arrive after a child, or be a local echo that has no event yet.
struct ChatTranscript {
    private var lines: [ChatLine] = []
    private var index: [String: Int] = [:]

    init(_ history: [ChatLine], pending: [ChatLine] = []) {
        // one batch can contain both the transaction and the server acknowledgement.
        let confirmed = Set(history.compactMap { $0.event.isEmpty ? nil : $0.echoID })
        let echoes = Set(history.map(\.presentationID))
        var aliases: [String: Int] = [:]
        for line in history + pending.filter({ !echoes.contains($0.presentationID) }) {
            if line.event.isEmpty && confirmed.contains(line.presentationID) { continue }
            let key = line.event.isEmpty ? line.presentationID : line.event
            if let i = index[key] {
                // a repeated page boundary is one message. never revive a redacted quote.
                if !lines[i].hiddenContent { lines[i] = line }
                continue
            }
            if line.event.isEmpty {
                aliases[line.id] = aliases[line.id] == nil ? lines.count : -1
            }
            index[key] = lines.count
            lines.append(line)
        }
        for (key, i) in aliases where i >= 0 && index[key] == nil { index[key] = i }
        let parents = lines.map { $0.quote.flatMap { index[$0.id] } }
        var children = Array(repeating: 0, count: lines.count)
        for i in lines.indices {
            if let parent = parents[i] { children[parent] += 1 }
            lines[i].display = ChatLine.Display(root: lines[i].event.isEmpty ? lines[i].presentationID : lines[i].event)
        }
        // count from the leaves and propagate roots back down without recursion. nodes
        // left with unprocessed children form cycles, so drop just those edges.
        var ready = lines.indices.filter { children[$0] == 0 }
        var cursor = 0
        while cursor < ready.count {
            let i = ready[cursor]
            cursor += 1
            guard let parent = parents[i] else { continue }
            let count = lines[i].replyCount + 1
            lines[parent].display?.descendants += count
            children[parent] -= 1
            if children[parent] == 0 { ready.append(parent) }
        }
        for i in ready.reversed() {
            if let parent = parents[i] {
                let root = lines[parent].replyRoot
                lines[i].display?.root = root
                lines[i].display?.adjacent = parent == i - 1
            } else if let missing = lines[i].quote?.id, !missing.isEmpty {
                lines[i].display?.root = missing
            }
        }
        for i in lines.indices {
            if children[i] != 0 || lines[i].hiddenContent {
                lines[i].quote = nil
            } else if let parent = parents[i] {
                let original = lines[parent]
                lines[i].quote = original.hiddenContent ? nil : original.quoteValue
            }
            // timeline ids can be used to open a thread but never override a server event.
            if index[lines[i].id] == nil { index[lines[i].id] = i }
            if index[lines[i].presentationID] == nil { index[lines[i].presentationID] = i }
        }
    }

    func rows(direct: Bool, focusedOn target: String? = nil, delaying: String? = nil) -> [ChatLine] {
        let root = target.map { key in index[key].map { lines[$0].replyRoot } ?? key }
        // group read markers are room-wide. only direct chats have separate exchange receipts.
        var rows = lines
        if direct, let root { rows = lines.filter { $0.replyRoot == root } }
        // the latest delivery and latest explicit read may be different messages.
        // an incoming message, a pending send or a failure must not displace either.
        var confirmed = false, read = false, pending = false
        for i in rows.indices.reversed() {
            let line = rows[i]
            guard !line.hiddenContent else { continue }
            if !line.own {
                if !direct, i == rows.count - 1, line.readerNames?.isEmpty == false {
                    rows[i].display?.receipt = line.seenBy
                }
                continue
            }
            switch line.status {
            case "Sending":
                if !confirmed && !pending && line.presentationID != delaying &&
                    ((direct && root != nil) || i == rows.count - 1) {
                    rows[i].display?.receipt = "Sending…"
                }
                pending = true
            case "Sent", "Delivered", "Read":
                if direct && line.status == "Read" && !read {
                    read = true
                    rows[i].display?.receipt = "Read" + (line.readAt.map { " " + $0.formatted(date: .omitted, time: .shortened) } ?? "")
                    if i + 1 < rows.count {
                        let next = rows[i + 1]
                        rows[i].display?.readBreak = next.own && next.continuesGroup(after: line)
                    }
                } else if !confirmed {
                    rows[i].display?.receipt = line.status == "Read" ? line.seenBy : line.status
                }
                confirmed = true
            default: break
            }
        }
        if !direct, let root { return rows.filter { $0.replyRoot == root } }
        return rows
    }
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
                let sent = date.addingTimeInterval(Double(i - lines.count + 1) * 110)
                let read = mine && !(index == 0 && i == 7)
                return ChatLine(id: key, sender: mine ? "You" : author, text: body,
                                date: sent, own: mine, status: read ? "Read" : mine ? "Delivered" : "",
                                event: key, editable: mine, readAt: read ? sent.addingTimeInterval(20) : nil)
            }
            if index == 0, var picnic = messages[id] {
                let original = picnic[4].quoteValue
                picnic[5].quote = original
                picnic[7].quote = original
                messages[id] = picnic
            }
        }
    }
}
