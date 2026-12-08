import SwiftUI
import SwiftData

struct RoutinesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Routine.sortIndex) private var routines: [Routine]

    @Binding var selectedDate: Date
    var onOpenTagalog: (() -> Void)?

    @State private var showingEditor = false
    @State private var editingRoutine: Routine?
    @State private var timerRoutine: Routine?

    private var scheduledToday: [Routine] {
        routines.filter { $0.isScheduled(on: selectedDate) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Routines")
                    .font(.hostGrotesk(18, weight: .semibold))
                Spacer()
                Button {
                    editingRoutine = nil
                    showingEditor = true
                } label: {
                    LucideIcon(type: .plus, size: 16, color: .textPrimary)
                        .glassCircleButton(size: 34)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add a routine")
            }
            .padding(.horizontal, 20)

            if scheduledToday.isEmpty {
                emptyState
                    .padding(.horizontal, 20)
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(scheduledToday, id: \.persistentModelID) { routine in
                        RoutineRow(
                            routine: routine,
                            selectedDate: selectedDate,
                            onOpenTagalog: onOpenTagalog,
                            onOpenTimer: { timerRoutine = routine },
                            onEdit: {
                                editingRoutine = routine
                                showingEditor = true
                            }
                        )
                    }
                }
                .padding(.horizontal, 20)
            }

            Spacer(minLength: 40)
        }
        .onAppear {
            RoutineTimerSession.shared.reconcileIfNeeded(in: modelContext)
        }
        .sheet(isPresented: $showingEditor) {
            RoutineEditorSheet(routine: editingRoutine)
        }
        .fullScreenCover(isPresented: Binding(
            get: { timerRoutine != nil },
            set: { if !$0 { timerRoutine = nil } }
        )) {
            if let timerRoutine {
                RoutineTimerView(routine: timerRoutine, selectedDate: selectedDate)
            }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("No routines yet")
                .font(.hostGrotesk(17, weight: .semibold))
            Text("Add the ones you actually do — e.g. wash face, or a 15‑minute yoga timer. Nothing is pre-installed.")
                .font(.hostGrotesk(14))
                .foregroundStyle(.secondary)
            Button {
                editingRoutine = nil
                showingEditor = true
            } label: {
                Text("Add a routine")
                    .font(.hostGrotesk(15, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Color.scarlet, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 18, shadow: false)
    }
}

struct RoutineRow: View {
    @Environment(\.modelContext) private var modelContext
    let routine: Routine
    let selectedDate: Date
    var onOpenTagalog: (() -> Void)?
    var onOpenTimer: (() -> Void)?
    var onEdit: () -> Void

    private var timerSession: RoutineTimerSession { .shared }

    private var check: RoutineCheck? {
        RoutineCompletionService.check(for: routine, on: selectedDate)
    }

    private var isComplete: Bool {
        check?.completedAt != nil
    }

    private var timerActive: Bool {
        timerSession.isRunning(routineID: routine.id)
    }

    private var timerCounting: Bool {
        timerActive && !timerSession.isPaused
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(routine.title)
                    .font(.hostGrotesk(16, weight: .medium))
                    .foregroundStyle(isComplete && !timerActive ? Color.textPrimary.opacity(0.55) : Color.textPrimary)
                Text(subtitle)
                    .font(.hostGrotesk(12))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { handleRowTap() }
            .contextMenu {
                Button("Edit") { onEdit() }
            }

            Button {
                handleAction()
            } label: {
                Text(actionLabel)
                    .font(.hostGrotesk(14, weight: .semibold))
                    .foregroundStyle(actionIsAccent ? Color.scarlet : Color.textPrimary.opacity(0.45))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(actionLabel)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .glassInset(cornerRadius: 14)
        .onChange(of: timerSession.remainingSeconds) { _, remaining in
            guard timerActive, remaining <= 0 else { return }
            _ = timerSession.reconcileIfNeeded(in: modelContext)
        }
    }

    private var actionLabel: String {
        switch routine.kind {
        case .manual:
            return isComplete ? "Undo" : "Done"
        case .tagalogPractice:
            return isComplete ? "Again" : "Practice"
        case .timer:
            return timerCounting ? "Pause" : "Start"
        }
    }

    private var actionIsAccent: Bool {
        switch routine.kind {
        case .timer:
            return !timerCounting
        default:
            return !isComplete
        }
    }

    private var subtitle: String {
        switch routine.kind {
        case .manual:
            return isComplete ? "Done for today" : "Mark when finished"
        case .tagalogPractice:
            return isComplete ? "Practice done" : "Tagalog session"
        case .timer:
            if timerActive {
                let remaining = timerSession.remainingSeconds
                let m = remaining / 60
                let s = remaining % 60
                let clock = String(format: "%d:%02d", m, s)
                return timerCounting ? "Running · \(clock) left" : "Paused · \(clock) left"
            }
            if isComplete { return "Done · \(routine.resolvedTimerMinutes) min" }
            return "\(routine.resolvedTimerMinutes) min"
        }
    }

    private func handleRowTap() {
        switch routine.kind {
        case .timer:
            onOpenTimer?()
        case .tagalogPractice:
            onOpenTagalog?()
        case .manual:
            onEdit()
        }
    }

    private func handleAction() {
        switch routine.kind {
        case .manual:
            RoutineCompletionService.toggleManual(routine: routine, on: selectedDate, in: modelContext)
        case .tagalogPractice:
            onOpenTagalog?()
        case .timer:
            if timerActive {
                if timerSession.isPaused {
                    timerSession.resume()
                } else {
                    timerSession.pause()
                }
            } else {
                timerSession.start(routine: routine, on: selectedDate)
            }
        }
    }
}

struct RoutineEditorSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Routine.sortIndex) private var routines: [Routine]

    let routine: Routine?

    @State private var title = ""
    @State private var detail = ""
    @State private var kind: RoutineKind = .manual
    @State private var scheduleKind: RoutineScheduleKind = .daily
    @State private var isEnabled = true
    @State private var timerMinutes = 15

    private var isEditing: Bool { routine != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $title)
                    TextField("Optional note", text: $detail, axis: .vertical)
                        .lineLimit(2...4)
                }

                Section("Kind") {
                    Picker("Kind", selection: $kind) {
                        ForEach(RoutineKind.allCases) { item in
                            Text(item.label).tag(item)
                        }
                    }
                    Text(kind.detail)
                        .font(.hostGrotesk(12))
                        .foregroundStyle(.secondary)

                    if kind == .timer {
                        Stepper(value: $timerMinutes, in: 1...180) {
                            Text("Duration: \(timerMinutes) min")
                        }
                    }
                }

                Section("Schedule") {
                    Picker("Schedule", selection: $scheduleKind) {
                        ForEach(RoutineScheduleKind.allCases.filter { $0 != .customWeekdays }) { item in
                            Text(item.label).tag(item)
                        }
                    }
                    Toggle("Enabled", isOn: $isEnabled)
                }

                if isEditing {
                    Section {
                        Button("Delete routine", role: .destructive) {
                            if let routine {
                                if RoutineTimerSession.shared.isRunning(routineID: routine.id) {
                                    RoutineTimerSession.shared.cancel()
                                }
                                modelContext.delete(routine)
                                try? modelContext.save()
                            }
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(isEditing ? "Edit routine" : "New routine")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.scarlet)
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let routine {
                    title = routine.title
                    detail = routine.detail
                    kind = routine.kind
                    scheduleKind = routine.scheduleKind
                    isEnabled = routine.isEnabled
                    timerMinutes = routine.resolvedTimerMinutes
                } else if kind == .timer {
                    timerMinutes = 15
                }
            }
            .onChange(of: kind) { _, newKind in
                if newKind == .timer, timerMinutes < 1 {
                    timerMinutes = 15
                }
            }
        }
        .themedSheet()
    }

    private func save() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let minutes = min(max(timerMinutes, 1), 180)

        if let routine {
            routine.title = trimmed
            routine.detail = detail
            routine.kind = kind
            routine.scheduleKind = scheduleKind
            routine.isEnabled = isEnabled
            routine.timerDurationMinutes = minutes
        } else {
            let nextIndex = (routines.map(\.sortIndex).max() ?? -1) + 1
            modelContext.insert(Routine(
                title: trimmed,
                detail: detail,
                kind: kind,
                sortIndex: nextIndex,
                scheduleKind: scheduleKind,
                timerDurationMinutes: minutes
            ))
        }
        try? modelContext.save()
        dismiss()
    }
}
