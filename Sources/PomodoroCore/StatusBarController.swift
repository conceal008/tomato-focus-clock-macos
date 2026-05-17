import AppKit
import Combine

@MainActor
public final class StatusBarController: NSObject {
    private let statusItem: NSStatusItem
    private weak var store: AppStore?
    private var cancellable: AnyCancellable?

    public override init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        statusItem.button?.title = "🍅 25:00"
        statusItem.button?.toolTip = "番茄时光钟"
    }

    public func bind(store: AppStore) {
        self.store = store
        cancellable = store.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async {
                self?.refresh()
            }
        }
        refresh()
    }

    private func refresh() {
        guard let store else { return }
        statusItem.button?.title = store.statusBarTitle
        statusItem.menu = buildMenu(store: store)
    }

    private func buildMenu(store: AppStore) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(item("打开主窗口", action: #selector(openMainWindow), symbol: "macwindow"))
        menu.addItem(.separator())
        menu.addItem(disabledItem(store.currentTask?.title ?? "未选择任务"))
        menu.addItem(disabledItem("\(store.mode.title) · \(store.displayTime)"))
        menu.addItem(.separator())
        menu.addItem(item(store.isRunning ? "暂停" : "开始", action: #selector(toggleStartPause), symbol: store.isRunning ? "pause.fill" : "play.fill"))
        menu.addItem(item("重置", action: #selector(reset), symbol: "arrow.counterclockwise"))
        menu.addItem(item("跳过", action: #selector(skip), symbol: "forward.end.fill"))
        menu.addItem(.separator())

        for mode in TimerMode.allCases {
            let menuItem = item("切换到\(mode.title)", action: #selector(selectMode(_:)), symbol: mode.symbolName)
            menuItem.representedObject = mode.rawValue
            menuItem.state = store.mode == mode ? .on : .off
            menu.addItem(menuItem)
        }

        menu.addItem(.separator())
        for template in store.templates.prefix(5) {
            let menuItem = item("模板：\(template.name)", action: #selector(applyTemplate(_:)), symbol: "rectangle.stack")
            menuItem.representedObject = template.id.uuidString
            menu.addItem(menuItem)
        }
        menu.addItem(.separator())
        menu.addItem(item("打开悬浮窗", action: #selector(openFloating), symbol: "macwindow.on.rectangle"))
        menu.addItem(item("打开沉浸模式", action: #selector(openImmersive), symbol: "arrow.up.left.and.arrow.down.right"))
        menu.addItem(item("纯倒计时全屏", action: #selector(openCountdownFullscreen), symbol: "rectangle.inset.filled"))
        menu.addItem(.separator())
        menu.addItem(item("退出番茄时光钟", action: #selector(quit), symbol: "power"))
        return menu
    }

    private func item(_ title: String, action: Selector, symbol: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        if let image = NSImage(systemSymbolName: symbol, accessibilityDescription: title) {
            item.image = image
        }
        return item
    }

    private func disabledItem(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    @objc private func openMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first(where: { $0.title.contains("番茄时光钟") && $0.isVisible }) {
            window.makeKeyAndOrderFront(nil)
        }
    }

    @objc private func toggleStartPause() {
        store?.toggleStartPause()
    }

    @objc private func reset() {
        store?.resetTimer()
    }

    @objc private func skip() {
        store?.skipStage()
    }

    @objc private func selectMode(_ sender: NSMenuItem) {
        guard let rawValue = sender.representedObject as? String,
              let mode = TimerMode(rawValue: rawValue) else { return }
        store?.selectMode(mode)
    }

    @objc private func applyTemplate(_ sender: NSMenuItem) {
        guard let idString = sender.representedObject as? String,
              let id = UUID(uuidString: idString),
              let template = store?.templates.first(where: { $0.id == id }) else { return }
        store?.applyTemplate(template)
    }

    @objc private func openFloating() {
        guard let store else { return }
        AuxiliaryWindowController.shared.showFloating(store: store)
    }

    @objc private func openImmersive() {
        guard let store else { return }
        AuxiliaryWindowController.shared.showImmersive(store: store)
    }

    @objc private func openCountdownFullscreen() {
        guard let store else { return }
        AuxiliaryWindowController.shared.toggleCountdownFullscreen(store: store)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
