import Foundation

enum TimerMode: String, Codable, CaseIterable, Identifiable {
    case focus
    case shortBreak
    case longBreak
    case custom
    case stopwatch

    var id: String { rawValue }

    var title: String {
        switch self {
        case .focus: return "专注"
        case .shortBreak: return "短休息"
        case .longBreak: return "长休息"
        case .custom: return "自定义"
        case .stopwatch: return "正计时"
        }
    }

    var menuTitle: String {
        switch self {
        case .focus: return "专注中"
        case .shortBreak: return "短休息"
        case .longBreak: return "长休息"
        case .custom: return "自定义"
        case .stopwatch: return "自由计时"
        }
    }
}

enum SessionStatus: String, Codable, CaseIterable {
    case completed
    case abandoned
    case interrupted
}

enum Priority: String, Codable, CaseIterable, Identifiable {
    case high
    case medium
    case low

    var id: String { rawValue }

    var title: String {
        switch self {
        case .high: return "高"
        case .medium: return "中"
        case .low: return "低"
        }
    }
}

enum ThemeChoice: String, Codable, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }
}

enum BackgroundTheme: String, Codable, CaseIterable, Identifiable {
    case dawn
    case forest
    case ocean
    case night
    case paper

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dawn: return "晚霞云彩"
        case .forest: return "林间小径"
        case .ocean: return "海浪沙滩"
        case .night: return "星空夜景"
        case .paper: return "柔和纸感"
        }
    }
}

enum SoundPreset: String, Codable, CaseIterable, Identifiable {
    case none
    case rain
    case forest
    case cafe
    case waves
    case fireplace
    case breeze
    case keyboard

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "无"
        case .rain: return "雨声"
        case .forest: return "森林"
        case .cafe: return "咖啡馆"
        case .waves: return "海浪"
        case .fireplace: return "壁炉"
        case .breeze: return "微风"
        case .keyboard: return "键盘声"
        }
    }
}

struct FocusTask: Codable, Identifiable, Equatable {
    var id: UUID
    var title: String
    var note: String
    var priority: Priority
    var tags: [String]
    var estimatedPomodoros: Int
    var defaultFocusMinutes: Int?
    var completedPomodoros: Int
    var isCurrent: Bool
    var isCompleted: Bool
    var isInbox: Bool
    var plannedForToday: Bool
    var order: Int
    var createdAt: Date
    var completedAt: Date?

    init(
        id: UUID = UUID(),
        title: String,
        note: String = "",
        priority: Priority = .medium,
        tags: [String] = [],
        estimatedPomodoros: Int = 1,
        defaultFocusMinutes: Int? = nil,
        completedPomodoros: Int = 0,
        isCurrent: Bool = false,
        isCompleted: Bool = false,
        isInbox: Bool = false,
        plannedForToday: Bool = true,
        order: Int = 0,
        createdAt: Date = Date(),
        completedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.note = note
        self.priority = priority
        self.tags = tags
        self.estimatedPomodoros = estimatedPomodoros
        self.defaultFocusMinutes = defaultFocusMinutes
        self.completedPomodoros = completedPomodoros
        self.isCurrent = isCurrent
        self.isCompleted = isCompleted
        self.isInbox = isInbox
        self.plannedForToday = plannedForToday
        self.order = order
        self.createdAt = createdAt
        self.completedAt = completedAt
    }
}

struct FocusSession: Codable, Identifiable, Equatable {
    var id: UUID
    var taskId: UUID?
    var taskTitle: String
    var mode: TimerMode
    var startTime: Date
    var endTime: Date
    var plannedDuration: TimeInterval
    var actualDuration: TimeInterval
    var status: SessionStatus
    var focusScore: Int?
    var note: String
    var tags: [String]

    init(
        id: UUID = UUID(),
        taskId: UUID?,
        taskTitle: String,
        mode: TimerMode,
        startTime: Date,
        endTime: Date,
        plannedDuration: TimeInterval,
        actualDuration: TimeInterval,
        status: SessionStatus,
        focusScore: Int? = nil,
        note: String = "",
        tags: [String] = []
    ) {
        self.id = id
        self.taskId = taskId
        self.taskTitle = taskTitle
        self.mode = mode
        self.startTime = startTime
        self.endTime = endTime
        self.plannedDuration = plannedDuration
        self.actualDuration = actualDuration
        self.status = status
        self.focusScore = focusScore
        self.note = note
        self.tags = tags
    }
}

struct FocusTemplate: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var focusMinutes: Int
    var shortBreakMinutes: Int
    var longBreakMinutes: Int
    var accentName: String

    init(id: UUID = UUID(), name: String, focusMinutes: Int, shortBreakMinutes: Int, longBreakMinutes: Int, accentName: String) {
        self.id = id
        self.name = name
        self.focusMinutes = focusMinutes
        self.shortBreakMinutes = shortBreakMinutes
        self.longBreakMinutes = longBreakMinutes
        self.accentName = accentName
    }
}

struct UserSettings: Codable, Equatable {
    var focusMinutes: Int
    var shortBreakMinutes: Int
    var longBreakMinutes: Int
    var customMinutes: Int
    var longBreakInterval: Int
    var autoStartBreak: Bool
    var autoStartFocus: Bool
    var askOnFocusEnd: Bool
    var confirmBeforeReset: Bool
    var dailyGoalPomodoros: Int
    var dailyGoalMinutes: Int
    var minimumValidFocusMinutes: Int
    var soundPreset: SoundPreset
    var soundVolume: Double
    var continueSoundOnBreak: Bool
    var theme: ThemeChoice
    var backgroundTheme: BackgroundTheme
    var backgroundOpacity: Double
    var showMilliseconds: Bool
    var enableNotifications: Bool
    var enableFocusQuotes: Bool
    var keepDisplayAwakeDuringTimer: Bool?
    var lowMotion: Bool
    var minimalistMode: Bool
    var lockTaskDuringFocus: Bool
    var quietNightStartHour: Int
    var quietNightEndHour: Int

    static let standard = UserSettings(
        focusMinutes: 25,
        shortBreakMinutes: 5,
        longBreakMinutes: 15,
        customMinutes: 20,
        longBreakInterval: 4,
        autoStartBreak: true,
        autoStartFocus: false,
        askOnFocusEnd: false,
        confirmBeforeReset: true,
        dailyGoalPomodoros: 8,
        dailyGoalMinutes: 180,
        minimumValidFocusMinutes: 1,
        soundPreset: .rain,
        soundVolume: 0.28,
        continueSoundOnBreak: false,
        theme: .system,
        backgroundTheme: .dawn,
        backgroundOpacity: 0.34,
        showMilliseconds: false,
        enableNotifications: true,
        enableFocusQuotes: true,
        keepDisplayAwakeDuringTimer: true,
        lowMotion: false,
        minimalistMode: false,
        lockTaskDuringFocus: true,
        quietNightStartHour: 22,
        quietNightEndHour: 7
    )
}

struct TimerSnapshot: Codable, Equatable {
    var mode: TimerMode
    var isRunning: Bool
    var isPaused: Bool
    var startedAt: Date?
    var endDate: Date?
    var plannedDuration: TimeInterval
    var remainingSeconds: TimeInterval
    var elapsedSeconds: TimeInterval
    var completedFocusRounds: Int
    var currentSessionTaskId: UUID?
    var currentSessionTaskTitle: String
    var currentSessionTags: [String]
}

struct AppData: Codable, Equatable {
    var settings: UserSettings
    var tasks: [FocusTask]
    var sessions: [FocusSession]
    var templates: [FocusTemplate]
    var snapshot: TimerSnapshot?

    static let empty = AppData(
        settings: .standard,
        tasks: [
            FocusTask(title: "完成重点写作", note: "先列提纲，再进入一轮深度专注", priority: .high, tags: ["写作", "深度工作"], estimatedPomodoros: 4, defaultFocusMinutes: 45, isCurrent: true, order: 0),
            FocusTask(title: "复习核心知识", priority: .medium, tags: ["学习"], estimatedPomodoros: 3, defaultFocusMinutes: 30, order: 1),
            FocusTask(title: "整理阅读笔记", priority: .low, tags: ["归档"], estimatedPomodoros: 1, defaultFocusMinutes: 20, isInbox: true, plannedForToday: false, order: 2)
        ],
        sessions: [],
        templates: [
            FocusTemplate(name: "经典番茄", focusMinutes: 25, shortBreakMinutes: 5, longBreakMinutes: 15, accentName: "tomato"),
            FocusTemplate(name: "深度专注", focusMinutes: 50, shortBreakMinutes: 10, longBreakMinutes: 20, accentName: "blue"),
            FocusTemplate(name: "快速启动", focusMinutes: 15, shortBreakMinutes: 3, longBreakMinutes: 12, accentName: "green"),
            FocusTemplate(name: "论文写作", focusMinutes: 45, shortBreakMinutes: 8, longBreakMinutes: 20, accentName: "purple")
        ],
        snapshot: nil
    )
}

struct DaySummary: Identifiable, Equatable {
    var id: Date { day }
    var day: Date
    var focusSeconds: TimeInterval
    var completedPomodoros: Int
}

struct Achievement: Identifiable, Equatable {
    var id: String
    var title: String
    var subtitle: String
    var isUnlocked: Bool
    var symbolName: String = "seal"
    var accentName: String = "orange"
    var progress: Double = 0
    var progressText: String = ""
}
