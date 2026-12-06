import SwiftUI
import SwiftData

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var tagalogSettingsRows: [TagalogSettings]
    @Query private var gratitudeSettingsRows: [GratitudeSettings]
    @Query private var proficiencyRows: [TagalogProficiency]

    @State private var apiKeyDraft = ""
    @State private var didLoadKey = false
    @State private var showingAPIKey = false

    private var tagalogSettings: TagalogSettings {
        if let first = tagalogSettingsRows.first { return first }
        return DewSettingsStore.tagalogSettings(in: modelContext)
    }

    private var gratitudeSettings: GratitudeSettings {
        if let first = gratitudeSettingsRows.first { return first }
        return DewSettingsStore.gratitudeSettings(in: modelContext)
    }

    private var proficiency: TagalogProficiency {
        if let first = proficiencyRows.first { return first }
        return DewSettingsStore.tagalogProficiency(in: modelContext)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        GoalSheet(embedded: true)
                    } label: {
                        settingsLabel("Calories & weight", subtitle: "Daily goal, TDEE, weigh-ins")
                    }
                } header: {
                    Text("Calories")
                }

                Section {
                    Text("Create and edit routines from the Routines module. Nothing is pre-installed.")
                        .font(.hostGrotesk(13))
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Routines")
                }

                Section {
                    Toggle("Cloud AI corrections", isOn: Binding(
                        get: { tagalogSettings.allowCloudAI },
                        set: { tagalogSettings.allowCloudAI = $0; try? modelContext.save() }
                    ))

                    Toggle("Speak prompt aloud", isOn: Binding(
                        get: { tagalogSettings.ttsEnabled },
                        set: { tagalogSettings.ttsEnabled = $0; try? modelContext.save() }
                    ))

                    Stepper(
                        value: Binding(
                            get: { tagalogSettings.dailyIntentMinutes },
                            set: { tagalogSettings.dailyIntentMinutes = $0; try? modelContext.save() }
                        ),
                        in: 3...30
                    ) {
                        Text("Daily intent: \(tagalogSettings.dailyIntentMinutes) min")
                    }

                    Stepper(
                        value: Binding(
                            get: { tagalogSettings.softDailyCloudCap },
                            set: { tagalogSettings.softDailyCloudCap = $0; try? modelContext.save() }
                        ),
                        in: 0...100
                    ) {
                        Text("Soft cloud cap: \(tagalogSettings.softDailyCloudCap)/day")
                    }

                    HStack {
                        Text("Speaking")
                        Spacer()
                        Text(proficiency.speakingLevel.rawValue)
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Comprehension")
                        Spacer()
                        Text(proficiency.comprehensionLevel.rawValue)
                            .foregroundStyle(.secondary)
                    }

                    apiKeyRow
                } header: {
                    Text("Tagalog")
                } footer: {
                    Text(tagalogPrivacyCopy)
                        .font(.hostGrotesk(12))
                }

                Section {
                    Stepper(
                        value: Binding(
                            get: { gratitudeSettings.promptsPerEntry },
                            set: {
                                gratitudeSettings.promptsPerEntry = min(max($0, 1), 3)
                                try? modelContext.save()
                            }
                        ),
                        in: 1...3
                    ) {
                        Text("Lines per entry: \(gratitudeSettings.promptsPerEntry)")
                    }

                    Picker("Prompt style", selection: Binding(
                        get: { gratitudeSettings.promptStyle },
                        set: { gratitudeSettings.promptStyle = $0; try? modelContext.save() }
                    )) {
                        ForEach(GratitudePromptStyle.allCases) { style in
                            Text(style.label).tag(style)
                        }
                    }

                    Toggle("Evening reminder", isOn: Binding(
                        get: { gratitudeSettings.reminderEnabled },
                        set: {
                            gratitudeSettings.reminderEnabled = $0
                            try? modelContext.save()
                            GratitudeReminderScheduler.reschedule(using: gratitudeSettings)
                        }
                    ))

                    if gratitudeSettings.reminderEnabled {
                        DatePicker(
                            "Reminder time",
                            selection: Binding(
                                get: {
                                    Calendar.current.date(
                                        bySettingHour: gratitudeSettings.reminderMinutes / 60,
                                        minute: gratitudeSettings.reminderMinutes % 60,
                                        second: 0,
                                        of: Date()
                                    ) ?? Date()
                                },
                                set: { date in
                                    let comps = Calendar.current.dateComponents([.hour, .minute], from: date)
                                    gratitudeSettings.reminderMinutes = (comps.hour ?? 20) * 60 + (comps.minute ?? 30)
                                    try? modelContext.save()
                                    GratitudeReminderScheduler.reschedule(using: gratitudeSettings)
                                }
                            ),
                            displayedComponents: .hourAndMinute
                        )
                    }
                } header: {
                    Text("Gratitude")
                }

                Section {
                    LabeledContent("App", value: "Dew")
                    LabeledContent("Bundle ID", value: "ewew.design.Calorie-Tracker")
                    Text("Calories, routines, and journal sync with your private iCloud database. Tagalog cloud replies use OpenAI when enabled and never store raw audio by default.")
                        .font(.hostGrotesk(12))
                        .foregroundStyle(.secondary)
                } header: {
                    Text("About & data")
                }
            }
            .navigationTitle("Settings")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.scarlet)
                }
            }
            .onAppear {
                _ = tagalogSettings
                _ = gratitudeSettings
                _ = proficiency
                if !didLoadKey {
                    apiKeyDraft = DewAPIKeyStore.load() ?? ""
                    didLoadKey = true
                }
            }
        }
        .themedSheet()
        .presentationDetents([.large])
    }

    private var apiKeyRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("OpenAI API key")
                Spacer()
                Button(showingAPIKey ? "Hide" : "Show") {
                    showingAPIKey.toggle()
                }
                .font(.hostGrotesk(13, weight: .medium))
            }
            Group {
                if showingAPIKey {
                    TextField("sk-…", text: $apiKeyDraft)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                } else {
                    SecureField("sk-…", text: $apiKeyDraft)
                }
            }
            #if os(iOS)
            .textContentType(.password)
            #endif
            .font(.hostGrotesk(14))

            HStack {
                Button("Save key") {
                    DewAPIKeyStore.save(apiKeyDraft)
                }
                .font(.hostGrotesk(13, weight: .semibold))
                .foregroundStyle(Color.scarlet)

                if DewAPIKeyStore.hasKey {
                    Button("Clear") {
                        apiKeyDraft = ""
                        DewAPIKeyStore.delete()
                    }
                    .font(.hostGrotesk(13))
                    .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var tagalogPrivacyCopy: String {
        """
        When Cloud AI is on, practice transcripts (and whatever the API needs) leave the device for a short correction. Raw audio is not archived. Kill the switch to keep practice offline with self-rating only.

        Key: paste an OpenAI API key here, or set DEW_OPENAI_API_KEY / OPENAI_API_KEY in the Xcode scheme environment. Model: gpt-4o-mini via api.openai.com.
        """
    }

    private func settingsLabel(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(subtitle)
                .font(.hostGrotesk(12))
                .foregroundStyle(.secondary)
        }
    }
}
