import SwiftUI
import SwiftData

/// Routines scheduled for the selected day — start/complete from home, not a siloed module.
struct DayRoutinesSection: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Routine.sortIndex) private var routines: [Routine]

    let selectedDate: Date
    var onOpenTagalog: () -> Void
    var onOpenTimer: (Routine) -> Void
    var onEditRoutine: (Routine) -> Void

    private var scheduled: [Routine] {
        routines.filter { $0.isScheduled(on: selectedDate) }
    }

    var body: some View {
        Group {
            if !scheduled.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Routines")
                        .font(.hostGrotesk(13, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)

                    VStack(spacing: 8) {
                        ForEach(scheduled, id: \.persistentModelID) { routine in
                            RoutineRow(
                                routine: routine,
                                selectedDate: selectedDate,
                                onOpenTagalog: onOpenTagalog,
                                onOpenTimer: { onOpenTimer(routine) },
                                onEdit: { onEditRoutine(routine) }
                            )
                        }
                    }
                }
                .onAppear {
                    RoutineTimerSession.shared.reconcileIfNeeded(in: modelContext)
                }
                .onChange(of: RoutineTimerSession.shared.remainingSeconds) { _, remaining in
                    guard remaining <= 0, RoutineTimerSession.shared.isActive else { return }
                    _ = RoutineTimerSession.shared.reconcileIfNeeded(in: modelContext)
                }
            }
        }
    }
}

struct DayGratitudeSection: View {
    @Query(sort: \GratitudeEntry.createdAt, order: .reverse) private var entries: [GratitudeEntry]

    let selectedDate: Date
    var onOpen: () -> Void

    private var todaysNotes: [GratitudeEntry] {
        let day = DewDay.start(of: selectedDate)
        return entries.filter {
            Calendar.current.isDate($0.dayStart, inSameDayAs: day) && !$0.isEmpty
        }
    }

    private var subtitle: String {
        let count = todaysNotes.count
        if count == 0 { return "A quiet moment when you’re ready" }
        if count == 1 { return "1 note today" }
        return "\(count) notes today"
    }

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                Image(systemName: "heart")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Color.scarlet)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Gratitude")
                        .font(.hostGrotesk(16, weight: .medium))
                        .foregroundStyle(Color.textPrimary)
                    Text(subtitle)
                        .font(.hostGrotesk(12))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.textPrimary.opacity(0.25))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .glassInset(cornerRadius: 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct DaySectionHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.hostGrotesk(13, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }
}
