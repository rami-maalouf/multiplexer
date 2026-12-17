import Foundation
#if canImport(MatrixRustSDK)
import MatrixRustSDK
#endif

extension MatrixAccount {
    /// whether someone else is typing. cancelling the consumer ends this room's subscription.
    public func typingUpdates(roomId: String) async throws -> AsyncStream<Bool> {
        let room = try await room(roomId, timeout: 30)
        var ignored = Set(try await room.roomInfo().serviceMembers)
        ignored.insert(try userId)
        try Task.checkCancellation()
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { updates in
            let listener = TypingListener(ignored: ignored, updates: updates)
            let handle = room.subscribeToTypingNotifications(listener: listener)
            updates.onTermination = { _ in handle.cancel() }
        }
    }
}

private final class TypingListener: TypingNotificationsListener {
    let ignored: Set<String>
    let updates: AsyncStream<Bool>.Continuation

    init(ignored: Set<String>, updates: AsyncStream<Bool>.Continuation) {
        self.ignored = ignored
        self.updates = updates
    }

    func call(typingUserIds: [String]) {
        updates.yield(typingUserIds.contains { !ignored.contains($0) })
    }
}
