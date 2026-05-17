import SwiftUI

public struct PomodoroCommands: Commands {
    @ObservedObject private var store: AppStore

    public init(store: AppStore) {
        self.store = store
    }

    public var body: some Commands {
        CommandMenu("番茄时光钟") {
            Button(store.isRunning ? "暂停" : "开始") {
                store.toggleStartPause()
            }
            .keyboardShortcut(.space, modifiers: [])

            Button("重置") {
                store.resetTimer()
            }
            .keyboardShortcut("r", modifiers: [])

            Button("跳过") {
                store.skipStage()
            }
            .keyboardShortcut(.rightArrow, modifiers: [])

            Divider()

            Button("专注模式") { store.selectMode(.focus) }
                .keyboardShortcut("1", modifiers: [.command])
            Button("短休息") { store.selectMode(.shortBreak) }
                .keyboardShortcut("2", modifiers: [.command])
            Button("长休息") { store.selectMode(.longBreak) }
                .keyboardShortcut("3", modifiers: [.command])
            Button("新建任务") { }
                .keyboardShortcut("n", modifiers: [.command])
                .disabled(true)

            Divider()

            Button("悬浮窗") {
                AuxiliaryWindowController.shared.showFloating(store: store)
            }
            Button("沉浸模式") {
                AuxiliaryWindowController.shared.showImmersive(store: store)
            }
            .keyboardShortcut("f", modifiers: [.command, .option])

            Button("纯倒计时全屏") {
                AuxiliaryWindowController.shared.toggleCountdownFullscreen(store: store)
            }
            .keyboardShortcut("f", modifiers: [.command, .shift])
        }
    }
}
