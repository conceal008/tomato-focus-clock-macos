import SwiftUI

struct StatisticsPanel: View {
    @ObservedObject var store: AppStore

    var body: some View {
        Panel {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Label("统计", systemImage: "chart.bar.xaxis")
                            .font(.headline)
                        Spacer()
                        Text("连续 \(store.streakDays) 天")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(store.streakDays > 0 ? .green : .secondary)
                    }

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        MetricTile(title: "今日番茄", value: "\(store.todayPomodoros)", symbol: "timer", color: .red)
                        MetricTile(title: "今日分钟", value: "\(Int(store.todayFocusSeconds / 60))", symbol: "clock", color: .blue)
                        MetricTile(title: "目标进度", value: "\(Int(store.todayGoalProgress * 100))%", symbol: "target", color: .green)
                        MetricTile(title: "最佳时段", value: store.bestFocusHourText, symbol: "sun.max", color: .orange)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("近 7 天")
                            .font(.subheadline.weight(.semibold))
                        WeekBars(summaries: store.weekSummaries, accent: store.mode.accentColor)
                            .frame(height: 116)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("分类投入")
                            .font(.subheadline.weight(.semibold))
                        CategoryBars(items: Array(store.categorySummaries.prefix(4)), accent: store.mode.accentColor)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("成就")
                            .font(.subheadline.weight(.semibold))
                        ForEach(store.achievements.prefix(3)) { achievement in
                            AchievementRow(achievement: achievement)
                        }
                    }

                    HStack {
                        Button("导出 CSV") {
                            store.exportCSV()
                        }
                        Button("导出 JSON") {
                            store.exportJSON()
                        }
                    }
                    if !store.lastExportMessage.isEmpty {
                        Text(store.lastExportMessage)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .textSelection(.enabled)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.automatic)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

struct StatisticsDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: AppStore

    var body: some View {
        ZStack {
            AppBackground(store: store)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        AppleTrafficLightCloseButton {
                            dismiss()
                        }

                        Text("专注统计")
                            .font(.largeTitle.bold())

                        Spacer()
                        Button("导出 CSV") { store.exportCSV() }
                        Button("导出 JSON") { store.exportJSON() }
                    }

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
                        MetricTile(title: "今日番茄", value: "\(store.todayPomodoros)", symbol: "timer", color: .red)
                        MetricTile(title: "今日专注", value: "\(Int(store.todayFocusSeconds / 60)) 分", symbol: "clock", color: .blue)
                        MetricTile(title: "连续达标", value: "\(store.streakDays) 天", symbol: "flame", color: .orange)
                        MetricTile(title: "本周目标", value: "\(Int(store.todayGoalProgress * 100))%", symbol: "target", color: .green)
                    }

                    Panel {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("周趋势")
                                .font(.headline)
                            WeekBars(summaries: store.weekSummaries, accent: store.mode.accentColor)
                                .frame(height: 180)
                        }
                    }

                    Panel {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("近 30 天热力图")
                                .font(.headline)
                            HeatmapView(summaries: store.heatmapSummaries, accent: store.mode.accentColor)
                        }
                    }

                    HStack(alignment: .top, spacing: 14) {
                        Panel {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("任务分类")
                                    .font(.headline)
                                CategoryBars(items: store.categorySummaries, accent: store.mode.accentColor)
                            }
                        }
                        Panel {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("成就记录")
                                    .font(.headline)
                                ForEach(store.achievements) { achievement in
                                    AchievementRow(achievement: achievement)
                                }
                            }
                        }
                    }

                    Panel {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("历史记录")
                                .font(.headline)
                            ForEach(store.sessions.sorted(by: { $0.endTime > $1.endTime }).prefix(12)) { session in
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(session.taskTitle)
                                            .font(.callout.weight(.semibold))
                                        Text("\(Formatters.shortDate.string(from: session.endTime)) \(Formatters.time.string(from: session.startTime)) · \(session.mode.title)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text("\(Int(session.actualDuration / 60)) 分")
                                        .font(.callout.monospacedDigit())
                                    Text(session.status == .completed ? "完成" : "中断")
                                        .font(.caption)
                                        .foregroundStyle(session.status == .completed ? .green : .orange)
                                }
                                Divider()
                            }
                        }
                    }
                }
                .padding(24)
            }
        }
    }
}

struct AchievementGalleryView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: AppStore

    private var unlockedCount: Int {
        store.achievements.filter(\.isUnlocked).count
    }

    var body: some View {
        ZStack {
            AppBackground(store: store)
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    AppleTrafficLightCloseButton {
                        dismiss()
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("成就图鉴")
                            .font(.largeTitle.bold())
                        Text("每一次专注都会给这里添一点光。")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Text("已解锁 \(unlockedCount) / \(store.achievements.count)")
                        .font(.callout.weight(.semibold).monospacedDigit())
                        .foregroundStyle(store.mode.accentColor)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(.thinMaterial, in: Capsule())
                }

                ScrollView(.vertical) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                        ForEach(store.achievements) { achievement in
                            AchievementCard(achievement: achievement)
                        }
                    }
                    .padding(.bottom, 10)
                }
                .scrollIndicators(.automatic)
            }
            .padding(24)
        }
    }
}

struct AchievementCard: View {
    let achievement: Achievement

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                achievementIcon(size: 42, symbolSize: 20)

                VStack(alignment: .leading, spacing: 4) {
                    Text(achievement.title)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                    Text(achievement.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)
            }

            ProgressView(value: achievement.progress)
                .tint(achievement.accentColor)

            HStack {
                Text(achievement.progressText)
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                Label(achievement.isUnlocked ? "已解锁" : "未解锁", systemImage: achievement.isUnlocked ? "checkmark.seal.fill" : "lock")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(achievement.isUnlocked ? achievement.accentColor : Color.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 142, alignment: .topLeading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .background(achievement.accentColor.opacity(achievement.isUnlocked ? 0.10 : 0.035), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(achievement.accentColor.opacity(achievement.isUnlocked ? 0.25 : 0.10), lineWidth: 1)
        }
        .opacity(achievement.isUnlocked ? 1 : 0.72)
    }

    private func achievementIcon(size: CGFloat, symbolSize: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(achievement.accentColor.opacity(achievement.isUnlocked ? 0.18 : 0.09))
            Image(systemName: achievement.symbolName)
                .font(.system(size: symbolSize, weight: .bold))
                .foregroundStyle(achievement.isUnlocked ? achievement.accentColor : Color.secondary)
        }
        .frame(width: size, height: size)
    }
}

struct WeekBars: View {
    let summaries: [DaySummary]
    let accent: Color

    var body: some View {
        let maxSeconds = max(1, summaries.map(\.focusSeconds).max() ?? 1)
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(summaries) { summary in
                VStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(accent.opacity(summary.focusSeconds > 0 ? 0.85 : 0.18))
                        .frame(height: max(8, CGFloat(summary.focusSeconds / maxSeconds) * 92))
                        .overlay(alignment: .top) {
                            if summary.completedPomodoros > 0 {
                                Text("\(summary.completedPomodoros)")
                                    .font(.caption2.bold())
                                    .foregroundStyle(.white)
                                    .padding(.top, 4)
                            }
                        }
                    Text(Formatters.shortDate.string(from: summary.day))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

struct HeatmapView: View {
    let summaries: [DaySummary]
    let accent: Color

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 10)
        let maxSeconds = max(1, summaries.map(\.focusSeconds).max() ?? 1)
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(summaries) { summary in
                RoundedRectangle(cornerRadius: 4)
                    .fill(accent.opacity(0.12 + 0.78 * summary.focusSeconds / maxSeconds))
                    .frame(height: 22)
                    .overlay {
                        if summary.completedPomodoros > 0 {
                            Text("\(summary.completedPomodoros)")
                                .font(.caption2.bold())
                                .foregroundStyle(.white)
                        }
                    }
                    .help("\(Formatters.shortDate.string(from: summary.day))：\(Int(summary.focusSeconds / 60)) 分钟")
            }
        }
    }
}

struct CategoryBars: View {
    let items: [(String, TimeInterval)]
    let accent: Color

    var body: some View {
        if items.isEmpty {
            Text("完成专注后会生成分类统计。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
        } else {
            let maxSeconds = max(1, items.map(\.1).max() ?? 1)
            VStack(spacing: 9) {
                ForEach(items, id: \.0) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(item.0)
                                .font(.caption.weight(.semibold))
                            Spacer()
                            Text("\(Int(item.1 / 60)) 分")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        GeometryReader { proxy in
                            RoundedRectangle(cornerRadius: 4)
                                .fill(accent.opacity(0.18))
                                .overlay(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(accent)
                                        .frame(width: proxy.size.width * item.1 / maxSeconds)
                                }
                        }
                        .frame(height: 8)
                    }
                }
            }
        }
    }
}

struct AchievementRow: View {
    let achievement: Achievement

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(achievement.accentColor.opacity(achievement.isUnlocked ? 0.18 : 0.08))
                Image(systemName: achievement.symbolName)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(achievement.isUnlocked ? achievement.accentColor : Color.secondary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(achievement.title)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Text(achievement.progressText)
                        .font(.caption2.weight(.medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                ProgressView(value: achievement.progress)
                    .tint(achievement.accentColor)
                    .frame(height: 4)
            }
            Spacer()
        }
        .padding(8)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
        .opacity(achievement.isUnlocked ? 1 : 0.58)
    }
}

private extension Achievement {
    var accentColor: Color {
        switch accentName {
        case "red":
            return Color(red: 0.94, green: 0.22, blue: 0.18)
        case "orange":
            return Color(red: 0.92, green: 0.56, blue: 0.12)
        case "green":
            return Color(red: 0.20, green: 0.64, blue: 0.38)
        case "blue":
            return Color(red: 0.18, green: 0.48, blue: 0.92)
        case "purple":
            return Color(red: 0.62, green: 0.34, blue: 0.82)
        default:
            return Color(red: 0.92, green: 0.56, blue: 0.12)
        }
    }
}
