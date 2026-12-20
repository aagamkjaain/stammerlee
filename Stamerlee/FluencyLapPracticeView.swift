import SwiftUI
import Speech

public struct FluencyLapPracticeView: View {
    @Bindable public var state: AppState
    @State private var showAnalysis: Bool = false
    @State private var scoredWords: Int = 0
    @State private var spokenWordsCount: Int = 0
    @State private var totalAttempts: Int = 0
    @State private var skippedWordsCount: Int = 0
    @State private var fetchedWords: [String] = []
    @State private var isLoading: Bool = true
    @State private var errorMessage: String?

    public init(state: AppState) {
        self.state = state
    }

    private var analysisSubtitle: String {
        guard spokenWordsCount > 0 else {
            return "No words were matched this round. Tap the mic and speak each word clearly!"
        }
        let accuracy = totalAttempts > 0 ? Int((Double(spokenWordsCount) / Double(totalAttempts) * 100.0).rounded()) : 100
        if skippedWordsCount > 0 {
            return "You spoke \(spokenWordsCount) \(spokenWordsCount == 1 ? "word" : "words") clearly (\(accuracy)% accuracy, \(skippedWordsCount) skipped)."
        }
        return "You spoke \(spokenWordsCount) \(spokenWordsCount == 1 ? "word" : "words") clearly in 60s (\(accuracy)% accuracy)."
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
                        scoreText: "\(scoredWords)",
                        scoreUnitText: scoredWords == 1 ? "WORD" : "WORDS",
                        highScoreText: "HIGH SCORE: \(state.fluencyLapPersonalBest) WORDS",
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
                SpeakPracticeScreen(
                    prompts: fetchedWords,
                    showBackgroundImages: true,
                    timerDurationSeconds: 60,
                    showProgressCounter: false,
                    showMicrophonePrompt: false,
                    loopPrompts: true,
                    checkingStatusText: "Checking word...",
                    onBack: {
                        state.navigate(to: .homeDashboard, forward: false)
                    },
                    onFinish: {
                        let completedCount = spokenWordsCount
                        scoredWords = completedCount
                        state.fluencyLapPreviousWordCount = completedCount
                        if completedCount > state.fluencyLapPersonalBest {
                            state.fluencyLapPersonalBest = completedCount
                        }
                        state.completeFluencyLap()
                        showAnalysis = true
                    },
                    onPromptRecorded: { _, targetWord, audioURL in
                        totalAttempts += 1
                        let matched = await checkNormalWordSpoken(targetWord: targetWord, audioURL: audioURL)
                        if matched {
                            spokenWordsCount += 1
                            return (true, nil)
                        } else {
                            return (false, "Didn't catch \"\(targetWord)\" — try saying it clearly.")
                        }
                    },
                    onPromptSkipped: { _, _ in
                        skippedWordsCount += 1
                    }
                )
            }
        }
        .task {
            await loadWords()
        }
    }

    private func checkNormalWordSpoken(targetWord: String, audioURL: URL) async -> Bool {
        let normalizedTarget = Self.normalizeWord(targetWord)
        guard !normalizedTarget.isEmpty else { return true }

        // 1. Try Apple Speech Recognition on the recorded clip (fast, normal speech)
        if let transcript = await recognizeSpeechFromFile(url: audioURL), !transcript.isEmpty {
            let spokenWords = transcript
                .split(whereSeparator: { $0.isWhitespace })
                .map { Self.normalizeWord(String($0)) }
                .filter { !$0.isEmpty }
            if spokenWords.contains(where: { Self.wordMatches($0, target: normalizedTarget) }) {
                return true
            }
        }

        // 2. Fallback to Whisper transcript via stutter_api if Apple STT missed it
        if let result = try? await StutterDetectorClient().analyzeAudio(fileURL: audioURL) {
            let spokenWords = result.transcript
                .map { Self.normalizeWord($0.word) }
                .filter { !$0.isEmpty }
            if spokenWords.contains(where: { Self.wordMatches($0, target: normalizedTarget) }) {
                return true
            }
        }

        return false
    }

    private func recognizeSpeechFromFile(url: URL) async -> String? {
        let status = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { authStatus in
                continuation.resume(returning: authStatus)
            }
        }
        guard status == .authorized else { return nil }
        guard let recognizer = SFSpeechRecognizer(locale: Locale.current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
              recognizer.isAvailable else {
            return nil
        }

        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false

        return await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            var didResume = false
            var task: SFSpeechRecognitionTask?
            task = recognizer.recognitionTask(with: request) { result, error in
                if didResume { return }
                if let result, result.isFinal {
                    didResume = true
                    continuation.resume(returning: result.bestTranscription.formattedString)
                    task?.cancel()
                } else if error != nil {
                    didResume = true
                    continuation.resume(returning: nil)
                    task?.cancel()
                }
            }
        }
    }

    private static func normalizeWord(_ word: String) -> String {
        word.lowercased()
            .trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
    }

    private static func wordMatches(_ spoken: String, target: String) -> Bool {
        if spoken == target { return true }
        if target.count >= 4 && (spoken.contains(target) || target.contains(spoken)) {
            return true
        }
        let maxEdits = target.count >= 6 ? 2 : 1
        return levenshtein(spoken, target) <= maxEdits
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

                Text("60s Fluency Lap")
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

private struct FluencyFinishButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(.ultraThinMaterial)

                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 155 / 255, green: 125 / 255, blue: 255 / 255).opacity(0.88),
                                    StamerleeTheme.primaryBlueDark.opacity(0.92)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )

                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.70),
                                    Color.white.opacity(0.20),
                                    StamerleeTheme.primaryBlue.opacity(0.40)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.2
                        )
                }
            }
            .shadow(color: StamerleeTheme.primaryBlue.opacity(0.4), radius: 12, x: 0, y: 5)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeInOut(duration: 0.15), value: configuration.isPressed)
    }
}
