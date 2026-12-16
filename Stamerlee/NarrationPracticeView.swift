import SwiftUI
import AVFoundation
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - Narration Practice
/// Guided narration practice with an on-device FoundationModels prompt and analysis result.
public struct NarrationPracticeView: View {
    @Bindable public var state: AppState
    @State private var showAnalysis = false
    @State private var isListening = false
    @State private var isAnalyzingSpeech = false
    @State private var recordedAudioURL: URL?
    @State private var speechAnalysisSubtitle: String?
    @State private var audioRecorder = SpeechAudioRecorder()
    @State private var generatedQuestion: String?
    @State private var isGeneratingQuestion = false
    @State private var generationError: String?

    public init(state: AppState) {
        self.state = state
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
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 24)
                .padding(.top, 22)

            Text("Speak freely for 2–3 minutes to answer the question below.")
                .font(.system(size: 14, design: .rounded))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 24)
                .padding(.top, 8)

            SelfieCameraPreview()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .padding(.horizontal, 24)
                .padding(.top, 20)

            promptCard
                .padding(.horizontal, 24)
                .padding(.top, 14)

            Spacer(minLength: 12)

            PulsingMicrophoneButton(isListening: $isListening) {
                toggleRecording()
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 22)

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
                .padding(.bottom, 24)
            } else {
                PrimaryActionButton(title: "Finish") {
                    Task { await completeAndAnalyze() }
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
    }

    @ViewBuilder
    private var promptCard: some View {
        VStack(spacing: 8) {
            if isGeneratingQuestion {
                HStack(spacing: 10) {
                    ProgressView()
                        .tint(.black)
                    Text("Generating a 2–3 min question...")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.black)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            } else if let question = generatedQuestion {
                Text(question)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.black)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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

    private var scoreText: String {
        switch difficulty {
        case "Hard":
            return "8.1"
        case "Medium":
            return "8.7"
        default:
            return "9.3"
        }
    }

    private var analysisView: some View {
        ExerciseAnalysisSkeletonView(
            scoreText: scoreText,
            maxScoreText: "/ 10",
            subtitle: speechAnalysisSubtitle ?? "Great job completing your narration session!",
            onDone: {
                state.navigate(to: .homeDashboard)
            }
        )
    }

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
                if !newWords.isEmpty {
                    speechAnalysisSubtitle = "Added to BeatBuddy: \(newWords.joined(separator: ", "))"
                } else {
                    speechAnalysisSubtitle = "No stutters detected (\(result.summary.stutterEvents) events). Great fluency!"
                }
            } catch {
                speechAnalysisSubtitle = "Session complete! (Start the stutter API server to sync words to BeatBuddy.)"
            }
            try? FileManager.default.removeItem(at: url)
            recordedAudioURL = nil
            isAnalyzingSpeech = false
        }

        state.completeNarration()
        withAnimation(.easeInOut(duration: 0.25)) {
            showAnalysis = true
        }
    }
}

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

final class CameraPreviewView: UIView {
    private let session = AVCaptureSession()
    private var isConfigured = false

    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    private var previewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }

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

    func stopSession() {
        guard session.isRunning else { return }
        DispatchQueue.global(qos: .userInitiated).async { [session] in
            session.stopRunning()
        }
    }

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

enum NarrationQuestionGenerator {
    private static var isRunningInPreviews: Bool {
        ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }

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

            let levelGuidance: String
            switch difficulty {
            case "Medium":
                levelGuidance = "Ask for a descriptive story or sequence of events from their life or imagination that takes 2–3 minutes to explain clearly."
            case "Hard":
                levelGuidance = "Ask a deep, reflective, or thought-provoking open-ended question with multiple angles so the speaker can build a rich 2–3 minute response."
            default:
                levelGuidance = "Ask an approachable, warm, everyday open-ended question that invites a relaxed 2–3 minute personal response."
            }

            let session = LanguageModelSession(
                instructions: """
                You are a supportive speech-therapy coach creating a narration prompt.
                Generate exactly ONE genuine, open-ended question that a person can answer aloud in 2 to 3 minutes.
                \(levelGuidance)
                Rules:
                - Output ONLY the question text.
                - Do not include quotation marks, numbering, bullet points, labels, or extra commentary.
                - Make it conversational, specific enough to spark ideas, and natural to answer in 2–3 minutes.
                """
            )

            let randomWords = (try? await ProlongedSpeechAPIService.fetchRandomWords(count: 3)) ?? []
            let entropy = UUID().uuidString.prefix(8)
            let prompt: String
            if randomWords.isEmpty {
                prompt = "Create one fresh, original 2–3 minute narration question (variation \(entropy))."
            } else {
                prompt = "Create one fresh, original 2–3 minute narration question inspired by one or more of these random words: \(randomWords.joined(separator: ", ")). Make it natural and engaging to talk about for 2–3 minutes (variation \(entropy))."
            }
            let options = GenerationOptions(temperature: 0.95)
            let response = try await session.respond(to: prompt, options: options)
            let cleaned = response.content
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"“”'"))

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
