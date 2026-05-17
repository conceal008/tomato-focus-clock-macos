import Foundation
import UserNotifications

final class NotificationManager {
    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
            // The settings UI remains usable even when macOS denies notification permission.
        }
    }

    func sendStageFinished(mode: TimerMode, taskTitle: String, quiet: Bool) {
        let content = UNMutableNotificationContent()
        content.title = mode == .focus ? "专注完成" : "休息结束"
        if mode == .focus {
            content.body = taskTitle.isEmpty ? "很好，这个番茄已经收下了。可以休息一下。" : "“\(taskTitle)” 的一个番茄已完成。"
        } else {
            content.body = "休息时间结束，可以慢慢回到下一轮。"
        }
        if !quiet {
            content.sound = .default
        }
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    func sendOneMinuteReminder(mode: TimerMode, quiet: Bool) {
        let content = UNMutableNotificationContent()
        content.title = "还有 1 分钟"
        content.body = mode == .focus ? "收尾一下当前思路。" : "准备回到下一轮专注。"
        if !quiet {
            content.sound = .default
        }
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
