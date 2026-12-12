import CryptoKit
import Foundation

struct ReminderPlan: Equatable {
    static let prefix = "mux3.reminder."
    let dates: [String: Date]

    init(scope: String, chats: [Chat]) {
        dates = Dictionary(chats.compactMap { chat -> (String, Date)? in
            guard let due = chat.reminder else { return nil }
            return (Self.id(scope: scope, chat: chat.id), due)
        }, uniquingKeysWith: min)
    }

    static func id(scope: String, chat: String) -> String {
        let hash = SHA256.hash(data: Data((scope + "\0" + chat).utf8))
        return prefix + hash.map { String(format: "%02x", $0) }.joined()
    }

    func upcoming(now: Date) -> [String: Date] {
        let sorted = dates.filter { $0.value > now }.sorted { left, right in
            left.value == right.value ? left.key < right.key : left.value < right.value
        }
        return Dictionary(uniqueKeysWithValues: sorted.prefix(60).map { ($0.key, $0.value) })
    }
}
