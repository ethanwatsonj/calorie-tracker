import SwiftUI
import SwiftData

struct RoutineTimerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    let routine: Routine
    let selectedDate: Date

    private var session: RoutineTimerSession { .shared }

    @State private var didAutoComplete = false

    private var isThisSession: Bool {
        session.isRunning(routineID: routine.id)
    }

    private var displayRemaining: Int {
        if isThisSession {
            return session.remainingSeconds
        }
        return routine.resolvedTimerMinutes * 60
    }

    private var displayProgress: Double {
        if isThisSession {
            return session.progress
        }
        return 0
    }

    private var isRunning: Bool {
        isThisSession && !session.isPaused
    }

    private var isPaused: Bool {
        isThisSession && session.isPaused
    }

    var body: some View {
        NavigationStack {
            ZStack {
                GlassBackgroundView()

                VStack(spacing: 28) {
                    VStack(spacing: 6) {
                        Text(routine.title)
                            .font(.hostGrotesk(22, weight: .semibold))
                            .foregroundStyle(Color.textPrimary)
                            .multilineTextAlignment(.center)
                        Text(statusLabel)
                            .font(.hostGrotesk(14))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 12)

                    timerRing
                        .frame(maxWidth: 320)
                        .aspectRatio(1, contentMode: .fit)
                        .padding(.horizontal, 28)

                    controls
                        .padding(.horizontal, 24)

                    Spacer(minLength: 12)
                }
                .padding(.bottom, 24)
            }
            .navigationTitle("Timer")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isThisSession ? "Hide" : "Close") {
                        dismiss()
                    }
                }
            }
            .onAppear {
                reconcile()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    reconcile()
                    session.endBackgroundGrace()
                } else if phase == .background {
                    session.beginBackgroundGrace()
                }
            }
            .onChange(of: session.remainingSeconds) { _, remaining in
                if isThisSession, remaining <= 0, !didAutoComplete {
                    reconcile()
                }
            }
        }
        .themedSheet()
    }

    private var statusLabel: String {
        if didAutoComplete || (!isThisSession && RoutineCompletionService.check(for: routine, on: selectedDate)?.completedAt != nil && session.snapshot == nil) {
            return "Done for today"
        }
        if isPaused {
            return "Paused · \(routine.resolvedTimerMinutes) min session"
        }
        if isRunning {
            return "In progress"
        }
        return "\(routine.resolvedTimerMinutes) minutes"
    }

    private var timerRing: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let line: CGFloat = 14
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.10), lineWidth: line)
                    .background {
                        Circle()
                            .fill(.ultraThinMaterial)
                            .padding(line / 2)
                    }

                Circle()
                    .trim(from: 0, to: displayProgress)
                    .stroke(
                        Color.scarlet,
                        style: StrokeStyle(lineWidth: line, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.2), value: displayProgress)

                VStack(spacing: 4) {
                    Text(formatTime(displayRemaining))
                        .font(.hostGrotesk(48, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Color.textPrimary)
                        .contentTransition(.numericText())

                    Text(isPaused ? "paused" : isRunning ? "remaining" : "ready")
                        .font(.hostGrotesk(14))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: size, height: size)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private var controls: some View {
        if didAutoComplete {
            Button {
                dismiss()
            } label: {
                Text("Done")
                    .font(.hostGrotesk(16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(Color.scarlet, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
        } else if !isThisSession {
            Button {
                session.start(routine: routine, on: selectedDate)
            } label: {
                Text("Start")
                    .font(.hostGrotesk(16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(Color.scarlet, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
        } else {
            HStack(spacing: 10) {
                Button {
                    if isPaused {
                        session.resume()
                    } else {
                        session.pause()
                    }
                } label: {
                    Text(isPaused ? "Resume" : "Pause")
                        .font(.hostGrotesk(15, weight: .semibold))
                        .foregroundStyle(Color.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .glassInset(cornerRadius: 14)
                }
                .buttonStyle(.plain)

                Button {
                    session.finishEarly(in: modelContext)
                    didAutoComplete = true
                } label: {
                    Text("Finish")
                        .font(.hostGrotesk(15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.scarlet, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            Button {
                session.cancel()
            } label: {
                Text("Cancel timer")
                    .font(.hostGrotesk(13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
            .buttonStyle(.plain)
        }
    }

    private func reconcile() {
        let completed = session.reconcileIfNeeded(in: modelContext)
        if completed {
            didAutoComplete = true
        }
        // If this routine’s wall-clock session just expired while we weren’t looking.
        if session.snapshot == nil,
           let check = RoutineCompletionService.check(for: routine, on: selectedDate),
           check.completedAt != nil {
            didAutoComplete = true
        }
    }

    private func formatTime(_ totalSeconds: Int) -> String {
        let seconds = max(0, totalSeconds)
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d:%02d", m, s)
    }
}
