import Foundation
import SwiftUI

enum TaskFilter: String, CaseIterable, Identifiable {
    case today
    case inbox
    case done
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return "今日"
        case .inbox: return "Inbox"
        case .done: return "已完成"
        case .all: return "全部"
        }
    }
}

struct TaskPanel: View {
    @ObservedObject var store: AppStore
    @State private var filter: TaskFilter = .today
    @State private var editingTask: FocusTask?
    @State private var showingTaskCreator = false
    @State private var taskPendingDeletion: FocusTask?

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("任务", systemImage: "checklist")
                        .font(.headline)
                    Spacer()
                    Text("\(visibleTasks.count)")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.thinMaterial, in: Capsule())
                }

                Picker("", selection: $filter) {
                    ForEach(TaskFilter.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Button {
                    showingTaskCreator = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus.circle.fill")
                            .foregroundStyle(.white, .blue)
                        Text("新建任务")
                            .font(.callout.weight(.semibold))
                        Spacer()
                        Image(systemName: "chevron.forward")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                }
                .buttonStyle(MacPanelButtonStyle(tint: .blue))
                .keyboardShortcut("n", modifiers: [.command])
                .help("打开新建任务窗口")

                if visibleTasks.isEmpty {
                    emptyState
                } else {
                    FadingTaskScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(visibleTasks) { task in
                                TaskRow(
                                    task: task,
                                    fallbackFocusMinutes: store.settings.focusMinutes,
                                    todayCompletedCount: store.todayCompletedCount(for: task),
                                    historyCompletedCount: store.historyCompletedCount(for: task),
                                    isLocked: store.settings.lockTaskDuringFocus && store.isRunning && store.mode == .focus,
                                    isActiveFocus: store.isRunning && store.mode == .focus && task.isCurrent,
                                    isPausedFocus: store.isPaused && store.mode == .focus && task.isCurrent,
                                    beginFocus: { store.beginFocus(for: task) },
                                    toggleComplete: { store.toggleTaskCompletion(task) },
                                    edit: { editingTask = task },
                                    delete: { taskPendingDeletion = task }
                                )
                            }
                        }
                        .padding(.top, 10)
                        .padding(.bottom, 118)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .clipped()
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .sheet(isPresented: $showingTaskCreator) {
            TaskCreatorView(store: store)
        }
        .sheet(item: $editingTask) { task in
            TaskEditorView(store: store, task: task)
        }
        .alert("删除该专注？", isPresented: deleteConfirmationBinding) {
            Button("取消", role: .cancel) {
                taskPendingDeletion = nil
            }
            Button("删除", role: .destructive) {
                if let taskPendingDeletion {
                    store.deleteTask(taskPendingDeletion)
                }
                taskPendingDeletion = nil
            }
        } message: {
            Text(deleteConfirmationMessage)
        }
    }

    private var visibleTasks: [FocusTask] {
        store.tasks
            .filter { task in
                switch filter {
                case .today: return task.plannedForToday && !task.isCompleted
                case .inbox: return task.isInbox && !task.isCompleted
                case .done: return task.isCompleted
                case .all: return true
                }
            }
            .sorted { $0.order < $1.order }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "tray")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(filter == .done ? "还没有完成任务" : "现在很清爽")
                .font(.headline)
            Text(filter == .done ? "完成的任务会保留投入记录。" : "添加一个任务后即可开始专注。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, 40)
    }

    private var deleteConfirmationBinding: Binding<Bool> {
        Binding(
            get: { taskPendingDeletion != nil },
            set: { isPresented in
                if !isPresented {
                    taskPendingDeletion = nil
                }
            }
        )
    }

    private var deleteConfirmationMessage: String {
        guard let task = taskPendingDeletion else {
            return "该操作不可撤销。"
        }
        return "将删除“\(task.title)”及其任务设置，已完成的专注统计记录会继续保留。"
    }
}

private struct TaskScrollMetrics: Equatable {
    var offset: CGFloat = 0
    var contentHeight: CGFloat = 1
    var viewportHeight: CGFloat = 1
}

private struct TaskScrollMetricsPreferenceKey: PreferenceKey {
    static var defaultValue = TaskScrollMetrics()

    static func reduce(value: inout TaskScrollMetrics, nextValue: () -> TaskScrollMetrics) {
        value = nextValue()
    }
}

private struct FadingTaskScrollView<Content: View>: View {
    let content: Content

    @State private var isHovering = false
    @State private var isHoveringIndicatorArea = false
    @State private var isScrolling = false
    @State private var metrics = TaskScrollMetrics()
    @State private var hideWorkItem: DispatchWorkItem?

    private let coordinateSpaceName = "TaskListScrollSpace"

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        GeometryReader { outer in
            ScrollView(.vertical) {
                content
                    .background(
                        GeometryReader { inner in
                            let frame = inner.frame(in: .named(coordinateSpaceName))
                            Color.clear.preference(
                                key: TaskScrollMetricsPreferenceKey.self,
                                value: TaskScrollMetrics(
                                    offset: max(0, -frame.minY),
                                    contentHeight: max(1, inner.size.height),
                                    viewportHeight: max(1, outer.size.height)
                                )
                            )
                        }
                    )
            }
            .scrollIndicators(.hidden)
            .coordinateSpace(name: coordinateSpaceName)
            .overlay(alignment: .trailing) {
                customScrollIndicator
                    .padding(.trailing, 1)
            }
            .overlay(alignment: .trailing) {
                Color.clear
                    .frame(width: 20)
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        isHoveringIndicatorArea = hovering
                    }
            }
            .onHover { hovering in
                isHovering = hovering
                if !hovering {
                    isHoveringIndicatorArea = false
                }
            }
            .onPreferenceChange(TaskScrollMetricsPreferenceKey.self) { newMetrics in
                let offsetChanged = abs(newMetrics.offset - metrics.offset) > 0.5
                metrics = newMetrics
                if offsetChanged {
                    revealScrollbarTemporarily()
                }
            }
        }
    }

    private var customScrollIndicator: some View {
        GeometryReader { proxy in
            let availableHeight = max(1, proxy.size.height - 8)
            let thumbHeight = scrollbarThumbHeight(trackHeight: availableHeight)
            let thumbOffset = scrollbarThumbOffset(trackHeight: availableHeight, thumbHeight: thumbHeight)

            Capsule()
                .fill(scrollbarColor)
                .frame(width: isHoveringIndicatorArea ? 5 : 3.5, height: thumbHeight)
                .offset(x: 0, y: 4 + thumbOffset)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .opacity(scrollbarOpacity)
                .animation(.easeOut(duration: 0.18), value: scrollbarOpacity)
                .animation(.easeOut(duration: 0.12), value: isHoveringIndicatorArea)
        }
        .frame(width: 10)
        .allowsHitTesting(false)
    }

    private var canScroll: Bool {
        metrics.contentHeight > metrics.viewportHeight + 1
    }

    private var scrollbarOpacity: Double {
        guard canScroll else { return 0 }
        return (isHoveringIndicatorArea || isScrolling) ? 1 : 0
    }

    private var scrollbarColor: Color {
        Color(red: 0.45, green: 0.56, blue: 0.58)
            .opacity(isHoveringIndicatorArea ? 0.30 : 0.18)
    }

    private func scrollbarThumbHeight(trackHeight: CGFloat) -> CGFloat {
        guard canScroll else { return trackHeight }
        let ratio = metrics.viewportHeight / metrics.contentHeight
        return min(trackHeight, max(44, trackHeight * ratio))
    }

    private func scrollbarThumbOffset(trackHeight: CGFloat, thumbHeight: CGFloat) -> CGFloat {
        let maxOffset = max(1, metrics.contentHeight - metrics.viewportHeight)
        let maxThumbOffset = max(0, trackHeight - thumbHeight)
        return min(maxThumbOffset, max(0, metrics.offset / maxOffset * maxThumbOffset))
    }

    private func revealScrollbarTemporarily() {
        isScrolling = true
        hideWorkItem?.cancel()
        let workItem = DispatchWorkItem {
            isScrolling = false
        }
        hideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85, execute: workItem)
    }
}

struct TaskRow: View {
    let task: FocusTask
    let fallbackFocusMinutes: Int
    let todayCompletedCount: Int
    let historyCompletedCount: Int
    let isLocked: Bool
    let isActiveFocus: Bool
    let isPausedFocus: Bool
    let beginFocus: () -> Void
    let toggleComplete: () -> Void
    let edit: () -> Void
    let delete: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button(action: toggleComplete) {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(task.isCompleted ? .green : .secondary)
                    .frame(width: 34, height: 34)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(task.isCompleted ? "标记未完成" : "完成任务")
            .disabled(isActiveFocus || isPausedFocus)
            .opacity((isActiveFocus || isPausedFocus) ? 0.45 : 1)

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(task.title)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .strikethrough(task.isCompleted)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                        if !task.note.isEmpty {
                            Text(task.note)
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                    Spacer(minLength: 4)
                    if task.isCurrent {
                        Image(systemName: "pin.fill")
                            .foregroundStyle(.red)
                            .help("当前任务")
                    }
                }

                HStack(spacing: 6) {
                    Text(task.priority.title)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(task.priority.accentColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(task.priority.accentColor.opacity(0.14), in: Capsule())

                    Text("\(task.completedPomodoros)/\(task.estimatedPomodoros) 🍅")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)

                    Text("默认 \(task.defaultFocusMinutes ?? fallbackFocusMinutes) 分")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.thinMaterial, in: Capsule())

                    ForEach(task.tags.prefix(2), id: \.self) { tag in
                        Text(tag)
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.thinMaterial, in: Capsule())
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.72)

                HStack(spacing: 10) {
                    Label("今日 \(todayCompletedCount) 次", systemImage: "calendar")
                    Label("历史 \(historyCompletedCount) 次", systemImage: "clock.arrow.circlepath")
                }
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.78)

                LazyVGrid(columns: actionColumns, spacing: 8) {
                    taskActionButton(
                        title: task.isCompleted ? "移出已完成" : "移入已完成",
                        symbol: task.isCompleted ? "arrow.uturn.left.circle" : "checkmark.circle",
                        tint: .green,
                        isDisabled: isActiveFocus || isPausedFocus,
                        action: toggleComplete
                    )

                    taskActionButton(
                        title: focusActionTitle,
                        symbol: isActiveFocus ? "target" : "play.circle",
                        tint: .blue,
                        isProminent: !isActiveFocus,
                        isDisabled: task.isCompleted || isActiveFocus || (isLocked && !task.isCurrent),
                        action: beginFocus
                    )

                    taskActionButton(
                        title: "编辑专注",
                        symbol: "pencil",
                        tint: .orange,
                        action: edit
                    )

                    taskActionButton(
                        title: "删除专注",
                        symbol: "trash",
                        tint: .red,
                        isDisabled: isActiveFocus || isPausedFocus,
                        action: delete
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(task.isCurrent ? Color.red.opacity(0.08) : Color.primary.opacity(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(task.isCurrent ? Color.red.opacity(0.22) : Color.white.opacity(0.12), lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var actionColumns: [GridItem] {
        [
            GridItem(.flexible(minimum: 98), spacing: 8),
            GridItem(.flexible(minimum: 98), spacing: 8)
        ]
    }

    private var focusActionTitle: String {
        if isActiveFocus {
            return "正在专注"
        }
        if isPausedFocus {
            return "继续该项专注"
        }
        return "开始该项专注"
    }

    private func taskActionButton(
        title: String,
        symbol: String,
        tint: Color,
        isProminent: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 12.5, weight: .semibold))
                    .frame(width: 24, height: 24)
                    .foregroundStyle(isDisabled ? Color.secondary : tint)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill((isDisabled ? Color.secondary : tint).opacity(0.14))
                    )
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(MacTaskActionButtonStyle(tint: tint, isProminent: isProminent, isDisabled: isDisabled))
        .disabled(isDisabled)
        .help(title)
        .accessibilityLabel(title)
    }
}

struct MacPanelButtonStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(.thinMaterial)
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(tint.opacity(configuration.isPressed ? 0.15 : 0.08))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(tint.opacity(configuration.isPressed ? 0.32 : 0.18), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.99 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

struct MacTaskActionButtonStyle: ButtonStyle {
    let tint: Color
    let isProminent: Bool
    let isDisabled: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
            .foregroundStyle(foregroundColor)
            .background {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(.thinMaterial)
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(fillColor(isPressed: configuration.isPressed))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(borderColor(isPressed: configuration.isPressed), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .scaleEffect(configuration.isPressed && !isDisabled ? 0.985 : 1)
            .opacity(isDisabled ? 0.48 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }

    private var foregroundColor: Color {
        if isDisabled {
            return .secondary
        }
        return isProminent ? tint : .primary
    }

    private func fillColor(isPressed: Bool) -> Color {
        if isDisabled {
            return Color.secondary.opacity(0.04)
        }
        let baseOpacity = isProminent ? 0.12 : 0.055
        let pressedBoost = isPressed ? 0.06 : 0
        return tint.opacity(baseOpacity + pressedBoost)
    }

    private func borderColor(isPressed: Bool) -> Color {
        if isDisabled {
            return Color.primary.opacity(0.07)
        }
        if isProminent {
            return tint.opacity(isPressed ? 0.36 : 0.24)
        }
        return tint.opacity(isPressed ? 0.24 : 0.15)
    }
}

struct TaskCreatorView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: AppStore
    @State private var title = ""
    @State private var note = ""
    @State private var priority: Priority = .medium
    @State private var estimatedPomodoros = 1
    @State private var defaultFocusMinutes: Int
    @State private var tagsText = ""
    @State private var plannedForToday = true
    @State private var isInbox = true
    @State private var makeCurrent = false

    init(store: AppStore) {
        self.store = store
        _defaultFocusMinutes = State(initialValue: store.settings.focusMinutes)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                AppleTrafficLightCloseButton {
                    dismiss()
                }

                Label("新建任务", systemImage: "plus.circle")
                    .font(.title2.bold())

                Spacer()
            }

            Form {
                Section("内容") {
                    TextField("任务名称", text: $title)
                    TextField("备注", text: $note, axis: .vertical)
                }

                Section("专注设置") {
                    Picker("优先级", selection: $priority) {
                        ForEach(Priority.allCases) { priority in
                            Text(priority.title).tag(priority)
                        }
                    }
                    IntegerStepperField(title: "预计番茄", value: $estimatedPomodoros, range: 1...24, suffix: "个")
                    IntegerStepperField(title: "本任务默认专注", value: $defaultFocusMinutes, range: 1...180, suffix: "分钟")
                    TextField("标签，用逗号分隔", text: $tagsText)
                }

                Section("归类") {
                    Toggle("今日任务", isOn: $plannedForToday)
                    Toggle("收集箱", isOn: $isInbox)
                    Toggle("设为当前专注", isOn: $makeCurrent)
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("取消") {
                    dismiss()
                }
                Button("创建") {
                    createTask()
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 540, height: 560)
    }

    private func createTask() {
        let tags = tagsText
            .split(separator: ",")
            .map(String.init)
            .normalizedTags
        store.addTask(
            title: title,
            note: note,
            priority: priority,
            tags: tags,
            estimatedPomodoros: estimatedPomodoros,
            defaultFocusMinutes: defaultFocusMinutes,
            isInbox: isInbox,
            plannedForToday: plannedForToday,
            makeCurrent: makeCurrent
        )
    }
}

struct TaskEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: AppStore
    @State private var task: FocusTask
    @State private var tagsText: String
    @State private var defaultFocusMinutes: Int

    init(store: AppStore, task: FocusTask) {
        self.store = store
        _task = State(initialValue: task)
        _tagsText = State(initialValue: task.tags.joined(separator: ", "))
        _defaultFocusMinutes = State(initialValue: task.defaultFocusMinutes ?? store.settings.focusMinutes)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                AppleTrafficLightCloseButton {
                    dismiss()
                }

                Label("编辑任务", systemImage: "pencil.and.list.clipboard")
                    .font(.title2.bold())

                Spacer()
            }

            Form {
                TextField("任务名称", text: $task.title)
                TextField("备注", text: $task.note, axis: .vertical)
                Picker("优先级", selection: $task.priority) {
                    ForEach(Priority.allCases) { priority in
                        Text(priority.title).tag(priority)
                    }
                }
                IntegerStepperField(title: "预计番茄", value: $task.estimatedPomodoros, range: 1...24, suffix: "个")
                IntegerStepperField(title: "任务默认专注", value: $defaultFocusMinutes, range: 1...180, suffix: "分钟")
                TextField("标签，用逗号分隔", text: $tagsText)
                Toggle("今日任务", isOn: $task.plannedForToday)
                Toggle("收集箱", isOn: $task.isInbox)
                Toggle("当前任务", isOn: $task.isCurrent)
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                Button("保存") {
                    task.tags = tagsText
                        .split(separator: ",")
                        .map(String.init)
                        .normalizedTags
                    task.defaultFocusMinutes = defaultFocusMinutes
                    store.updateTask(task)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 520, height: 520)
    }
}
