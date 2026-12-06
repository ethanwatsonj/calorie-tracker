import SwiftUI

enum DayModule: String, CaseIterable, Identifiable {
    case calories
    case routines
    case tagalog
    case gratitude

    var id: String { rawValue }

    var title: String {
        switch self {
        case .calories: return "Calories"
        case .routines: return "Routines"
        case .tagalog: return "Tagalog"
        case .gratitude: return "Journal"
        }
    }
}

struct DayModuleRail: View {
    @Binding var selection: DayModule

    var body: some View {
        HStack(spacing: 4) {
            ForEach(DayModule.allCases) { module in
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        selection = module
                    }
                } label: {
                    Text(module.title)
                        .font(.hostGrotesk(13, weight: selection == module ? .semibold : .medium))
                        .foregroundStyle(selection == module ? Color.textPrimary : Color.textPrimary.opacity(0.45))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background {
                            if selection == module {
                                Capsule(style: .continuous)
                                    .fill(.regularMaterial)
                                    .overlay {
                                        Capsule(style: .continuous)
                                            .strokeBorder(Color.glassStroke(opacity: 0.4), lineWidth: 0.5)
                                    }
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Day modules")
    }
}
