import SwiftUI
import SwiftData
import Speech
import AVFoundation

struct TagalogPracticeView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TagalogAttempt.createdAt, order: .reverse) private var attempts: [TagalogAttempt]
    @Query private var tagalogSettingsRows: [TagalogSettings]
    @Query private var proficiencyRows: [TagalogProficiency]
    @Query(sort: \TagalogSkillSignal.dayStart, order: .reverse) private var skillSignals: [TagalogSkillSignal]

    let selectedDate: Date
    var embeddedInShell: Bool = true
    var onSessionComplete: (() -> Void)? = nil

    @State private var prompt: TagalogSeedPrompt = TagalogSeedDeck.nextPrompt()
    @State private var recognizer = LocaleSpeechRecognizer(localeIdentifier: "fil_PH")
    @State private var rating = 2
    @State private var notes = ""
    @State private var feedback = ""
    @State private var statusMessage: String?
    @State private var isRequestingCloud = false
    @State private var didSaveAttempt = false
    @State private var sessionStartedAt = Date()
    @State private var synthesizer = AVSpeechSynthesizer()

    private var settings: TagalogSettings {
        if let first = tagalogSettingsRows.first { return first }
        return DewSettingsStore.tagalogSettings(in: modelContext)
    }

    private var proficiency: TagalogProficiency {
        if let first = proficiencyRows.first { return first }
        return DewSettingsStore.tagalogProficiency(in: modelContext)
    }

    private var cloudCallsToday: Int {
        let start = DewDay.start(of: Date())
        return attempts.filter {
            Calendar.current.isDate($0.createdAt, inSameDayAs: start) && $0.usedCloudAI
        }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if embeddedInShell {
                proficiencyHeader
            }

            promptCard

            transcriptSection

            ratingRow

            if !feedback.isEmpty {
                Text(feedback)
                    .font(.hostGrotesk(15))
                    .foregroundStyle(Color.textPrimary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassInset(cornerRadius: 14)
            }

            if let statusMessage {
                Text(statusMessage)
                    .font(.hostGrotesk(13))
                    .foregroundStyle(.secondary)
            }

            actionRow

            Spacer(minLength: 24)
        }
        .padding(.horizontal, embeddedInShell ? 20 : 0)
        .onAppear {
            _ = settings
            _ = proficiency
            recognizer = LocaleSpeechRecognizer(localeIdentifier: settings.voiceInputLocale)
            sessionStartedAt = Date()
        }
    }

    private var proficiencyHeader: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Speaking \(proficiency.speakingLevel.rawValue)")
                    .font(.hostGrotesk(15, weight: .semibold))
                Text("Comprehension \(proficiency.comprehensionLevel.rawValue)")
                    .font(.hostGrotesk(13))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if settings.allowCloudAI {
                Text(DewAPIKeyStore.hasKey ? "Cloud AI on" : "Needs API key")
                    .font(.hostGrotesk(12, weight: .medium))
                    .foregroundStyle(DewAPIKeyStore.hasKey ? Color.ringGood : .secondary)
            } else {
                Text("Cloud AI off")
                    .font(.hostGrotesk(12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 4)
    }

    private var promptCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(prompt.filipino)
                .font(.hostGrotesk(28, weight: .semibold))
                .foregroundStyle(Color.textPrimary)
            Text(prompt.english)
                .font(.hostGrotesk(15))
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Button {
                    speakPrompt()
                } label: {
                    Label("Hear", systemImage: "speaker.wave.2")
                        .font(.hostGrotesk(14, weight: .medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .glassInset(cornerRadius: 12)
                }
                .buttonStyle(.plain)
                .disabled(!settings.ttsEnabled)

                Button {
                    nextPrompt()
                } label: {
                    Text("Next line")
                        .font(.hostGrotesk(14, weight: .medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .glassInset(cornerRadius: 12)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 18, shadow: false)
    }

    private var transcriptSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(recognizer.isRecording ? "Listening…" : "Your attempt")
                .font(.hostGrotesk(13, weight: .medium))
                .foregroundStyle(.secondary)

            Text(recognizer.transcript.isEmpty ? "Tap Speak, then say the line." : recognizer.transcript)
                .font(.hostGrotesk(17))
                .foregroundStyle(recognizer.transcript.isEmpty ? .secondary : Color.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .glassInset(cornerRadius: 14)
        }
    }

    private var ratingRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How clear was that?")
                .font(.hostGrotesk(13, weight: .medium))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                ForEach([(1, "Rough"), (2, "Ok"), (3, "Clear")], id: \.0) { value, label in
                    Button {
                        rating = value
                    } label: {
                        Text(label)
                            .font(.hostGrotesk(14, weight: rating == value ? .semibold : .medium))
                            .foregroundStyle(rating == value ? .white : Color.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(rating == value ? Color.scarlet : Color.clear)
                                    .background {
                                        if rating != value {
                                            GlassInsetBackground(cornerRadius: 12)
                                        }
                                    }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var actionRow: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    toggleListening()
                } label: {
                    Label(recognizer.isRecording ? "Stop" : "Speak", systemImage: recognizer.isRecording ? "stop.fill" : "mic.fill")
                        .font(.hostGrotesk(15, weight: .semibold))
                        .foregroundStyle(Color.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .glassInset(cornerRadius: 14)
                }
                .buttonStyle(.plain)

                Button {
                    Task { await saveAttempt(requestCloud: true) }
                } label: {
                    if isRequestingCloud {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    } else {
                        Text("Save attempt")
                            .font(.hostGrotesk(15, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.scarlet, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
                .buttonStyle(.plain)
                .disabled(isRequestingCloud)
            }

            Button {
                Task { await finishSession() }
            } label: {
                Text(didSaveAttempt ? "Done for now" : "Done for now (skip reply)")
                    .font(.hostGrotesk(14, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.plain)
        }
    }

    private func nextPrompt() {
        prompt = TagalogSeedDeck.nextPrompt(after: prompt.id, favoring: proficiency.speakingLevel)
        recognizer.reset()
        feedback = ""
        notes = ""
        statusMessage = nil
        didSaveAttempt = false
        rating = 2
    }

    private func speakPrompt() {
        guard settings.ttsEnabled else { return }
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: prompt.filipino)
        utterance.voice = AVSpeechSynthesisVoice(language: "fil-PH")
            ?? AVSpeechSynthesisVoice(language: "tl-PH")
            ?? AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9
        synthesizer.speak(utterance)
    }

    private func toggleListening() {
        if recognizer.isRecording {
            recognizer.finishListening()
            return
        }
        Task {
            let speechStatus = await withCheckedContinuation { cont in
                SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0) }
            }
            guard speechStatus == .authorized else {
                statusMessage = "Speech recognition permission is needed for Tagalog practice."
                return
            }
            let micGranted = await AVAudioApplication.requestRecordPermission()
            guard micGranted else {
                statusMessage = "Microphone permission is needed for Tagalog practice."
                return
            }
            await MainActor.run {
                recognizer = LocaleSpeechRecognizer(
                    localeIdentifier: settings.voiceInputLocale,
                    preferOnDevice: !settings.allowCloudAI
                )
                recognizer.start()
            }
        }
    }

    @MainActor
    private func saveAttempt(requestCloud: Bool) async {
        if recognizer.isRecording {
            recognizer.finishListening()
        }

        var modelFeedback = ""
        var usedCloud = false
        statusMessage = nil

        if requestCloud {
            isRequestingCloud = true
            defer { isRequestingCloud = false }
            do {
                let reply = try await TagalogCloudAIClient().requestCorrection(
                    prompt: prompt,
                    transcript: recognizer.transcript,
                    rating: rating,
                    allowCloudAI: settings.allowCloudAI,
                    softDailyCap: settings.softDailyCloudCap,
                    cloudCallsToday: cloudCallsToday
                )
                modelFeedback = reply
                feedback = reply
                usedCloud = true
            } catch {
                statusMessage = error.localizedDescription
            }
        }

        let attempt = TagalogAttempt(
            promptID: prompt.id,
            promptFilipino: prompt.filipino,
            promptEnglish: prompt.english,
            transcriptIn: recognizer.transcript,
            mode: .speak,
            rating: rating,
            notes: notes,
            modelFeedback: modelFeedback,
            usedCloudAI: usedCloud
        )
        modelContext.insert(attempt)
        updateSkillSignal()
        updateProficiencyEvidence()
        didSaveAttempt = true
        try? modelContext.save()
    }

    @MainActor
    private func finishSession() async {
        if !didSaveAttempt {
            await saveAttempt(requestCloud: false)
        }
        _ = RoutineCompletionService.completeTagalogLinkedSession(on: selectedDate, in: modelContext)
        statusMessage = "Session saved. Tagalog routines for this day are marked done."
        onSessionComplete?()
    }

    private func updateSkillSignal() {
        let dayStart = DewDay.start(of: selectedDate)
        let todays = attempts.filter { Calendar.current.isDate($0.createdAt, inSameDayAs: dayStart) }
        // Include the attempt we just inserted (query may lag one frame).
        let count = todays.count + (didSaveAttempt ? 0 : 1)
        let avg: Double = {
            let ratings = todays.map(\.rating) + [rating]
            return Double(ratings.reduce(0, +)) / Double(max(ratings.count, 1))
        }()
        let minutes = max(Date().timeIntervalSince(sessionStartedAt) / 60.0, 0.5)

        if let existing = skillSignals.first(where: { Calendar.current.isDate($0.dayStart, inSameDayAs: dayStart) }) {
            existing.attemptsCount = max(existing.attemptsCount + 1, count)
            existing.avgRating = avg
            existing.minutesPracticed += minutes
        } else {
            modelContext.insert(TagalogSkillSignal(
                dayStart: dayStart,
                attemptsCount: max(count, 1),
                avgRating: avg,
                minutesPracticed: minutes
            ))
        }
    }

    private func updateProficiencyEvidence() {
        // Conservative: only nudge evidence notes; levels stay rare/manual-ish from aggregates later.
        let recent = Array(attempts.prefix(12))
        let clearCount = recent.filter { $0.rating >= 3 }.count
        if clearCount >= 8, proficiency.speakingLevel == .a1 {
            proficiency.speakingLevel = .a2
            proficiency.speakingUpdatedAt = Date()
            proficiency.evidenceNotes = "Moved speaking to A2 after several clear attempts."
        } else if rating == 1 {
            proficiency.evidenceNotes = "Recent rough attempt on “\(prompt.filipino)” — keep that line in rotation."
        }
    }
}

/// Speech recognizer with a configurable locale (Tagalog / Filipino).
@Observable
final class LocaleSpeechRecognizer {
    var transcript = ""
    var isRecording = false
    var didFinishListening = false

    private let speechRecognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()
    private var tapInstalled = false
    private let preferOnDevice: Bool

    init(localeIdentifier: String, preferOnDevice: Bool = false) {
        self.preferOnDevice = preferOnDevice
        let primary = SFSpeechRecognizer(locale: Locale(identifier: localeIdentifier))
        if primary?.isAvailable == true {
            speechRecognizer = primary
        } else if localeIdentifier != "en_US" {
            speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en_US"))
        } else {
            speechRecognizer = primary
        }
    }

    func reset() {
        stop()
        transcript = ""
        didFinishListening = false
    }

    func start() {
        guard !isRecording, let recognizer = speechRecognizer, recognizer.isAvailable else { return }

        didFinishListening = false
        recognitionTask?.cancel()
        recognitionTask = nil

        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            return
        }
        #endif

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        if preferOnDevice, recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        recognitionRequest = request

        let inputNode = audioEngine.inputNode
        if tapInstalled {
            inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.recognitionRequest?.append(buffer)
        }
        tapInstalled = true

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            inputNode.removeTap(onBus: 0)
            tapInstalled = false
            recognitionRequest = nil
            return
        }

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }
            DispatchQueue.main.async {
                if let result {
                    self.transcript = result.bestTranscription.formattedString
                    if result.isFinal {
                        self.endAudioCapture()
                        self.didFinishListening = true
                        self.recognitionTask = nil
                    }
                } else if error != nil {
                    self.endAudioCapture()
                    self.didFinishListening = true
                    self.recognitionTask = nil
                }
            }
        }

        isRecording = true
    }

    func finishListening() {
        endAudioCapture()
        didFinishListening = true
    }

    func stop() {
        endAudioCapture()
        recognitionTask?.cancel()
        recognitionTask = nil
        didFinishListening = false
    }

    private func endAudioCapture() {
        guard isRecording || tapInstalled else { return }
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        if tapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
        isRecording = false
    }
}
