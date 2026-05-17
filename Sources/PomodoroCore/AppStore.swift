import AppKit
import Combine
import Foundation

@MainActor
public final class AppStore: ObservableObject {
    @Published var settings: UserSettings {
        didSet { settingsDidChange(from: oldValue) }
    }

    @Published var tasks: [FocusTask] {
        didSet { persist() }
    }

    @Published var sessions: [FocusSession] {
        didSet { persist() }
    }

    @Published var templates: [FocusTemplate] {
        didSet { persist() }
    }

    @Published var mode: TimerMode
    @Published var isRunning: Bool {
        didSet {
            guard oldValue != isRunning else { return }
            updatePowerAssertion()
        }
    }
    @Published var isPaused: Bool
    @Published var remainingSeconds: TimeInterval
    @Published var elapsedSeconds: TimeInterval
    @Published var plannedDuration: TimeInterval
    @Published var completedFocusRounds: Int
    @Published var pendingFocusReview: Bool
    @Published var currentQuote: String
    @Published var lastExportMessage: String
    @Published var appNotice: String?
    @Published var countdownFullscreenActive: Bool

    private let persistence: PersistenceController
    private let notifications: NotificationManager
    private let audio: AmbientSoundManager
    private let powerAssertion: PowerAssertionManager
    private var ticker: Timer?
    private var currentRunStartedAt: Date?
    private var countdownEndDate: Date?
    private var currentSessionStartedAt: Date?
    private var currentSessionTaskId: UUID?
    private var currentSessionTaskTitle: String
    private var currentSessionTags: [String]
    private var oneMinuteReminderSent: Bool
    private var lastQuoteUpdate: Date
    private var quoteIndex: Int
    private var isRestoring: Bool

    public convenience init() {
        self.init(persistence: PersistenceController(), startTicker: true)
    }

    init(persistence: PersistenceController, startTicker: Bool) {
        let data = persistence.load()
        let initialQuoteIndex = AppStore.focusQuotes.indices.randomElement() ?? 0
        self.persistence = persistence
        self.notifications = NotificationManager()
        self.audio = AmbientSoundManager()
        self.powerAssertion = PowerAssertionManager()
        self.settings = data.settings
        self.tasks = data.tasks.sorted { $0.order < $1.order }
        self.sessions = data.sessions.sorted { $0.startTime < $1.startTime }
        self.templates = data.templates.isEmpty ? AppData.empty.templates : data.templates
        self.mode = data.snapshot?.mode ?? .focus
        self.isRunning = data.snapshot?.isRunning ?? false
        self.isPaused = data.snapshot?.isPaused ?? false
        self.remainingSeconds = data.snapshot?.remainingSeconds ?? TimeInterval(data.settings.focusMinutes * 60)
        self.elapsedSeconds = data.snapshot?.elapsedSeconds ?? 0
        self.plannedDuration = data.snapshot?.plannedDuration ?? TimeInterval(data.settings.focusMinutes * 60)
        self.completedFocusRounds = data.snapshot?.completedFocusRounds ?? 0
        self.pendingFocusReview = false
        self.currentQuote = AppStore.focusQuotes[initialQuoteIndex]
        self.lastExportMessage = ""
        self.appNotice = nil
        self.countdownFullscreenActive = false
        self.currentRunStartedAt = nil
        self.countdownEndDate = nil
        self.currentSessionStartedAt = data.snapshot?.startedAt
        self.currentSessionTaskId = data.snapshot?.currentSessionTaskId
        self.currentSessionTaskTitle = data.snapshot?.currentSessionTaskTitle ?? ""
        self.currentSessionTags = data.snapshot?.currentSessionTags ?? []
        self.oneMinuteReminderSent = false
        self.lastQuoteUpdate = Date()
        self.quoteIndex = initialQuoteIndex
        self.isRestoring = true

        ensureSingleCurrentTask()
        restoreTimer(from: data.snapshot)
        self.isRestoring = false
        updatePowerAssertion()

        if startTicker {
            startClock()
        }
    }

    deinit {
        ticker?.invalidate()
        powerAssertion.endKeepingDisplayAwake()
    }

    var currentTask: FocusTask? {
        tasks.first { $0.isCurrent && !$0.isCompleted }
    }

    var displayTime: String {
        if mode == .stopwatch {
            return format(seconds: elapsedSeconds, showsMilliseconds: settings.showMilliseconds)
        }
        return format(seconds: remainingSeconds, showsMilliseconds: settings.showMilliseconds)
    }

    var progress: Double {
        guard plannedDuration > 0 else { return 0 }
        if mode == .stopwatch {
            let cycle = max(1, TimeInterval(settings.focusMinutes * 60))
            return min(1, elapsedSeconds.truncatingRemainder(dividingBy: cycle) / cycle)
        }
        return min(1, max(0, elapsedSeconds / plannedDuration))
    }

    var expectedEndText: String {
        guard mode != .stopwatch else { return "自由计时中" }
        let end = isRunning ? Date().addingTimeInterval(remainingSeconds) : Date().addingTimeInterval(remainingSeconds)
        return "预计 \(Formatters.time.string(from: end)) 完成"
    }

    var todayPomodoros: Int {
        StatisticsEngine.pomodoros(on: Date(), sessions: sessions)
    }

    var todayFocusSeconds: TimeInterval {
        StatisticsEngine.focusSeconds(on: Date(), sessions: sessions)
    }

    var todayGoalProgress: Double {
        let byPomodoro = Double(todayPomodoros) / Double(max(1, settings.dailyGoalPomodoros))
        let byMinutes = (todayFocusSeconds / 60) / Double(max(1, settings.dailyGoalMinutes))
        return min(1, max(byPomodoro, byMinutes))
    }

    var weekSummaries: [DaySummary] {
        StatisticsEngine.summaries(days: 7, sessions: sessions)
    }

    var heatmapSummaries: [DaySummary] {
        StatisticsEngine.summaries(days: 30, sessions: sessions)
    }

    var categorySummaries: [(String, TimeInterval)] {
        StatisticsEngine.categorySeconds(sessions: sessions)
    }

    var streakDays: Int {
        StatisticsEngine.streakDays(
            sessions: sessions,
            goalPomodoros: settings.dailyGoalPomodoros,
            goalMinutes: settings.dailyGoalMinutes
        )
    }

    var bestFocusHourText: String {
        guard let hour = StatisticsEngine.bestFocusHour(sessions: sessions) else {
            return "暂无"
        }
        return "\(String(format: "%02d", hour)):00"
    }

    var achievements: [Achievement] {
        let completedSessions = StatisticsEngine.completedFocusSessions(sessions)
        let completed = completedSessions.count
        let totalMinutes = Int(completedSessions.reduce(0) { $0 + $1.actualDuration } / 60)
        let hours = totalMinutes / 60
        let weekPomodoros = weekSummaries.reduce(0) { $0 + $1.completedPomodoros }
        let bestDayPomodoros = bestDayCount(from: completedSessions)
        let activeDays = Set(completedSessions.map { $0.endTime.startOfDay }).count
        let uniqueTasks = Set(completedSessions.compactMap(\.taskId)).count
        let completedTasks = tasks.filter(\.isCompleted).count
        let tagCount = Set(completedSessions.flatMap(\.tags).filter { !$0.isEmpty }).count
        let customDefaultTasks = tasks.filter { $0.defaultFocusMinutes != nil }.count
        let deepBlocks = completedSessions.filter { $0.actualDuration >= 45 * 60 }.count
        let earlyBlocks = completedSessions.filter { session in
            let hour = Calendar.app.component(.hour, from: session.startTime)
            return (5..<9).contains(hour)
        }.count
        let nightBlocks = completedSessions.filter { session in
            let hour = Calendar.app.component(.hour, from: session.startTime)
            return hour >= 21 || hour <= 1
        }.count
        let reviewedBlocks = completedSessions.filter { session in
            session.focusScore != nil || !session.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }.count
        let perfectScoreBlocks = completedSessions.filter { ($0.focusScore ?? 0) >= 5 }.count

        return [
            achievement(id: "first-bite", title: "第一口番茄", subtitle: "完成第 1 个完整专注", current: completed, target: 1, unit: " 个", symbolName: "sparkle", accentName: "red"),
            achievement(id: "tiny-flame", title: "十连小火苗", subtitle: "累计完成 10 个番茄", current: completed, target: 10, unit: " 个", symbolName: "flame", accentName: "orange"),
            achievement(id: "tomato-basket", title: "番茄小篮子", subtitle: "累计完成 25 个番茄", current: completed, target: 25, unit: " 个", symbolName: "basket", accentName: "red"),
            achievement(id: "half-hundred", title: "半百红星", subtitle: "累计完成 50 个番茄", current: completed, target: 50, unit: " 个", symbolName: "star.fill", accentName: "orange"),
            achievement(id: "tomato-manor", title: "百番茄庄园", subtitle: "累计完成 100 个番茄", current: completed, target: 100, unit: " 个", symbolName: "house.and.flag", accentName: "green"),
            achievement(id: "ripe-clocktower", title: "熟成钟楼", subtitle: "累计完成 300 个番茄", current: completed, target: 300, unit: " 个", symbolName: "building.columns", accentName: "blue"),
            achievement(id: "tomato-constellation", title: "番茄星图", subtitle: "累计完成 1000 个番茄", current: completed, target: 1000, unit: " 个", symbolName: "sparkles", accentName: "purple"),
            achievement(id: "first-hour", title: "一小时开光", subtitle: "累计专注 60 分钟", current: totalMinutes, target: 60, unit: " 分钟", symbolName: "clock.badge.checkmark", accentName: "blue"),
            achievement(id: "ten-hour-clock", title: "十小时铸钟", subtitle: "累计专注 10 小时", current: hours, target: 10, unit: " 小时", symbolName: "hammer", accentName: "orange"),
            achievement(id: "hundred-hour-tower", title: "百小时钟塔", subtitle: "累计专注 100 小时", current: hours, target: 100, unit: " 小时", symbolName: "clock.fill", accentName: "purple"),
            achievement(id: "today-goal", title: "今日八颗红", subtitle: "当天达成番茄目标", current: todayPomodoros, target: settings.dailyGoalPomodoros, unit: " 个", symbolName: "checkmark.seal", accentName: "green"),
            achievement(id: "week-skillet", title: "本周热锅", subtitle: "近 7 天完成 20 个番茄", current: weekPomodoros, target: 20, unit: " 个", symbolName: "calendar.badge.clock", accentName: "red"),
            achievement(id: "one-day-feast", title: "完美番茄日", subtitle: "单日完成 8 个番茄", current: bestDayPomodoros, target: 8, unit: " 个", symbolName: "sun.max", accentName: "orange"),
            achievement(id: "three-day-wick", title: "三日不熄", subtitle: "连续 3 天达标", current: streakDays, target: 3, unit: " 天", symbolName: "flame.circle", accentName: "red"),
            achievement(id: "seven-day-echo", title: "七日回响", subtitle: "连续 7 天达标", current: streakDays, target: 7, unit: " 天", symbolName: "waveform.path.ecg", accentName: "blue"),
            achievement(id: "moon-line", title: "月光连线", subtitle: "连续 30 天达标", current: streakDays, target: 30, unit: " 天", symbolName: "moon.stars", accentName: "purple"),
            achievement(id: "active-days", title: "日历开花", subtitle: "累计 14 天留下专注记录", current: activeDays, target: 14, unit: " 天", symbolName: "calendar", accentName: "green"),
            achievement(id: "deep-dive", title: "深潜 45", subtitle: "完成 5 次 45 分钟以上深度专注", current: deepBlocks, target: 5, unit: " 次", symbolName: "drop.fill", accentName: "blue"),
            achievement(id: "morning-ignition", title: "晨间点火", subtitle: "清晨完成 5 次专注", current: earlyBlocks, target: 5, unit: " 次", symbolName: "sunrise", accentName: "orange"),
            achievement(id: "night-closer", title: "夜色收官", subtitle: "夜间完成 5 次专注", current: nightBlocks, target: 5, unit: " 次", symbolName: "moon.zzz", accentName: "purple"),
            achievement(id: "task-sniper", title: "任务狙击手", subtitle: "为 5 个不同任务完成专注", current: uniqueTasks, target: 5, unit: " 项", symbolName: "scope", accentName: "blue"),
            achievement(id: "done-stamp", title: "收尾盖章员", subtitle: "移入已完成 5 个任务", current: completedTasks, target: 5, unit: " 项", symbolName: "checkmark.rectangle.stack", accentName: "green"),
            achievement(id: "tag-collector", title: "标签收藏家", subtitle: "使用 5 个不同标签完成专注", current: tagCount, target: 5, unit: " 类", symbolName: "tag", accentName: "purple"),
            achievement(id: "custom-crafter", title: "时长调香师", subtitle: "为 3 个任务设置专属默认时长", current: customDefaultTasks, target: 3, unit: " 项", symbolName: "slider.horizontal.3", accentName: "blue"),
            achievement(id: "reviewer", title: "复盘炼金术", subtitle: "完成 10 次专注复盘", current: reviewedBlocks, target: 10, unit: " 次", symbolName: "wand.and.stars", accentName: "orange"),
            achievement(id: "perfect-score", title: "满分手感", subtitle: "获得 5 次满分专注评分", current: perfectScoreBlocks, target: 5, unit: " 次", symbolName: "hand.thumbsup", accentName: "green"),
            achievement(id: "template-keeper", title: "时间配方师", subtitle: "保存 6 组时间模板", current: templates.count, target: 6, unit: " 组", symbolName: "rectangle.stack.badge.plus", accentName: "red")
        ]
    }

    private func achievement(
        id: String,
        title: String,
        subtitle: String,
        current: Int,
        target: Int,
        unit: String,
        symbolName: String,
        accentName: String
    ) -> Achievement {
        let safeTarget = max(1, target)
        return Achievement(
            id: id,
            title: title,
            subtitle: subtitle,
            isUnlocked: current >= safeTarget,
            symbolName: symbolName,
            accentName: accentName,
            progress: min(1, Double(max(0, current)) / Double(safeTarget)),
            progressText: "\(current)/\(safeTarget)\(unit)"
        )
    }

    private func bestDayCount(from sessions: [FocusSession]) -> Int {
        var buckets: [Date: Int] = [:]
        for session in sessions {
            buckets[session.endTime.startOfDay, default: 0] += 1
        }
        return buckets.values.max() ?? 0
    }

    var statusBarTitle: String {
        let prefix: String
        if isRunning {
            prefix = mode == .focus ? "🍅" : "☕️"
        } else if isPaused {
            prefix = "⏸"
        } else {
            prefix = "◷"
        }
        return "\(prefix) \(displayTime)"
    }

    func toggleStartPause() {
        isRunning ? pause() : start()
    }

    func start() {
        guard !isRunning else { return }
        pendingFocusReview = false

        if mode != .stopwatch, remainingSeconds <= 0 {
            resetTimer(recordAbandon: false)
        }

        let now = Date()
        isRunning = true
        isPaused = false
        oneMinuteReminderSent = remainingSeconds <= 60
        currentRunStartedAt = mode == .stopwatch ? now.addingTimeInterval(-elapsedSeconds) : now

        if mode == .focus, currentSessionStartedAt == nil {
            currentSessionStartedAt = now
            currentSessionTaskId = currentTask?.id
            currentSessionTaskTitle = currentTask?.title ?? "未命名专注"
            currentSessionTags = currentTask?.tags ?? []
        }

        if mode == .stopwatch {
            elapsedSeconds = max(0, elapsedSeconds)
        } else {
            plannedDuration = max(1, plannedDuration)
            remainingSeconds = max(1, remainingSeconds)
        }

        if mode != .stopwatch {
            let endDate = now.addingTimeInterval(remainingSeconds)
            currentRunStartedAt = now
            setEndDate(endDate)
        }

        updateAmbientAudioForCurrentState()

        persist()
    }

    func pause() {
        guard isRunning else { return }
        updateElapsedAndRemaining()
        isRunning = false
        isPaused = true
        audio.stop()
        persist()
    }

    func resetTimer(recordAbandon: Bool = true) {
        if recordAbandon, mode == .focus, hasMeaningfulFocusProgress {
            recordCurrentFocus(status: .abandoned, score: nil, note: "用户重置")
        }
        isRunning = false
        isPaused = false
        pendingFocusReview = false
        currentRunStartedAt = nil
        countdownEndDate = nil
        currentSessionStartedAt = nil
        currentSessionTaskId = nil
        currentSessionTaskTitle = ""
        currentSessionTags = []
        oneMinuteReminderSent = false
        plannedDuration = duration(for: mode)
        remainingSeconds = plannedDuration
        elapsedSeconds = 0
        audio.stop()
        persist()
    }

    func skipStage() {
        updateElapsedAndRemaining()
        let previousMode = mode
        if previousMode == .focus, hasMeaningfulFocusProgress {
            recordCurrentFocus(status: .interrupted, score: nil, note: "用户跳过")
        }
        isRunning = false
        isPaused = false
        pendingFocusReview = false
        audio.stop()
        transitionAfterStage(completedMode: previousMode, autoStartOverride: false)
    }

    func selectMode(_ newMode: TimerMode) {
        guard newMode != mode || isRunning || isPaused else { return }
        if mode == .focus, hasMeaningfulFocusProgress {
            recordCurrentFocus(status: .interrupted, score: nil, note: "切换模式")
        }
        isRunning = false
        isPaused = false
        pendingFocusReview = false
        audio.stop()
        configureMode(newMode)
        persist()
    }

    func extendFocus(by minutes: Int) {
        guard minutes > 0 else { return }
        let shouldResumeAfterReview = pendingFocusReview && !isRunning
        let extra = TimeInterval(minutes * 60)
        pendingFocusReview = false
        remainingSeconds += extra
        plannedDuration += extra
        if isRunning {
            setEndDate(Date().addingTimeInterval(remainingSeconds))
        }
        if shouldResumeAfterReview {
            start()
            return
        }
        persist()
    }

    func completePendingFocus(score: Int?, note: String) {
        guard pendingFocusReview else { return }
        recordCurrentFocus(status: .completed, score: score, note: note)
        pendingFocusReview = false
        transitionAfterStage(completedMode: .focus, autoStartOverride: settings.autoStartBreak)
    }

    func abandonPendingFocus(note: String) {
        guard pendingFocusReview else { return }
        recordCurrentFocus(status: .abandoned, score: nil, note: note)
        pendingFocusReview = false
        transitionAfterStage(completedMode: .focus, autoStartOverride: false)
    }

    func applyTemplate(_ template: FocusTemplate) {
        settings.focusMinutes = template.focusMinutes
        settings.shortBreakMinutes = template.shortBreakMinutes
        settings.longBreakMinutes = template.longBreakMinutes
        if !isRunning {
            configureMode(.focus)
        }
        lastExportMessage = "已应用模板：\(template.name)"
    }

    func saveCurrentTemplate(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        templates.append(FocusTemplate(
            name: trimmed,
            focusMinutes: settings.focusMinutes,
            shortBreakMinutes: settings.shortBreakMinutes,
            longBreakMinutes: settings.longBreakMinutes,
            accentName: "custom"
        ))
    }

    func addTask(
        title: String,
        note: String = "",
        priority: Priority = .medium,
        tags: [String] = [],
        estimatedPomodoros: Int = 1,
        defaultFocusMinutes: Int? = nil,
        isInbox: Bool = true,
        plannedForToday: Bool = true,
        makeCurrent: Bool? = nil
    ) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let shouldBecomeCurrent = makeCurrent ?? (currentTask == nil)
        var normalizedTags = tags.normalizedTags
        if isInbox, !normalizedTags.contains("Inbox") {
            normalizedTags.append("Inbox")
        }
        let task = FocusTask(
            title: trimmed,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            priority: priority,
            tags: normalizedTags,
            estimatedPomodoros: max(1, min(24, estimatedPomodoros)),
            defaultFocusMinutes: clampedFocusMinutes(defaultFocusMinutes),
            isCurrent: shouldBecomeCurrent,
            isInbox: isInbox,
            plannedForToday: plannedForToday,
            order: (tasks.map(\.order).max() ?? -1) + 1
        )
        if shouldBecomeCurrent {
            tasks = tasks.map { existing in
                var copy = existing
                copy.isCurrent = false
                return copy
            }
        }
        tasks.append(task)
        if shouldBecomeCurrent {
            refreshFocusDurationForCurrentTaskIfIdle()
        }
    }

    func updateTask(_ task: FocusTask) {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        let focusTaskLocked = mode == .focus && (isRunning || isPaused)
        let lockedCurrentTaskId = focusTaskLocked ? currentTask?.id : nil
        var edited = task
        edited.title = edited.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if edited.title.isEmpty {
            edited.title = tasks[index].title
        }
        edited.tags = edited.tags.normalizedTags
        edited.estimatedPomodoros = max(1, min(24, edited.estimatedPomodoros))
        edited.defaultFocusMinutes = clampedFocusMinutes(edited.defaultFocusMinutes)
        if edited.isCompleted {
            edited.isCurrent = false
        }
        if let lockedCurrentTaskId {
            edited.isCurrent = edited.id == lockedCurrentTaskId
        }
        if edited.isCurrent {
            for i in tasks.indices {
                tasks[i].isCurrent = tasks[i].id == edited.id
            }
        }
        tasks[index] = edited
        if let lockedCurrentTaskId, tasks.contains(where: { $0.id == lockedCurrentTaskId && !$0.isCompleted }) {
            for i in tasks.indices {
                tasks[i].isCurrent = tasks[i].id == lockedCurrentTaskId
            }
        }
        ensureSingleCurrentTask()
        if edited.isCurrent {
            refreshFocusDurationForCurrentTaskIfIdle()
        }
    }

    func setCurrentTask(_ task: FocusTask) {
        guard !settings.lockTaskDuringFocus || !isRunning || mode != .focus else {
            appNotice = "当前专注已锁定任务，暂停或结束后再切换。"
            return
        }
        for index in tasks.indices {
            tasks[index].isCurrent = tasks[index].id == task.id
        }
        refreshFocusDurationForCurrentTaskIfIdle()
    }

    func beginFocus(for task: FocusTask) {
        guard !task.isCompleted else { return }
        if isPaused, mode == .focus, currentTask?.id == task.id {
            start()
            return
        }

        guard !isRunning else {
            if mode == .focus, currentTask?.id == task.id {
                return
            }
            appNotice = "请先暂停或结束当前计时，再进行新的任务专注。"
            return
        }

        if isPaused, mode == .focus, hasMeaningfulFocusProgress {
            recordCurrentFocus(status: .interrupted, score: nil, note: "切换任务")
        }
        isPaused = false

        for index in tasks.indices {
            tasks[index].isCurrent = tasks[index].id == task.id
        }
        configureMode(.focus)
        start()
    }

    func toggleTaskCompletion(_ task: FocusTask) {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        if tasks[index].isCurrent, mode == .focus, (isRunning || isPaused) {
            appNotice = "请先结束或重置当前专注，再将该任务移入已完成。"
            return
        }
        tasks[index].isCompleted.toggle()
        tasks[index].completedAt = tasks[index].isCompleted ? Date() : nil
        if tasks[index].isCompleted, tasks[index].isCurrent {
            tasks[index].isCurrent = false
            if let next = tasks.firstIndex(where: { !$0.isCompleted }) {
                tasks[next].isCurrent = true
            }
            refreshFocusDurationForCurrentTaskIfIdle()
        }
    }

    func deleteTask(_ task: FocusTask) {
        if task.isCurrent, mode == .focus, (isRunning || isPaused) {
            appNotice = "请先结束或重置当前专注，再删除该专注。"
            return
        }
        let wasCurrent = task.isCurrent
        tasks.removeAll { $0.id == task.id }
        if wasCurrent, let next = tasks.firstIndex(where: { !$0.isCompleted }) {
            tasks[next].isCurrent = true
        }
        reorderTasks()
        if wasCurrent {
            refreshFocusDurationForCurrentTaskIfIdle()
        }
    }

    func moveTask(from offsets: IndexSet, to destination: Int, visibleTasks: [FocusTask]) {
        var orderedVisible = visibleTasks
        orderedVisible.move(fromOffsets: offsets, toOffset: destination)
        for (visibleIndex, task) in orderedVisible.enumerated() {
            if let realIndex = tasks.firstIndex(where: { $0.id == task.id }) {
                tasks[realIndex].order = visibleIndex
            }
        }
        tasks.sort { $0.order < $1.order }
        reorderTasks()
    }

    func todayCompletedCount(for task: FocusTask) -> Int {
        completedSessions(for: task)
            .filter { $0.endTime.isSameDay(as: Date()) }
            .count
    }

    func historyCompletedCount(for task: FocusTask) -> Int {
        max(completedSessions(for: task).count, task.completedPomodoros)
    }

    func requestNotificationPermission() {
        notifications.requestAuthorization()
    }

    func exportCSV() {
        do {
            let file = try persistence.exportSessionsCSV(sessions)
            lastExportMessage = "CSV 已导出：\(file.path)"
        } catch {
            lastExportMessage = "CSV 导出失败：\(error.localizedDescription)"
        }
    }

    func exportJSON() {
        do {
            let file = try persistence.exportSessionsJSON(sessions)
            lastExportMessage = "JSON 已导出：\(file.path)"
        } catch {
            lastExportMessage = "JSON 导出失败：\(error.localizedDescription)"
        }
    }

    func seedDemoSessionForTesting() {
        let now = Date()
        let task = currentTask
        sessions.append(FocusSession(
            taskId: task?.id,
            taskTitle: task?.title ?? "演示专注",
            mode: .focus,
            startTime: now.addingTimeInterval(-1_500),
            endTime: now,
            plannedDuration: 1_500,
            actualDuration: 1_500,
            status: .completed,
            focusScore: 4,
            note: "演示记录",
            tags: task?.tags ?? ["演示"]
        ))
    }

    func closeAppNotice() {
        appNotice = nil
    }

    private func startClock() {
        ticker = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
    }

    private func tick() {
        rotateQuoteIfNeeded()
        guard isRunning else { return }
        updateElapsedAndRemaining()

        if mode != .stopwatch,
           plannedDuration > 61,
           remainingSeconds <= 60,
           !oneMinuteReminderSent,
           settings.enableNotifications {
            oneMinuteReminderSent = true
            notifications.sendOneMinuteReminder(mode: mode, quiet: isQuietHour)
        }

        if mode != .stopwatch, remainingSeconds <= 0 {
            finishCurrentStage()
        }
    }

    private func updateElapsedAndRemaining() {
        let now = Date()
        if mode == .stopwatch {
            guard let currentRunStartedAt else { return }
            elapsedSeconds = max(0, now.timeIntervalSince(currentRunStartedAt))
            remainingSeconds = elapsedSeconds
            return
        }

        guard let endDate = countdownEndDate else { return }
        remainingSeconds = max(0, endDate.timeIntervalSince(now))
        elapsedSeconds = min(plannedDuration, max(0, plannedDuration - remainingSeconds))
    }

    private func finishCurrentStage() {
        updateElapsedAndRemaining()
        isRunning = false
        isPaused = false
        remainingSeconds = 0
        audio.stop()

        if settings.enableNotifications {
            notifications.sendStageFinished(mode: mode, taskTitle: currentSessionTaskTitle, quiet: isQuietHour)
        }

        let completedMode = mode
        if mode == .focus {
            if settings.askOnFocusEnd {
                pendingFocusReview = true
                persist()
                return
            }
            recordCurrentFocus(status: .completed, score: nil, note: "")
        }

        transitionAfterStage(
            completedMode: completedMode,
            autoStartOverride: completedMode == .focus ? settings.autoStartBreak : settings.autoStartFocus
        )
    }

    private func setEndDate(_ date: Date) {
        countdownEndDate = date
    }

    private func recordCurrentFocus(status: SessionStatus, score: Int?, note: String) {
        let now = Date()
        let startedAt = currentSessionStartedAt ?? now.addingTimeInterval(-elapsedSeconds)
        let actual = status == .completed ? plannedDuration : max(0, min(plannedDuration, elapsedSeconds))
        let taskId = currentSessionTaskId ?? currentTask?.id
        let taskTitle = currentSessionTaskTitle.isEmpty ? (currentTask?.title ?? "未命名专注") : currentSessionTaskTitle
        let tags = currentSessionTags.isEmpty ? (currentTask?.tags ?? []) : currentSessionTags
        let session = FocusSession(
            taskId: taskId,
            taskTitle: taskTitle,
            mode: .focus,
            startTime: startedAt,
            endTime: now,
            plannedDuration: plannedDuration,
            actualDuration: actual,
            status: status,
            focusScore: score,
            note: note,
            tags: tags
        )
        sessions.append(session)

        if status == .completed, actual >= TimeInterval(settings.minimumValidFocusMinutes * 60) {
            completedFocusRounds += 1
            if let taskId, let index = tasks.firstIndex(where: { $0.id == taskId }) {
                tasks[index].completedPomodoros += 1
            }
        }

        currentSessionStartedAt = nil
        currentSessionTaskId = nil
        currentSessionTaskTitle = ""
        currentSessionTags = []
    }

    private var hasMeaningfulFocusProgress: Bool {
        mode == .focus && (elapsedSeconds >= 10 || (plannedDuration - remainingSeconds) >= 10)
    }

    private func completedSessions(for task: FocusTask) -> [FocusSession] {
        sessions.filter { session in
            session.mode == .focus
                && session.status == .completed
                && (session.taskId == task.id || (session.taskId == nil && session.taskTitle == task.title))
        }
    }

    private func transitionAfterStage(completedMode: TimerMode, autoStartOverride: Bool) {
        let next = nextMode(after: completedMode)
        configureMode(next)
        persist()
        if autoStartOverride {
            start()
        }
    }

    private func nextMode(after completedMode: TimerMode) -> TimerMode {
        switch completedMode {
        case .focus, .custom, .stopwatch:
            return completedFocusRounds > 0 && completedFocusRounds % settings.longBreakInterval == 0 ? .longBreak : .shortBreak
        case .shortBreak, .longBreak:
            return .focus
        }
    }

    private func configureMode(_ newMode: TimerMode) {
        mode = newMode
        isRunning = false
        isPaused = false
        currentRunStartedAt = nil
        countdownEndDate = nil
        currentSessionStartedAt = nil
        currentSessionTaskId = nil
        currentSessionTaskTitle = ""
        currentSessionTags = []
        plannedDuration = duration(for: newMode)
        remainingSeconds = plannedDuration
        elapsedSeconds = 0
        oneMinuteReminderSent = false
        let pool = quotePool(for: newMode)
        if let randomIndex = pool.indices.randomElement() {
            quoteIndex = randomIndex
            currentQuote = pool[randomIndex]
        }
        lastQuoteUpdate = Date()
    }

    private func duration(for mode: TimerMode) -> TimeInterval {
        switch mode {
        case .focus:
            return TimeInterval((currentTask?.defaultFocusMinutes ?? settings.focusMinutes) * 60)
        case .shortBreak:
            return TimeInterval(settings.shortBreakMinutes * 60)
        case .longBreak:
            return TimeInterval(settings.longBreakMinutes * 60)
        case .custom:
            return TimeInterval(settings.customMinutes * 60)
        case .stopwatch:
            return TimeInterval(settings.focusMinutes * 60)
        }
    }

    private func settingsDidChange(from oldValue: UserSettings) {
        guard !isRestoring else { return }
        if !isRunning, !isPaused, oldValue.focusMinutes != settings.focusMinutes || oldValue.shortBreakMinutes != settings.shortBreakMinutes || oldValue.longBreakMinutes != settings.longBreakMinutes || oldValue.customMinutes != settings.customMinutes {
            plannedDuration = duration(for: mode)
            remainingSeconds = mode == .stopwatch ? elapsedSeconds : plannedDuration
            elapsedSeconds = mode == .stopwatch ? elapsedSeconds : 0
        }

        if oldValue.soundVolume != settings.soundVolume {
            audio.updateVolume(settings.soundVolume)
        }

        if oldValue.soundPreset != settings.soundPreset || oldValue.continueSoundOnBreak != settings.continueSoundOnBreak {
            updateAmbientAudioForCurrentState()
        }

        if oldValue.enableNotifications == false, settings.enableNotifications {
            notifications.requestAuthorization()
        }
        updatePowerAssertion()
        persist()
    }

    private func clampedFocusMinutes(_ minutes: Int?) -> Int? {
        guard let minutes else { return nil }
        return max(1, min(180, minutes))
    }

    private func refreshFocusDurationForCurrentTaskIfIdle() {
        guard mode == .focus, !isRunning, !isPaused else { return }
        plannedDuration = duration(for: .focus)
        remainingSeconds = plannedDuration
        elapsedSeconds = 0
        persist()
    }

    private func updateAmbientAudioForCurrentState() {
        guard isRunning else {
            audio.stop()
            return
        }
        if mode == .focus {
            audio.play(settings.soundPreset, volume: settings.soundVolume)
        } else if settings.continueSoundOnBreak {
            audio.play(settings.soundPreset, volume: settings.soundVolume * 0.55)
        } else {
            audio.stop()
        }
    }

    private func updatePowerAssertion() {
        let shouldKeepDisplayAwake = isRunning && (settings.keepDisplayAwakeDuringTimer ?? true)
        powerAssertion.update(shouldKeepDisplayAwake: shouldKeepDisplayAwake)
    }

    private func rotateQuoteIfNeeded() {
        guard settings.enableFocusQuotes else { return }
        let now = Date()
        guard now.timeIntervalSince(lastQuoteUpdate) >= 30 else { return }
        let pool = quotePool(for: mode)
        guard !pool.isEmpty else { return }
        if pool.count > 1 {
            var nextIndex = pool.indices.randomElement() ?? ((quoteIndex + 1) % pool.count)
            if nextIndex == quoteIndex {
                nextIndex = (nextIndex + 1) % pool.count
            }
            quoteIndex = nextIndex
        } else {
            quoteIndex = 0
        }
        currentQuote = pool[quoteIndex]
        lastQuoteUpdate = now
    }

    private func quotePool(for mode: TimerMode) -> [String] {
        switch mode {
        case .focus, .custom, .stopwatch:
            return AppStore.focusQuotes
        case .shortBreak, .longBreak:
            return AppStore.breakQuotes
        }
    }

    private func ensureSingleCurrentTask() {
        var foundCurrent = false
        for index in tasks.indices {
            if tasks[index].isCurrent && !tasks[index].isCompleted {
                if foundCurrent {
                    tasks[index].isCurrent = false
                } else {
                    foundCurrent = true
                }
            }
        }
        if !foundCurrent, let index = tasks.firstIndex(where: { !$0.isCompleted }) {
            tasks[index].isCurrent = true
        }
    }

    private func reorderTasks() {
        tasks.sort { lhs, rhs in
            if lhs.isCompleted != rhs.isCompleted {
                return !lhs.isCompleted
            }
            return lhs.order < rhs.order
        }
        for index in tasks.indices {
            tasks[index].order = index
        }
    }

    private func restoreTimer(from snapshot: TimerSnapshot?) {
        guard let snapshot else {
            configureMode(.focus)
            return
        }

        plannedDuration = snapshot.plannedDuration
        completedFocusRounds = snapshot.completedFocusRounds
        currentSessionStartedAt = snapshot.startedAt
        currentSessionTaskId = snapshot.currentSessionTaskId
        currentSessionTaskTitle = snapshot.currentSessionTaskTitle
        currentSessionTags = snapshot.currentSessionTags

        if snapshot.mode == .stopwatch {
            mode = .stopwatch
            currentRunStartedAt = snapshot.isRunning ? (snapshot.startedAt ?? Date().addingTimeInterval(-snapshot.elapsedSeconds)) : nil
            elapsedSeconds = snapshot.isRunning ? Date().timeIntervalSince(currentRunStartedAt ?? Date()) : snapshot.elapsedSeconds
            remainingSeconds = elapsedSeconds
            return
        }

        mode = snapshot.mode
        if snapshot.isRunning, let endDate = snapshot.endDate {
            let remaining = endDate.timeIntervalSince(Date())
            if remaining <= 0 {
                remainingSeconds = 0
                elapsedSeconds = plannedDuration
                isRunning = false
                isPaused = false
                if snapshot.mode == .focus {
                    recordCurrentFocus(status: .completed, score: nil, note: "恢复时补记完成")
                }
                transitionAfterStage(
                    completedMode: snapshot.mode,
                    autoStartOverride: snapshot.mode == .focus ? settings.autoStartBreak : settings.autoStartFocus
                )
            } else {
                remainingSeconds = remaining
                elapsedSeconds = max(0, plannedDuration - remaining)
                countdownEndDate = endDate
                updateAmbientAudioForCurrentState()
            }
        } else {
            remainingSeconds = snapshot.remainingSeconds
            elapsedSeconds = snapshot.elapsedSeconds
            isRunning = false
            isPaused = snapshot.isPaused
        }
    }

    private func persist() {
        guard !isRestoring else { return }
        persistence.save(AppData(
            settings: settings,
            tasks: tasks,
            sessions: sessions,
            templates: templates,
            snapshot: makeSnapshot()
        ))
    }

    private func makeSnapshot() -> TimerSnapshot {
        let endDate: Date?
        if isRunning, mode != .stopwatch {
            endDate = countdownEndDate ?? Date().addingTimeInterval(remainingSeconds)
        } else {
            endDate = nil
        }
        return TimerSnapshot(
            mode: mode,
            isRunning: isRunning,
            isPaused: isPaused,
            startedAt: mode == .stopwatch ? currentRunStartedAt : currentSessionStartedAt,
            endDate: endDate,
            plannedDuration: plannedDuration,
            remainingSeconds: remainingSeconds,
            elapsedSeconds: elapsedSeconds,
            completedFocusRounds: completedFocusRounds,
            currentSessionTaskId: currentSessionTaskId,
            currentSessionTaskTitle: currentSessionTaskTitle,
            currentSessionTags: currentSessionTags
        )
    }

    private var isQuietHour: Bool {
        let hour = Calendar.app.component(.hour, from: Date())
        let start = settings.quietNightStartHour
        let end = settings.quietNightEndHour
        if start < end {
            return hour >= start && hour < end
        }
        return hour >= start || hour < end
    }

    private func format(seconds: TimeInterval, showsMilliseconds: Bool) -> String {
        let safe = max(0, seconds)
        let total = Int(safe)
        let minutes = total / 60
        let secs = total % 60
        if showsMilliseconds {
            let tenths = Int((safe - Double(total)) * 10)
            return String(format: "%02d:%02d.%01d", minutes, secs, tenths)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }

    private static let focusQuotes = [
        "保持节奏，比追求完美更重要。",
        "One clean minute can restart the whole day.",
        "把注意力放回眼前这一小块。",
        "你不需要赶，只需要持续。",
        "Deep work begins with a small promise.",
        "先完成，再优化。",
        "把噪音留在门外，把时间放在手里。",
        "Stay with the sentence in front of you.",
        "今天的稳定，会成为明天的轻松。",
        "少一点切换，多一点抵达。",
        "A focused hour is a generous gift to yourself.",
        "先坐稳，再向前。",
        "把复杂问题切成一个番茄。",
        "Your future self is watching kindly.",
        "现在这 25 分钟，只服务于一件事。",
        "Every return to focus counts.",
        "专注不是紧绷，是温柔地回来。",
        "Small progress is still progress.",
        "别急着判断，先把这一轮做完。",
        "Attention is a craft.",
        "把手机放远一点，把思路拉近一点。",
        "The page changes when you stay.",
        "一次只打开一个问题。",
        "Start narrow, finish clear.",
        "慢慢来，但不要停。",
        "Focus is choosing again.",
        "把今天过成有证据的一天。",
        "One task. One breath. One round.",
        "让计时器替你守住边界。",
        "You are allowed to be quietly excellent.",
        "做完这一轮，再和世界打招呼。",
        "Momentum likes humble beginnings.",
        "清晰来自持续接触。",
        "The work gets lighter when you begin.",
        "不需要状态完美，也可以开始。",
        "Stay. The shape will appear.",
        "把眼前这一步做扎实，后面的路会自己亮起来。",
        "今天不用赢过所有人，只要赢回注意力。",
        "Steady work turns pressure into proof.",
        "把任务放小，把执行放稳。",
        "此刻的专注，是给未来减负。",
        "Make the next action obvious.",
        "不要等灵感，先给它一个座位。",
        "一页一页推进，复杂会慢慢变清楚。",
        "Calm effort compounds.",
        "把最重要的事情放在最安静的位置。",
        "你正在训练一种稀缺能力：持续看向同一件事。",
        "Small promises kept become confidence.",
        "先把手放到工作上，状态会随后赶来。",
        "专注不是用力抓住，而是一次次温和地回来。",
        "Choose depth for this round.",
        "别让开头的阻力伪装成结论。",
        "清晰不是想出来的，是做出来的。",
        "Let attention become momentum.",
        "这轮只需要一个干净的推进。",
        "慢一点没关系，散掉才可惜。",
        "A good rhythm beats a heroic burst.",
        "把复杂留给系统，把现在留给行动。",
        "你可以安静地把事情做成。",
        "One focused block changes the texture of a day.",
        "把焦虑翻译成下一步。",
        "先交付一个版本，再雕刻它。",
        "Energy follows committed attention.",
        "这一刻不需要更多信息，只需要开始。",
        "把分心放到稍后，把行动放到现在。",
        "Deep work is built one return at a time.",
        "今天的每一次回来，都算数。",
        "做小一点，做真一点，做完一点。",
        "Clarity rewards contact.",
        "把时间花在会留下痕迹的地方。",
        "开始之后，阻力会比想象中小。",
        "Stay close to the work.",
        "一轮专注，不解决人生，只推进眼前。",
        "不要急着变快，先变稳定。",
        "Your attention is a lever.",
        "把这 25 分钟过成一块完整的时间。",
        "行动会替你筛掉很多噪音。",
        "Progress likes quiet repetition.",
        "先完成一个小闭环。",
        "此刻做对一件小事，今天就有了支点。",
        "Let the work be simple enough to enter.",
        "把注意力收回来，就是重新掌舵。",
        "稳定不是慢，是可持续地快。",
        "A finished round is a vote for yourself.",
        "让心慢下来，让手动起来。",
        "一次不切换，就是一次胜利。",
        "Good focus feels clean, not frantic.",
        "把最难的部分切到能开始的大小。",
        "专注是一种温柔的纪律。",
        "The next minute is enough.",
        "把成果留给最后，把开始留给现在。",
        "今天先不完美，今天先前进。",
        "Attention turns time into work.",
        "你不用证明自己很忙，只要证明事情在前进。",
        "把世界调低一点，把任务调清楚一点。",
        "Do the part that unlocks the rest.",
        "一段完整时间，会养出完整思路。",
        "现在选择专注，就是选择少一点后悔。"
    ]

    private static let breakQuotes = [
        "站起来，给眼睛一点远处。",
        "Rest is part of the method.",
        "喝水，伸展，慢慢回来。",
        "让肩膀松一点。",
        "A calm pause protects the next sprint.",
        "休息不是中断，是续航。",
        "看看窗外，让大脑换一口气。",
        "Breathe out the last round.",
        "不要把休息也变成任务。",
        "短暂停顿，会让下一轮更稳。",
        "The mind also needs room tone.",
        "把屏幕亮度调低一点。",
        "走两步，回来会更清楚。",
        "Pause with intention.",
        "放松下颌，松开眉心。",
        "Good work includes recovery.",
        "让刚才的思路沉一沉。",
        "A softer minute is still productive.",
        "不用立刻回应所有消息。",
        "休息时也对自己友好。",
        "Reset your breath, not your ambition.",
        "下一轮不需要现在开始担心。",
        "把注意力从屏幕上取下来。",
        "The next focus begins in this rest.",
        "小休息，长收益。",
        "Let the clock be gentle.",
        "你已经完成了一段。",
        "Recovery keeps promises sustainable.",
        "轻轻收束，再轻轻开始。",
        "Stillness has its own momentum.",
        "起身，倒水，回来。",
        "Give your eyes a horizon.",
        "把手离开键盘，让脑子轻轻换气。",
        "Rest now so focus can return cleanly.",
        "看远处十秒，给眼睛一点空间。",
        "暂停不是退后，是给下一步蓄力。",
        "Let the last round settle.",
        "喝一口水，松开肩膀。",
        "让身体先回来，思路会跟上。",
        "A small reset keeps the day kind.",
        "别把休息填满，留一点空白。",
        "把呼吸放慢，把下一轮放轻。",
        "Recovery is part of discipline.",
        "站起来，重新认识一下自己的坐姿。",
        "让眼睛离开屏幕，让注意力重新蓄水。",
        "The pause protects the pace.",
        "这一小段安静，是下一轮的燃料。",
        "不需要刷消息来证明休息。",
        "Step back without drifting away.",
        "放松手腕，松开眉心。",
        "休息时不赶路，也是在前进。",
        "Let your mind cool before it sharpens.",
        "短短几分钟，也可以恢复秩序。",
        "把刚才的努力收好，再开始下一段。",
        "Ease is not laziness; it is maintenance.",
        "去接一点自然光。",
        "让注意力有机会重新变亮。",
        "Pause cleanly, return clearly.",
        "别急着评价刚才，先恢复一下。",
        "伸展一下，给身体一个谢谢。",
        "A rested mind wastes less motion.",
        "休息是节奏的一部分，不是例外。",
        "让屏幕安静一会儿。",
        "The next round starts better when this break is real.",
        "轻轻停下，稳稳回来。"
    ]
}
