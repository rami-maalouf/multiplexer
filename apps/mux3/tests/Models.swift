import Foundation
import ImageIO
import UniformTypeIdentifiers

@main
enum ModelTests {
    static func animation(frames: Int) -> CGImageSource {
        let data = NSMutableData()
        let output = CGImageDestinationCreateWithData(data, UTType.gif.identifier as CFString, frames, nil)!
        let context = CGContext(data: nil, width: 32, height: 16, bitsPerComponent: 8, bytesPerRow: 128,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for frame in 0..<frames {
            context.setFillColor(red: CGFloat(frame), green: 0.4, blue: 0.7, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 32, height: 16))
            CGImageDestinationAddImage(output, context.makeImage()!, nil)
        }
        precondition(CGImageDestinationFinalize(output))
        return CGImageSourceCreateWithData(data, nil)!
    }

    static func photoCopy() async throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        let output = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil)!
        let context = CGContext(data: nil, width: 1280, height: 960, bitsPerComponent: 8, bytesPerRow: 5120,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        // uncompressible pixels exercise the byte limit even below the dimension limit.
        let pixels = context.data!.assumingMemoryBound(to: UInt32.self)
        var seed: UInt32 = 9281
        for i in 0..<(context.width * context.height) {
            seed = seed &* 1664525 &+ 1013904223
            pixels[i] = seed >> 8
        }
        CGImageDestinationAddImage(output, context.makeImage()!, [
            kCGImagePropertyPNGDictionary: [kCGImagePropertyPNGDescription: "private marker"]
        ] as CFDictionary)
        precondition(CGImageDestinationFinalize(output))
        let original = try Data(contentsOf: file)
        let marker = Data("private marker".utf8)
        precondition(original.count > 2_000_000 && original.range(of: marker) != nil)
        let copy = try await ClipboardPhoto.png(from: file)
        precondition(copy.count <= 2_000_000 && copy.range(of: marker) == nil)
        let source = CGImageSourceCreateWithData(copy as CFData, nil)!
        precondition(CGImageSourceGetType(source) as String? == UTType.png.identifier)
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
        precondition(image.width < 1280 && abs(image.width * 3 - image.height * 4) <= 4)
        try Data("invalid".utf8).write(to: file)
        do {
            _ = try await ClipboardPhoto.png(from: file)
            preconditionFailure("invalid image data produced a clipboard entry")
        } catch CocoaError.fileReadCorruptFile {}
    }

    static func transcript() throws {
        let noon = Calendar.current.startOfDay(for: .now).addingTimeInterval(12 * 3600)
        func line(_ event: String, _ parent: String? = nil, status: String = "") -> ChatLine {
            ChatLine(id: "item-" + event, sender: status.isEmpty ? "Maya" : "You", text: event,
                     date: noon, own: !status.isEmpty, status: status, event: event,
                     quote: parent.map { Quote(id: $0, author: "cached", text: "cached") })
        }
        let original = line("a")
        var first = line("b", "a", status: "Read")
        first.readAt = noon
        let nested = line("c", "b")
        let latest = line("d", "a", status: "Delivered")
        let elsewhere = line("e", status: "Read")
        let page = ChatTranscript([original, first, nested, latest, latest, elsewhere])
        let main = page.rows(direct: true)
        precondition(main.map(\.replyCount) == [3, 1, 0, 0, 0])
        precondition(main.map(\.replyAdjacent) == [false, true, true, false, false])
        precondition(main.map(\.receipt) == ["", "", "", "", "Read"])
        precondition(main[2].quote == first.quoteValue && main[2].quote?.own == true)
        let read = "Read " + noon.formatted(date: .omitted, time: .shortened)
        let focused = page.rows(direct: true, focusedOn: nested.id)
        precondition(focused.map(\.receipt) == ["", read, "", "Delivered"])
        precondition(focused.allSatisfy { $0.replyRoot == original.event })
        precondition(!focused[1].readBreak && !main[1].readBreak)
        precondition(page.rows(direct: false, focusedOn: nested.event).allSatisfy { $0.receipt.isEmpty })
        let unloaded = ChatTranscript([first, latest, nested]).rows(direct: true, focusedOn: "a")
        precondition(unloaded.count == 3 && unloaded[0].quote?.text == "cached")
        precondition(unloaded[0].readBreak && unloaded[0].replyRoot == "a")
        var later = latest
        later.date = noon.addingTimeInterval(3600)
        precondition(ChatTranscript([first, later]).rows(direct: true)[0].readBreak)
        later.date = noon.addingTimeInterval(3601)
        precondition(!ChatTranscript([first, later]).rows(direct: true)[0].readBreak)
        var a = original, b = nested
        a.senderID = "person-one"
        b.senderID = "person-two"
        precondition(!a.sameSender(as: b) && a.sameSender(as: original))
        let bridge = Chat(id: "room", name: "Maya", network: "matrix", preview: "", date: noon, direct: false)
        precondition(bridge.isDirect(with: [a, first]))
        b.sender = "Ana"
        precondition(!bridge.isDirect(with: [a, b, first]))
        for locked in [true, false] {
            var hidden = original
            hidden.waitingForKey = locked
            hidden.deleted = !locked
            let rows = ChatTranscript([hidden, original, first]).rows(direct: true)
            precondition(rows.count == 2 && rows[1].quote == nil && first.quote?.text == "cached")
        }
        let cycle = ChatTranscript([line("x", "y"), line("y", "x"), line("z", "x")]).rows(direct: true)
        precondition(cycle.map(\.replyCount) == [1, 0, 0])
        precondition(cycle[0].quote == nil && cycle[1].quote == nil && cycle[2].replyRoot == "x")
        let chain = (0..<12000).map { line(String($0), $0 == 0 ? nil : String($0 - 1)) }
        let deep = ChatTranscript(chain).rows(direct: true, focusedOn: "11999")
        precondition(deep.count == chain.count && deep.first?.replyCount == chain.count - 1)

        var sending = line("", "a", status: "Sending")
        sending.id = "request"
        sending.attachment = .audio
        sending.waveform = [0.1, 0.8]
        let queue = ChatTranscript([original, first, latest], pending: [sending])
        precondition(queue.rows(direct: true, delaying: "request").map(\.receipt) == ["", read, "Delivered", ""])
        precondition(queue.rows(direct: true, focusedOn: "request").last?.receipt == "Sending…")
        var second = sending
        second.id = "second"
        let burst = ChatTranscript([original, latest], pending: [sending, second])
        precondition(burst.rows(direct: true, delaying: "second").map(\.receipt) == ["", "Delivered", "", ""])
        precondition(burst.rows(direct: true, focusedOn: "a").map(\.receipt) == ["", "Delivered", "", "Sending…"])
        precondition(burst.rows(direct: true).map(\.presentationID) == ["a", "d", "request", "second"])
        var echo = sending
        echo.id = "sdk"
        echo.echoID = sending.id
        var sent = echo
        sent.event = "ack"
        sent.status = "Delivered"
        let confirmed = ChatTranscript([original, first, latest, echo, sent], pending: [sending])
            .rows(direct: true, focusedOn: sending.id)
        precondition(confirmed.map(\.receipt) == ["", read, "", "Delivered"])
        precondition(confirmed.last?.presentationID == sending.id && confirmed.last?.quoteValue.id == "ack")
        precondition(confirmed.last?.waveform == sending.waveform && confirmed[0].replyCount == 3)
        var failed = echo
        failed.status = "Failed"
        let failure = ChatTranscript([first, latest, failed], pending: [sending]).rows(direct: true)
        precondition(failure.map(\.receipt) == [read, "Delivered", ""] && failure.last?.status == "Failed")
        var incoming = nested
        incoming.readerNames = ["Ana", "Ben", "", "Cleo", "Dev"]
        var own = first
        own.readerNames = ["Fred", "Lola"]
        let group = ChatTranscript([own, incoming])
        precondition(group.rows(direct: false).map(\.receipt) == ["Seen by Fred and Lola", "Seen by Ana, Ben and 2 others"])
        precondition(group.rows(direct: true).map(\.receipt) == [read, ""])
        let sample = try ChatTranscript(SampleInbox(now: noon).messages["sample-maya"]!).rows(direct: true)
        precondition(sample[4].replyCount == 2 && sample[5].receipt.hasPrefix("Read ") && sample[7].receipt == "Delivered")
        let legacyQuote = try JSONDecoder().decode(Quote.self, from: Data(#"{"id":"old","author":"You","text":"draft"}"#.utf8))
        precondition(legacyQuote.own)
    }

    static func main() async throws {
        try transcript()
        print("passed focused replies, receipt selection, pending voice handoff, redaction, cycles and long chains")
        try await photoCopy()
        print("passed clipboard image size, metadata and invalid input checks")
        precondition(ComposerPaste([]) == .text)
        precondition(ComposerPaste([.url, .plainText, .html]) == .text)
        precondition(ComposerPaste([.rtf, .utf8PlainText]) == .text)
        precondition(ComposerPaste([.url, .png, .plainText]) == .attachment(.png))
        precondition(ComposerPaste([.png, .gif]) == .attachment(.gif))
        precondition(ComposerPaste([.fileURL, .plainText, .pdf]) == .attachment(.pdf))
        precondition(ComposerPaste([.fileURL, .plainText]) == .fileReference)
        precondition(ComposerPaste([.fileURL]) == .fileReference)
        precondition(ComposerPaste([.mpeg4Movie]) == .attachment(.mpeg4Movie))
        precondition(ComposerPaste.fileName("Ticket.pdf", type: .pdf) == "Ticket.pdf")
        precondition(ComposerPaste.fileName("Ticket", type: .pdf) == "Ticket.pdf")
        precondition(ComposerPaste.fileName("../inbox", type: .pdf) == "Attachment.pdf")
        precondition(ComposerPaste.fileName("private\nname", type: .pdf) == "Attachment.pdf")
        print("passed clipboard format selection, file reference and filename checks")
        precondition(GIFCanvas(animation(frames: 1)) == nil)
        let canvas = GIFCanvas(animation(frames: 2))
        precondition(canvas?.width == 32 && canvas?.height == 16 && canvas?.autoplay == true)
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        for (json, supported) in [(#"{}"#, false), (#"{"unstable_features":{"org.matrix.msc4140":false}}"#, false),
                                  (#"{"unstable_features":{"org.matrix.msc4140":true}}"#, true)] {
            let server = try JSONDecoder().decode(ServerFeatures.self, from: Data(json.utf8))
            precondition(server.delayedMessages == supported)
        }
        let sample = try SampleInbox(now: date)
        precondition(sample.chats.filter(\.pinned).map(\.name) == ["Maya Chen", "Studio crew", "Leo Brooks"])
        precondition(sample.chats.filter(\.unread).count == 5 && sample.chats.allSatisfy { !$0.muted })
        precondition(sample.messages["sample-table"]?.last?.text == "I can bring the salad.")
        let avery = sample.chats.first { $0.id == "sample-avery" }!
        precondition(avery.previewReceipt(latest: nil) == .seen)
        var newer = sample.messages[avery.id]!.last!
        newer.status = "Delivered"
        precondition(avery.previewReceipt(latest: newer) == .delivered)
        newer.deleted = true
        precondition(avery.previewReceipt(latest: newer) == nil)
        let reminders = (0...66).map { i in
            Chat(id: "room-\(i)", name: "name", network: "matrix", preview: "", date: date,
                 reminder: date.addingTimeInterval(Double(i)))
        }
        let plan = ReminderPlan(scope: "session", chats: reminders)
        let upcoming = plan.upcoming(now: date)
        precondition(upcoming.count == 60 && upcoming.values.max() == date.addingTimeInterval(60))
        precondition(!upcoming.keys.contains(where: { $0.contains("room") || $0.contains("session") }))
        precondition(plan.dates.count == 67)
        precondition(ReminderPlan.id(scope: "first", chat: "a") != ReminderPlan.id(scope: "next", chat: "a"))
        precondition(ReminderPlan(scope: "session", chats: sample.chats).dates.isEmpty)
        let maya = sample.chats[0]
        var alias = maya
        alias.name = "Local contact name"
        alias.destinations = [Destination(id: "tab", name: "Contact from phone", network: "signal")]
        var privateBook = RecentChats()
        privateBook.remember(inbox: [alias], originalNames: [alias.id: maya.name, "tab": "Room name"])
        precondition(privateBook.inbox.first?.name == maya.name)
        precondition(privateBook.inbox.first?.destinations?.first?.name == "Room name")
        let safeInbox = try JSONEncoder().encode(privateBook)
        precondition(safeInbox.range(of: Data("Local contact name".utf8)) == nil)
        precondition(safeInbox.range(of: Data("Contact from phone".utf8)) == nil)
        precondition(maya.matches(.people, box: .inbox, network: "signal", query: "  fErrY  "))
        precondition(!maya.matches(.groups, box: .inbox, network: "", query: ""))
        precondition(!maya.matches(.unread, box: .archive, network: "", query: ""))
        precondition(!maya.matches(.all, box: .inbox, network: "matrix", query: ""))
        precondition(!ComposerDraft(text: "  \n ").canSend)
        precondition(sample.chats.allSatisfy { sample.messages[$0.id]?.last?.date == $0.date })
        var merged = maya
        merged.destinations = [Destination(id: "a", name: "First", network: "signal"),
                               Destination(id: "b", name: "Second", network: "whatsapp")]
        merged.opens = "a"
        precondition(merged.opening("b").network == "whatsapp" && merged.room == "a")
        precondition(merged.opening("other").room == "a")
        precondition(merged.matches(.all, box: .inbox, network: "whatsapp", query: ""))
        let label = InboxLabel(id: "l", name: "Weekend", members: ["b"])
        precondition(label.includes(merged) && !label.includes(maya))
        var tabs = RecentChats()
        tabs.remember(inbox: [merged])
        tabs.remember(token: "test", room: "a")
        tabs.remember(token: "test", room: "b")
        precondition(tabs.resumeToken == "test" && tabs.resolve("test")?.room == "b")
        tabs.remember(token: "next", room: "a")
        tabs.dismiss("test")
        precondition(tabs.resumeToken == "next" && tabs.resolve("next")?.room == "a")
        tabs.dismiss("next")
        precondition(tabs.resumeToken == nil && tabs.resolve("next") == nil)
        tabs.remember(token: "test", room: "b")
        tabs.remember(inbox: [])
        tabs.remember(inbox: [merged])
        precondition(tabs.resumeToken == nil && tabs.resolve("test") == nil)
        let locked = ChatLine(id: "locked", sender: "test", text: "", date: date, own: false, waitingForKey: true)
        let literal = ChatLine(id: "literal", sender: "test", text: "Waiting for encryption keys", date: date, own: false)
        let lines = (1...78).map { ChatLine(id: String($0), sender: "test", text: "synthetic payload", date: date, own: false) }
            + [locked, literal]
        let draft = ComposerDraft(text: "keep this", quote: lines.last!.quoteValue)
        var recent = RecentChats()
        // exercise eviction independently of the number of conversations in the sample.
        let historyRooms = [maya] + reminders.prefix(16)
        recent.remember(inbox: historyRooms)
        for chat in historyRooms { recent.remember(room: chat.room, lines: lines, draft: draft) }
        precondition(recent.history.count == 16 && recent.history[maya.room] == nil)
        precondition(recent.history[historyRooms.last!.room]?.first?.id == "21")
        recent.remember(inbox: [maya])
        precondition(recent.history.isEmpty && recent.drafts == [maya.room: draft])
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let id = UUID().uuidString
        let key = UUID().uuidString
        let cache = OfflineStore(directory: directory, store: id, secret: key)!
        precondition(OfflineStore(directory: directory, store: "../escape", secret: key) == nil)
        precondition(OfflineStore(directory: directory, store: id, secret: nil) == nil)
        recent.remember(inbox: sample.chats)
        recent.remember(room: maya.room, lines: lines, draft: draft)
        let token = UUID().uuidString
        recent.remember(token: token, room: maya.room)
        try await cache.save(recent, revision: 2)
        try await cache.save(RecentChats(), revision: 1)
        let sealed = directory.appending(path: id + ".sealed")
        var contents = try Data(contentsOf: sealed)
        for value in [maya.name, lines[0].text, draft.text, key, token] {
            precondition(contents.range(of: Data(value.utf8)) == nil)
        }
        let restored = await OfflineStore(directory: directory, store: id, secret: key)!.read()
        precondition(restored.history[maya.room] == Array(lines.suffix(60)))
        precondition(restored.drafts[maya.room] == draft && restored.inbox == sample.chats)
        precondition(restored.resolve(token)?.room == maya.room && restored.resolve("other") == nil)
        precondition(restored.resumeToken == token)
        // older snapshots retained the last token even after back. only ios can ask for that route.
        var legacy = try JSONSerialization.jsonObject(with: JSONEncoder().encode(restored)) as! [String: Any]
        legacy["route"] = ["token": token, "room": maya.room]
        let previous = try JSONDecoder().decode(RecentChats.self, from: JSONSerialization.data(withJSONObject: legacy))
        precondition(previous.resumeToken == nil && previous.resolve(token)?.room == maya.room)
        let other = await OfflineStore(directory: directory, store: id, secret: UUID().uuidString)!.read()
        precondition(other.inbox.isEmpty && other.resumeToken == nil && other.resolve(token) == nil)
        contents[contents.count - 1] ^= 1
        try contents.write(to: sealed)
        let corrupt = await cache.read()
        precondition(corrupt.inbox.isEmpty && corrupt.resumeToken == nil)
        await cache.erase()
        try await cache.save(recent, revision: 3)
        precondition(!FileManager.default.fileExists(atPath: sealed.path))
        print("passed contact privacy, reminder scheduling, animated gif detection, inbox filters, draft validation, history limits, pruning, out-of-order writes, encrypted restore, tamper rejection and logout")
    }
}
