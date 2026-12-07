import SwiftUI

enum GlobalAddAction: String, Identifiable {
    case logFood
    case speakFood
    case newRoutine
    case tagalog
    case gratitude

    var id: String { rawValue }
}

/// One global + menu for the day — food, routines, Tagalog, gratitude.
struct GlobalAddSheet: View {
    @Environment(\.dismiss) private var dismiss
    var onSelect: (GlobalAddAction) -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                Text("Add to today")
                    .font(.hostGrotesk(13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 12)

                VStack(spacing: 8) {
                    addRow(
                        title: "Food",
                        subtitle: "Log something you ate",
                        systemImage: "fork.knife"
                    ) { pick(.logFood) }

                    addRow(
                        title: "Speak food",
                        subtitle: "Mic → name and calories",
                        systemImage: "mic.fill"
                    ) { pick(.speakFood) }
                }
                .padding(.horizontal, 16)

                sectionRule

                VStack(spacing: 8) {
                    addRow(
                        title: "Routine",
                        subtitle: "Something you want on the day",
                        systemImage: "checklist"
                    ) { pick(.newRoutine) }

                    addRow(
                        title: "Tagalog",
                        subtitle: "Start a practice session",
                        systemImage: "text.bubble"
                    ) { pick(.tagalog) }

                    addRow(
                        title: "Gratitude",
                        subtitle: "One prompt, a quiet free-write",
                        systemImage: "heart"
                    ) { pick(.gratitude) }
                }
                .padding(.horizontal, 16)

                Spacer(minLength: 12)
            }
            .navigationTitle("Add")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .themedSheet()
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var sectionRule: some View {
        Rectangle()
            .fill(Color.textPrimary.opacity(0.08))
            .frame(height: 1)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
    }

    private func addRow(
        title: String,
        subtitle: String,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Color.scarlet)
                    .frame(width: 36, height: 36)
                    .background {
                        Circle()
                            .fill(Color.scarlet.opacity(0.12))
                    }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.hostGrotesk(16, weight: .semibold))
                        .foregroundStyle(Color.textPrimary)
                    Text(subtitle)
                        .font(.hostGrotesk(13))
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

    private func pick(_ action: GlobalAddAction) {
        dismiss()
        // Let the sheet finish dismissing before presenting the next surface.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            onSelect(action)
        }
    }
}
