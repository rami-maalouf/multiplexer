import ExactAppModules
import SafariServices
import UserNotifications
import struct ExactModules.CallContext

final class AlertsModule: ExactModule {
    private let center = UNUserNotificationCenter.current()
    private var observer: NotificationObserver?

    override func destroy() {
        stopListening()
    }

    private func stopListening() {
        guard let observer else { return }
        if center.delegate === observer { center.delegate = nil }
        observer.events.finish()
        self.observer = nil
    }

    func notificationTaps(context: CallContext) -> AsyncStream<NotificationEvent> {
        stopListening()
        let (stream, events) = AsyncStream<NotificationEvent>.makeStream(bufferingPolicy: .bufferingNewest(1))
        guard center.delegate == nil else {
            events.finish()
            return stream
        }
        let listener = NotificationObserver(events)
        events.onTermination = { [weak self, weak listener] _ in
            Task { @MainActor in
                if self?.observer === listener { self?.stopListening() }
            }
        }
        observer = listener
        center.delegate = listener
        return stream
    }

    private func status() async -> NotificationStatus {
        let permission = await center.notificationSettings().authorizationStatus
        switch permission {
        case .authorized, .provisional, .ephemeral: return NotificationStatus(state: "granted")
        case .notDetermined: return NotificationStatus(state: "prompt")
        default: return NotificationStatus(state: "denied")
        }
    }

    func notificationSettings(context: CallContext) -> AsyncStream<NotificationStatus> {
        AsyncStream { output in
            let read = Task {
                let value = await status()
                if !Task.isCancelled { output.yield(value) }
                output.finish()
            }
            output.onTermination = { _ in read.cancel() }
        }
    }

    func notificationStatus(context: CallContext, args: LocalAlerts_NotificationStatusArgs) async throws -> NotificationStatus {
        await status()
    }

    private func requestPermission() async throws -> NotificationStatus {
        if await status().state == "prompt" {
            try Task.checkCancellation()
            _ = try await center.requestAuthorization(options: [.alert, .badge, .sound])
        }
        return await status()
    }

    func requestNotificationPermission(context: CallContext, args: LocalAlerts_RequestNotificationPermissionArgs) async throws -> NotificationStatus {
        try await requestPermission()
    }

    func showNotification(context: CallContext, args: LocalAlerts_ShowNotificationArgs) async throws -> Bool {
        guard try await requestPermission().state == "granted" else { throw CocoaError(.userCancelled) }
        let content = UNMutableNotificationContent()
        content.title = args.title
        content.body = args.body
        content.sound = .default
        content.userInfo = ["tag": args.tag, "data": args.data]
        let when = Date(timeIntervalSince1970: args.showTrigger / 1000)
        let trigger = args.showTrigger > 0
            ? UNTimeIntervalNotificationTrigger(timeInterval: max(1, when.timeIntervalSinceNow), repeats: false)
            : nil
        try Task.checkCancellation()
        try await center.add(UNNotificationRequest(identifier: args.tag, content: content, trigger: trigger))
        return true
    }

    func closeNotification(context: CallContext, args: LocalAlerts_CloseNotificationArgs) async throws -> Bool {
        center.removePendingNotificationRequests(withIdentifiers: [args.tag])
        center.removeDeliveredNotifications(withIdentifiers: [args.tag])
        return true
    }

    func setAppBadge(context: CallContext, args: LocalAlerts_SetAppBadgeArgs) async throws -> Bool {
        guard let count = Int(exactly: args.contents), count >= 0 else { throw CocoaError(.coderInvalidValue) }
        try await center.setBadgeCount(count)
        return true
    }

    func clearAppBadge(context: CallContext, args: LocalAlerts_ClearAppBadgeArgs) async throws -> Bool {
        try await center.setBadgeCount(0)
        return true
    }

    var inAppBrowserStatus: InAppBrowserStatus {
        InAppBrowserStatus(available: true, overApp: true)
    }

    func openBrowser(context: CallContext, args: LocalAlerts_OpenBrowserArgs) async throws -> BrowserResult {
        guard let url = URL(string: args.url), let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme), let host = url.host, !host.isEmpty else { throw URLError(.badURL) }
        if await UIApplication.shared.open(url, options: [.universalLinksOnly: true]) {
            return BrowserResult(opened: true)
        }
        let opened: Bool = try await self.context.present(context) { presenter, reply in
            let browser = SFSafariViewController(url: url)
            let delegate = BrowserDelegate(reply)
            browser.delegate = delegate
            browser.presentationController?.delegate = delegate
            presenter.present(browser, animated: true)
            return { [weak browser, delegate] in
                browser?.dismiss(animated: false)
                withExtendedLifetime(delegate) {}
            }
        }
        return BrowserResult(opened: opened)
    }
}

@MainActor
private final class BrowserDelegate: NSObject, SFSafariViewControllerDelegate, UIAdaptivePresentationControllerDelegate {
    private let reply: ExactSDKReply<Bool>
    init(_ reply: ExactSDKReply<Bool>) { self.reply = reply }

    nonisolated func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
        Task { @MainActor in reply.send(true) }
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        reply.send(true)
    }
}

private final class NotificationObserver: NSObject, UNUserNotificationCenterDelegate, Sendable {
    let events: AsyncStream<NotificationEvent>.Continuation
    init(_ events: AsyncStream<NotificationEvent>.Continuation) { self.events = events }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
        willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse, withCompletionHandler finish: @escaping () -> Void) {
        defer { finish() }
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        let request = response.notification.request
        let info = request.content.userInfo
        if request.trigger is UNPushNotificationTrigger {
            guard let entry = info["exact"] as? [String: Any],
                  entry["extension"] as? String == "notifications", entry["event"] as? String == "notificationclick",
                  let encoded = entry["args"] as? String,
                  let args = try? JSONSerialization.jsonObject(with: Data(encoded.utf8)) as? [Any],
                  args.count == 2, let tag = args[0] as? String, tag.hasPrefix("chat:"),
                  let event = args[1] as? [String: Any], event["tag"] as? String == tag,
                  let room = event["data"] as? String, info["room_id"] as? String == room else { return }
            events.yield(NotificationEvent(tag: tag, data: room, token: UUID().uuidString))
        } else if let room = info["data"] as? String, let tag = info["tag"] as? String, tag == request.identifier {
            events.yield(NotificationEvent(tag: tag, data: room, token: UUID().uuidString))
        }
    }
}
