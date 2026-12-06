import SwiftUI
import SwiftData

struct RoutinesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Routine.sortIndex) private var routines: [Routine]

    @Binding var selectedDate: Date
    var onOpenTagalog: (() -> Void)?

    @State private var showingEditor = false
    @State private var editingRoutine: Routine?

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
        .sheet(isPresented: $showingEditor) {
            RoutineEditorSheet(routine: editingRoutine)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("No routines yet")
                .font(.hostGrotesk(17, weight: .semibold))
            Text("Add the ones you actually do — e.g. wash face. Nothing is pre-installed.")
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

private struct RoutineRow: View {
    @Environment(\.modelContext) private var modelContext
    let routine: Routine
    let selectedDate: Date
    var onOpenTagalog: (() -> Void)?
    var onEdit: () -> Void

    private var check: RoutineCheck? {
        RoutineCompletionService.check(for: routine, on: selectedDate)
    }

    private var isComplete: Bool {
        check?.completedAt != nil
    }

    var body: some View {
        HStack(spacing: 12) {
            Button {
                handlePrimary()
            } label: {
                Image(systemName: isComplete ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24))
                    .foregroundStyle(isComplete ? Color.ringGood : Color.textPrimary.opacity(0.28))
            }
            .buttonStyle(.plain)
            .disabled(routine.kind == .tagalogPractice && !isComplete)
            .opacity(routine.kind == .tagalogPractice && !isComplete ? 0.55 : 1)

            Button {
                handlePrimary()
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(routine.title)
                        .font(.hostGrotesk(16, weight: .medium))
                        .foregroundStyle(Color.textPrimary)
                        .strikethrough(isComplete, color: .secondary)
                    Text(subtitle)
                        .font(.hostGrotesk(12))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onEdit) {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .glassInset(cornerRadius: 14)
    }

    private var subtitle: String {
        switch routine.kind {
        case .manual:
            return isComplete ? "Done" : "Tap to complete"
        case .tagalogPractice:
            return isComplete ? "Practice done" : "Opens Tagalog practice"
        }
    }

    private func handlePrimary() {
        switch routine.kind {
        case .manual:
            RoutineCompletionService.toggleManual(routine: routine, on: selectedDate, in: modelContext)
        case .tagalogPractice:
            onOpenTagalog?()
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
                }
            }
        }
        .themedSheet()
    }

    private func save() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if let routine {
            routine.title = trimmed
            routine.detail = detail
            routine.kind = kind
            routine.scheduleKind = scheduleKind
            routine.isEnabled = isEnabled
        } else {
            let nextIndex = (routines.map(\.sortIndex).max() ?? -1) + 1
            modelContext.insert(Routine(
                title: trimmed,
                detail: detail,
                kind: kind,
                sortIndex: nextIndex,
                scheduleKind: scheduleKind
            ))
        }
        try? modelContext.save()
        dismiss()
    }
}
