import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: AppStore

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                AppleTrafficLightCloseButton {
                    dismiss()
                }

                Label("设置", systemImage: "gearshape")
                    .font(.title2.bold())

                Spacer()
            }
            .padding(18)

            Divider()

            TabView {
                timerSettings
                    .tabItem { Label("计时器", systemImage: "timer") }
                taskSettings
                    .tabItem { Label("任务", systemImage: "checklist") }
                soundSettings
                    .tabItem { Label("声音", systemImage: "speaker.wave.2") }
                backgroundSettings
                    .tabItem { Label("背景", systemImage: "paintpalette") }
                notificationSettings
                    .tabItem { Label("通知", systemImage: "bell") }
                aboutSettings
                    .tabItem { Label("关于", systemImage: "info.circle") }
            }
            .padding(18)
        }
        .background(.regularMaterial)
    }

    private var timerSettings: some View {
        Form {
            Section("番茄节奏") {
                IntegerStepperField(title: "专注", value: $store.settings.focusMinutes, range: 1...180, suffix: "分钟")
                IntegerStepperField(title: "短休息", value: $store.settings.shortBreakMinutes, range: 1...60, suffix: "分钟")
                IntegerStepperField(title: "长休息", value: $store.settings.longBreakMinutes, range: 1...90, suffix: "分钟")
                IntegerStepperField(title: "自定义倒计时", value: $store.settings.customMinutes, range: 1...240, suffix: "分钟")
                IntegerStepperField(title: "长休间隔", value: $store.settings.longBreakInterval, range: 2...8, suffix: "个")
            }

            Section("自动化与保护") {
                Toggle("专注结束后自动休息", isOn: $store.settings.autoStartBreak)
                Toggle("休息结束后自动专注", isOn: $store.settings.autoStartFocus)
                Toggle("专注结束时复盘确认", isOn: $store.settings.askOnFocusEnd)
                Toggle("重置前二次确认", isOn: $store.settings.confirmBeforeReset)
                Toggle("计时运行时防止屏幕熄灭", isOn: keepDisplayAwakeBinding)
                Toggle("显示十分之一秒", isOn: $store.settings.showMilliseconds)
            }

            Section("目标") {
                IntegerStepperField(title: "每日番茄目标", value: $store.settings.dailyGoalPomodoros, range: 1...24, suffix: "个")
                IntegerStepperField(title: "每日专注时长", value: $store.settings.dailyGoalMinutes, range: 10...720, step: 10, suffix: "分钟")
                IntegerStepperField(title: "有效专注下限", value: $store.settings.minimumValidFocusMinutes, range: 1...30, suffix: "分钟")
            }
        }
        .formStyle(.grouped)
    }

    private var taskSettings: some View {
        Form {
            Section("交互") {
                Toggle("专注时锁定当前任务", isOn: $store.settings.lockTaskDuringFocus)
                Toggle("极简模式", isOn: $store.settings.minimalistMode)
            }

            Section("数据") {
                HStack {
                    Text("任务数量")
                    Spacer()
                    Text("\(store.tasks.count)")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("专注记录")
                    Spacer()
                    Text("\(store.sessions.count)")
                        .foregroundStyle(.secondary)
                }
                Button("生成一条演示记录") {
                    store.seedDemoSessionForTesting()
                }
            }
        }
        .formStyle(.grouped)
    }

    private var soundSettings: some View {
        Form {
            Section("环境音") {
                Picker("音效类型", selection: $store.settings.soundPreset) {
                    ForEach(SoundPreset.allCases) { preset in
                        Text(preset.title).tag(preset)
                    }
                }
                HStack {
                    Text("音量")
                    Slider(value: $store.settings.soundVolume, in: 0...1)
                    Text("\(Int(store.settings.soundVolume * 100))%")
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }
                Toggle("休息时继续播放", isOn: $store.settings.continueSoundOnBreak)
            }

            Section("语录") {
                Toggle("启用专注语录", isOn: $store.settings.enableFocusQuotes)
            }
        }
        .formStyle(.grouped)
    }

    private var backgroundSettings: some View {
        Form {
            Section("主题") {
                Picker("显示模式", selection: $store.settings.theme) {
                    ForEach(ThemeChoice.allCases) { theme in
                        Text(theme.title).tag(theme)
                    }
                }
                Picker("背景", selection: $store.settings.backgroundTheme) {
                    ForEach(BackgroundTheme.allCases) { theme in
                        Text(theme.title).tag(theme)
                    }
                }
                HStack {
                    Text("背景强度")
                    Slider(value: $store.settings.backgroundOpacity, in: 0.1...0.7)
                    Text(String(format: "%.1f", store.settings.backgroundOpacity))
                        .foregroundStyle(.secondary)
                        .frame(width: 36)
                }
            }

            Section("可访问性") {
                Toggle("减少动态效果", isOn: $store.settings.lowMotion)
                Toggle("极简模式", isOn: $store.settings.minimalistMode)
            }
        }
        .formStyle(.grouped)
    }

    private var notificationSettings: some View {
        Form {
            Section("通知") {
                Toggle("阶段结束通知", isOn: $store.settings.enableNotifications)
                Button("请求系统通知权限") {
                    store.requestNotificationPermission()
                }
                Stepper("夜间开始：\(store.settings.quietNightStartHour):00", value: $store.settings.quietNightStartHour, in: 0...23)
                Stepper("夜间结束：\(store.settings.quietNightEndHour):00", value: $store.settings.quietNightEndHour, in: 0...23)
            }
        }
        .formStyle(.grouped)
    }

    private var aboutSettings: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.red.gradient)
                    Image(systemName: "timer")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 4) {
                    Text("番茄时光钟")
                        .font(.largeTitle.bold())
                    Text("专注计时与任务管理工具")
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("应用说明")
                    .font(.headline)
                Text("番茄时光钟是一款面向学习、写作与日常工作的 macOS 专注效率应用。应用围绕番茄工作法提供清晰的倒计时体验、任务绑定、休息节奏管理、统计分析与成就激励，帮助用户以更稳定的节奏规划和完成专注任务。")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 10) {
                Text("核心能力")
                    .font(.headline)
                AboutFeatureRow(symbol: "timer", title: "多模式计时", detail: "支持专注、短休息、长休息、自定义倒计时与正计时。")
                AboutFeatureRow(symbol: "checklist", title: "任务化专注", detail: "可为不同任务设置专属默认时长，并记录完成次数。")
                AboutFeatureRow(symbol: "chart.bar.xaxis", title: "统计与成就", detail: "提供每日、每周、分类投入和成就图鉴等反馈。")
                AboutFeatureRow(symbol: "rectangle.inset.filled", title: "多窗口体验", detail: "支持主窗口、悬浮窗、沉浸模式与纯倒计时全屏。")
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 10) {
                Text("隐私说明")
                    .font(.headline)
                Text("应用以本地使用为核心，不要求用户登录账号，不展示个人身份信息。专注任务、统计记录和偏好设置仅用于应用功能呈现与本地体验维护。")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            Spacer()
        }
        .padding(8)
    }

    private var keepDisplayAwakeBinding: Binding<Bool> {
        Binding(
            get: { store.settings.keepDisplayAwakeDuringTimer ?? true },
            set: { store.settings.keepDisplayAwakeDuringTimer = $0 }
        )
    }
}

private struct AboutFeatureRow: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.red)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
