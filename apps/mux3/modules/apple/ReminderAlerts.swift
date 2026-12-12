import Foundation
import UserNotifications

@MainActor
final class ReminderAlerts: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ReminderAlerts()
    private let center = UNUserNotificationCenter.current()
    private var scheduled: ReminderPlan?
    private var pending: Task<Void, Never>?
    var open: ((String) -> Void)?
    private var launchID: String?

    func install() {
        if center.delegate == nil { center.delegate = self }
    }

    func start() {
        install()
        if let launchID { self.launchID = nil; open?(launchID) }
    }

    func authorize() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound])) == true
        case .authorized, .provisional, .ephemeral: return true
        default: return false
        }
    }

    func update(_ plan: ReminderPlan, force: Bool = false) {
        guard force || scheduled != plan else { return }
        scheduled = plan
        let previous = pending
        pending = Task {
            await previous?.value
            guard scheduled == plan else { return }
            let existing = await center.pendingNotificationRequests()
            let delivered = await center.deliveredNotifications()
            let future = plan.upcoming(now: .now)
            let stale = delivered.map(\.request).filter { request in
                request.identifier.hasPrefix(ReminderPlan.prefix) &&
                    !matches(request, due: plan.dates[request.identifier])
            }
            center.removeDeliveredNotifications(withIdentifiers: stale.map(\.identifier))
            let removed = existing.filter { $0.identifier.hasPrefix(ReminderPlan.prefix) && future[$0.identifier] == nil }
            center.removePendingNotificationRequests(withIdentifiers: removed.map(\.identifier))
            guard !future.isEmpty else { return }
            switch await center.notificationSettings().authorizationStatus {
            case .authorized, .provisional, .ephemeral: break
            default: return
            }
            for (id, date) in future {
                guard scheduled == plan else { return }
                if existing.contains(where: { $0.identifier == id && matches($0, due: date) }) { continue }
                let content = UNMutableNotificationContent()
                content.title = "Reply reminder"
                content.body = "Open Mux to return to the conversation."
                content.sound = .default
                content.userInfo = ["due": Int(date.timeIntervalSince1970)]
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
                do { try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger)) }
                catch { if scheduled == plan { scheduled = nil } }
            }
        }
    }

    private func matches(_ request: UNNotificationRequest, due: Date?) -> Bool {
        guard let due else { return false }
        return request.content.userInfo["due"] as? Int == Int(due.timeIntervalSince1970)
    }

    func clear() async {
        launchID = nil
        update(ReminderPlan(scope: "", chats: []), force: true)
        await pending?.value
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    // ios can complete a launch transaction directly from this callback.
    // both routing and the completion must run on the main thread.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse, withCompletionHandler finish: @escaping () -> Void) {
        let id = response.notification.request.identifier
        let tapped = response.actionIdentifier == UNNotificationDefaultActionIdentifier
        Task { @MainActor in
            defer { finish() }
            guard tapped, id.hasPrefix(ReminderPlan.prefix) else { return }
            if let open { open(id) }
            else { launchID = id }
        }
    }
}
