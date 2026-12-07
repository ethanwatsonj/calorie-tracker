import Foundation
import SwiftData
import UserNotifications
#if os(iOS)
import UIKit
#endif

/// Persisted wall-clock timer so countdown survives leaving the page / backgrounding.
/// Completion is driven by end date + local notification + foreground reconcile — not a silent audio hack.
@Observable
@MainActor
final class RoutineTimerSession {
    static let shared = RoutineTimerSession()

    static let notificationID = "dew.routine.timer.complete"
    private static let storageKey = "dew.routine.timer.session"
    private static let pendingCompleteKey = "dew.routine.timer.pendingComplete"

    private(set) var snapshot: Snapshot?
    private(set) var now: Date = Date()

    private var tickTask: Task<Void, Never>?
    #if os(iOS)
    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid
    #endif

    struct Snapshot: Codable, Equatable {
        var routineID: UUID
        var routineTitle: String
        var dayStart: Date
        var durationSeconds: Int
        /// Absolute end instant while running; nil when paused.
        var endsAt: Date?
        /// Remaining seconds when paused.
        var remainingWhenPaused: TimeInterval?
        var startedAt: Date

        var isPaused: Bool { endsAt == nil }

        func remaining(at date: Date = Date()) -> TimeInterval {
            if let endsAt {
                return max(0, endsAt.timeIntervalSince(date))
            }
            return max(0, remainingWhenPaused ?? 0)
        }

        func progress(at date: Date = Date()) -> Double {
            guard durationSeconds > 0 else { return 1 }
            let elapsed = Double(durationSeconds) - remaining(at: date)
            return min(max(elapsed / Double(durationSeconds), 0), 1)
        }

        var isExpired: Bool {
            if let endsAt { return endsAt <= Date() }
            return (remainingWhenPaused ?? 0) <= 0
        }
    }

    struct PendingCompletion: Codable {
        var routineID: UUID
        var dayStart: Date
        var completedAt: Date
    }

    private init() {
        snapshot = Self.load()
        if snapshot != nil {
            startTicking()
        }
        requestNotificationAccessIfNeeded()
    }

    var isActive: Bool { snapshot != nil }

    var remainingSeconds: Int {
        guard let snapshot else { return 0 }
        return Int(ceil(snapshot.remaining(at: now)))
    }

    var progress: Double {
        snapshot?.progress(at: now) ?? 0
    }

    var isPaused: Bool {
        snapshot?.isPaused ?? true
    }

    func isRunning(routineID: UUID) -> Bool {
        snapshot?.routineID == routineID
    }

    // MARK: - Control

    func start(routine: Routine, on day: Date) {
        cancelNotification()
        let minutes = routine.resolvedTimerMinutes
        let duration = minutes * 60
        let dayStart = DewDay.start(of: day)
        let endsAt = Date().addingTimeInterval(TimeInterval(duration))
        let next = Snapshot(
            routineID: routine.id,
            routineTitle: routine.title,
            dayStart: dayStart,
            durationSeconds: duration,
            endsAt: endsAt,
            remainingWhenPaused: nil,
            startedAt: Date()
        )
        snapshot = next
        persist()
        scheduleCompletionNotification(for: next)
        startTicking()
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        #endif
    }

    func pause() {
        guard var snapshot, let endsAt = snapshot.endsAt else { return }
        snapshot.remainingWhenPaused = max(0, endsAt.timeIntervalSince(Date()))
        snapshot.endsAt = nil
        self.snapshot = snapshot
        persist()
        cancelNotification()
    }

    func resume() {
        guard var snapshot, snapshot.endsAt == nil else { return }
        let remaining = max(0, snapshot.remainingWhenPaused ?? 0)
        guard remaining > 0 else {
            finishExpired()
            return
        }
        snapshot.endsAt = Date().addingTimeInterval(remaining)
        snapshot.remainingWhenPaused = nil
        self.snapshot = snapshot
        persist()
        scheduleCompletionNotification(for: snapshot)
        startTicking()
    }

    /// Early complete — marks routine done and clears session.
    func finishEarly(in context: ModelContext) {
        guard let snapshot else { return }
        complete(snapshot: snapshot, in: context, at: Date())
        clearSession()
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }

    func cancel() {
        clearSession()
    }

    /// Call on appear / scene active: if wall-clock passed, complete the routine.
    @discardableResult
    func reconcileIfNeeded(in context: ModelContext) -> Bool {
        flushPendingCompletion(in: context)

        guard let snapshot else { return false }
        let remaining = snapshot.remaining(at: Date())
        if remaining <= 0.05 {
            complete(snapshot: snapshot, in: context, at: snapshot.endsAt ?? Date())
            clearSession()
            #if os(iOS)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            #endif
            return true
        }
        now = Date()
        if snapshot.endsAt != nil, tickTask == nil {
            startTicking()
        }
        return false
    }

    /// Called from notification delegate when the timer fire notification arrives or is tapped.
    func handleTimerNotification(in context: ModelContext) {
        if let snapshot {
            complete(snapshot: snapshot, in: context, at: Date())
            clearSession()
        } else if let pending = Self.loadPending() {
            _ = RoutineCompletionService.completeTimer(
                routineID: pending.routineID,
                on: pending.dayStart,
                in: context,
                at: pending.completedAt
            )
            Self.clearPending()
        }
    }

    // MARK: - Background

    func beginBackgroundGrace() {
        #if os(iOS)
        guard snapshot?.endsAt != nil else { return }
        endBackgroundGrace()
        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "DewRoutineTimer") { [weak self] in
            Task { @MainActor in
                self?.endBackgroundGrace()
            }
        }
        // Ensure notification is still scheduled for the absolute end time.
        if let snapshot {
            scheduleCompletionNotification(for: snapshot)
        }
        #endif
    }

    func endBackgroundGrace() {
        #if os(iOS)
        guard backgroundTaskID != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTaskID)
        backgroundTaskID = .invalid
        #endif
    }

    // MARK: - Private

    private func finishExpired() {
        // Tick loop will reconcile via view; here just clamp display.
        now = Date()
    }

    private func complete(snapshot: Snapshot, in context: ModelContext, at completedAt: Date) {
        let didComplete = RoutineCompletionService.completeTimer(
            routineID: snapshot.routineID,
            on: snapshot.dayStart,
            in: context,
            at: completedAt
        )
        if !didComplete {
            // Store pending in case the model wasn't ready yet.
            Self.savePending(PendingCompletion(
                routineID: snapshot.routineID,
                dayStart: snapshot.dayStart,
                completedAt: completedAt
            ))
        } else {
            Self.clearPending()
        }
        cancelNotification()
    }

    private func flushPendingCompletion(in context: ModelContext) {
        guard let pending = Self.loadPending() else { return }
        _ = RoutineCompletionService.completeTimer(
            routineID: pending.routineID,
            on: pending.dayStart,
            in: context,
            at: pending.completedAt
        )
        Self.clearPending()
    }

    private func clearSession() {
        tickTask?.cancel()
        tickTask = nil
        snapshot = nil
        persist()
        cancelNotification()
        endBackgroundGrace()
        now = Date()
    }

    private func startTicking() {
        tickTask?.cancel()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.now = Date()
                if let snapshot = self.snapshot, snapshot.remaining(at: self.now) <= 0, snapshot.endsAt != nil {
                    // Leave snapshot so the view can call reconcile and mark complete with ModelContext.
                    break
                }
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    private func persist() {
        if let snapshot, let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.storageKey)
        }
    }

    private static func load() -> Snapshot? {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    private static func savePending(_ pending: PendingCompletion) {
        if let data = try? JSONEncoder().encode(pending) {
            UserDefaults.standard.set(data, forKey: pendingCompleteKey)
        }
    }

    private static func loadPending() -> PendingCompletion? {
        guard let data = UserDefaults.standard.data(forKey: pendingCompleteKey) else { return nil }
        return try? JSONDecoder().decode(PendingCompletion.self, from: data)
    }

    private static func clearPending() {
        UserDefaults.standard.removeObject(forKey: pendingCompleteKey)
    }

    private func requestNotificationAccessIfNeeded() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    private func scheduleCompletionNotification(for snapshot: Snapshot) {
        cancelNotification()
        guard let endsAt = snapshot.endsAt else { return }
        let interval = endsAt.timeIntervalSince(Date())
        guard interval > 0.5 else { return }

        let content = UNMutableNotificationContent()
        content.title = "Dew"
        content.body = "\(snapshot.routineTitle) — time’s up."
        content.sound = .default
        content.userInfo = [
            "kind": "routineTimer",
            "routineID": snapshot.routineID.uuidString,
            "dayStart": snapshot.dayStart.timeIntervalSince1970
        ]

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    private func cancelNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [Self.notificationID])
    }
}
