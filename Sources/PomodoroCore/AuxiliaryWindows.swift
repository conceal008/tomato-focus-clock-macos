import AppKit
import SwiftUI

@MainActor
final class AuxiliaryWindowController {
    static let shared = AuxiliaryWindowController()

    private var floatingWindow: NSWindow?
    private var immersiveWindow: NSWindow?
    private var countdownFullscreenWindow: CountdownFullscreenWindow?
    private var floatingDelegate: WindowDelegate?
    private var immersiveDelegate: WindowDelegate?
    private var countdownFullscreenDelegate: WindowDelegate?
    private var countdownKeyMonitor: Any?
    private weak var countdownReturnWindow: NSWindow?
    private weak var mainWindow: NSWindow?
    private weak var countdownStore: AppStore?

    func registerMainWindow(_ window: NSWindow) {
        mainWindow = window
    }

    func showFloating(store: AppStore) {
        if let floatingWindow {
            floatingWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let controller = NSHostingController(rootView: FloatingTimerView(store: store))
        let window = NSWindow(contentViewController: controller)
        window.title = "番茄时光钟悬浮窗"
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.level = .floating
        window.setContentSize(NSSize(width: 310, height: 210))
        window.center()
        let delegate = WindowDelegate(onClose: { [weak self] in
            self?.floatingWindow = nil
            self?.floatingDelegate = nil
        })
        floatingDelegate = delegate
        window.delegate = delegate
        floatingWindow = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func showImmersive(store: AppStore) {
        if let immersiveWindow {
            immersiveWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let controller = NSHostingController(rootView: ImmersiveFocusView(store: store))
        let window = NSWindow(contentViewController: controller)
        window.title = "沉浸专注"
        window.styleMask = [.titled, .closable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.setContentSize(NSSize(width: 960, height: 640))
        window.center()
        let delegate = WindowDelegate(onClose: { [weak self] in
            self?.immersiveWindow = nil
            self?.immersiveDelegate = nil
        })
        immersiveDelegate = delegate
        window.delegate = delegate
        immersiveWindow = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func toggleCountdownFullscreen(store: AppStore) {
        countdownStore = store
        if store.countdownFullscreenActive {
            closeCountdownFullscreen()
            return
        }

        countdownReturnWindow = bestReturnWindow()
        store.countdownFullscreenActive = true
    }

    func closeCountdownFullscreen() {
        countdownStore?.countdownFullscreenActive = false
        let window = countdownFullscreenWindow
        countdownFullscreenWindow = nil
        if let countdownKeyMonitor {
            NSEvent.removeMonitor(countdownKeyMonitor)
            self.countdownKeyMonitor = nil
        }
        window?.close()
        countdownFullscreenDelegate = nil
        DispatchQueue.main.async { [weak self] in
            self?.restoreAfterCountdownFullscreen()
        }
    }

    private func showCountdownFullscreen(store: AppStore) {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let controller = NSHostingController(rootView: CountdownFullscreenView(store: store))
        countdownReturnWindow = bestReturnWindow()
        let window = CountdownFullscreenWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = controller
        window.title = "倒计时全屏"
        window.setFrame(frame, display: true)
        window.backgroundColor = .black
        window.isOpaque = true
        window.acceptsMouseMovedEvents = true
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.closeAction = { [weak self] in
            self?.closeCountdownFullscreen()
        }
        let delegate = WindowDelegate(onClose: { [weak self] in
            self?.countdownFullscreenWindow = nil
            self?.countdownFullscreenDelegate = nil
            if let monitor = self?.countdownKeyMonitor {
                NSEvent.removeMonitor(monitor)
                self?.countdownKeyMonitor = nil
            }
        })
        countdownFullscreenDelegate = delegate
        window.delegate = delegate
        countdownFullscreenWindow = window
        countdownKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .mouseMoved, .leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard self?.countdownFullscreenWindow != nil else { return event }
            CountdownFullscreenWindow.publishActivity()
            if event.type == .keyDown, CountdownFullscreenWindow.shouldClose(for: event) {
                self?.closeCountdownFullscreen()
                return nil
            }
            return event
        }
        window.makeKeyAndOrderFront(nil)
        window.makeMain()
        NSApp.activate(ignoringOtherApps: true)
    }

    private func restoreAfterCountdownFullscreen() {
        let target = countdownReturnWindow ?? mainWindow ?? bestReturnWindow()
        countdownReturnWindow = nil

        if let target {
            target.deminiaturize(nil)
            target.makeKeyAndOrderFront(nil)
        }

        NSApp.activate(ignoringOtherApps: true)
    }

    private func bestReturnWindow() -> NSWindow? {
        let candidates = [NSApp.keyWindow, NSApp.mainWindow] + NSApp.windows
        return candidates.compactMap { $0 }.first { window in
            window !== countdownFullscreenWindow
                && window.isVisible
                && !window.title.contains("倒计时全屏")
                && window.canBecomeKey
        }
    }
}

private final class CountdownFullscreenWindow: NSWindow {
    var closeAction: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func keyDown(with event: NSEvent) {
        Self.publishActivity()
        if Self.shouldClose(for: event) {
            closeAction?()
        } else {
            super.keyDown(with: event)
        }
    }

    override func mouseMoved(with event: NSEvent) {
        Self.publishActivity()
        super.mouseMoved(with: event)
    }

    static let activityNotification = Notification.Name("PomodoroCountdownFullscreenActivity")

    static func publishActivity() {
        NotificationCenter.default.post(name: activityNotification, object: nil)
    }

    static func shouldClose(for event: NSEvent) -> Bool {
        if event.keyCode == 53 {
            return true
        }

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let isCommandShiftF = flags.contains(.command)
            && flags.contains(.shift)
            && event.charactersIgnoringModifiers?.lowercased() == "f"
        return isCommandShiftF
    }
}

private final class WindowDelegate: NSObject, NSWindowDelegate {
    private let onClose: () -> Void

    init(onClose: @escaping () -> Void) {
        self.onClose = onClose
    }

    func windowWillClose(_ notification: Notification) {
        onClose()
    }
}

struct FloatingTimerView: View {
    @ObservedObject var store: AppStore

    var body: some View {
        ZStack {
            AppBackground(store: store)
            VStack(spacing: 12) {
                HStack {
                    Label(store.mode.title, systemImage: store.mode.symbolName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(store.mode.accentColor)
                    Spacer()
                    Text(store.currentTask?.title ?? "未选择任务")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Text(store.displayTime)
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                ProgressView(value: store.progress)
                    .tint(store.mode.accentColor)

                HStack(spacing: 14) {
                    IconCircleButton(symbol: "arrow.counterclockwise", label: "重置", tint: .secondary) {
                        store.resetTimer()
                    }
                    IconCircleButton(
                        symbol: store.isRunning ? "pause.fill" : "play.fill",
                        label: store.isRunning ? "暂停" : "开始",
                        tint: store.mode.accentColor,
                        prominence: false
                    ) {
                        store.toggleStartPause()
                    }
                    IconCircleButton(symbol: "forward.end.fill", label: "跳过", tint: .secondary) {
                        store.skipStage()
                    }
                }
            }
            .padding(18)
        }
    }
}

struct ImmersiveFocusView: View {
    @ObservedObject var store: AppStore

    var body: some View {
        ZStack {
            AppBackground(store: store)
            VStack(spacing: 24) {
                Spacer()
                VStack(spacing: 12) {
                    Label(store.mode.menuTitle, systemImage: store.mode.symbolName)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(store.mode.accentColor)

                    Text(store.displayTime)
                        .font(.system(size: 156, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .shadow(color: .black.opacity(0.16), radius: 24, y: 10)

                    Text(store.currentTask?.title ?? "自由专注")
                        .font(.title2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }

                ProgressView(value: store.progress)
                    .tint(store.mode.accentColor)
                    .frame(maxWidth: 520)

                HStack(spacing: 18) {
                    IconCircleButton(symbol: "arrow.counterclockwise", label: "重置", tint: .secondary) {
                        store.resetTimer()
                    }
                    IconCircleButton(
                        symbol: store.isRunning ? "pause.fill" : "play.fill",
                        label: store.isRunning ? "暂停" : "开始",
                        tint: store.mode.accentColor,
                        prominence: true
                    ) {
                        store.toggleStartPause()
                    }
                    IconCircleButton(symbol: "forward.end.fill", label: "跳过", tint: .secondary) {
                        store.skipStage()
                    }
                }

                Text("“\(store.currentQuote)”")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 760)

                Spacer()

                HStack {
                    Text("今日 \(store.todayPomodoros) / \(store.settings.dailyGoalPomodoros) 🍅")
                    Spacer()
                    Text(store.expectedEndText)
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 36)
                .padding(.bottom, 28)
            }
            .padding(40)
        }
    }
}

struct CountdownFullscreenView: View {
    @ObservedObject var store: AppStore
    @State private var showsExitButton = false
    @State private var hideExitButtonWorkItem: DispatchWorkItem?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                CountdownBrightBackground(store: store)

                VStack(spacing: max(16, proxy.size.height * 0.025)) {
                    Text(store.displayTime)
                        .font(.system(size: countdownFontSize(in: proxy.size), weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color(red: 0.10, green: 0.13, blue: 0.12))
                        .lineLimit(1)
                        .minimumScaleFactor(0.42)
                        .contentTransition(.numericText())
                        .accessibilityLabel("倒计时 \(store.displayTime)")

                    if store.settings.enableFocusQuotes {
                        Text(store.currentQuote)
                            .font(.system(size: fullscreenQuoteFontSize(in: proxy.size), weight: .medium, design: .rounded))
                            .foregroundStyle(Color(red: 0.12, green: 0.18, blue: 0.16).opacity(0.54))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.72)
                            .frame(maxWidth: min(proxy.size.width * 0.72, 980))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

                AppleTrafficLightCloseButton(isVisible: showsExitButton) {
                    AuxiliaryWindowController.shared.closeCountdownFullscreen()
                }
                .help("退出全屏（Esc）")
                .accessibilityLabel("退出全屏")
                .animation(.easeInOut(duration: 0.18), value: showsExitButton)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.leading, 18)
                .padding(.top, 18)
            }
        }
        .onAppear {
            revealExitButton()
        }
        .onReceive(NotificationCenter.default.publisher(for: CountdownFullscreenWindow.activityNotification)) { _ in
            revealExitButton()
        }
        .onExitCommand {
            AuxiliaryWindowController.shared.closeCountdownFullscreen()
        }
    }

    private func countdownFontSize(in size: CGSize) -> CGFloat {
        min(size.width * 0.23, size.height * 0.42)
    }

    private func fullscreenQuoteFontSize(in size: CGSize) -> CGFloat {
        min(max(size.width * 0.022, 18), 32)
    }

    private func revealExitButton() {
        showsExitButton = true
        hideExitButtonWorkItem?.cancel()
        let workItem = DispatchWorkItem {
            showsExitButton = false
        }
        hideExitButtonWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: workItem)
    }
}

private struct CountdownBrightBackground: View {
    @ObservedObject var store: AppStore

    var body: some View {
        ZStack {
            AppBackground(store: store)

            LinearGradient(
                colors: [
                    Color.white.opacity(0.34),
                    store.mode.accentColor.opacity(0.10),
                    Color.white.opacity(0.42)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [
                    Color.white.opacity(0.44),
                    store.mode.accentColor.opacity(0.08),
                    .clear
                ],
                center: .trailing,
                startRadius: 120,
                endRadius: 820
            )

            Rectangle()
                .fill(Color.white.opacity(0.12))
        }
        .ignoresSafeArea()
    }
}
