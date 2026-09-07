import SwiftUI

struct CalorieRingView: View {
    let consumed: Int
    let goal: Int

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
                    .blendMode(.multiply)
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
                    .font(.custom("Host Grotesk", size: 12))
                    .foregroundStyle(.secondary)

                if overGoal {
                    Text("+\(consumed - goal) over")
                        .font(.custom("Host Grotesk", size: 11))
                        .foregroundStyle(Color.ringOver)
                }
            }
        }
        .padding(8)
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
