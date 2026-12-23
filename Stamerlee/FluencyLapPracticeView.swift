import SwiftUI
import Speech
import AVFoundation

// MARK: - Daily Challenge Practice View
/// Timed 60-second word-speaking challenge ("Fluency Lap") that loads a word pool,
/// hosts `FluencyLapHandsFreeView`, updates personal-best/previous fluent word counts,
/// and presents the end-of-lap analysis summary.
public struct FluencyLapPracticeView: View {
    @Bindable public var state: AppState
    @State private var showAnalysis: Bool = false
    @State private var spokenWordsCount: Int = 0
    @State private var fluentWordsCount: Int = 0
    @State private var stutteredWordsCount: Int = 0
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
        if stutteredWordsCount > 0 {
            return "You spoke \(spokenWordsCount) \(spokenWordsCount == 1 ? "word" : "words") — \(fluentWordsCount) without stuttering."
        }
        return "You spoke \(spokenWordsCount) \(spokenWordsCount == 1 ? "word" : "words") without stuttering!"
    }

    private var analysisScoreText: String {
        "\(fluentWordsCount)"
    }

    private var analysisUnitText: String {
        fluentWordsCount == 1 ? "fluent word" : "fluent words"
    }

    private var analysisAffirmation: String {
        if fluentWordsCount >= 10 { return "Awesome pace today!!" }
        if fluentWordsCount > 0 { return "Great effort today!!" }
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
                        maxScoreText: "",
                        scoreUnitText: analysisUnitText,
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
                    initialWords: fetchedWords,
                    durationSeconds: 60,
                    fetchMoreWords: {
                        try? await state.getOrFetchFluencyLapWords()
                    },
                    onBack: {
                        state.navigate(to: .homeDashboard, forward: false)
                    },
                    onFinish: { totalSpoken, fluentCount, stutteredCount in
                        spokenWordsCount = totalSpoken
                        fluentWordsCount = fluentCount
                        stutteredWordsCount = stutteredCount
                        // Record fluent word count as the session score and update personal best if exceeded.
                        state.fluencyLapPreviousWordCount = fluentCount
                        if fluentCount > state.fluencyLapPersonalBest {
                            state.fluencyLapPersonalBest = fluentCount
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

    /// Consumes prefetched Fluency Lap words when available (immediately refilling the cache),
    /// or fetches a fresh batch from `AppState`.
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

// MARK: - Daily Challenge Hands-Free Session
/// Active 60-second word prompt view with per-word mic gating, infinite word prefetching, and background stutter checks.
private struct FluencyLapHandsFreeView: View {
    let durationSeconds: Int
    let fetchMoreWords: () async -> [String]?
    let onBack: () -> Void
    let onFinish: (Int, Int, Int) -> Void

    @State private var wordPool: [String]
    @State private var isFetchingMore = false
    @State private var currentWordIndex = 0
    @State private var wordsCompleted = 0
    @State private var fluentWordsCount = 0
    @State private var stutteredWordsCount = 0
    @State private var matchedTokenOffset = 0
    @State private var isCheckingFallback = false
    @State private var pendingCheckTasks: [Task<Void, Never>] = []
    @State private var isFinalizing = false
    @State private var timeRemaining: Int
    @State private var timerTask: Task<Void, Never>?
    @State private var detector = ContinuousWordDetector()
    @State private var isListening = false
    @State private var hasStartedTimer = false
    @State private var liveHeardText: String = ""
    @State private var statusMessage: String?

    init(
        initialWords: [String],
        durationSeconds: Int = 60,
        fetchMoreWords: @escaping () async -> [String]? = { nil },
        onBack: @escaping () -> Void,
        onFinish: @escaping (Int, Int, Int) -> Void
    ) {
        self._wordPool = State(initialValue: initialWords)
        self.durationSeconds = durationSeconds
        self.fetchMoreWords = fetchMoreWords
        self.onBack = onBack
        self.onFinish = onFinish
        _timeRemaining = State(initialValue: durationSeconds)
    }

    private var currentWord: String {
        guard !wordPool.isEmpty else { return "" }
        return wordPool[currentWordIndex % wordPool.count]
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

                    if isFinalizing || isCheckingFallback {
                        HStack(spacing: 8) {
                            ProgressView()
                                .scaleEffect(0.85)
                                .tint(.white)
                            Text(isFinalizing ? "Checking fluency..." : "Checking...")
                                .font(.system(size: 13.5, weight: .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        .padding(.top, 4)
                    } else if isListening && !liveHeardText.isEmpty {
                        Text("Heard: \"\(liveHeardText)\"")
                            .font(.system(size: 13.5, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.85))
                            .multilineTextAlignment(.center)
                    }
                    if let statusMessage, !isFinalizing {
                        Text(statusMessage)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(Color(red: 255 / 255, green: 195 / 255, blue: 120 / 255))
                            .multilineTextAlignment(.center)
                            .padding(.top, 2)
                    }
                }

                Spacer(minLength: 24)

                UniversalMicrophoneButton(isListening: isListening, disabled: false) {
                    toggleMic()
                }
                .padding(.bottom, 12)

                Text(isListening ? "Listening... speak the word" : (wordsCompleted == 0 ? "Tap mic to speak the first word" : "Tap mic to speak the next word"))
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
            handleManualMicClose()
        } else {
            startListeningForWord()
        }
    }

    /// Starts the 60-second countdown once on the user's first microphone tap and auto-finishes at `0`.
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

    /// Opens `ContinuousWordDetector` for the current prompt, wiring live Apple STT transcripts,
    /// VAD silence-flush Whisper fallbacks, and recognizer restart token-offset resets.
    private func startListeningForWord() {
        startTimerIfNeeded()
        matchedTokenOffset = 0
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
                    onSilenceFlush: { audioURL in
                        handleSilenceFallback(audioURL: audioURL)
                    },
                    onRecognitionRestart: {
                        matchedTokenOffset = 0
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

    /// Evaluates incremental `SFSpeechRecognizer` transcripts against `currentWord`.
    /// Uses `matchedTokenOffset` so earlier matched tokens are not re-evaluated after recognizer updates;
    /// on match, slices the word's WAV audio and advances immediately.
    private func handleTranscriptUpdate(_ transcript: String) {
        guard isListening else { return }
        let trimmed = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        liveHeardText = trimmed

        let target = Self.normalize(currentWord)
        guard !target.isEmpty else { return }

        let spokenTokens = trimmed
            .split(whereSeparator: { $0.isWhitespace })
            .map { Self.normalize(String($0)) }
            .filter { !$0.isEmpty }

        if spokenTokens.count < matchedTokenOffset {
            matchedTokenOffset = 0
        }
        guard spokenTokens.count > matchedTokenOffset else { return }

        for idx in matchedTokenOffset..<spokenTokens.count {
            if Self.matches(spokenTokens[idx], target: target) {
                matchedTokenOffset = idx + 1
                let wordURL = detector.consumeMatchedWordAudio()
                advanceMatchedWord(wordAudioURL: wordURL)
                return
            }
        }

        if let latest = spokenTokens.last, !latest.isEmpty {
            statusMessage = "Say \"\(currentWord)\""
        }
    }

    /// Handles manual mic-stop: first checks the live Apple STT snapshot for a match, and if unmatched,
    /// sends the stopped WAV clip to the local Whisper/stutter API as a fallback before prompting retry.
    private func handleManualMicClose() {
        guard isListening else { return }
        let targetWord = currentWord
        let targetIndex = currentWordIndex
        let heardSnapshot = liveHeardText.trimmingCharacters(in: .whitespacesAndNewlines)
        isListening = false
        liveHeardText = ""
        let recordedURL = detector.stop()

        if !heardSnapshot.isEmpty && Self.transcriptMatches(heardSnapshot, target: targetWord) {
            advanceMatchedWord(wordAudioURL: recordedURL)
            return
        }

        guard let recordedURL else {
            statusMessage = "Didn't catch \"\(targetWord)\" — tap mic & try again"
            return
        }

        // Whisper fallback: Apple STT missed the word, so transcribe & check fluency via StutterDetectorClient.
        isCheckingFallback = true
        Task { @MainActor in
            defer {
                isCheckingFallback = false
                try? FileManager.default.removeItem(at: recordedURL)
            }
            guard currentWordIndex == targetIndex else { return }
            do {
                let result = try await StutterDetectorClient().analyzeAudio(fileURL: recordedURL)
                guard currentWordIndex == targetIndex else { return }
                let whisperText = result.transcript.map(\.word).joined(separator: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !whisperText.isEmpty && Self.transcriptMatches(whisperText, target: targetWord) {
                    statusMessage = nil
                    let isFluent = result.summary.stutterEvents == 0
                    advanceMatchedWord(wordAudioURL: nil, precomputedFluent: isFluent)
                } else if !whisperText.isEmpty {
                    statusMessage = "Heard \"\(whisperText)\" — tap mic & say \"\(targetWord)\""
                } else {
                    statusMessage = "Didn't catch \"\(targetWord)\" — tap mic & try again"
                }
            } catch {
                if !heardSnapshot.isEmpty {
                    statusMessage = "Heard \"\(heardSnapshot)\" — tap mic & say \"\(targetWord)\""
                } else {
                    statusMessage = "Didn't catch \"\(targetWord)\" — tap mic & try again"
                }
            }
        }
    }

    /// Invoked by `ContinuousWordDetector`'s VAD after ~0.95s of post-speech silence while still listening.
    /// Runs Whisper fallback on the flushed WAV slice; if it matches `targetWord`, advances using the
    /// already-computed `stutterEvents == 0` fluency result without queueing a duplicate background check.
    private func handleSilenceFallback(audioURL: URL?) {
        guard isListening, !isCheckingFallback, let audioURL else {
            if let audioURL { try? FileManager.default.removeItem(at: audioURL) }
            return
        }
        let targetWord = currentWord
        let targetIndex = currentWordIndex
        isCheckingFallback = true

        Task { @MainActor in
            defer {
                isCheckingFallback = false
                try? FileManager.default.removeItem(at: audioURL)
            }
            guard isListening, currentWordIndex == targetIndex else { return }
            do {
                let result = try await StutterDetectorClient().analyzeAudio(fileURL: audioURL)
                guard isListening, currentWordIndex == targetIndex else { return }
                let whisperText = result.transcript.map(\.word).joined(separator: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !whisperText.isEmpty && Self.transcriptMatches(whisperText, target: targetWord) {
                    statusMessage = nil
                    let isFluent = result.summary.stutterEvents == 0
                    advanceMatchedWord(wordAudioURL: nil, precomputedFluent: isFluent)
                } else if !whisperText.isEmpty {
                    statusMessage = "Heard \"\(whisperText)\" — say \"\(targetWord)\""
                } else {
                    statusMessage = "Didn't catch \"\(targetWord)\" — speak clearly"
                }
            } catch {
                // Local stutter API unavailable: if Apple STT didn't match, prompt user to say the word.
                if !liveHeardText.isEmpty {
                    statusMessage = "Say \"\(targetWord)\""
                }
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

    /// Fuzzy token matcher: accepts exact matches, simple plural/singular `s` variants (length >= 3),
    /// or Levenshtein distance <= 1 for words >= 5 characters sharing the first or last character.
    private static func matches(_ spoken: String, target: String) -> Bool {
        if spoken == target { return true }
        if target.count >= 3 && (spoken == target + "s" || target == spoken + "s") {
            return true
        }
        if target.count >= 5 && levenshtein(spoken, target) <= 1 &&
            (spoken.first == target.first || spoken.last == target.last) {
            return true
        }
        return false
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

    private func stopListeningOnly() {
        isListening = false
        liveHeardText = ""
        if let trailingURL = detector.stop() {
            try? FileManager.default.removeItem(at: trailingURL)
        }
    }

    /// Advances to the next word immediately after a match, recording fluency from `precomputedFluent`
    /// (Whisper fallback) or queueing an asynchronous background stutter check on `wordAudioURL`.
    private func advanceMatchedWord(wordAudioURL: URL?, precomputedFluent: Bool? = nil) {
        stopListeningOnly()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        statusMessage = nil
        withAnimation(.easeInOut(duration: 0.16)) {
            wordsCompleted += 1
            currentWordIndex += 1
        }
        if let precomputedFluent {
            if precomputedFluent {
                fluentWordsCount += 1
            } else {
                stutteredWordsCount += 1
            }
        } else {
            enqueueBackgroundStutterCheck(audioURL: wordAudioURL)
        }
        loadMoreWordsIfNeeded()
    }

    /// Sends the matched word's WAV slice to `StutterDetectorClient().analyzeAudio` in the background,
    /// incrementing `fluentWordsCount` when `stutterEvents == 0` (or defaulting to fluent if offline).
    private func enqueueBackgroundStutterCheck(audioURL: URL?) {
        guard let audioURL else {
            fluentWordsCount += 1
            return
        }
        let task = Task { @MainActor in
            defer {
                try? FileManager.default.removeItem(at: audioURL)
            }
            do {
                let result = try await StutterDetectorClient().analyzeAudio(fileURL: audioURL)
                if result.summary.stutterEvents == 0 {
                    fluentWordsCount += 1
                } else {
                    stutteredWordsCount += 1
                }
            } catch {
                // If the local stutter API is unavailable, count the spoken word as fluent.
                fluentWordsCount += 1
            }
        }
        pendingCheckTasks.append(task)
    }

    /// Prefetches additional words when fewer than 5 prompts remain in `wordPool`.
    private func loadMoreWordsIfNeeded() {
        guard !isFetchingMore, currentWordIndex >= max(0, wordPool.count - 5) else { return }
        isFetchingMore = true
        Task { @MainActor in
            defer { isFetchingMore = false }
            if let more = await fetchMoreWords(), !more.isEmpty {
                let existing = Set(wordPool.map { $0.lowercased() })
                let valid = more.filter { $0.trimmingCharacters(in: .whitespacesAndNewlines).count >= 3 }
                let fresh = valid.filter { !existing.contains($0.lowercased()) }
                wordPool.append(contentsOf: fresh.isEmpty ? valid : fresh)
            }
        }
    }

    private func stopSession() {
        timerTask?.cancel()
        timerTask = nil
        isListening = false
        liveHeardText = ""
        if let trailingURL = detector.stop() {
            try? FileManager.default.removeItem(at: trailingURL)
        }
        for task in pendingCheckTasks {
            task.cancel()
        }
        pendingCheckTasks.removeAll()
    }

    /// Stops audio capture and waits up to 2.5 seconds for any in-flight background stutter checks
    /// to settle before invoking `onFinish` with the final spoken, fluent, and stuttered counts.
    private func finishSession() {
        guard !isFinalizing else { return }
        timerTask?.cancel()
        timerTask = nil
        isListening = false
        liveHeardText = ""
        if let trailingURL = detector.stop() {
            try? FileManager.default.removeItem(at: trailingURL)
        }

        let tasksToAwait = pendingCheckTasks
        pendingCheckTasks.removeAll()
        if tasksToAwait.isEmpty {
            onFinish(wordsCompleted, fluentWordsCount, stutteredWordsCount)
            return
        }

        // Race all pending background stutter checks against a 2.5s timeout so finish never hangs.
        isFinalizing = true
        Task { @MainActor in
            await withTaskGroup(of: Void.self) { group in
                for task in tasksToAwait {
                    group.addTask { await task.value }
                }
                group.addTask {
                    try? await Task.sleep(for: .seconds(2.5))
                }
                await group.next()
                group.cancelAll()
            }
            isFinalizing = false
            onFinish(wordsCompleted, fluentWordsCount, stutteredWordsCount)
        }
    }
}

// MARK: - Word Speech Detector & Audio Slicer
/// Streams microphone audio to `SFSpeechRecognizer` while writing per-word WAV slices for background stutter checks.
@MainActor
private final class ContinuousWordDetector {
    private var audioEngine: AVAudioEngine?
    private var audioFormat: AVAudioFormat?
    private var currentWordFile: AVAudioFile?
    private var currentWordURL: URL?
    private let fileQueue = DispatchQueue(label: "com.stamerlee.dailychallenge.audiofile")
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var speechRecognizer: SFSpeechRecognizer?
    private var vadMonitorTask: Task<Void, Never>?
    private var isRunning = false
    private var hasDetectedSpeech = false
    private var lastSpeechTime: Date = .distantPast
    private var lastAdvanceTime: Date = .distantPast
    private var onTranscript: ((String) -> Void)?
    private var onSilenceFlush: ((URL?) -> Void)?
    private var onRecognitionRestart: (() -> Void)?

    /// Configures `AVAudioSession`, opens the initial WAV slice, installs the `AVAudioEngine` tap
    /// (feeding both `SFSpeechRecognizer` and `currentWordFile` while tracking `-45.0 dB` RMS speech activity),
    /// and starts the VAD silence monitor.
    func start(
        onTranscript: @escaping (String) -> Void,
        onSilenceFlush: @escaping (URL?) -> Void,
        onRecognitionRestart: @escaping () -> Void
    ) async throws {
        if let leftover = stop() {
            try? FileManager.default.removeItem(at: leftover)
        }
        self.onTranscript = onTranscript
        self.onSilenceFlush = onSilenceFlush
        self.onRecognitionRestart = onRecognitionRestart
        self.hasDetectedSpeech = false
        self.lastSpeechTime = .distantPast
        self.lastAdvanceTime = .distantPast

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

        self.audioFormat = format
        openNextWordFile(format: format)

        self.audioEngine = engine
        self.isRunning = true

        startRecognitionTask()

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            self.recognitionRequest?.append(buffer)
            self.fileQueue.async {
                try? self.currentWordFile?.write(from: buffer)
            }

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
                    if db > -45.0 {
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

        startVADMonitor()
    }

    private func startRecognitionTask() {
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest?.endAudio()
        recognitionRequest = nil

        guard isRunning, let speechRecognizer else { return }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        self.recognitionRequest = request

        recognitionTask = speechRecognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }
            if let result {
                let text = result.bestTranscription.formattedString
                let isFinal = result.isFinal
                Task { @MainActor in
                    guard self.isRunning else { return }
                    self.onTranscript?(text)
                    if isFinal {
                        self.onRecognitionRestart?()
                        self.startRecognitionTask()
                    }
                }
            } else if error != nil {
                Task { @MainActor in
                    guard self.isRunning else { return }
                    self.onRecognitionRestart?()
                    try? await Task.sleep(for: .milliseconds(150))
                    if self.isRunning {
                        self.startRecognitionTask()
                    }
                }
            }
        }
    }

    /// Rotates the active WAV file when a word is matched so the completed clip can be analyzed independently.
    func consumeMatchedWordAudio() -> URL? {
        hasDetectedSpeech = false
        lastAdvanceTime = Date()
        return rotateWordAudioFile()
    }

    private func openNextWordFile(format: AVAudioFormat) {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("dc-word-\(UUID().uuidString).wav")
        let file = try? AVAudioFile(forWriting: url, settings: format.settings)
        fileQueue.sync {
            self.currentWordFile = file
            self.currentWordURL = file != nil ? url : nil
        }
    }

    private func rotateWordAudioFile() -> URL? {
        var finishedURL: URL?
        let nextURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("dc-word-\(UUID().uuidString).wav")
        let nextFile = audioFormat.flatMap { try? AVAudioFile(forWriting: nextURL, settings: $0.settings) }
        fileQueue.sync {
            finishedURL = self.currentWordURL
            self.currentWordFile = nextFile
            self.currentWordURL = nextFile != nil ? nextURL : nil
        }
        return finishedURL
    }

    /// Polls every 100ms; if speech was detected and silence persists for >= 0.95s (with a 1.0s cooldown
    /// since the last word advance), rotates the WAV file and invokes `onSilenceFlush` for Whisper fallback.
    private func startVADMonitor() {
        vadMonitorTask?.cancel()
        vadMonitorTask = Task { @MainActor [weak self] in
            while let self, !Task.isCancelled, self.isRunning {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled, self.isRunning else { break }
                let now = Date()
                let silenceElapsed = now.timeIntervalSince(self.lastSpeechTime)
                let sinceLastAdvance = now.timeIntervalSince(self.lastAdvanceTime)
                if self.hasDetectedSpeech && silenceElapsed >= 0.95 && sinceLastAdvance >= 1.0 {
                    self.hasDetectedSpeech = false
                    self.lastAdvanceTime = now
                    let finishedURL = self.rotateWordAudioFile()
                    self.onSilenceFlush?(finishedURL)
                }
            }
        }
    }

    @discardableResult
    func stop() -> URL? {
        isRunning = false
        vadMonitorTask?.cancel()
        vadMonitorTask = nil
        if let engine = audioEngine {
            if engine.isRunning {
                engine.stop()
            }
            engine.inputNode.removeTap(onBus: 0)
        }
        audioEngine = nil
        audioFormat = nil
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        var trailingURL: URL?
        fileQueue.sync {
            trailingURL = self.currentWordURL
            self.currentWordFile = nil
            self.currentWordURL = nil
        }
        return trailingURL
    }
}

// MARK: - Shared Prolonged Speech Practice Screen
/// Reusable prompt-by-prompt speaking view used by Prolonged Speech with vowel-stretch feedback.
public struct SpeakPracticeScreen: View {
    let prompts: [String]
    let smallHeaderPrompts: [String]?
    let instruction: String?
    let onBack: () -> Void
    let onFinish: () -> Void
    let allowsMultilinePrompt: Bool
    let showBackgroundImages: Bool
    let showProgressCounter: Bool
    let showMicrophonePrompt: Bool
    let checkingStatusText: String
    let onPromptRecorded: ((_ index: Int, _ displayPrompt: String, _ audioURL: URL) async -> (passed: Bool, feedback: String?))?
    let onPromptSkipped: ((_ index: Int, _ displayPrompt: String) -> Void)?

    @State private var currentWordIndex = 0
    @State private var isListening = false
    @State private var advanceTask: Task<Void, Never>?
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
        showProgressCounter: Bool = true,
        showMicrophonePrompt: Bool = true,
        checkingStatusText: String = "Checking vowel stretch...",
        onBack: @escaping () -> Void,
        onFinish: @escaping () -> Void,
        onPromptRecorded: ((_ index: Int, _ displayPrompt: String, _ audioURL: URL) async -> (passed: Bool, feedback: String?))? = nil,
        onPromptSkipped: ((_ index: Int, _ displayPrompt: String) -> Void)? = nil
    ) {
        self.prompts = prompts
        self.smallHeaderPrompts = smallHeaderPrompts
        self.instruction = instruction
        self.allowsMultilinePrompt = allowsMultilinePrompt
        self.showBackgroundImages = showBackgroundImages
        self.showProgressCounter = showProgressCounter
        self.showMicrophonePrompt = showMicrophonePrompt
        self.checkingStatusText = checkingStatusText
        self.onBack = onBack
        self.onFinish = onFinish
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
        .onDisappear {
            advanceTask?.cancel()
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
                ForEach(0..<min(promptCount, 10), id: \.self) { index in
                    Circle()
                        .fill(index == currentWordIndex % min(promptCount, 10) ? .white : Color(red: 80 / 255, green: 79 / 255, blue: 111 / 255))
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

    /// Starts audio recording (when `onPromptRecorded` is provided) and polls RMS power every 100ms.
    /// Speech above `-38.0 dB` advances `spokenProgress`; 8 consecutive silent ticks (~0.8s) after speech
    /// or an 8.0s max cap triggers `stopListeningAndAdvance()`.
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

    /// Stops recording, awaits any pending `onPromptRecorded` alignment check, and advances on pass
    /// or increments `failedAttemptsForCurrentWord` on fail (unlocking "Skip Word" after 4 failures).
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

    private func advanceWord() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if currentWordIndex + 1 < promptCount {
            currentWordIndex += 1
        } else {
            finishPractice()
        }
    }

    private func finishPractice() {
        advanceTask?.cancel()
        isListening = false
        onFinish()
    }
}
