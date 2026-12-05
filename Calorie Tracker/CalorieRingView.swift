import SwiftUI

struct CalorieRingView: View {
    let consumed: Int
    let goal: Int
    @Environment(\.colorScheme) private var colorScheme

    private var rawProgress: Double {
        guard goal > 0 else { return 0 }
        return Double(consumed) / Double(goal)
    }

    private var clampedProgress: Double {
        min(rawProgress, 1.0)
    }

    private var overGoal: Bool {
        consumed > goal
    }

    private var overlapProgress: Double {
        guard rawProgress > 1.0 else { return 0 }
        return min(rawProgress - 1.0, 1.0)
    }

    private var ringColor: Color {
        if overGoal { return .ringOver }
        if rawProgress > 0.75 { return .ringWarning }
        return .ringGood
    }

    private let lineWidth: CGFloat = 14

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.10), lineWidth: lineWidth)
                .background {
                    Circle()
                        .fill(.ultraThinMaterial)
                        .padding(lineWidth / 2)
                }

            if overGoal {
                Circle()
                    .trim(from: 0, to: 1.0)
                    .stroke(ringColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))

                Circle()
                    .trim(from: 0, to: overlapProgress)
                    .stroke(ringColor.opacity(0.55), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .blendMode(colorScheme == .dark ? .screen : .multiply)
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.5), value: overlapProgress)
            } else {
                Circle()
                    .trim(from: 0, to: clampedProgress)
                    .stroke(ringColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.5), value: clampedProgress)
            }

            VStack(spacing: 2) {
                Text("\(consumed)")
                    .font(.custom("Host Grotesk", size: 32).weight(.bold))
                    .foregroundStyle(overGoal ? Color.ringOver : Color.textPrimary)

                Text("of \(goal) cal")
                    .font(.custom("Host Grotesk", size: 14))
                    .foregroundStyle(.secondary)

                if overGoal {
                    Text("+\(consumed - goal) over")
                        .font(.custom("Host Grotesk", size: 14))
                        .foregroundStyle(Color.ringOver)
                }
            }
        }
        .padding(8)
    }
}

/// Compact progress ring for tab bars — same color/progress logic as the main ring.
struct MiniCalorieRing: View {
    let consumed: Int
    let goal: Int
    var size: CGFloat = 22
    var lineWidth: CGFloat = 2.75
    var dimmed: Bool = false
    @Environment(\.colorScheme) private var colorScheme

    private var rawProgress: Double {
        guard goal > 0 else { return 0 }
        return Double(consumed) / Double(goal)
    }

    private var clampedProgress: Double {
        min(rawProgress, 1.0)
    }

    private var overGoal: Bool {
        consumed > goal
    }

    private var overlapProgress: Double {
        guard rawProgress > 1.0 else { return 0 }
        return min(rawProgress - 1.0, 1.0)
    }

    private var ringColor: Color {
        let base: Color
        if overGoal {
            base = .ringOver
        } else if rawProgress > 0.75 {
            base = .ringWarning
        } else {
            base = .ringGood
        }
        return dimmed ? base.opacity(0.55) : base
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(dimmed ? 0.08 : 0.12), lineWidth: lineWidth)

            if overGoal {
                Circle()
                    .trim(from: 0, to: 1.0)
                    .stroke(ringColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))

                Circle()
                    .trim(from: 0, to: overlapProgress)
                    .stroke(ringColor.opacity(0.55), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .blendMode(colorScheme == .dark ? .screen : .multiply)
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.5), value: overlapProgress)
            } else {
                Circle()
                    .trim(from: 0, to: clampedProgress)
                    .stroke(ringColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.5), value: clampedProgress)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Daily progress")
        .accessibilityValue("\(consumed) of \(goal) calories")
    }
}

#Preview("Under goal") {
    CalorieRingView(consumed: 1200, goal: 1900)
        .frame(width: 200, height: 200)
}

#Preview("Over goal") {
    CalorieRingView(consumed: 2500, goal: 1900)
        .frame(width: 200, height: 200)
}

#Preview("Mini ring") {
    HStack(spacing: 16) {
        MiniCalorieRing(consumed: 900, goal: 1900)
        MiniCalorieRing(consumed: 1600, goal: 1900)
        MiniCalorieRing(consumed: 2100, goal: 1900)
        MiniCalorieRing(consumed: 900, goal: 1900, dimmed: true)
    }
    .padding()
}
