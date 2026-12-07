import SwiftUI
import SwiftData
import UserNotifications
#if os(iOS)
import UIKit
#endif

struct GratitudeView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \GratitudeEntry.createdAt, order: .reverse) private var entries: [GratitudeEntry]
    @Query private var settingsRows: [GratitudeSettings]

    let selectedDate: Date
    var showsTitle: Bool = true

    @State private var promptIndex = Int.random(in: 0..<max(GratitudePromptDeck.prompts.count, 1))
    @State private var draft = ""
    @State private var justSaved = false

    private var settings: GratitudeSettings {
        if let first = settingsRows.first { return first }
        return DewSettingsStore.gratitudeSettings(in: modelContext)
    }

    private var dayStart: Date { DewDay.start(of: selectedDate) }

    private var todaysNotes: [GratitudeEntry] {
        entries.filter {
            Calendar.current.isDate($0.dayStart, inSameDayAs: dayStart) && !$0.isEmpty
        }
    }

    private var currentPrompt: String {
        GratitudePromptDeck.prompt(at: promptIndex)
    }

    private var canSave: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if showsTitle {
                Text("Gratitude")
                    .font(.hostGrotesk(18, weight: .semibold))
                    .padding(.horizontal, 20)
            }

            // One strong prompt + spacious free-write (stoic.-style moment).
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text(currentPrompt)
                        .font(.hostGrotesk(24, weight: .semibold))
                        .foregroundStyle(Color.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 8)

                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            promptIndex += 1
                        }
                    } label: {
                        Text("Change")
                            .font(.hostGrotesk(13, weight: .medium))
                            .foregroundStyle(Color.scarlet)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Change prompt")
                }

                Text("Anything counts — a person, a detail, a pause.")
                    .font(.hostGrotesk(14))
                    .foregroundStyle(.secondary)

                ZStack(alignment: .topLeading) {
                    if draft.isEmpty {
                        Text("Start writing…")
                            .font(.hostGrotesk(18))
                            .foregroundStyle(Color.textPrimary.opacity(0.28))
                            .padding(.top, 8)
                            .allowsHitTesting(false)
                    }

                    TextEditor(text: $draft)
                        .font(.hostGrotesk(18))
                        .foregroundStyle(Color.textPrimary)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 160)
                        .padding(.horizontal, -4)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(cornerRadius: 18, shadow: false)
            .padding(.horizontal, 20)

            Button {
                saveNote()
            } label: {
                Text(justSaved ? "Saved" : "Save")
                    .font(.hostGrotesk(15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        (canSave || justSaved) ? Color.scarlet : Color.primary.opacity(0.2),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
            }
            .buttonStyle(.plain)
            .disabled(!canSave)
            .padding(.horizontal, 20)
            .animation(.easeInOut(duration: 0.15), value: justSaved)

            if !todaysNotes.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Today")
                        .font(.hostGrotesk(13, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)

                    ForEach(todaysNotes, id: \.persistentModelID) { note in
                        noteRow(note)
                    }
                }
                .padding(.horizontal, 20)
            }

            Spacer(minLength: 24)
        }
        .onAppear { _ = settings }
    }

    private func noteRow(_ note: GratitudeEntry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if !note.prompt.isEmpty {
                Text(note.prompt)
                    .font(.hostGrotesk(12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            Text(note.displayText)
                .font(.hostGrotesk(16))
                .foregroundStyle(Color.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Text(note.createdAt, format: .dateTime.hour().minute())
                .font(.hostGrotesk(11))
                .foregroundStyle(.secondary.opacity(0.8))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassInset(cornerRadius: 14)
        .contextMenu {
            Button("Delete", role: .destructive) {
                modelContext.delete(note)
                try? modelContext.save()
            }
        }
    }

    private func saveNote() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        modelContext.insert(GratitudeEntry(
            dayStart: dayStart,
            prompt: currentPrompt,
            body: text
        ))
        try? modelContext.save()
        GratitudeReminderScheduler.reschedule(using: settings)

        draft = ""
        justSaved = true
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        #endif
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            justSaved = false
        }
        promptIndex += 1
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
