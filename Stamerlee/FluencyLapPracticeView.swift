import SwiftUI
import Speech
import AVFoundation

public struct FluencyLapPracticeView: View {
    @Bindable public var state: AppState
    @State private var showAnalysis: Bool = false
    @State private var scoredWords: Int = 0
    @State private var spokenWordsCount: Int = 0
    @State private var fetchedWords: [String] = []
    @State private var isLoading: Bool = true
    @State private var errorMessage: String?

    public init(state: AppState) {
        self.state = state
    }

    private var analysisSubtitle: String {
        guard spokenWordsCount > 0 else {
            return "No words were spoken during this session."
        }
        return "Great job completing your 60-second daily challenge!"
    }

    private var analysisScoreText: String {
        guard spokenWordsCount > 0, !fetchedWords.isEmpty else { return "0.0" }
        let ratio = min(1.0, Double(spokenWordsCount) / Double(fetchedWords.count))
        let score = (ratio * 10.0 * 10.0).rounded() / 10.0
        return String(format: "%.1f", score)
    }

    private var analysisAffirmation: String {
        if spokenWordsCount >= 10 { return "Awesome pace today!!" }
        if spokenWordsCount > 0 { return "Great effort today!!" }
        return "Try again whenever you're ready!"
    }

    public var body: some View {
        Group {
            if showAnalysis {
                ZStack(alignment: .top) {
                    StamerleeTheme.backgroundDark.ignoresSafeArea()

                    BackgroundImagesDecorationView()

                    ExerciseAnalysisSkeletonView(
                        scoreText: analysisScoreText,
                        maxScoreText: "/ 10",
                        subtitle: analysisSubtitle,
                        affirmation: analysisAffirmation,
                        onDone: {
                            state.completeFluencyLap()
                            state.navigate(to: .homeDashboard, forward: false)
                        }
                    )
                }
            } else if isLoading && fetchedWords.isEmpty {
                loadingView
            } else if let errorMessage, fetchedWords.isEmpty {
                errorView(message: errorMessage)
            } else {
                FluencyLapHandsFreeView(
                    words: fetchedWords,
                    durationSeconds: 60,
                    onBack: {
                        state.navigate(to: .homeDashboard, forward: false)
                    },
                    onFinish: { completedCount in
                        spokenWordsCount = completedCount
                        scoredWords = completedCount
                        state.fluencyLapPreviousWordCount = completedCount
                        if completedCount > state.fluencyLapPersonalBest {
                            state.fluencyLapPersonalBest = completedCount
                        }
                        state.completeFluencyLap()
                        showAnalysis = true
                    }
                )
            }
        }
        .task {
            await loadWords()
        }
    }

    private var loadingView: some View {
        ZStack(alignment: .top) {
            StamerleeTheme.backgroundDark.ignoresSafeArea()
            BackgroundImagesDecorationView()

            VStack(spacing: 0) {
                HStack {
                    BackNavButton {
                        state.navigate(to: .homeDashboard, forward: false)
                    }
                    Spacer()
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)

                Spacer()

                VStack(spacing: 16) {
                    ProgressView()
                        .scaleEffect(1.2)
                        .tint(.white)
                    Text("Fetching random words...")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.85))
                }

                Spacer()
            }
        }
        .preferredColorScheme(.dark)
    }

    private func errorView(message: String) -> some View {
        ZStack(alignment: .top) {
            StamerleeTheme.backgroundDark.ignoresSafeArea()
            BackgroundImagesDecorationView()

            VStack(spacing: 0) {
                HStack {
                    BackNavButton {
                        state.navigate(to: .homeDashboard, forward: false)
                    }
                    Spacer()
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)

                Spacer()

                VStack(spacing: 16) {
                    Text(message)
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)

                    PrimaryActionButton(title: "Try Again") {
                        Task { await loadWords() }
                    }
                    .padding(.horizontal, 48)
                }

                Spacer()
            }
        }
        .preferredColorScheme(.dark)
    }

    @MainActor
    private func loadWords() async {
        if let cached = state.prefetchedFluencyLapWords, !cached.isEmpty {
            fetchedWords = cached
            errorMessage = nil
            isLoading = false
            state.prefetchedFluencyLapWords = nil
            state.prefetchFluencyLapWords(force: true)
            return
        }
        isLoading = true
        errorMessage = nil
        do {
            fetchedWords = try await state.getOrFetchFluencyLapWords()
        } catch {
            fetchedWords = []
            errorMessage = "Could not load random words right now. Please check your internet connection and try again."
        }
        isLoading = false
    }
}

private struct FluencyLapHandsFreeView: View {
    let words: [String]
    let durationSeconds: Int
    let onBack: () -> Void
    let onFinish: (Int) -> Void

    @State private var currentWordIndex = 0
    @State private var wordsCompleted = 0
    @State private var timeRemaining: Int
    @State private var timerTask: Task<Void, Never>?
    @State private var detector = ContinuousWordDetector()
    @State private var matchedWordOffset = 0
    @State private var isListening = false
    @State private var hasStartedTimer = false
    @State private var liveHeardText: String = ""
    @State private var statusMessage: String?
    @State private var isChecking = false

    init(
        words: [String],
        durationSeconds: Int = 60,
        onBack: @escaping () -> Void,
        onFinish: @escaping (Int) -> Void
    ) {
        self.words = words
        self.durationSeconds = durationSeconds
        self.onBack = onBack
        self.onFinish = onFinish
        _timeRemaining = State(initialValue: durationSeconds)
    }

    private var currentWord: String {
        guard !words.isEmpty else { return "" }
        return words[currentWordIndex % words.count]
    }

    var body: some View {
        ZStack(alignment: .top) {
            StamerleeTheme.backgroundDark
                .ignoresSafeArea()

            BackgroundImagesDecorationView()

            VStack(spacing: 0) {
                HStack {
                    BackNavButton(action: {
                        stopSession()
                        onBack()
                    })
                    Spacer()
                }
                .padding(.top, 8)
                .padding(.bottom, 12)

                timerProgressBar

                Spacer(minLength: 24)

                VStack(spacing: 14) {
                    Text(currentWord)
                        .font(.system(size: 52, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .shadow(color: StamerleeTheme.primaryBlue.opacity(0.45), radius: 14)
                        .multilineTextAlignment(.center)
                        .id(currentWordIndex)
                        .transition(.opacity.combined(with: .scale(scale: 0.94)))

                    if wordsCompleted == 0 {
                        Text("Speak the word aloud")
                            .font(.system(size: 16, weight: .medium, design: .rounded))
                            .foregroundStyle(Color(red: 205 / 255, green: 200 / 255, blue: 235 / 255))
                    }

                    if isChecking {
                        HStack(spacing: 8) {
                            ProgressView()
                                .scaleEffect(0.85)
                                .tint(.white)
                            Text("Checking...")
                                .font(.system(size: 13.5, weight: .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        .padding(.top, 4)
                    } else if isListening && !liveHeardText.isEmpty {
                        Text("Heard: \"\(liveHeardText)\"")
                            .font(.system(size: 13.5, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.85))
                            .multilineTextAlignment(.center)
                    } else if let statusMessage {
                        Text(statusMessage)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.8))
                            .multilineTextAlignment(.center)
                            .padding(.top, 4)
                    }
                }

                Spacer(minLength: 24)

                UniversalMicrophoneButton(isListening: isListening, disabled: isChecking) {
                    toggleMic()
                }
                .padding(.bottom, 12)

                Text(isChecking ? "Checking your word..." : (isListening ? "Listening... speak the word" : (wordsCompleted == 0 ? "Tap mic to speak the first word" : "Tap mic to speak the next word")))
                    .font(.system(size: 13.5, weight: .regular, design: .rounded))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.bottom, 16)

                PrimaryActionButton(title: "Finish") {
                    finishSession()
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.bottom, 16)
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
        }
        .preferredColorScheme(.dark)
        .onDisappear {
            stopSession()
        }
    }

    private var timerProgressBar: some View {
        VStack(spacing: 8) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "stopwatch.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(timeRemaining <= 10 ? Color(red: 255 / 255, green: 110 / 255, blue: 110 / 255) : Color(red: 180 / 255, green: 165 / 255, blue: 255 / 255))
                    Text("\(timeRemaining)s")
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(timeRemaining <= 10 ? Color(red: 255 / 255, green: 120 / 255, blue: 120 / 255) : .white)
                }

                Spacer()

                Text("60s Daily Challenge")
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Color(red: 194 / 255, green: 192 / 255, blue: 218 / 255))
            }

            GeometryReader { geo in
                let width = geo.size.width
                let progress = CGFloat(durationSeconds - timeRemaining) / CGFloat(max(durationSeconds, 1))
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.12))
                        .frame(height: 6)

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 160 / 255, green: 130 / 255, blue: 255 / 255),
                                    Color(red: 90 / 255, green: 200 / 255, blue: 255 / 255)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(6, width * progress), height: 6)
                        .animation(.linear(duration: 1.0), value: timeRemaining)
                }
            }
            .frame(height: 6)
        }
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    private func toggleMic() {
        if isListening {
            stopAndFallbackCheck()
        } else {
            startListeningForWord()
        }
    }

    private func startTimerIfNeeded() {
        guard !hasStartedTimer else { return }
        hasStartedTimer = true
        timeRemaining = durationSeconds
        timerTask?.cancel()
        timerTask = Task { @MainActor in
            while timeRemaining > 0 && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled else { break }
                timeRemaining -= 1
            }
            if timeRemaining == 0 && !Task.isCancelled {
                finishSession()
            }
        }
    }

    private func startListeningForWord() {
        startTimerIfNeeded()
        matchedWordOffset = 0
        liveHeardText = ""
        statusMessage = nil
        isListening = true
        UIImpactFeedbackGenerator(style: .light).impactOccurred()

        Task { @MainActor in
            do {
                try await detector.start(
                    onTranscript: { transcript in
                        handleTranscriptUpdate(transcript)
                    },
                    onNoMatchFlush: {
                        stopAndFallbackCheck()
                    }
                )
            } catch {
                isListening = false
                let nsError = error as NSError
                if nsError.domain == "ContinuousWordDetector" && nsError.code == 1 {
                    statusMessage = "Enable Microphone & Speech Recognition in Settings."
                } else {
                    statusMessage = "Mic error: \(error.localizedDescription)"
                }
            }
        }
    }

    private func stopListeningOnly() {
        isListening = false
        liveHeardText = ""
        detector.stop(deleteRecording: true)
    }

    private func stopAndFallbackCheck() {
        guard isListening else { return }
        isListening = false
        isChecking = true
        let targetWord = currentWord
        let heardSnapshot = liveHeardText.trimmingCharacters(in: .whitespacesAndNewlines)
        let recordedURL = detector.stop(deleteRecording: false)
        liveHeardText = ""

        Task { @MainActor in
            defer {
                isChecking = false
                if let recordedURL {
                    try? FileManager.default.removeItem(at: recordedURL)
                }
            }

            if !heardSnapshot.isEmpty, Self.transcriptMatches(heardSnapshot, target: targetWord) {
                advanceMatchedWord()
                return
            }

            if let recordedURL,
               let result = try? await StutterDetectorClient().analyzeAudio(fileURL: recordedURL) {
                let whisperText = result.transcript.map(\.word).joined(separator: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !whisperText.isEmpty && Self.transcriptMatches(whisperText, target: targetWord) {
                    advanceMatchedWord()
                    return
                }
                if !whisperText.isEmpty {
                    statusMessage = "Heard \"\(whisperText)\" — tap mic & try \"\(targetWord)\""
                    return
                }
            }

            if !heardSnapshot.isEmpty {
                statusMessage = "Heard \"\(heardSnapshot)\" — tap mic & try \"\(targetWord)\""
            } else {
                statusMessage = "Didn't catch \"\(targetWord)\" — tap mic & speak aloud"
            }
        }
    }

    private func advanceMatchedWord() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        statusMessage = nil
        liveHeardText = ""
        withAnimation(.easeInOut(duration: 0.16)) {
            wordsCompleted += 1
            currentWordIndex += 1
        }
    }

    private func stopSession() {
        timerTask?.cancel()
        timerTask = nil
        isListening = false
        liveHeardText = ""
        detector.stop(deleteRecording: true)
    }

    private func finishSession() {
        stopSession()
        onFinish(wordsCompleted)
    }

    private func handleTranscriptUpdate(_ transcript: String) {
        guard isListening else { return }
        liveHeardText = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = Self.normalize(currentWord)
        guard !target.isEmpty else { return }

        let spokenTokens = transcript
            .split(whereSeparator: { $0.isWhitespace })
            .map { Self.normalize(String($0)) }
            .filter { !$0.isEmpty }

        guard spokenTokens.count > matchedWordOffset else { return }

        for idx in matchedWordOffset..<spokenTokens.count {
            if Self.matches(spokenTokens[idx], target: target) {
                matchedWordOffset = idx + 1
                stopListeningOnly()
                advanceMatchedWord()
                break
            }
        }
    }

    private static func transcriptMatches(_ transcript: String, target: String) -> Bool {
        let normalizedTarget = normalize(target)
        guard !normalizedTarget.isEmpty else { return false }
        return transcript
            .split(whereSeparator: { $0.isWhitespace })
            .map { normalize(String($0)) }
            .filter { !$0.isEmpty }
            .contains { matches($0, target: normalizedTarget) }
    }

    private static func normalize(_ word: String) -> String {
        word.lowercased()
            .trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
    }

    private static func matches(_ spoken: String, target: String) -> Bool {
        if spoken == target { return true }
        if target.count >= 4 && (spoken.contains(target) || target.contains(spoken)) {
            return true
        }
        return levenshtein(spoken, target) <= 1
    }

    private static func levenshtein(_ a: String, _ b: String) -> Int {
        let aChars = Array(a)
        let bChars = Array(b)
        if aChars.isEmpty { return bChars.count }
        if bChars.isEmpty { return aChars.count }
        var prev = Array(0...bChars.count)
        for (i, ca) in aChars.enumerated() {
            var curr = [i + 1]
            for (j, cb) in bChars.enumerated() {
                let cost = ca == cb ? 0 : 1
                curr.append(min(prev[j + 1] + 1, curr[j] + 1, prev[j] + cost))
            }
            prev = curr
        }
        return prev[bChars.count]
    }
}

@MainActor
private final class ContinuousWordDetector {
    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var speechRecognizer: SFSpeechRecognizer?
    private var currentAudioFile: AVAudioFile?
    private var currentRecordingURL: URL?
    private var vadFlushTask: Task<Void, Never>?
    private var isRunning = false
    private var hasDetectedSpeech = false
    private var lastSpeechTime: Date = .distantPast
    private var onTranscript: ((String) -> Void)?
    private var onNoMatchFlush: (() -> Void)?

    func start(onTranscript: @escaping (String) -> Void, onNoMatchFlush: @escaping () -> Void) async throws {
        stop(deleteRecording: true)
        self.onTranscript = onTranscript
        self.onNoMatchFlush = onNoMatchFlush
        self.hasDetectedSpeech = false
        self.lastSpeechTime = .distantPast

        let micGranted = await AVAudioApplication.requestRecordPermission()
        guard micGranted else {
            throw NSError(domain: "ContinuousWordDetector", code: 1)
        }

        let speechStatus = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        if speechStatus == .authorized {
            let current = SFSpeechRecognizer(locale: Locale.current)
            let recognizer = (current?.isAvailable == true) ? current : SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
            self.speechRecognizer = (recognizer?.isAvailable == true) ? recognizer : nil
        } else {
            self.speechRecognizer = nil
        }

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .duckOthers])
        try session.setActive(true)

        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw NSError(domain: "ContinuousWordDetector", code: 4, userInfo: [NSLocalizedDescriptionKey: "Microphone audio format is unavailable."])
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("dailychallenge-\(UUID().uuidString).wav")
        let audioFile = try? AVAudioFile(forWriting: url, settings: format.settings)
        self.currentAudioFile = audioFile
        self.currentRecordingURL = audioFile != nil ? url : nil

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        self.recognitionRequest = request
        self.audioEngine = engine
        self.isRunning = true

        if let speechRecognizer {
            recognitionTask = speechRecognizer.recognitionTask(with: request) { [weak self] result, error in
                guard let self else { return }
                if let result {
                    let text = result.bestTranscription.formattedString
                    let isFinal = result.isFinal
                    Task { @MainActor in
                        self.onTranscript?(text)
                        if isFinal && self.isRunning {
                            self.onNoMatchFlush?()
                        }
                    }
                } else if error != nil {
                    Task { @MainActor in
                        if self.isRunning && self.hasDetectedSpeech {
                            self.onNoMatchFlush?()
                        }
                    }
                }
            }
        }

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self, weak request, weak audioFile] buffer, _ in
            guard let self else { return }
            try? audioFile?.write(from: buffer)
            request?.append(buffer)

            if let channelData = buffer.floatChannelData?[0] {
                let frameLength = Int(buffer.frameLength)
                if frameLength > 0 {
                    var sum: Float = 0
                    for i in 0..<frameLength {
                        let s = channelData[i]
                        sum += s * s
                    }
                    let rms = sqrt(sum / Float(frameLength))
                    let db = 20 * log10(max(rms, 1e-6))
                    if db > -55.0 {
                        Task { @MainActor [weak self] in
                            self?.hasDetectedSpeech = true
                            self?.lastSpeechTime = Date()
                        }
                    }
                }
            }
        }

        engine.prepare()
        try engine.start()

        startVADFlushMonitor()
    }

    private func startVADFlushMonitor() {
        vadFlushTask?.cancel()
        let startedAt = Date()
        vadFlushTask = Task { @MainActor [weak self] in
            while let self, !Task.isCancelled, self.isRunning {
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled, self.isRunning else { break }
                let silenceElapsed = Date().timeIntervalSince(self.lastSpeechTime)
                let totalElapsed = Date().timeIntervalSince(startedAt)
                if (self.hasDetectedSpeech && silenceElapsed >= 0.85) || totalElapsed >= 6.0 {
                    self.hasDetectedSpeech = false
                    self.recognitionRequest?.endAudio()
                    self.onNoMatchFlush?()
                    break
                }
            }
        }
    }

    @discardableResult
    func stop(deleteRecording: Bool) -> URL? {
        isRunning = false
        vadFlushTask?.cancel()
        vadFlushTask = nil
        if let engine = audioEngine {
            if engine.isRunning {
                engine.stop()
            }
            engine.inputNode.removeTap(onBus: 0)
        }
        audioEngine = nil
        currentAudioFile = nil
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil

        let url = currentRecordingURL
        currentRecordingURL = nil
        if deleteRecording, let url {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return url
    }
}

public struct SpeakPracticeScreen: View {
    let prompts: [String]
    let smallHeaderPrompts: [String]?
    let instruction: String?
    let onBack: () -> Void
    let onFinish: () -> Void
    let allowsMultilinePrompt: Bool
    let showBackgroundImages: Bool
    let timerDurationSeconds: Int?
    let showProgressCounter: Bool
    let showMicrophonePrompt: Bool
    let loopPrompts: Bool
    let checkingStatusText: String
    let onWordsCompletedCount: ((Int) -> Void)?
    let onPromptRecorded: ((_ index: Int, _ displayPrompt: String, _ audioURL: URL) async -> (passed: Bool, feedback: String?))?
    let onPromptSkipped: ((_ index: Int, _ displayPrompt: String) -> Void)?

    @State private var currentWordIndex = 0
    @State private var isListening = false
    @State private var advanceTask: Task<Void, Never>?
    @State private var timeRemaining = 60
    @State private var sessionTimerTask: Task<Void, Never>?
    @State private var wordsCompleted = 0
    @State private var audioRecorder = SpeechAudioRecorder()
    @State private var recordingStartTask: Task<Void, Never>?
    @State private var spokenProgress: Double = 0.0
    @State private var failedAttemptsForCurrentWord: Int = 0
    @State private var alignmentFeedback: String?
    @State private var isCheckingAlignment = false

    public init(
        prompts: [String],
        smallHeaderPrompts: [String]? = nil,
        instruction: String? = nil,
        allowsMultilinePrompt: Bool = false,
        showBackgroundImages: Bool = false,
        timerDurationSeconds: Int? = nil,
        showProgressCounter: Bool = true,
        showMicrophonePrompt: Bool = true,
        loopPrompts: Bool = false,
        checkingStatusText: String = "Checking vowel stretch...",
        onBack: @escaping () -> Void,
        onFinish: @escaping () -> Void,
        onWordsCompletedCount: ((Int) -> Void)? = nil,
        onPromptRecorded: ((_ index: Int, _ displayPrompt: String, _ audioURL: URL) async -> (passed: Bool, feedback: String?))? = nil,
        onPromptSkipped: ((_ index: Int, _ displayPrompt: String) -> Void)? = nil
    ) {
        self.prompts = prompts
        self.smallHeaderPrompts = smallHeaderPrompts
        self.instruction = instruction
        self.allowsMultilinePrompt = allowsMultilinePrompt
        self.showBackgroundImages = showBackgroundImages
        self.timerDurationSeconds = timerDurationSeconds
        self.showProgressCounter = showProgressCounter
        self.showMicrophonePrompt = showMicrophonePrompt
        self.loopPrompts = loopPrompts
        self.checkingStatusText = checkingStatusText
        self.onBack = onBack
        self.onFinish = onFinish
        self.onWordsCompletedCount = onWordsCompletedCount
        self.onPromptRecorded = onPromptRecorded
        self.onPromptSkipped = onPromptSkipped
    }

    private var promptCount: Int {
        max(prompts.count, 1)
    }

    private var currentPrompt: String {
        guard !prompts.isEmpty else { return "" }
        return prompts[min(currentWordIndex, prompts.count - 1)]
    }

    private var currentHeaderPrompt: String? {
        guard let smallHeaderPrompts, !smallHeaderPrompts.isEmpty else { return nil }
        return smallHeaderPrompts[min(currentWordIndex, smallHeaderPrompts.count - 1)]
    }

    public var body: some View {
        ZStack(alignment: .top) {
            StamerleeTheme.backgroundDark
                .ignoresSafeArea()

            if showBackgroundImages {
                BackgroundImagesDecorationView()
            }

            VStack(spacing: 0) {
                topBar

                if let duration = timerDurationSeconds {
                    timerProgressBar(duration: duration)
                }

                if let instruction, !instruction.isEmpty {
                    Text(instruction)
                        .font(.system(size: 15, weight: .regular, design: .rounded))
                        .foregroundStyle(.white)
                        .lineSpacing(5)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 28)
                }

                Spacer(minLength: 12)

                promptDisplay

                if showProgressCounter {
                    progress
                        .padding(.top, 22)
                }

                if isCheckingAlignment {
                    HStack(spacing: 8) {
                        ProgressView()
                            .scaleEffect(0.85)
                            .tint(.white)
                        Text(checkingStatusText)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .padding(.top, 12)
                } else if let alignmentFeedback {
                    Text(alignmentFeedback)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.14))
                        .clipShape(Capsule())
                        .padding(.top, 12)
                }

                if failedAttemptsForCurrentWord >= 4, !isCheckingAlignment {
                    Button {
                        onPromptSkipped?(currentWordIndex, currentPrompt)
                        withAnimation(.easeInOut(duration: 0.2)) {
                            alignmentFeedback = nil
                            spokenProgress = 0.0
                            failedAttemptsForCurrentWord = 0
                            advanceWord()
                        }
                    } label: {
                        Text("Skip Word")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(StamerleeTheme.accentPurpleLight)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Color.white.opacity(0.1))
                            .clipShape(Capsule())
                    }
                    .padding(.top, 8)
                }

                Spacer(minLength: 16)

                microphoneControl

                if showMicrophonePrompt {
                    Text(allowsMultilinePrompt ? "Tap and speak the prompt" : "Tap and speak the word")
                        .font(.system(size: 14, weight: .regular, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.top, 8)
                }

                PrimaryActionButton(title: "Finish") {
                    finishPractice()
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 16)
                .padding(.bottom, 12)
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if let duration = timerDurationSeconds {
                timeRemaining = duration
                sessionTimerTask?.cancel()
                sessionTimerTask = Task { @MainActor in
                    while timeRemaining > 0 && !Task.isCancelled {
                        try? await Task.sleep(nanoseconds: 1_000_000_000)
                        guard !Task.isCancelled else { break }
                        timeRemaining -= 1
                    }
                    if timeRemaining == 0 {
                        finishPractice()
                    }
                }
            }
        }
        .onDisappear {
            advanceTask?.cancel()
            sessionTimerTask?.cancel()
            recordingStartTask?.cancel()
            audioRecorder.cancelRecording()
        }
    }

    private var topBar: some View {
        HStack {
            BackNavButton {
                advanceTask?.cancel()
                onBack()
            }

            Spacer()
        }
    }

    private var promptDisplay: some View {
        let prompt = currentPrompt
        let highlightedCount: Int = {
            guard !prompt.isEmpty else { return 0 }
            if onPromptRecorded != nil, spokenProgress > 0 {
                return min(prompt.count, max(1, Int(round(spokenProgress * Double(prompt.count)))))
            }
            return 1
        }()
        let highlighted = (
            Text(String(prompt.prefix(highlightedCount)))
                .foregroundStyle(StamerleeTheme.accentPurpleLight)
            + Text(String(prompt.dropFirst(highlightedCount)))
                .foregroundStyle(.white)
        )
        .font(.system(size: promptFontSize, weight: .bold, design: .rounded))
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.7)
        .lineLimit(allowsMultilinePrompt ? 4 : 1)
        .frame(maxWidth: .infinity)
        .animation(.linear(duration: 0.1), value: highlightedCount)

        return VStack(spacing: 8) {
            if let headerPrompt = currentHeaderPrompt {
                Text(headerPrompt)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(allowsMultilinePrompt ? 3 : 1)
            }
            highlighted
        }
        .id(currentWordIndex)
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
    }

    private var promptFontSize: CGFloat {
        if !allowsMultilinePrompt {
            return 46
        }
        return currentPrompt.count > 42 ? 24 : 28
    }

    private var progress: some View {
        VStack(spacing: 10) {
            Text("\(currentWordIndex + 1) of \(promptCount)")
                .font(.system(size: 13, weight: .regular, design: .rounded))
                .foregroundStyle(.white)

            HStack(spacing: 7) {
                ForEach(0..<min(promptCount, 8), id: \.self) { index in
                    Circle()
                        .fill(index == currentWordIndex % min(promptCount, 8) ? .white : Color(red: 80 / 255, green: 79 / 255, blue: 111 / 255))
                        .frame(width: 7, height: 7)
                }
            }
        }
    }

    private var microphoneControl: some View {
        UniversalMicrophoneButton(isListening: isListening, disabled: false) {
            toggleListening()
        }
    }

    private func toggleListening() {
        if isListening {
            // Person hits mic again: stop recording & evaluate or advance
            advanceTask?.cancel()
            stopListeningAndAdvance()
        } else {
            startListening()
        }
    }

    private func startListening() {
        guard !isListening else { return }

        advanceTask?.cancel()
        recordingStartTask?.cancel()
        alignmentFeedback = nil
        spokenProgress = 0.0

        withAnimation(.easeInOut(duration: 0.22)) {
            isListening = true
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()

        if onPromptRecorded != nil {
            recordingStartTask = Task { @MainActor in
                do {
                    _ = try await audioRecorder.startRecording()
                    guard !Task.isCancelled, isListening else { return }
                    advanceTask = Task { @MainActor in
                        var hasDetectedSpeech = false
                        var silentTicks = 0
                        let maxTicks = 80 // 8.0s max

                        for _ in 0..<maxTicks {
                            try? await Task.sleep(for: .milliseconds(100))
                            guard !Task.isCancelled, isListening else { return }

                            if let db = audioRecorder.averagePowerDecibels() {
                                if db > -38.0 {
                                    hasDetectedSpeech = true
                                    silentTicks = 0
                                    spokenProgress = min(1.0, spokenProgress + 0.045)
                                } else if hasDetectedSpeech {
                                    silentTicks += 1
                                    // ~0.8s of silence after speaking -> auto-stop & check alignment
                                    if silentTicks >= 8 {
                                        break
                                    }
                                }
                            }
                        }

                        guard !Task.isCancelled, isListening else { return }
                        stopListeningAndAdvance()
                    }
                } catch {
                    isListening = false
                    alignmentFeedback = error.localizedDescription
                }
            }
        } else {
            advanceTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled else { return }
                stopListeningAndAdvance()
            }
        }
    }

    @MainActor
    private func stopListeningAndAdvance() {
        let indexSnapshot = currentWordIndex
        let promptSnapshot = currentPrompt
        let pendingStart = recordingStartTask
        recordingStartTask = nil

        withAnimation(.easeInOut(duration: 0.25)) {
            isListening = false
        }

        if let onPromptRecorded {
            Task { @MainActor in
                await pendingStart?.value
                if let recordedURL = audioRecorder.stopRecording() {
                    isCheckingAlignment = true
                    let outcome = await onPromptRecorded(indexSnapshot, promptSnapshot, recordedURL)
                    try? FileManager.default.removeItem(at: recordedURL)
                    isCheckingAlignment = false
                    withAnimation(.easeInOut(duration: 0.2)) {
                        alignmentFeedback = outcome.feedback
                        spokenProgress = 0.0
                        if outcome.passed {
                            failedAttemptsForCurrentWord = 0
                            advanceWord()
                        } else {
                            failedAttemptsForCurrentWord += 1
                        }
                    }
                } else {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        advanceWord()
                    }
                }
            }
        } else {
            withAnimation(.easeInOut(duration: 0.25)) {
                advanceWord()
            }
        }
    }

    private func timerProgressBar(duration: Int) -> some View {
        VStack(spacing: 8) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "stopwatch.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(timeRemaining <= 10 ? Color(red: 255 / 255, green: 110 / 255, blue: 110 / 255) : Color(red: 180 / 255, green: 165 / 255, blue: 255 / 255))
                    Text("\(timeRemaining)s")
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(timeRemaining <= 10 ? Color(red: 255 / 255, green: 120 / 255, blue: 120 / 255) : .white)
                }

                Spacer()

                Text("60s Daily Challenge")
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Color(red: 194 / 255, green: 192 / 255, blue: 218 / 255))
            }

            GeometryReader { geo in
                let width = geo.size.width
                let progress = CGFloat(duration - timeRemaining) / CGFloat(max(duration, 1))
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.12))
                        .frame(height: 6)

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 160 / 255, green: 130 / 255, blue: 255 / 255),
                                    Color(red: 90 / 255, green: 200 / 255, blue: 255 / 255)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(6, width * progress), height: 6)
                        .animation(.linear(duration: 1.0), value: timeRemaining)
                }
            }
            .frame(height: 6)
        }
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    private func advanceWord() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        wordsCompleted += 1
        onWordsCompletedCount?(wordsCompleted)
        if loopPrompts {
            currentWordIndex = (currentWordIndex + 1) % promptCount
        } else if currentWordIndex + 1 < promptCount {
            currentWordIndex += 1
        } else {
            finishPractice()
        }
    }

    private func finishPractice() {
        advanceTask?.cancel()
        sessionTimerTask?.cancel()
        isListening = false
        onFinish()
    }
}
