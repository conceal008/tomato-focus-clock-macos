import Foundation

final class PowerAssertionManager {
    private var activity: NSObjectProtocol?

    func update(shouldKeepDisplayAwake: Bool) {
        if shouldKeepDisplayAwake {
            beginKeepingDisplayAwake()
        } else {
            endKeepingDisplayAwake()
        }
    }

    func endKeepingDisplayAwake() {
        guard let activity else { return }
        ProcessInfo.processInfo.endActivity(activity)
        self.activity = nil
    }

    private func beginKeepingDisplayAwake() {
        guard activity == nil else { return }
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleDisplaySleepDisabled],
            reason: "番茄时光钟计时运行中，保持屏幕唤醒。"
        )
    }
}
