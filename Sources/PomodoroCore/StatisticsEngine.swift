import Foundation

enum StatisticsEngine {
    static func completedFocusSessions(_ sessions: [FocusSession]) -> [FocusSession] {
        sessions.filter { $0.mode == .focus && $0.status == .completed }
    }

    static func focusSeconds(on day: Date, sessions: [FocusSession]) -> TimeInterval {
        completedFocusSessions(sessions)
            .filter { $0.endTime.isSameDay(as: day) }
            .reduce(0) { $0 + $1.actualDuration }
    }

    static func pomodoros(on day: Date, sessions: [FocusSession]) -> Int {
        completedFocusSessions(sessions)
            .filter { $0.endTime.isSameDay(as: day) }
            .count
    }

    static func summaries(days: Int, endingAt endDate: Date = Date(), sessions: [FocusSession]) -> [DaySummary] {
        let calendar = Calendar.app
        return (0..<days).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: endDate.startOfDay) else {
                return nil
            }
            return DaySummary(
                day: day,
                focusSeconds: focusSeconds(on: day, sessions: sessions),
                completedPomodoros: pomodoros(on: day, sessions: sessions)
            )
        }
    }

    static func categorySeconds(sessions: [FocusSession]) -> [(String, TimeInterval)] {
        var buckets: [String: TimeInterval] = [:]
        for session in completedFocusSessions(sessions) {
            let tags = session.tags.isEmpty ? ["未分类"] : session.tags
            for tag in tags {
                buckets[tag, default: 0] += session.actualDuration / Double(tags.count)
            }
        }
        return buckets.sorted { lhs, rhs in
            if lhs.value == rhs.value {
                return lhs.key < rhs.key
            }
            return lhs.value > rhs.value
        }
    }

    static func bestFocusHour(sessions: [FocusSession]) -> Int? {
        var buckets: [Int: TimeInterval] = [:]
        for session in completedFocusSessions(sessions) {
            let hour = Calendar.app.component(.hour, from: session.startTime)
            buckets[hour, default: 0] += session.actualDuration
        }
        return buckets.max { $0.value < $1.value }?.key
    }

    static func streakDays(sessions: [FocusSession], goalPomodoros: Int, goalMinutes: Int, today: Date = Date()) -> Int {
        var streak = 0
        var cursor = today.startOfDay
        while true {
            let pomodoros = pomodoros(on: cursor, sessions: sessions)
            let minutes = Int(focusSeconds(on: cursor, sessions: sessions) / 60)
            guard pomodoros >= goalPomodoros || minutes >= goalMinutes else {
                break
            }
            streak += 1
            guard let previous = Calendar.app.date(byAdding: .day, value: -1, to: cursor) else {
                break
            }
            cursor = previous
        }
        return streak
    }
}
