import Foundation
import UserNotifications

/// Tells the lifter that rest is over when the phone is locked or another app is open. Inside Headroom, the rest bar does.
@MainActor
enum RestAlert {
    private static var pending: Task<Void, Never>?

    static func schedule(at end: Date) {
        cancel()
        // Each alert has its own ID, so cancelling an old one can't remove its replacement.
        let id = UUID().uuidString
        pending = Task {
            let center = UNUserNotificationCenter.current()
            // iOS asks the first time only, and answers at once after that.
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true, !Task.isCancelled else { return }
            let left = end.timeIntervalSinceNow
            guard left > 0 else { return }
            let content = UNMutableNotificationContent()
            content.title = "Rest is over"
            content.body = "Time for your next set."
            content.sound = .default
            try? await center.add(UNNotificationRequest(identifier: id, content: content,
                                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: left, repeats: false)))
            if Task.isCancelled { center.removePendingNotificationRequests(withIdentifiers: [id]) }
        }
    }

    static func cancel() {
        pending?.cancel()
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }
}
