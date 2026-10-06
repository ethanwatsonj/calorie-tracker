import WidgetKit
import SwiftUI

extension Font {
    static func hostGrotesk(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .custom("Host Grotesk", size: size).weight(weight)
    }
}

struct CalorieEntry: TimelineEntry {
    let date: Date
    let consumed: Int
    let goal: Int
}

struct CalorieTimelineProvider: TimelineProvider {
    private let suiteName = "group.ewew.design.Calorie-Tracker"

    func placeholder(in context: Context) -> CalorieEntry {
        CalorieEntry(date: .now, consumed: 1200, goal: 1900)
    }

    func getSnapshot(in context: Context, completion: @escaping (CalorieEntry) -> Void) {
        completion(currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CalorieEntry>) -> Void) {
        let entry = currentEntry()
        let nextMidnight = Calendar.current.startOfDay(
            for: Calendar.current.date(byAdding: .day, value: 1, to: .now)!
        )
        let timeline = Timeline(entries: [entry], policy: .after(nextMidnight))
        completion(timeline)
    }

    private func currentEntry() -> CalorieEntry {
        let defaults = UserDefaults(suiteName: suiteName)
        let consumed = defaults?.integer(forKey: "todayCalories") ?? 0
        let goal = defaults?.integer(forKey: "dailyGoal") ?? 1900
        return CalorieEntry(date: .now, consumed: consumed, goal: goal)
    }
}

// MARK: - Widget Views

struct CalorieWidgetEntryView: View {
    var entry: CalorieEntry
    @Environment(\.widgetFamily) var family

    private var progress: Double {
        guard entry.goal > 0 else { return 0 }
        return min(Double(entry.consumed) / Double(entry.goal), 1.0)
    }

    private var remaining: Int {
        max(entry.goal - entry.consumed, 0)
    }

    private var ringColor: Color {
        if entry.consumed > entry.goal { return Color(red: 1.0, green: 0.259, blue: 0.259) }
        if progress > 0.75 { return Color(red: 1.0, green: 0.471, blue: 0.259) }
        return Color(red: 0.318, green: 0.804, blue: 0.333)
    }

    var body: some View {
        switch family {
        case .systemMedium:
            mediumView
        default:
            smallView
        }
    }

    private var voiceURL: URL { URL(string: "calorietracker://voice")! }

    private var smallView: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.1), lineWidth: 8)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(ringColor, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))

                VStack(spacing: 2) {
                    Text("\(entry.consumed)")
                        .font(.hostGrotesk(22, weight: .bold))
                    Text("cal")
                        .font(.hostGrotesk(11))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 80, height: 80)

            HStack(spacing: 4) {
                Text("\(remaining) left")
                Spacer()
                Image(systemName: "mic.fill")
            }
            .font(.hostGrotesk(12, weight: .medium))
            .foregroundStyle(.secondary)
        }
        .widgetURL(voiceURL)
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private var mediumView: some View {
        HStack(spacing: 20) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.1), lineWidth: 10)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(ringColor, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))

                VStack(spacing: 2) {
                    Text("\(entry.consumed)")
                        .font(.hostGrotesk(28, weight: .bold))
                    Text("cal")
                        .font(.hostGrotesk(13))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 100, height: 100)

            VStack(alignment: .leading, spacing: 6) {
                Text("Today")
                    .font(.hostGrotesk(15, weight: .semibold))

                HStack(spacing: 4) {
                    Text("\(remaining)")
                        .font(.hostGrotesk(24, weight: .bold))
                    Text("cal left")
                        .font(.hostGrotesk(14))
                        .foregroundStyle(.secondary)
                }

                Text("Goal: \(entry.goal) cal")
                    .font(.hostGrotesk(12))
                    .foregroundStyle(.tertiary)

                Spacer()

                Link(destination: voiceURL) {
                    HStack(spacing: 5) {
                        Image(systemName: "mic.fill")
                        Text("Voice Log")
                    }
                    .font(.hostGrotesk(12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color(red: 1.0, green: 0.286, blue: 0.0), in: Capsule())
                }
            }

            Spacer()
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

// MARK: - Widget Configuration

struct CalorieTrackerWidget: Widget {
    let kind: String = "CalorieTrackerWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CalorieTimelineProvider()) { entry in
            CalorieWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Calorie Tracker")
        .description("Track your daily calorie intake.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
