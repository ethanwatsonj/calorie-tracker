import SwiftUI
import SwiftData
import UserNotifications

struct GratitudeView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \GratitudeEntry.dayStart, order: .reverse) private var entries: [GratitudeEntry]
    @Query private var settingsRows: [GratitudeSettings]

    let selectedDate: Date

    @State private var item1 = ""
    @State private var item2 = ""
    @State private var item3 = ""
    @State private var didLoad = false

    private var settings: GratitudeSettings {
        if let first = settingsRows.first { return first }
        return DewSettingsStore.gratitudeSettings(in: modelContext)
    }

    private var dayStart: Date { DewDay.start(of: selectedDate) }

    private var existing: GratitudeEntry? {
        entries.first { Calendar.current.isDate($0.dayStart, inSameDayAs: dayStart) }
    }

    private var promptCount: Int {
        min(max(settings.promptsPerEntry, 1), 3)
    }

    private var stems: [String] {
        switch settings.promptStyle {
        case .free:
            return Array(repeating: "Something you're grateful for", count: promptCount)
        case .guided:
            return [
                "Someone who helped…",
                "A small comfort today…",
                "Something that went quietly right…"
            ].prefix(promptCount).map { $0 }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Journal")
                    .font(.hostGrotesk(18, weight: .semibold))
                Text(daytimeCopy)
                    .font(.hostGrotesk(14))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 20)

            VStack(spacing: 10) {
                ForEach(0..<promptCount, id: \.self) { index in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(stems[index])
                            .font(.hostGrotesk(12, weight: .medium))
                            .foregroundStyle(.secondary)
                        TextField("Write a line", text: binding(for: index), axis: .vertical)
                            .font(.hostGrotesk(16))
                            .lineLimit(2...4)
                            .padding(12)
                            .glassInset(cornerRadius: 12)
                    }
                }
            }
            .padding(.horizontal, 20)

            Button {
                save()
            } label: {
                Text("Save")
                    .font(.hostGrotesk(15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color.scarlet, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)

            Spacer(minLength: 40)
        }
        .onAppear {
            _ = settings
            loadIfNeeded()
        }
        .onChange(of: selectedDate) { _, _ in
            didLoad = false
            loadIfNeeded()
        }
    }

    private var daytimeCopy: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if Calendar.current.isDateInToday(selectedDate), hour < 17 {
            return "Tonight’s \(promptCount == 1 ? "one thing" : "\(promptCount) things") — whenever you’re ready."
        }
        return "Quiet notes for this day. Private on your devices via iCloud."
    }

    private func binding(for index: Int) -> Binding<String> {
        switch index {
        case 0: return $item1
        case 1: return $item2
        default: return $item3
        }
    }

    private func loadIfNeeded() {
        guard !didLoad else { return }
        didLoad = true
        if let existing {
            item1 = existing.item1
            item2 = existing.item2
            item3 = existing.item3
        } else {
            item1 = ""
            item2 = ""
            item3 = ""
        }
    }

    private func save() {
        if let existing {
            existing.item1 = item1
            existing.item2 = item2
            existing.item3 = item3
        } else {
            modelContext.insert(GratitudeEntry(
                dayStart: dayStart,
                item1: item1,
                item2: item2,
                item3: item3
            ))
        }
        try? modelContext.save()
        GratitudeReminderScheduler.reschedule(using: settings)
    }
}

enum GratitudeReminderScheduler {
    static let identifier = "dew.gratitude.evening"

    static func reschedule(using settings: GratitudeSettings) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        guard settings.reminderEnabled else { return }

        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Dew"
            content.body = "A quiet moment for tonight’s gratitude."
            content.sound = .default

            var comps = DateComponents()
            comps.hour = settings.reminderMinutes / 60
            comps.minute = settings.reminderMinutes % 60
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
            center.add(request)
        }
    }
}
