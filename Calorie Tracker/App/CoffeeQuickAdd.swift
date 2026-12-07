import SwiftUI
import SwiftData
#if os(iOS)
import UIKit
#endif

/// Shared coffee quick-add math + persisted prefs (same path as Add Food → Quick Add).
enum CoffeeQuickAdd {
    static let sugarDefaultsKey = "dew.coffee.sugarEnabled"
    static let milkDefaultsKey = "dew.coffee.milkEnabled"

    /// Black coffee base when milk is off.
    static let blackCalories = 5
    /// With milk (default).
    static let milkCalories = 100
    /// Sugar / sweet add-on.
    static let sugarCalories = 50

    static func calories(milk: Bool, sugar: Bool) -> Int {
        (milk ? milkCalories : blackCalories) + (sugar ? sugarCalories : 0)
    }

    static func name(milk: Bool, sugar: Bool) -> String {
        var parts = ["Coffee"]
        if milk { parts.append("Milk") }
        if sugar { parts.append("Sweet") }
        return parts.count == 1 ? "Black Coffee" : parts.joined(separator: " + ")
    }

    static func addEntry(
        milk: Bool,
        sugar: Bool,
        on date: Date,
        in context: ModelContext
    ) {
        let now = Date()
        let cal = Calendar.current
        let comps = cal.dateComponents([.hour, .minute, .second], from: now)
        let finalDate = cal.date(
            bySettingHour: comps.hour ?? 0,
            minute: comps.minute ?? 0,
            second: comps.second ?? 0,
            of: date
        ) ?? date

        context.insert(FoodEntry(
            name: name(milk: milk, sugar: sugar),
            calories: calories(milk: milk, sugar: sugar),
            date: finalDate
        ))
        try? context.save()
    }
}

/// Homepage one-tap coffee: toggle sugar (remembered), add with same calories as Add Food preset.
struct HomeCoffeeQuickAdd: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(CoffeeQuickAdd.sugarDefaultsKey) private var sugarEnabled = false
    @AppStorage(CoffeeQuickAdd.milkDefaultsKey) private var milkEnabled = true

    let selectedDate: Date
    @State private var didAddFlash = false

    private var totalCalories: Int {
        CoffeeQuickAdd.calories(milk: milkEnabled, sugar: sugarEnabled)
    }

    var body: some View {
        HStack(spacing: 12) {
            LucideIcon(type: .coffee, size: 18, color: .white)
                .frame(width: 40, height: 40)
                .background(Color.scarlet, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text("Coffee")
                    .font(.hostGrotesk(16, weight: .semibold))
                    .foregroundStyle(Color.textPrimary)
                Text("\(totalCalories) cal")
                    .font(.hostGrotesk(13))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.easeInOut(duration: 0.15), value: totalCalories)
            }

            Spacer(minLength: 8)

            Button {
                withAnimation(.easeInOut(duration: 0.15)) {
                    sugarEnabled.toggle()
                }
            } label: {
                Text(sugarEnabled ? "Sugar" : "No sugar")
                    .font(.hostGrotesk(13, weight: .semibold))
                    .foregroundStyle(sugarEnabled ? .white : Color.textPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background {
                        Capsule(style: .continuous)
                            .fill(sugarEnabled ? Color.scarlet : Color.clear)
                            .background {
                                if !sugarEnabled {
                                    Capsule(style: .continuous)
                                        .fill(.regularMaterial)
                                }
                            }
                            .overlay {
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        sugarEnabled ? Color.clear : Color.glassStroke(opacity: 0.4),
                                        lineWidth: 0.5
                                    )
                            }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(sugarEnabled ? "Sugar on" : "Sugar off")
            .accessibilityHint("Toggle sugar for coffee")

            Button {
                addCoffee()
            } label: {
                Group {
                    if didAddFlash {
                        Image(systemName: "checkmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                    } else {
                        Text("Add")
                            .font(.hostGrotesk(14, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(minWidth: 52)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.scarlet, in: Capsule(style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add coffee")
        }
        .padding(12)
        .glassInset(cornerRadius: 16)
    }

    private func addCoffee() {
        CoffeeQuickAdd.addEntry(
            milk: milkEnabled,
            sugar: sugarEnabled,
            on: selectedDate,
            in: modelContext
        )
        didAddFlash = true
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        #endif
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            didAddFlash = false
        }
    }
}
