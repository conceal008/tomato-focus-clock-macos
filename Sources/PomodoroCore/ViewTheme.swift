import SwiftUI

extension TimerMode {
    var accentColor: Color {
        switch self {
        case .focus: return Color(red: 0.92, green: 0.24, blue: 0.20)
        case .shortBreak: return Color(red: 0.18, green: 0.62, blue: 0.42)
        case .longBreak: return Color(red: 0.22, green: 0.42, blue: 0.82)
        case .custom: return Color(red: 0.64, green: 0.32, blue: 0.72)
        case .stopwatch: return Color(red: 0.88, green: 0.56, blue: 0.16)
        }
    }

    var symbolName: String {
        switch self {
        case .focus: return "timer"
        case .shortBreak: return "cup.and.saucer"
        case .longBreak: return "moon.stars"
        case .custom: return "slider.horizontal.3"
        case .stopwatch: return "stopwatch"
        }
    }
}

extension Priority {
    var accentColor: Color {
        switch self {
        case .high: return Color(red: 0.88, green: 0.22, blue: 0.18)
        case .medium: return Color(red: 0.86, green: 0.55, blue: 0.14)
        case .low: return Color(red: 0.20, green: 0.54, blue: 0.72)
        }
    }
}

extension BackgroundTheme {
    var gradient: LinearGradient {
        switch self {
        case .dawn:
            return LinearGradient(colors: [
                Color(red: 1.00, green: 0.88, blue: 0.74),
                Color(red: 0.82, green: 0.96, blue: 0.90),
                Color(red: 0.80, green: 0.91, blue: 1.00)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .forest:
            return LinearGradient(colors: [
                Color(red: 0.86, green: 0.97, blue: 0.82),
                Color(red: 0.64, green: 0.88, blue: 0.73),
                Color(red: 0.74, green: 0.92, blue: 0.95)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .ocean:
            return LinearGradient(colors: [
                Color(red: 0.82, green: 0.96, blue: 1.00),
                Color(red: 0.54, green: 0.83, blue: 0.93),
                Color(red: 0.76, green: 0.88, blue: 1.00)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .night:
            return LinearGradient(colors: [
                Color(red: 0.82, green: 0.87, blue: 1.00),
                Color(red: 0.74, green: 0.92, blue: 0.98),
                Color(red: 0.91, green: 0.82, blue: 0.98)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .paper:
            return LinearGradient(colors: [
                Color(red: 1.00, green: 0.96, blue: 0.86),
                Color(red: 0.92, green: 0.98, blue: 0.91),
                Color(red: 0.86, green: 0.94, blue: 1.00)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

struct AppBackground: View {
    @ObservedObject var store: AppStore

    var body: some View {
        ZStack {
            Color(red: 0.96, green: 1.00, blue: 0.97)
            store.settings.backgroundTheme.gradient
                .opacity(min(1.0, store.settings.backgroundOpacity + 0.54))
            Rectangle()
                .fill(Color.white.opacity(0.18))
            Rectangle()
                .fill(Color(red: 0.88, green: 1.00, blue: 0.93).opacity(0.08))
            RadialGradient(
                colors: [store.mode.accentColor.opacity(0.14), .clear],
                center: .topTrailing,
                startRadius: 80,
                endRadius: 620
            )
            .opacity(store.settings.lowMotion ? 0.18 : 0.52)
            RadialGradient(
                colors: [Color.white.opacity(0.42), .clear],
                center: .bottomLeading,
                startRadius: 40,
                endRadius: 540
            )
        }
        .ignoresSafeArea()
    }
}

struct Panel<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(16)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .background(Color.white.opacity(0.30), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(.white.opacity(0.42), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.025), radius: 12, y: 6)
    }
}

struct IconCircleButton: View {
    let symbol: String
    let label: String
    var tint: Color = .primary
    var prominence: Bool = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: prominence ? 22 : 16, weight: .semibold))
                .frame(width: prominence ? 58 : 36, height: prominence ? 58 : 36)
                .foregroundStyle(prominence ? .white : tint)
                .background(
                    Circle()
                        .fill(prominence ? tint : tint.opacity(0.12))
                )
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

struct IntegerStepperField: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var step: Int = 1
    var suffix: String = ""

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
            Spacer(minLength: 12)
            TextField("", value: clampedValue, format: .number)
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .font(.body.monospacedDigit())
                .frame(width: 72)
                .accessibilityLabel(title)
            if !suffix.isEmpty {
                Text(suffix)
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 30, alignment: .leading)
            }
            Stepper("", value: clampedValue, in: range, step: step)
                .labelsHidden()
                .frame(width: 42)
        }
    }

    private var clampedValue: Binding<Int> {
        Binding(
            get: { min(max(value, range.lowerBound), range.upperBound) },
            set: { value = min(max($0, range.lowerBound), range.upperBound) }
        )
    }
}

struct AppleTrafficLightCloseButton: View {
    var isVisible: Bool = true
    var action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Color(red: 1.0, green: 0.38, blue: 0.34))
                    .overlay(
                        Circle()
                            .stroke(Color(red: 0.62, green: 0.10, blue: 0.08).opacity(0.38), lineWidth: 0.8)
                    )
                    .shadow(color: .black.opacity(0.12), radius: 1, y: 0.5)

                Image(systemName: "xmark")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(Color(red: 0.45, green: 0.08, blue: 0.07))
                    .opacity(isHovering ? 1 : 0)
            }
            .frame(width: 13, height: 13)
            .frame(width: 28, height: 24, alignment: .center)
            .contentShape(Rectangle())
            .opacity(isVisible ? 1 : 0)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(isVisible)
        .help("关闭")
        .accessibilityLabel("关闭")
        .onHover { hovering in
            isHovering = hovering
        }
    }
}

struct MetricTile: View {
    let title: String
    let value: String
    let symbol: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: symbol)
                    .foregroundStyle(color)
                Spacer()
            }
            Text(value)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
