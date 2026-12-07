import SwiftUI
import SwiftData
import CoreText
import UserNotifications

@main
struct Calorie_TrackerApp: App {
    let container: ModelContainer
    /// Retained strongly — `UNUserNotificationCenter.delegate` is weak.
    private let notificationDelegate = DewNotificationDelegate()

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
        // Warm timer session so persisted countdown restores immediately.
        _ = RoutineTimerSession.shared

        let builtContainer: ModelContainer
        do {
            let config = ModelConfiguration(
                cloudKitDatabase: .private("iCloud.ewew.design.Calorie-Tracker")
            )
            builtContainer = try ModelContainer(
                for: FoodEntry.self, SavedFood.self, UserSettings.self, WeightEntry.self,
                    Routine.self, RoutineCheck.self,
                    GratitudeSettings.self, GratitudeEntry.self,
                    TagalogSettings.self, TagalogAttempt.self, TagalogSkillSignal.self, TagalogProficiency.self,
                configurations: config
            )
        } catch {
            fatalError("Failed to create ModelContainer: \(error)")
        }
        container = builtContainer

        DataMigration.migrateIfNeeded(to: builtContainer.mainContext)
        notificationDelegate.container = builtContainer
        UNUserNotificationCenter.current().delegate = notificationDelegate
        RoutineTimerSession.shared.reconcileIfNeeded(in: builtContainer.mainContext)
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

/// Marks timer routines complete when the fire notification is delivered or opened.
final class DewNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    var container: ModelContainer?

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        await handleTimerNotificationIfNeeded(notification)
        return [.banner, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        await handleTimerNotificationIfNeeded(response.notification)
    }

    @MainActor
    private func handleTimerNotificationIfNeeded(_ notification: UNNotification) async {
        let userInfo = notification.request.content.userInfo
        guard (userInfo["kind"] as? String) == "routineTimer" else { return }
        guard let container else { return }
        RoutineTimerSession.shared.handleTimerNotification(in: container.mainContext)
    }
}
