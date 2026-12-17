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
    enum Receipt: String, Codable {
        case sent, delivered, seen
    }

    let id: String
    var name: String
    var network: String
    var preview: String
    var date: Date
    var own = false
    var receipt: Receipt?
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
    func previewReceipt(latest: ChatLine?) -> Receipt? {
        guard own, !preview.isEmpty else { return nil }
        guard let latest, latest.date == date else { return receipt }
        if latest.deleted == true { return nil }
        switch latest.status {
        case "Read": return .seen
        case "Delivered": return .delivered
        case "Sent": return .sent
        default: return nil
        }
    }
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

    private struct Fixture: Decodable {
        struct Room: Decodable {
            let id, name, network, lastSender, lastMessage, lastStatus: String
            let isDirect, lastIsOwn: Bool
            let lastTime: Double
            let unread: Int
        }
        struct Message: Decodable {
            let id, room, body: String
            let own, read: Bool
            let replyTo: String?
            let time: Double
        }
        let rooms: [Room]
        let messages: [Message]
    }

    init(now: Date = .now) throws {
        guard let url = Bundle.main.url(forResource: "SampleInbox", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
        let messagesByRoom = Dictionary(grouping: fixture.messages, by: \.room)
        for room in fixture.rooms {
            let id = "sample-\(room.id)"
            let prefix = room.isDirect || room.lastIsOwn ? "" : room.lastSender + ": "
            chats.append(Chat(id: id, name: room.name, network: room.network, preview: prefix + room.lastMessage,
                              date: now.addingTimeInterval(room.lastTime / 1000), own: room.lastIsOwn,
                              receipt: Chat.Receipt(rawValue: room.lastStatus), count: room.unread,
                              pinned: ["maya", "studio", "leo"].contains(room.id), direct: room.isDirect))
            var lines: [ChatLine] = []
            for message in messagesByRoom[room.id] ?? [] {
                let key = "sample-\(message.id)"
                let sent = now.addingTimeInterval(message.time / 1000)
                let read = message.own && message.read
                let name = room.isDirect ? room.name : room.lastSender
                var line = ChatLine(id: key, sender: message.own ? "You" : name, text: message.body,
                                    date: sent, own: message.own, status: read ? "Read" : message.own ? "Delivered" : "",
                                    event: key, editable: message.own, readAt: read ? sent.addingTimeInterval(20) : nil)
                if let original = message.replyTo {
                    line.quote = lines.first(where: { $0.id == "sample-" + original })?.quoteValue
                }
                lines.append(line)
            }
            messages[id] = lines
        }
    }
}
