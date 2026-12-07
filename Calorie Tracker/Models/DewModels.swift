import Foundation
import SwiftData

// MARK: - Shared day helpers

enum DewDay {
    static func start(of date: Date, calendar: Calendar = .current) -> Date {
        calendar.startOfDay(for: date)
    }
}

// MARK: - Routines

enum RoutineKind: String, Codable, CaseIterable, Identifiable {
    case manual
    case tagalogPractice
    case timer

    var id: String { rawValue }

    var label: String {
        switch self {
        case .manual: return "Manual"
        case .tagalogPractice: return "Tagalog practice"
        case .timer: return "Timer"
        }
    }

    var detail: String {
        switch self {
        case .manual: return "Tap to mark done for the day."
        case .tagalogPractice: return "Opens Tagalog practice; finishing a session marks it done."
        case .timer: return "Opens a countdown; finishing the timer marks it done."
        }
    }
}

enum RoutineScheduleKind: String, Codable, CaseIterable, Identifiable {
    case daily
    case weekdays
    case customWeekdays

    var id: String { rawValue }

    var label: String {
        switch self {
        case .daily: return "Every day"
        case .weekdays: return "Weekdays"
        case .customWeekdays: return "Custom days"
        }
    }
}

enum RoutineCompletionSource: String, Codable {
    case manual
    case linkedSession
    case timer
}

@Model
final class Routine {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var title: String = ""
    var detail: String = ""
    var kindRaw: String = RoutineKind.manual.rawValue
    var isEnabled: Bool = true
    var sortIndex: Int = 0
    var scheduleKindRaw: String = RoutineScheduleKind.daily.rawValue
    /// Bitmask Sun=1 << 0 … Sat=1 << 6 when schedule is customWeekdays.
    var customWeekdaysMask: Int = 0
    /// Minutes from midnight; nil means no reminder.
    var reminderMinutes: Int?
    var requiresNote: Bool = false
    /// Duration for `.timer` routines. Default 15 minutes (yoga-length).
    var timerDurationMinutes: Int = 15
    @Relationship(deleteRule: .cascade, inverse: \RoutineCheck.routine)
    var checks: [RoutineCheck]? = []

    var kind: RoutineKind {
        get { RoutineKind(rawValue: kindRaw) ?? .manual }
        set { kindRaw = newValue.rawValue }
    }

    var scheduleKind: RoutineScheduleKind {
        get { RoutineScheduleKind(rawValue: scheduleKindRaw) ?? .daily }
        set { scheduleKindRaw = newValue.rawValue }
    }

    var resolvedTimerMinutes: Int {
        min(max(timerDurationMinutes, 1), 180)
    }

    init(
        title: String,
        detail: String = "",
        kind: RoutineKind = .manual,
        sortIndex: Int = 0,
        scheduleKind: RoutineScheduleKind = .daily,
        customWeekdaysMask: Int = 0,
        reminderMinutes: Int? = nil,
        requiresNote: Bool = false,
        timerDurationMinutes: Int = 15
    ) {
        self.title = title
        self.detail = detail
        self.kindRaw = kind.rawValue
        self.sortIndex = sortIndex
        self.scheduleKindRaw = scheduleKind.rawValue
        self.customWeekdaysMask = customWeekdaysMask
        self.reminderMinutes = reminderMinutes
        self.requiresNote = requiresNote
        self.timerDurationMinutes = timerDurationMinutes
    }

    func isScheduled(on date: Date, calendar: Calendar = .current) -> Bool {
        guard isEnabled else { return false }
        switch scheduleKind {
        case .daily:
            return true
        case .weekdays:
            let weekday = calendar.component(.weekday, from: date) // 1=Sun … 7=Sat
            return weekday >= 2 && weekday <= 6
        case .customWeekdays:
            let weekday = calendar.component(.weekday, from: date) // 1=Sun
            let bit = 1 << (weekday - 1)
            return (customWeekdaysMask & bit) != 0
        }
    }
}

@Model
final class RoutineCheck {
    var dayStart: Date = Date()
    var completedAt: Date?
    var completionSourceRaw: String = RoutineCompletionSource.manual.rawValue
    var note: String = ""
    var routine: Routine?

    var completionSource: RoutineCompletionSource {
        get { RoutineCompletionSource(rawValue: completionSourceRaw) ?? .manual }
        set { completionSourceRaw = newValue.rawValue }
    }

    var isComplete: Bool { completedAt != nil }

    init(
        routine: Routine,
        dayStart: Date,
        completedAt: Date? = Date(),
        source: RoutineCompletionSource = .manual,
        note: String = ""
    ) {
        self.routine = routine
        self.dayStart = dayStart
        self.completedAt = completedAt
        self.completionSourceRaw = source.rawValue
        self.note = note
    }
}

// MARK: - Gratitude

enum GratitudePromptDeck {
    static let prompts: [String] = [
        "What stayed with you today?",
        "Who made something easier?",
        "A small comfort you noticed.",
        "Something that went quietly right.",
        "What are you glad you didn’t rush?",
        "A detail you’d miss if it were gone."
    ]

    static func prompt(at index: Int) -> String {
        prompts[index % prompts.count]
    }
}

@Model
final class GratitudeSettings {
    var reminderEnabled: Bool = false
    /// Minutes from midnight.
    var reminderMinutes: Int = 20 * 60 + 30
    /// Kept for CloudKit compatibility; UI no longer uses numbered line counts.
    var promptsPerEntry: Int = 1
    var promptStyleRaw: String = "moment"

    init(
        reminderEnabled: Bool = false,
        reminderMinutes: Int = 20 * 60 + 30
    ) {
        self.reminderEnabled = reminderEnabled
        self.reminderMinutes = reminderMinutes
    }
}

/// One gratitude moment. Multiple rows can share a `dayStart` as a quiet day timeline.
@Model
final class GratitudeEntry {
    var dayStart: Date = Date()
    var createdAt: Date = Date()
    /// Prompt shown when the note was written.
    var prompt: String = ""
    /// Free-write body.
    var body: String = ""
    /// Legacy fields — kept additive for CloudKit; prefer `body`.
    var item1: String = ""
    var item2: String = ""
    var item3: String = ""

    init(
        dayStart: Date,
        prompt: String = "",
        body: String = "",
        createdAt: Date = Date()
    ) {
        self.dayStart = dayStart
        self.prompt = prompt
        self.body = body
        self.createdAt = createdAt
    }

    var displayText: String {
        let trimmedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedBody.isEmpty { return trimmedBody }
        return [item1, item2, item3]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    var isEmpty: Bool {
        displayText.isEmpty
    }
}

// MARK: - Tagalog

enum CEFRLevel: String, Codable, CaseIterable, Identifiable, Comparable {
    case a1 = "A1"
    case a2 = "A2"
    case b1 = "B1"
    case b2 = "B2"
    case c1 = "C1"
    case c2 = "C2"

    var id: String { rawValue }

    private var rank: Int {
        switch self {
        case .a1: return 0
        case .a2: return 1
        case .b1: return 2
        case .b2: return 3
        case .c1: return 4
        case .c2: return 5
        }
    }

    static func < (lhs: CEFRLevel, rhs: CEFRLevel) -> Bool {
        lhs.rank < rhs.rank
    }
}

enum TagalogPracticeMode: String, Codable, CaseIterable, Identifiable {
    case speak
    case listenRepeat
    case freeTalk

    var id: String { rawValue }

    var label: String {
        switch self {
        case .speak: return "Speak"
        case .listenRepeat: return "Listen & repeat"
        case .freeTalk: return "Free talk"
        }
    }
}

@Model
final class TagalogSettings {
    var dailyIntentMinutes: Int = 8
    var voiceInputLocale: String = "fil_PH"
    /// Cloud AI on by default; Settings kill switch flips this off.
    var allowCloudAI: Bool = true
    var ttsEnabled: Bool = true
    /// Soft daily cloud-call budget (corrections).
    var softDailyCloudCap: Int = 20

    init(
        dailyIntentMinutes: Int = 8,
        voiceInputLocale: String = "fil_PH",
        allowCloudAI: Bool = true,
        ttsEnabled: Bool = true,
        softDailyCloudCap: Int = 20
    ) {
        self.dailyIntentMinutes = dailyIntentMinutes
        self.voiceInputLocale = voiceInputLocale
        self.allowCloudAI = allowCloudAI
        self.ttsEnabled = ttsEnabled
        self.softDailyCloudCap = softDailyCloudCap
    }
}

@Model
final class TagalogAttempt {
    var createdAt: Date = Date()
    var promptID: String = ""
    var promptFilipino: String = ""
    var promptEnglish: String = ""
    var transcriptIn: String = ""
    var modeRaw: String = TagalogPracticeMode.speak.rawValue
    /// 1 rough, 2 ok, 3 clear
    var rating: Int = 2
    var notes: String = ""
    var modelFeedback: String = ""
    var usedCloudAI: Bool = false

    var mode: TagalogPracticeMode {
        get { TagalogPracticeMode(rawValue: modeRaw) ?? .speak }
        set { modeRaw = newValue.rawValue }
    }

    init(
        promptID: String,
        promptFilipino: String,
        promptEnglish: String = "",
        transcriptIn: String,
        mode: TagalogPracticeMode = .speak,
        rating: Int = 2,
        notes: String = "",
        modelFeedback: String = "",
        usedCloudAI: Bool = false,
        createdAt: Date = Date()
    ) {
        self.promptID = promptID
        self.promptFilipino = promptFilipino
        self.promptEnglish = promptEnglish
        self.transcriptIn = transcriptIn
        self.modeRaw = mode.rawValue
        self.rating = rating
        self.notes = notes
        self.modelFeedback = modelFeedback
        self.usedCloudAI = usedCloudAI
        self.createdAt = createdAt
    }
}

@Model
final class TagalogSkillSignal {
    var dayStart: Date = Date()
    var attemptsCount: Int = 0
    var avgRating: Double = 0
    var minutesPracticed: Double = 0

    init(dayStart: Date, attemptsCount: Int = 0, avgRating: Double = 0, minutesPracticed: Double = 0) {
        self.dayStart = dayStart
        self.attemptsCount = attemptsCount
        self.avgRating = avgRating
        self.minutesPracticed = minutesPracticed
    }
}

@Model
final class TagalogProficiency {
    var speakingLevelRaw: String = CEFRLevel.a1.rawValue
    var comprehensionLevelRaw: String = CEFRLevel.a1.rawValue
    var speakingUpdatedAt: Date?
    var comprehensionUpdatedAt: Date?
    var evidenceNotes: String = "Starting conservative at A1 until there is enough practice evidence."

    var speakingLevel: CEFRLevel {
        get { CEFRLevel(rawValue: speakingLevelRaw) ?? .a1 }
        set { speakingLevelRaw = newValue.rawValue }
    }

    var comprehensionLevel: CEFRLevel {
        get { CEFRLevel(rawValue: comprehensionLevelRaw) ?? .a1 }
        set { comprehensionLevelRaw = newValue.rawValue }
    }

    init(
        speaking: CEFRLevel = .a1,
        comprehension: CEFRLevel = .a1,
        evidenceNotes: String = "Starting conservative at A1 until there is enough practice evidence."
    ) {
        self.speakingLevelRaw = speaking.rawValue
        self.comprehensionLevelRaw = comprehension.rawValue
        self.evidenceNotes = evidenceNotes
    }
}

// MARK: - Settings helpers

enum DewSettingsStore {
    static func gratitudeSettings(in context: ModelContext) -> GratitudeSettings {
        let descriptor = FetchDescriptor<GratitudeSettings>()
        if let existing = try? context.fetch(descriptor).first {
            return existing
        }
        let created = GratitudeSettings()
        context.insert(created)
        return created
    }

    static func tagalogSettings(in context: ModelContext) -> TagalogSettings {
        let descriptor = FetchDescriptor<TagalogSettings>()
        if let existing = try? context.fetch(descriptor).first {
            return existing
        }
        let created = TagalogSettings()
        context.insert(created)
        return created
    }

    static func tagalogProficiency(in context: ModelContext) -> TagalogProficiency {
        let descriptor = FetchDescriptor<TagalogProficiency>()
        if let existing = try? context.fetch(descriptor).first {
            return existing
        }
        let created = TagalogProficiency()
        context.insert(created)
        return created
    }
}

enum RoutineCompletionService {
    /// Marks every enabled Tagalog-practice routine scheduled for `day` as complete via linked session.
    @discardableResult
    static func completeTagalogLinkedSession(
        on day: Date,
        in context: ModelContext,
        at completedAt: Date = Date()
    ) -> Int {
        let dayStart = DewDay.start(of: day)
        let descriptor = FetchDescriptor<Routine>(sortBy: [SortDescriptor(\.sortIndex)])
        guard let routines = try? context.fetch(descriptor) else { return 0 }

        var updated = 0
        for routine in routines where routine.kind == .tagalogPractice && routine.isScheduled(on: day) {
            let existing = (routine.checks ?? []).first { Calendar.current.isDate($0.dayStart, inSameDayAs: dayStart) }
            if let existing {
                if existing.completedAt == nil {
                    existing.completedAt = completedAt
                    existing.completionSource = .linkedSession
                    updated += 1
                }
            } else {
                context.insert(RoutineCheck(
                    routine: routine,
                    dayStart: dayStart,
                    completedAt: completedAt,
                    source: .linkedSession
                ))
                updated += 1
            }
        }
        try? context.save()
        return updated
    }

    static func check(for routine: Routine, on day: Date) -> RoutineCheck? {
        let dayStart = DewDay.start(of: day)
        return (routine.checks ?? []).first { Calendar.current.isDate($0.dayStart, inSameDayAs: dayStart) }
    }

    static func toggleManual(routine: Routine, on day: Date, in context: ModelContext) {
        guard routine.kind == .manual else { return }
        let dayStart = DewDay.start(of: day)
        if let existing = check(for: routine, on: day) {
            if existing.completedAt == nil {
                existing.completedAt = Date()
                existing.completionSource = .manual
            } else {
                existing.completedAt = nil
            }
        } else {
            context.insert(RoutineCheck(
                routine: routine,
                dayStart: dayStart,
                completedAt: Date(),
                source: .manual
            ))
        }
        try? context.save()
    }

    /// Marks a single timer routine complete for `day` (idempotent).
    @discardableResult
    static func completeTimer(
        routine: Routine,
        on day: Date,
        in context: ModelContext,
        at completedAt: Date = Date()
    ) -> Bool {
        guard routine.kind == .timer else { return false }
        let dayStart = DewDay.start(of: day)
        if let existing = check(for: routine, on: day) {
            if existing.completedAt == nil {
                existing.completedAt = completedAt
                existing.completionSource = .timer
                try? context.save()
                return true
            }
            return false
        }
        context.insert(RoutineCheck(
            routine: routine,
            dayStart: dayStart,
            completedAt: completedAt,
            source: .timer
        ))
        try? context.save()
        return true
    }

    /// Completes a timer routine by persisted UUID (used after background / notification).
    @discardableResult
    static func completeTimer(
        routineID: UUID,
        on day: Date,
        in context: ModelContext,
        at completedAt: Date = Date()
    ) -> Bool {
        let descriptor = FetchDescriptor<Routine>()
        guard let routines = try? context.fetch(descriptor),
              let routine = routines.first(where: { $0.id == routineID }) else {
            return false
        }
        return completeTimer(routine: routine, on: day, in: context, at: completedAt)
    }

    /// Clears today's completion for a timer routine (homepage Undo).
    static func clearTimerCompletion(routine: Routine, on day: Date, in context: ModelContext) {
        guard routine.kind == .timer, let existing = check(for: routine, on: day) else { return }
        existing.completedAt = nil
        try? context.save()
    }
}
