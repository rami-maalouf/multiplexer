#if !targetEnvironment(simulator)
#error("offline chats are for the simulator only")
#endif
import Foundation
import notify

@MainActor
final class Offline {
    typealias Row = [String: Any]
    private var rows: [Row] = []
    private var typing = false
    private var tokens: [Int32] = []

    // let the driver advance the other participant only after each visible state.
    func observe(_ module: Matrix) {
        guard tokens.isEmpty else { return }
        for event in ["read", "typing", "receive"] {
            var token: Int32 = 0
            let result = notify_register_dispatch("org.exact.skeleton.mux-offline." + event, &token, .main) {
                [weak self, weak module] _ in
                MainActor.assumeIsolated {
                    if let module { self?.advance(event, module: module) }
                }
            }
            precondition(result == NOTIFY_STATUS_OK)
            tokens.append(token)
        }
    }

    deinit { tokens.forEach { notify_cancel($0) } }

    private func advance(_ event: String, module: Matrix) {
        let now = Date().timeIntervalSince1970 * 1000
        switch event {
        case "read":
            guard rows.last?["isOwn"] as? Bool == true else { return }
            rows[rows.count - 1]["readers"] = [["name": "Maya", "time": now] as Row]
            module.notify("thread")
        case "typing":
            typing = true
            module.notify("typing")
        case "receive" where typing:
            append(id: "incoming-\(rows.count)", body: "See you there!", own: false, time: now, parent: nil)
            typing = false
            module.notify("thread")
            module.notify("typing")
        default: break
        }
    }

    init() {
        let now = Date().timeIntervalSince1970 * 1000
        let lines = ["Back on the trail today?", "Just got home.", "Did you stop by the lake?",
                     "Yes, we saw a heron!", "Any plans for the weekend?", "Just a bike ride. Want to join?",
                     "I would love to.", "Meet at the park?", "Around ten?", "That works for me.",
                     "Great. What about lunch?", "We could pack a picnic.", "I can bring sandwiches.",
                     "Perfect!", "See you soon!"]
        for (i, body) in lines.enumerated() {
            let parent = i == 9 || i == 11 ? 8 : i == 13 ? 12 : nil
            append(id: "old\(i)", body: body, own: i % 2 == 1 || i == 14,
                   time: now - Double(lines.count - i) * 30000, parent: parent.map { rows[$0] })
        }
        rows[13]["readers"] = [["name": "Maya", "time": now - 19000] as Row]
    }

    private func append(id: String, body: String, own: Bool, time: Double, parent: Row?) {
        let reply: Row = parent?.filter { ["body", "event", "isOwn", "senderName"].contains($0.key) } ?? [:]
        rows.append([
            "id": id, "presentationId": id, "event": "evt-" + id, "time": time,
            "sender": own ? "me" : "them", "senderName": own ? "You" : "Maya", "senderPicture": "",
            "isOwn": own, "body": body, "reply": reply, "state": "sent", "isDelivered": own, "readers": [],
            "waitingForKey": false, "isDeleted": false, "isEdited": false, "isEditable": false,
            "isImage": false, "image": "", "imageWidth": 0, "imageHeight": 0, "isSticker": false,
            "reactions": [], "file": [:], "video": [:], "poster": "", "audio": [:], "progress": -1
        ])
    }

    func answer(_ request: Row) throws -> Row {
        let room = request["roomId"] as? String ?? ""
        let operation = request["op"] as? String ?? ""
        switch operation {
        case "rooms":
            let sample = try JSONSerialization.jsonObject(with: Data(#"SAMPLE_ROOM"#.utf8))
            return ["rooms": [sample], "pinned": [], "networks": [], "communities": [],
                    "unread": 0, "archiveUnread": 0, "lowPriorityUnread": 0, "reminders": 0]
        case "messages":
            return ["atStart": true, "firstUnread": "", "settling": false, "messages": rows]
        case "send":
            guard room == "maya", let id = request["presentationId"] as? String,
                  let text = request["text"] as? String, let reply = request["replyTo"] as? String,
                  !text.isEmpty, !id.isEmpty else { throw ExactNativeRefusal("invalid offline send") }
            let parent = rows.first { $0["event"] as? String == reply }
            guard reply.isEmpty || parent != nil else { throw ExactNativeRefusal("missing reply target") }
            append(id: id, body: text, own: true, time: Date().timeIntervalSince1970 * 1000, parent: parent)
            return ["ok": true, "id": id]
        case "draft": return ["room": room, "text": "", "replyTo": "", "replyName": "", "replyBody": ""]
        case "typing": return ["room": room, "active": typing]
        case "canSendLater": return ["room": room, "can": false]
        case "phoneContacts": return ["on": false, "denied": false, "limited": false, "count": 0]
        case "profile": return ["userId": "me", "name": "You", "avatar": "", "version": "1"]
        case "recovery": return ["status": ""]
        case "clearChatNotifications": return ["count": 0]
        case "maxUploadSize": return ["bytes": 10000000]
        case "scheduled": return ["messages": []]
        case "readSnapshot": return ["text": ""]
        case "requests", "labels", "bookmarks", "emojis": return [operation: []]
        case "saveSnapshot", "listShown", "saveDraft", "markRead": return ["ok": true]
        default: throw ExactNativeRefusal("unsupported offline operation " + operation)
        }
    }
}
