import AppKit
import PomodoroCore
import SwiftUI

@main
struct PomodoroClockApp: App {
    @StateObject private var store = AppStore()
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup("番茄时光钟") {
            RootView(store: store)
                .onAppear {
                    appDelegate.configure(store: store)
                }
        }
        .windowStyle(.titleBar)
        .commands {
            PomodoroCommands(store: store)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusBar = StatusBarController()
    private var hasConfigured = false

    func configure(store: AppStore) {
        guard !hasConfigured else { return }
        hasConfigured = true
        statusBar.bind(store: store)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
