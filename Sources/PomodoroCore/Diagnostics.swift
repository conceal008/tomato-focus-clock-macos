import Foundation

public enum PomodoroDiagnostics {
    public static func runAll() throws -> [String] {
        try checkStatisticsCountCompletedFocusOnly()
        try checkCategoryStatisticsSplitTimeAcrossTags()
        try checkStreakGoal()
        try checkAppDataRoundTrip()
        return [
            "统计聚合：通过",
            "分类统计：通过",
            "连续达标：通过",
            "JSON 编解码：通过"
        ]
    }

    private static func checkStatisticsCountCompletedFocusOnly() throws {
        let day = fixedDate(year: 2026, month: 5, day: 16, hour: 10)
        let sessions = [
            makeSession(day: day, minutes: 25, status: .completed, tags: ["学习"]),
            makeSession(day: day, minutes: 10, status: .interrupted, tags: ["学习"]),
            makeSession(day: day, minutes: 5, mode: .shortBreak, status: .completed, tags: ["休息"])
        ]

        try expect(StatisticsEngine.pomodoros(on: day, sessions: sessions) == 1, "番茄数统计错误")
        try expect(Int(StatisticsEngine.focusSeconds(on: day, sessions: sessions) / 60) == 25, "专注分钟统计错误")
    }

    private static func checkCategoryStatisticsSplitTimeAcrossTags() throws {
        let day = fixedDate(year: 2026, month: 5, day: 16, hour: 11)
        let sessions = [
            makeSession(day: day, minutes: 30, status: .completed, tags: ["写作", "课程"]),
            makeSession(day: day, minutes: 20, status: .completed, tags: ["写作"])
        ]
        let categories = Dictionary(uniqueKeysWithValues: StatisticsEngine.categorySeconds(sessions: sessions))
        try expect(Int((categories["写作"] ?? 0) / 60) == 35, "写作分类统计错误")
        try expect(Int((categories["课程"] ?? 0) / 60) == 15, "课程分类统计错误")
    }

    private static func checkStreakGoal() throws {
        let today = fixedDate(year: 2026, month: 5, day: 16, hour: 9)
        let yesterday = Calendar.app.date(byAdding: .day, value: -1, to: today)!
        let twoDaysAgo = Calendar.app.date(byAdding: .day, value: -2, to: today)!
        let sessions = [
            makeSession(day: today, minutes: 25, status: .completed, tags: ["学习"]),
            makeSession(day: yesterday, minutes: 60, status: .completed, tags: ["学习"]),
            makeSession(day: twoDaysAgo, minutes: 10, status: .completed, tags: ["学习"])
        ]

        try expect(StatisticsEngine.streakDays(sessions: sessions, goalPomodoros: 1, goalMinutes: 50, today: today) == 3, "连续达标应为 3 天")
        try expect(StatisticsEngine.streakDays(sessions: sessions, goalPomodoros: 2, goalMinutes: 50, today: today) == 0, "未达标时连续天数应为 0")
    }

    private static func checkAppDataRoundTrip() throws {
        let data = AppData.empty
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let encoded = try encoder.encode(data)
        let decoded = try decoder.decode(AppData.self, from: encoded)

        try expect(decoded.settings.focusMinutes == 25, "设置编解码错误")
        try expect(decoded.tasks.first?.title == "完成重点写作", "任务编解码错误")
        try expect(decoded.templates.count == data.templates.count, "模板编解码错误")
    }

    private static func makeSession(
        day: Date,
        minutes: Int,
        mode: TimerMode = .focus,
        status: SessionStatus,
        tags: [String]
    ) -> FocusSession {
        FocusSession(
            taskId: UUID(),
            taskTitle: "测试任务",
            mode: mode,
            startTime: day,
            endTime: day.addingTimeInterval(TimeInterval(minutes * 60)),
            plannedDuration: TimeInterval(minutes * 60),
            actualDuration: TimeInterval(minutes * 60),
            status: status,
            tags: tags
        )
    }

    private static func fixedDate(year: Int, month: Int, day: Int, hour: Int) -> Date {
        var components = DateComponents()
        components.calendar = Calendar.app
        components.timeZone = TimeZone(secondsFromGMT: 8 * 3600)
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        return components.date!
    }

    private static func expect(_ condition: Bool, _ message: String) throws {
        if !condition {
            throw DiagnosticFailure(message: message)
        }
    }
}

public struct DiagnosticFailure: Error, CustomStringConvertible {
    public let message: String
    public var description: String { message }
}
