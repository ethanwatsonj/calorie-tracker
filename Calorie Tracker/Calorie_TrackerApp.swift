import SwiftUI
import SwiftData
import CoreText

@main
struct Calorie_TrackerApp: App {
    let container: ModelContainer

    init() {
        let fontFiles = [
            ("Manrope-VariableFont_wght", "ttf"),
            ("HostGrotesk-VariableFont_wght", "ttf")
        ]
        for (name, ext) in fontFiles {
            if let fontURL = Bundle.main.url(forResource: name, withExtension: ext) {
                CTFontManagerRegisterFontsForURL(fontURL as CFURL, .process, nil)
            }
        }

        // Warm reachability for Tagalog cloud degrade path.
        _ = PathReachability.shared

        do {
            let config = ModelConfiguration(
                cloudKitDatabase: .private("iCloud.ewew.design.Calorie-Tracker")
            )
            container = try ModelContainer(
                for: FoodEntry.self, SavedFood.self, UserSettings.self, WeightEntry.self,
                    Routine.self, RoutineCheck.self,
                    GratitudeSettings.self, GratitudeEntry.self,
                    TagalogSettings.self, TagalogAttempt.self, TagalogSkillSignal.self, TagalogProficiency.self,
                configurations: config
            )
        } catch {
            fatalError("Failed to create ModelContainer: \(error)")
        }

        DataMigration.migrateIfNeeded(to: container.mainContext)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
            #if os(macOS)
                .frame(minWidth: 720, minHeight: 520)
            #endif
        }
        .modelContainer(container)
        #if os(macOS)
        .defaultSize(width: 820, height: 600)
        #endif
    }
}
