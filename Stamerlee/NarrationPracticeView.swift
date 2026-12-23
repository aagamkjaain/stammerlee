import SwiftUI
import AVFoundation
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - Narration Practice
/// Guided mirror-narration practice combining a live front-camera preview,
/// an on-device FoundationModels prompt, audio capture, and stutter analysis.
///
/// Users speak freely for 2–3 minutes while looking into `SelfieCameraPreview`,
/// then tap Finish to submit the recorded WAV to `StutterDetectorClient` for
/// fluency scoring (`0.0–10.0`) and BeatBuddy word collection.
public struct NarrationPracticeView: View {
    @Bindable public var state: AppState
    @State private var showAnalysis = false
    @State private var isListening = false
    @State private var isAnalyzingSpeech = false
    @State private var recordedAudioURL: URL?
    @State private var detectedWordsInSession: [String] = []
    @State private var computedScoreText: String?
    @State private var speechAnalysisSubtitle: String?
    @State private var audioRecorder = SpeechAudioRecorder()
    @State private var generatedQuestion: String?
    @State private var isGeneratingQuestion = false
    @State private var generationError: String?

    public init(state: AppState) {
        self.state = state
        _generatedQuestion = State(initialValue: state.prefetchedNarrationQuestion)
    }

    private var difficulty: String { state.selectedNarrationDifficulty }

    public var body: some View {
        ZStack(alignment: .top) {
            StamerleeTheme.backgroundDark.ignoresSafeArea()
            BackgroundImagesDecorationView()
            if showAnalysis { analysisView } else { practiceView }
        }
        .onDisappear {
            audioRecorder.cancelRecording()
        }
        .task(id: difficulty) {
            await loadQuestion()
        }
    }

    private var practiceView: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                BackNavButton { state.navigate(to: .homeDashboard, forward: false) }
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)

            Text("Narration")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 24)
                .padding(.top, 14)

            Text("Speak freely for 2–3 minutes to answer the question below.")
                .font(.system(size: 13.5, design: .rounded))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 24)
                .padding(.top, 4)

            // Live front-facing camera mirror so users can practice eye contact and pacing.
            SelfieCameraPreview()
                .frame(maxWidth: .infinity, minHeight: 260, maxHeight: .infinity)
                .layoutPriority(1)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .padding(.horizontal, 24)
                .padding(.top, 12)

            promptCard
                .padding(.horizontal, 24)
                .padding(.top, 18)

            PulsingMicrophoneButton(isListening: $isListening) {
                toggleRecording()
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 12)
            .padding(.bottom, 14)

            if isAnalyzingSpeech {
                HStack(spacing: 10) {
                    ProgressView()
                        .tint(.white)
                    Text("Analyzing your speech...")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            } else {
                PrimaryActionButton(title: "Finish") {
                    Task { await completeAndAnalyze() }
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }
        }
    }

    @ViewBuilder
    private var promptCard: some View {
        VStack(spacing: 8) {
            if isGeneratingQuestion {
                HStack(spacing: 10) {
                    ProgressView()
                        .tint(.white)
                    Text("Generating a 2–3 min question...")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            } else if let question = generatedQuestion {
                Text(question)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            } else if let generationError {
                VStack(spacing: 8) {
                    Text(generationError)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    Button("Try Again") {
                        Task { await loadQuestion() }
                    }
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(StamerleeTheme.accentPurpleLight)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.white.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
    }

    /// Loads the prefetched narration prompt or generates a new one for `difficulty`.
    @MainActor
    private func loadQuestion() async {
        if let prefetched = state.prefetchedNarrationQuestion {
            generatedQuestion = prefetched
            generationError = nil
            isGeneratingQuestion = false
            return
        }
        isGeneratingQuestion = true
        generationError = nil
        do {
            generatedQuestion = try await state.getOrGenerateNarrationQuestion()
        } catch {
            generatedQuestion = nil
            generationError = error.localizedDescription
        }
        isGeneratingQuestion = false
    }

    private var analysisView: some View {
        ExerciseAnalysisSkeletonView(
            scoreText: computedScoreText ?? "0.0",
            maxScoreText: "/ 10",
            subtitle: speechAnalysisSubtitle ?? "Unable to calculate score.",
            wordsList: detectedWordsInSession,
            selectedWords: $state.beatBuddySelectedWords,
            onDone: {
                state.navigate(to: .homeDashboard)
            }
        )
    }

    /// Toggles microphone recording via `SpeechAudioRecorder`, saving the WAV URL on stop.
    private func toggleRecording() {
        if isListening {
            if let url = audioRecorder.stopRecording() {
                recordedAudioURL = url
            }
            isListening = false
        } else {
            Task { @MainActor in
                do {
                    recordedAudioURL = try await audioRecorder.startRecording()
                    isListening = true
                } catch {
                    isListening = false
                    generationError = error.localizedDescription
                }
            }
        }
    }

    /// Stops any active recording, analyzes the WAV via `StutterDetectorClient`,
    /// computes the 0–10 fluency score, and presents the analysis summary.
    @MainActor
    private func completeAndAnalyze() async {
        if isListening {
            if let url = audioRecorder.stopRecording() {
                recordedAudioURL = url
            }
            isListening = false
        }

        if let url = recordedAudioURL {
            isAnalyzingSpeech = true
            do {
                let result = try await StutterDetectorClient().analyzeAudio(fileURL: url)
                let newWords = state.recordDetectedStutterWords(from: result)
                detectedWordsInSession = newWords
                let totalWords = result.transcript.count
                // Compute 0–10 smoothness score from stuttered words vs. total spoken words.
                let smooth = AppState.smoothScore(
                    stutteredWordCount: newWords.count,
                    totalWordsSpoken: totalWords
                )
                computedScoreText = String(format: "%.1f", smooth)
                if totalWords == 0 {
                    speechAnalysisSubtitle = "No speech detected during this session."
                } else if !newWords.isEmpty {
                    speechAnalysisSubtitle = "Stuttered words (\(newWords.count)/\(max(totalWords, newWords.count)) words) added to BeatBuddy:"
                } else {
                    speechAnalysisSubtitle = "No stutters detected (\(result.summary.stutterEvents) events). Great fluency!"
                }
            } catch {
                computedScoreText = "0.0"
                speechAnalysisSubtitle = "Unable to calculate score. Start the stutter API server to analyze fluency."
            }
            // Remove temporary WAV file after analysis completes.
            try? FileManager.default.removeItem(at: url)
            recordedAudioURL = nil
            isAnalyzingSpeech = false
        } else {
            computedScoreText = "0.0"
            speechAnalysisSubtitle = "No speech detected during this session."
        }

        let finalScore = Double(computedScoreText ?? "0.0") ?? 0.0
        state.recordExerciseScore(.narration, score: finalScore)
        state.completeNarration()
        withAnimation(.easeInOut(duration: 0.25)) {
            showAnalysis = true
        }
    }
}

// MARK: - Front Camera Mirror Preview
/// SwiftUI wrapper around `CameraPreviewView` so users can practice narration in front of a mirror.
struct SelfieCameraPreview: UIViewRepresentable {
    func makeUIView(context: Context) -> CameraPreviewView {
        let view = CameraPreviewView()
        view.startSession()
        return view
    }

    func updateUIView(_ uiView: CameraPreviewView, context: Context) {}

    static func dismantleUIView(_ uiView: CameraPreviewView, coordinator: ()) {
        uiView.stopSession()
    }
}

/// `UIView` backed by `AVCaptureVideoPreviewLayer` displaying the front-facing camera feed.
final class CameraPreviewView: UIView {
    private let session = AVCaptureSession()
    private var isConfigured = false

    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    private var previewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }

    /// Requests video permission if needed and starts the front-camera session.
    func startSession() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndStart()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                guard granted else { return }
                DispatchQueue.main.async {
                    self?.configureAndStart()
                }
            }
        default:
            break
        }
    }

    /// Stops the capture session on a background queue to avoid blocking the main thread.
    func stopSession() {
        guard session.isRunning else { return }
        DispatchQueue.global(qos: .userInitiated).async { [session] in
            session.stopRunning()
        }
    }

    /// Configures the `.high` preset with the front wide-angle camera once, then starts running.
    private func configureAndStart() {
        guard !isConfigured else {
            startRunning()
            return
        }

        session.beginConfiguration()
        session.sessionPreset = .high
        defer {
            session.commitConfiguration()
            isConfigured = true
            previewLayer.session = session
            previewLayer.videoGravity = .resizeAspectFill
            startRunning()
        }

        guard
            let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
            let input = try? AVCaptureDeviceInput(device: camera),
            session.canAddInput(input)
        else {
            return
        }

        session.addInput(input)
    }

    private func startRunning() {
        guard !session.isRunning else { return }
        DispatchQueue.global(qos: .userInitiated).async { [session] in
            session.startRunning()
        }
    }
}

// MARK: - On-Device FoundationModels Question Generator
/// Errors raised when on-device narration prompt generation is unavailable or fails.
private enum NarrationQuestionError: LocalizedError {
    case unsupportedOS
    case modelUnavailable
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .unsupportedOS:
            return "On-device question generation requires iOS 26 or later."
        case .modelUnavailable:
            return "Apple Intelligence is not available on this device. Enable Apple Intelligence in Settings to generate a narration question."
        case .emptyResponse:
            return "Could not generate a question right now. Please try again."
        }
    }
}

/// Generates a single difficulty-tailored narration prompt using Apple's on-device `LanguageModelSession`.
enum NarrationQuestionGenerator {
    private static var isRunningInPreviews: Bool {
        ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }

    /// Generates one concise, relatable question (under 18 words) suited to `difficulty` (`Easy`, `Medium`, `Hard`).
    static func generateQuestion(difficulty: String) async throws -> String {
        guard !isRunningInPreviews else {
            throw NarrationQuestionError.modelUnavailable
        }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            let model = SystemLanguageModel.default
            guard model.isAvailable else {
                throw NarrationQuestionError.modelUnavailable
            }

            let themes: [String]
            let levelGuidance: String
            switch difficulty {
            case "Medium":
                themes = [
                    "a memorable trip or adventure",
                    "a challenge you overcame",
                    "a skill you worked hard to learn",
                    "a proud moment or achievement",
                    "a family tradition you cherish",
                    "an unexpected change of plans"
                ]
                levelGuidance = "Ask a natural, engaging question about a personal experience or story with a clear beginning, middle, and end."
            case "Hard":
                themes = [
                    "a time you changed your mind about something important",
                    "the best advice you would give your younger self",
                    "a mistake that taught you a valuable lesson",
                    "how a person shaped who you are today",
                    "a difficult decision you had to make",
                    "what success means to you personally"
                ]
                levelGuidance = "Ask a thoughtful, grounded, open-ended question that invites deep reflection and multiple real-life examples."
            default:
                themes = [
                    "your favorite weekend routine",
                    "a favorite meal or comfort food",
                    "a happy childhood memory",
                    "a hobby you really enjoy",
                    "a place where you feel most relaxed",
                    "a friend or family member who makes you laugh"
                ]
                levelGuidance = "Ask a warm, simple, everyday question that anyone can comfortably talk about for 2–3 minutes."
            }

            let chosenTheme = themes.randomElement() ?? "a memorable personal experience"

            let session = LanguageModelSession(
                instructions: """
                You are a supportive speech-therapy coach creating a natural conversation prompt.
                Output ONLY ONE clear, relatable, everyday question (under 18 words, 1 sentence) that invites a 2–3 minute personal story.
                \(levelGuidance)
                Rules:
                - Maximum 18 words. One sentence ending with a question mark.
                - Keep it grounded in real life—never surreal, bizarre, or overly abstract.
                - No preamble ("I'd love to hear...", "Feel free to..."), no follow-up sentences, no quotes, no bullets.
                """
            )

            let prompt = "Ask one natural, relatable question (max 18 words) about \(chosenTheme)."
            let options = GenerationOptions(temperature: 0.65, maximumResponseTokens: 45)
            let response = try await session.respond(to: prompt, options: options)
            var cleaned = response.content
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"“”'"))

            // Truncate after the first question mark to enforce a single-sentence prompt.
            if let qMark = cleaned.firstIndex(of: "?") {
                cleaned = String(cleaned[...qMark])
            }

            guard !cleaned.isEmpty else {
                throw NarrationQuestionError.emptyResponse
            }
            return cleaned
        } else {
            throw NarrationQuestionError.unsupportedOS
        }
        #else
        throw NarrationQuestionError.unsupportedOS
        #endif
    }
}

#Preview("Narration Practice") {
    @Previewable @State var state = AppState()

    NarrationPracticeView(state: state)
}
