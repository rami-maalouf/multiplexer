import Foundation

// the front conversation owns one listener. replacing it cancels both the stream and its
// timeout, including when another visit opens the same room before the first has settled.
@MainActor final class RoomTyping {
    let room: String
    private(set) var active = false
    private var listener: Task<Void, Never>?
    private var expiry: Task<Void, Never>?
    private weak var module: Matrix?

    init(room: String, module: Matrix) {
        self.room = room
        self.module = module
        listener = Task { [weak self, weak module] in
            guard let account = try? await module?.signedIn(), !Task.isCancelled,
                  let updates = try? await account.typingUpdates(roomId: room) else { return }
            for await typing in updates {
                guard !Task.isCancelled else { return }
                self?.receive(typing)
            }
        }
    }

    deinit {
        listener?.cancel()
        expiry?.cancel()
    }

    private func receive(_ typing: Bool) {
        // repeated notifications renew the deadline without redrawing the chat. a lost stop
        // notification (for example during a disconnect) must not leave the dots forever.
        expiry?.cancel()
        if typing {
            expiry = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(30)) } catch { return }
                self?.setActive(false)
            }
        }
        setActive(typing)
    }

    private func setActive(_ value: Bool) {
        guard active != value else { return }
        active = value
        module?.context.changed("typing")
    }
}
