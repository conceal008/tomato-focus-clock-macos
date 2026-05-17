import AppKit
import SwiftUI

public struct RootView: View {
    @ObservedObject private var store: AppStore
    @State private var showingSettings = false
    @State private var showingStats = false
    @State private var showingAchievements = false
    @State private var showingResetConfirm = false
    @State private var reviewNote = ""
    @State private var reviewScore = 4
    @State private var hostWindow: NSWindow?
    @State private var enteredNativeCountdownFullscreen = false
    @State private var countdownEventMonitor: Any?

    public init(store: AppStore) {
        self.store = store
    }

    public var body: some View {
        GeometryReader { proxy in
            let bottomReserve = store.countdownFullscreenActive ? 0 : systemBottomReserve

            ZStack(alignment: .top) {
                AppBackground(store: store)
                if store.countdownFullscreenActive {
                    CountdownFullscreenView(store: store)
                        .transition(.opacity)
                } else {
                    scaledWorkspace(size: proxy.size, bottomReserve: bottomReserve)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(
            WindowAccessor { window in
                hostWindow = window
                AuxiliaryWindowController.shared.registerMainWindow(window)
            }
        )
        .frame(minWidth: 560, maxWidth: .infinity, minHeight: 360, maxHeight: .infinity)
        .preferredColorScheme(colorScheme)
        .onChange(of: store.countdownFullscreenActive) { active in
            syncCountdownFullscreen(active)
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView(store: store)
                .frame(minWidth: 680, minHeight: 540)
        }
        .sheet(isPresented: $showingStats) {
            StatisticsDetailView(store: store)
                .frame(minWidth: 760, minHeight: 560)
        }
        .sheet(isPresented: $showingAchievements) {
            AchievementGalleryView(store: store)
                .frame(minWidth: 760, minHeight: 560)
        }
        .sheet(isPresented: $store.pendingFocusReview) {
            FocusReviewSheet(store: store, note: $reviewNote, score: $reviewScore)
        }
        .alert("重置当前计时？", isPresented: $showingResetConfirm) {
            Button("取消", role: .cancel) {}
            Button("重置", role: .destructive) {
                store.resetTimer()
            }
        } message: {
            Text("当前专注进度会记为放弃或中断。")
        }
        .alert("操作提示", isPresented: appNoticeBinding) {
            Button("知道了") {
                store.closeAppNotice()
            }
        } message: {
            Text(store.appNotice ?? "")
        }
    }

    private var systemBottomReserve: CGFloat {
        0
    }

    private var designWorkspaceSize: CGSize {
        CGSize(width: 1360, height: 744)
    }

    private func scaledWorkspace(size: CGSize, bottomReserve: CGFloat) -> some View {
        let availableHeight = max(1, size.height - bottomReserve)
        let scale = workspaceScale(for: CGSize(width: size.width, height: availableHeight))
        let scaledWidth = designWorkspaceSize.width * scale
        let scaledHeight = designWorkspaceSize.height * scale

        return workspaceCanvas(size: designWorkspaceSize)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: scaledWidth, height: scaledHeight, alignment: .topLeading)
            .frame(width: size.width, height: availableHeight, alignment: .top)
            .clipped()
    }

    private func workspaceCanvas(size: CGSize) -> some View {
        let horizontalPadding = workspaceHorizontalPadding(for: size.width)
        let verticalPadding = workspaceVerticalPadding(for: size.height)
        let contentWidth = max(1, size.width - horizontalPadding * 2)
        let sideWidth = sideColumnWidth(for: contentWidth)

        return VStack(spacing: 14) {
            header
                .frame(maxWidth: .infinity)
            if store.settings.minimalistMode {
                Spacer(minLength: 0)
                TimerPanel(
                    store: store,
                    showingResetConfirm: $showingResetConfirm,
                    compact: true
                )
                .frame(maxWidth: 760)
                Spacer(minLength: 0)
            } else {
                HStack(alignment: .top, spacing: 14) {
                    TaskPanel(store: store)
                        .frame(width: sideWidth)
                        .frame(maxHeight: .infinity, alignment: .top)
                    TimerPanel(
                        store: store,
                        showingResetConfirm: $showingResetConfirm,
                        compact: false
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    StatisticsPanel(store: store)
                        .frame(width: sideWidth)
                        .frame(maxHeight: .infinity, alignment: .top)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.top, verticalPadding)
        .padding(.bottom, verticalPadding)
        .frame(width: size.width, height: size.height, alignment: .top)
    }

    private func workspaceScale(for availableSize: CGSize) -> CGFloat {
        let rawScale = min(
            max(1, availableSize.width) / designWorkspaceSize.width,
            max(1, availableSize.height) / designWorkspaceSize.height
        )
        return min(max(rawScale, 0.42), 2.25)
    }

    private func workspaceHorizontalPadding(for width: CGFloat) -> CGFloat {
        min(24, max(8, width * 0.01))
    }

    private func workspaceVerticalPadding(for height: CGFloat) -> CGFloat {
        min(16, max(7, height * 0.012))
    }

    private func sideColumnWidth(for contentWidth: CGFloat) -> CGFloat {
        if contentWidth < 980 {
            return min(300, max(230, contentWidth * 0.3))
        }
        return min(520, max(340, contentWidth * 0.25))
    }

    private var header: some View {
        HStack(spacing: 14) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(store.mode.accentColor)
                    Image(systemName: "timer")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text("番茄时光钟")
                        .font(.system(.title3, design: .rounded, weight: .bold))
                    Text(store.mode.menuTitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 6) {
                ForEach(TimerMode.allCases) { mode in
                    ModeSwitchButton(
                        mode: mode,
                        isSelected: store.mode == mode,
                        isLowMotion: store.settings.lowMotion
                    ) {
                        store.selectMode(mode)
                    }
                }
            }
            .padding(4)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            Spacer()

            HStack(spacing: 8) {
                Button {
                    showingStats = true
                } label: {
                    Label("统计", systemImage: "chart.xyaxis.line")
                }
                .keyboardShortcut("s", modifiers: [.command])

                Button {
                    showingAchievements = true
                } label: {
                    Label("成就", systemImage: "sparkles")
                }
                .help("查看成就图鉴")

                Button {
                    AuxiliaryWindowController.shared.showFloating(store: store)
                } label: {
                    Label("悬浮", systemImage: "macwindow.on.rectangle")
                }
                .help("打开极简悬浮窗")

                Button {
                    AuxiliaryWindowController.shared.showImmersive(store: store)
                } label: {
                    Label("沉浸", systemImage: "arrow.up.left.and.arrow.down.right")
                }
                .keyboardShortcut("f", modifiers: [.command, .option])

                Button {
                    AuxiliaryWindowController.shared.toggleCountdownFullscreen(store: store)
                } label: {
                    Label("全屏", systemImage: "rectangle.inset.filled")
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .help("纯倒计时全屏，快捷键 ⌘⇧F，Esc 退出")

                Button {
                    showingSettings = true
                } label: {
                    Label("设置", systemImage: "gearshape")
                }
                .keyboardShortcut(",", modifiers: [.command])
            }
            .buttonStyle(.bordered)
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(.white.opacity(0.16), lineWidth: 1)
        )
    }

    private var colorScheme: ColorScheme? {
        switch store.settings.theme {
        case .system: return .light
        case .light: return .light
        case .dark: return .dark
        }
    }

    private var appNoticeBinding: Binding<Bool> {
        Binding(
            get: { store.appNotice != nil },
            set: { if !$0 { store.closeAppNotice() } }
        )
    }

    private func syncCountdownFullscreen(_ active: Bool) {
        if active {
            installCountdownEventMonitor()
            if let hostWindow {
                hostWindow.acceptsMouseMovedEvents = true
                if !hostWindow.styleMask.contains(.fullScreen) {
                    enteredNativeCountdownFullscreen = true
                    hostWindow.toggleFullScreen(nil)
                }
                hostWindow.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
            }
        } else {
            removeCountdownEventMonitor()
            if let hostWindow {
                hostWindow.deminiaturize(nil)
                hostWindow.makeKeyAndOrderFront(nil)
                if enteredNativeCountdownFullscreen, hostWindow.styleMask.contains(.fullScreen) {
                    hostWindow.toggleFullScreen(nil)
                }
                NSApp.activate(ignoringOtherApps: true)
            }
            enteredNativeCountdownFullscreen = false
        }
    }

    private func installCountdownEventMonitor() {
        removeCountdownEventMonitor()
        countdownEventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .mouseMoved, .leftMouseDown, .rightMouseDown]) { event in
            NotificationCenter.default.post(name: Notification.Name("PomodoroCountdownFullscreenActivity"), object: nil)
            if event.type == .keyDown, shouldCloseCountdownFullscreen(for: event) {
                store.countdownFullscreenActive = false
                return nil
            }
            return event
        }
    }

    private func removeCountdownEventMonitor() {
        if let countdownEventMonitor {
            NSEvent.removeMonitor(countdownEventMonitor)
            self.countdownEventMonitor = nil
        }
    }

    private func shouldCloseCountdownFullscreen(for event: NSEvent) -> Bool {
        if event.keyCode == 53 {
            return true
        }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        return flags.contains(.command)
            && flags.contains(.shift)
            && event.charactersIgnoringModifiers?.lowercased() == "f"
    }
}

private struct ModeSwitchButton: View {
    let mode: TimerMode
    let isSelected: Bool
    let isLowMotion: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: mode.symbolName)
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 18, height: 18)
                Text(mode.title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
            }
            .frame(minWidth: 86, minHeight: 42)
            .padding(.horizontal, 8)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(ModeSwitchButtonStyle(tint: mode.accentColor, isSelected: isSelected, isLowMotion: isLowMotion))
        .help("切换到\(mode.title)")
        .accessibilityLabel("切换到\(mode.title)")
    }
}

private struct ModeSwitchButtonStyle: ButtonStyle {
    let tint: Color
    let isSelected: Bool
    let isLowMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isSelected ? tint : Color.secondary)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.thinMaterial)
                    .opacity(isSelected ? 1 : configuration.isPressed ? 0.7 : 0.001)
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tint.opacity(fillOpacity(isPressed: configuration.isPressed)))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(tint.opacity(borderOpacity(isPressed: configuration.isPressed)), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(isLowMotion ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
            .animation(isLowMotion ? nil : .easeOut(duration: 0.16), value: isSelected)
    }

    private func fillOpacity(isPressed: Bool) -> Double {
        if isSelected {
            return isPressed ? 0.28 : 0.18
        }
        return isPressed ? 0.13 : 0.001
    }

    private func borderOpacity(isPressed: Bool) -> Double {
        if isSelected {
            return isPressed ? 0.34 : 0.20
        }
        return isPressed ? 0.20 : 0.001
    }
}

private struct WindowAccessor: NSViewRepresentable {
    let onResolve: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let window = view.window {
                onResolve(window)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            if let window = nsView.window {
                onResolve(window)
            }
        }
    }
}

struct TimerPanel: View {
    @ObservedObject var store: AppStore
    @Binding var showingResetConfirm: Bool
    var compact: Bool

    @State private var showingTemplateSaver = false

    var body: some View {
        Panel {
            VStack(spacing: compact ? 18 : 22) {
                if !compact {
                    taskHeader
                }
                progressClock
                if !compact {
                    quote
                }
                controls
                if !compact {
                    footer
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .sheet(isPresented: $showingTemplateSaver) {
            TemplateSaverSheet(store: store)
        }
    }

    private var taskHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 6) {
                Text("当前任务")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(store.currentTask?.title ?? "未选择任务")
                    .font(.system(.title3, design: .rounded, weight: .semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                Text("第 \(store.completedFocusRounds + 1) 轮")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(store.expectedEndText)
                    .font(.callout.weight(.medium))
            }
        }
    }

    private var progressClock: some View {
        GeometryReader { proxy in
            let diameter = clockDiameter(in: proxy.size)
            let lineWidth = clockLineWidth(for: diameter)

            ZStack {
                Circle()
                    .stroke(store.mode.accentColor.opacity(0.16), lineWidth: lineWidth)
                Circle()
                    .trim(from: 0, to: store.progress)
                    .stroke(
                        AngularGradient(colors: [store.mode.accentColor, .white.opacity(0.9), store.mode.accentColor], center: .center),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(store.settings.lowMotion ? nil : .easeInOut(duration: 0.35), value: store.progress)

                VStack(spacing: max(8, diameter * 0.025)) {
                    Label(store.mode.title, systemImage: store.mode.symbolName)
                        .font(.system(size: max(13, diameter * 0.028), weight: .semibold, design: .rounded))
                        .foregroundStyle(store.mode.accentColor)
                    Text(store.displayTime)
                        .font(.system(size: clockTimeFontSize(for: diameter), weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.52)
                        .contentTransition(.numericText())
                    if store.mode != .stopwatch {
                        Text("\(Int(store.elapsedSeconds / 60)) / \(Int(store.plannedDuration / 60)) 分钟")
                            .font(.system(size: max(11, diameter * 0.022), weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(max(18, diameter * 0.07))
            }
            .frame(width: diameter, height: diameter)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .frame(minHeight: compact ? 300 : 360)
        .layoutPriority(1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(store.mode.title)，\(store.displayTime)")
    }

    private func clockDiameter(in size: CGSize) -> CGFloat {
        let available = max(1, min(size.width, size.height))
        let minimum: CGFloat = compact ? 260 : 340
        let maximum: CGFloat = compact ? 420 : 660
        return min(max(available * 0.94, minimum), maximum)
    }

    private func clockLineWidth(for diameter: CGFloat) -> CGFloat {
        min(max(diameter * 0.035, 12), compact ? 18 : 24)
    }

    private func clockTimeFontSize(for diameter: CGFloat) -> CGFloat {
        min(max(diameter * (compact ? 0.24 : 0.255), compact ? 76 : 96), compact ? 112 : 164)
    }

    private var controls: some View {
        VStack(spacing: 14) {
            HStack(spacing: 18) {
                IconCircleButton(symbol: "arrow.counterclockwise", label: "重置", tint: .secondary) {
                    if store.settings.confirmBeforeReset {
                        showingResetConfirm = true
                    } else {
                        store.resetTimer()
                    }
                }
                .keyboardShortcut("r", modifiers: [])

                IconCircleButton(
                    symbol: store.isRunning ? "pause.fill" : "play.fill",
                    label: store.isRunning ? "暂停" : "开始",
                    tint: store.mode.accentColor,
                    prominence: true
                ) {
                    store.toggleStartPause()
                }
                .keyboardShortcut(.space, modifiers: [])

                IconCircleButton(symbol: "forward.end.fill", label: "跳过", tint: .secondary) {
                    store.skipStage()
                }
                .keyboardShortcut(.rightArrow, modifiers: [])
            }

            if store.mode == .focus || store.mode == .custom {
                HStack(spacing: 8) {
                    ForEach([5, 10, 15], id: \.self) { minutes in
                        Button("+\(minutes) 分钟") {
                            store.extendFocus(by: minutes)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
    }

    private var templateStrip: some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: templateColumns, spacing: 10) {
                ForEach(Array(visibleTemplates.enumerated()), id: \.element.id) { index, template in
                    TemplatePresetButton(
                        template: template,
                        tint: templateAccent(at: index)
                    ) {
                        store.applyTemplate(template)
                    }
                }
            }

            Button {
                showingTemplateSaver = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus.rectangle.on.rectangle")
                        .foregroundStyle(store.mode.accentColor)
                    Text("保存当前时间组为模板")
                        .font(.callout.weight(.semibold))
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
            }
            .buttonStyle(MacPanelButtonStyle(tint: store.mode.accentColor))
            .help("保存模板")
        }
    }

    private var visibleTemplates: [FocusTemplate] {
        Array(store.templates.prefix(4))
    }

    private var templateColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(minimum: 74), spacing: 10), count: 4)
    }

    private func templateAccent(at index: Int) -> Color {
        let colors: [Color] = [
            Color(red: 0.92, green: 0.24, blue: 0.20),
            Color(red: 0.22, green: 0.46, blue: 0.86),
            Color(red: 0.20, green: 0.62, blue: 0.42),
            Color(red: 0.86, green: 0.48, blue: 0.16)
        ]
        return colors[index % colors.count]
    }

    private var quote: some View {
        Text(store.currentQuote)
            .font(.system(size: 14, weight: .medium, design: .rounded))
            .foregroundStyle(.secondary.opacity(0.86))
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.82)
            .frame(maxWidth: 360, minHeight: 34)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .transition(.opacity)
    }

    private var footer: some View {
        VStack(spacing: 8) {
            HStack {
                Text("今日目标：\(store.todayPomodoros) / \(store.settings.dailyGoalPomodoros)")
                Spacer()
                Text("\(Int(store.todayFocusSeconds / 60)) 分钟")
                Spacer()
                Text(store.bestFocusHourText == "暂无" ? "最佳时段：暂无" : "最佳时段：\(store.bestFocusHourText)")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            ProgressView(value: store.todayGoalProgress)
                .tint(store.mode.accentColor)
        }
    }

}

struct TemplatePresetButton: View {
    let template: FocusTemplate
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: "timer")
                        .font(.caption.weight(.semibold))
                    Spacer(minLength: 2)
                    Text("\(template.focusMinutes)")
                        .font(.caption2.weight(.bold).monospacedDigit())
                }
                .foregroundStyle(tint)

                Text(template.name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                Text("\(template.focusMinutes)/\(template.shortBreakMinutes)")
                    .font(.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
        }
        .buttonStyle(TemplatePresetButtonStyle(tint: tint))
        .help("应用模板：\(template.name)")
    }
}

struct TemplatePresetButtonStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.thinMaterial)
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tint.opacity(configuration.isPressed ? 0.16 : 0.08))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(tint.opacity(configuration.isPressed ? 0.35 : 0.18), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

struct TemplateSaverSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: AppStore
    @State private var templateName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                AppleTrafficLightCloseButton {
                    dismiss()
                }

                Label("保存模板", systemImage: "plus.rectangle.on.rectangle")
                    .font(.title2.bold())

                Spacer()
            }

            HStack(spacing: 10) {
                TemplateDurationTile(title: "专注", value: "\(store.settings.focusMinutes) 分", tint: store.mode.accentColor)
                TemplateDurationTile(title: "短休", value: "\(store.settings.shortBreakMinutes) 分", tint: .green)
                TemplateDurationTile(title: "长休", value: "\(store.settings.longBreakMinutes) 分", tint: .blue)
            }

            TextField("模板名称", text: $templateName)
                .textFieldStyle(.roundedBorder)
                .onSubmit(saveTemplate)

            HStack {
                Spacer()
                Button("取消") {
                    dismiss()
                }
                Button("保存") {
                    saveTemplate()
                }
                .buttonStyle(.borderedProminent)
                .disabled(trimmedName.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 440, height: 260)
    }

    private var trimmedName: String {
        templateName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func saveTemplate() {
        guard !trimmedName.isEmpty else { return }
        store.saveCurrentTemplate(named: trimmedName)
        dismiss()
    }
}

struct TemplateDurationTile: View {
    let title: String
    let value: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout.weight(.bold))
                .monospacedDigit()
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(tint.opacity(0.18), lineWidth: 1)
        )
    }
}

struct FocusReviewSheet: View {
    @ObservedObject var store: AppStore
    @Binding var note: String
    @Binding var score: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                AppleTrafficLightCloseButton {
                    store.completePendingFocus(score: nil, note: note)
                    note = ""
                }

                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(store.mode.accentColor)
                    .font(.title)

                VStack(alignment: .leading) {
                    Text("本轮专注完成")
                        .font(.title2.bold())
                    Text("给这一轮做个轻量复盘。")
                        .foregroundStyle(.secondary)
                }
            }

            Stepper("专注评分：\(score)", value: $score, in: 1...5)
            TextField("复盘备注", text: $note, axis: .vertical)
                .textFieldStyle(.roundedBorder)

            HStack {
                Button("放弃记录", role: .destructive) {
                    store.abandonPendingFocus(note: note.isEmpty ? "结束时放弃" : note)
                    note = ""
                }
                Spacer()
                Button("+5 分钟") {
                    store.extendFocus(by: 5)
                }
                Button("完成") {
                    store.completePendingFocus(score: score, note: note)
                    note = ""
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 440)
    }
}
