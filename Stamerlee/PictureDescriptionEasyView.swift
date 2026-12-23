import SwiftUI
import UIKit
import Vision
import AVFoundation
import Speech
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - Picture Description Practice
/// Picture-description practice that pairs a random Unsplash scene photo with
/// three on-device Vision + Apple FoundationModels speaking questions.
///
/// Exercise flow:
/// 1. Reuse the prefetched `PictureDescriptionPromptPayload` (or fetch on demand).
/// 2. Display one question at a time; tapping the mic captures a WAV file and live
///    `SFSpeechRecognizer` transcript via `LiveSpeechRecorder`.
/// 3. Stopping the mic saves the turn WAV and auto-advances to the next question.
/// 4. Tapping Finish submits all recorded turn WAVs to `StutterDetectorClient`,
///    aggregates unique stuttered words for BeatBuddy, computes the 0–10 smoothness
///    score, and presents `ExerciseAnalysisSkeletonView`.
public struct PictureDescriptionEasyView: View {
    @Bindable public var state: AppState
    @State private var isAnalysisVisible = false
    @State private var isListening = false
    @State private var isAnalyzingSpeech = false
    @State private var recordedAudioURLs: [URL] = []
    @State private var liveTranscript: String = ""
    @State private var detectedWordsInSession: [String] = []
    @State private var computedScoreText: String?
    @State private var speechAnalysisSubtitle: String?
    @State private var liveRecorder = LiveSpeechRecorder()
    @State private var payload: PictureDescriptionPromptPayload?
    @State private var currentQuestionIndex: Int = 0
    @State private var errorMessage: String?

    private var difficulty: String {
        state.selectedPictureDescriptionDifficulty
    }

    public init(state: AppState) {
        self.state = state
        _payload = State(initialValue: state.prefetchedPictureDescription)
    }

    public var body: some View {
        ZStack(alignment: .top) {
            StamerleeTheme.backgroundDark.ignoresSafeArea()

            BackgroundImagesDecorationView()

            if isAnalysisVisible {
                analysisView
            } else {
                practiceView
            }
        }
        .onAppear {
            state.attemptPictureDescription()
        }
        .onDisappear {
            liveRecorder.cancel()
        }
        .task {
            await loadPictureAndQuestion()
        }
    }

    private var practiceView: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                BackNavButton {
                    state.navigate(to: .homeDashboard, forward: false)
                }
                Spacer()
                // Allow revisiting the previous question if the user wants to re-record an answer.
                if currentQuestionIndex > 0 && !isAnalyzingSpeech {
                    Button {
                        if isListening {
                            isListening = false
                            liveRecorder.cancel()
                        }
                        liveTranscript = ""
                        withAnimation(.easeInOut(duration: 0.2)) {
                            currentQuestionIndex = max(0, currentQuestionIndex - 1)
                        }
                    } label: {
                        ZStack {
                            Circle()
                                .fill(Color.white.opacity(0.14))
                                .frame(width: 38, height: 38)

                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                        }
                    }
                    .buttonStyle(.haptic)
                    .accessibilityLabel("Retry previous question")
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)

            Text("Picture Description")
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 24)
                .padding(.top, 18)

            Text("Look at the picture and answer the question aloud.")
                .font(.system(size: 14, design: .rounded))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 24)
                .padding(.top, 6)

            Spacer(minLength: 12)

            pictureCard
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.horizontal, 20)

            if let questions = payload?.questionResult.questions, !questions.isEmpty {
                let safeIndex = min(currentQuestionIndex, questions.count - 1)
                Text(questions[safeIndex])
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 24)
                    .padding(.top, 28)
            }

            Spacer(minLength: 16)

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
                    Task { await finishAndAnalyze() }
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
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

    /// Starts or stops `LiveSpeechRecorder` for the active question.
    ///
    /// When stopping, appends the recorded WAV URL to `recordedAudioURLs` and
    /// automatically advances `currentQuestionIndex` to the next follow-up question.
    private func toggleRecording() {
        if isListening {
            if let url = liveRecorder.stop() {
                recordedAudioURLs.append(url)
            }
            isListening = false
            // Automatically advance to the next follow-up question when the mic closes
            if let count = payload?.questionResult.questions.count,
               currentQuestionIndex + 1 < count {
                withAnimation(.easeInOut(duration: 0.25)) {
                    currentQuestionIndex += 1
                    liveTranscript = ""
                }
            }
        } else {
            Task { @MainActor in
                do {
                    liveTranscript = ""
                    try await liveRecorder.start { text in
                        liveTranscript = text
                    }
                    isListening = true
                } catch {
                    isListening = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    /// Stops any active recording, analyzes all recorded question turns via `StutterDetectorClient`,
    /// deduplicates detected stuttered words, records the `.pictureDescription` score, and shows analysis.
    @MainActor
    private func finishAndAnalyze() async {
        if isListening {
            if let url = liveRecorder.stop() {
                recordedAudioURLs.append(url)
            }
            isListening = false
        }

        if !recordedAudioURLs.isEmpty {
            isAnalyzingSpeech = true
            var allSessionWords: [String] = []
            var seenWords = Set<String>()
            var totalWordsSpoken = 0
            var totalEvents = 0
            var anySucceeded = false

            // Analyze each question's WAV independently and merge word counts/events across turns.
            for url in recordedAudioURLs {
                if let result = try? await StutterDetectorClient().analyzeAudio(fileURL: url) {
                    anySucceeded = true
                    totalEvents += result.summary.stutterEvents
                    totalWordsSpoken += result.transcript.count
                    let newWords = state.recordDetectedStutterWords(from: result)
                    for word in newWords {
                        let key = word.lowercased()
                        if !seenWords.contains(key) {
                            seenWords.insert(key)
                            allSessionWords.append(word)
                        }
                    }
                }
                // Clean up temporary WAV file once analyzed.
                try? FileManager.default.removeItem(at: url)
            }
            recordedAudioURLs.removeAll()

            if anySucceeded {
                detectedWordsInSession = allSessionWords
                // Compute 0–10 smoothness score from unique stuttered words vs. total spoken words.
                let smooth = AppState.smoothScore(
                    stutteredWordCount: allSessionWords.count,
                    totalWordsSpoken: totalWordsSpoken
                )
                computedScoreText = String(format: "%.1f", smooth)
                if totalWordsSpoken == 0 {
                    speechAnalysisSubtitle = "No speech detected during this session."
                } else if !allSessionWords.isEmpty {
                    speechAnalysisSubtitle = "Stuttered words (\(allSessionWords.count)/\(max(totalWordsSpoken, allSessionWords.count)) words) added to BeatBuddy:"
                } else {
                    speechAnalysisSubtitle = "No stutters detected (\(totalEvents) events). Great fluency!"
                }
            } else {
                computedScoreText = "0.0"
                speechAnalysisSubtitle = "Unable to calculate score. Start the stutter API server to analyze fluency."
            }
            isAnalyzingSpeech = false
        } else {
            computedScoreText = "0.0"
            speechAnalysisSubtitle = "No speech detected during this session."
        }

        let finalScore = Double(computedScoreText ?? "0.0") ?? 0.0
        state.recordExerciseScore(.pictureDescription, score: finalScore)
        completeCurrentDifficulty()
        withAnimation(.easeInOut(duration: 0.25)) {
            isAnalysisVisible = true
        }
    }

    @ViewBuilder
    private var pictureCard: some View {
        if let image = payload?.image {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity)
                .frame(maxHeight: 250)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.3), radius: 10, x: 0, y: 4)
                .accessibilityLabel("Picture to describe")
        } else {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.white.opacity(0.08))
                .frame(maxWidth: .infinity)
                .frame(height: 230)
                .overlay {
                    if let errorMessage {
                        VStack(spacing: 12) {
                            Text(errorMessage)
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 20)
                            Button("Try Again") {
                                Task { await loadPictureAndQuestion() }
                            }
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(StamerleeTheme.accentPurpleLight)
                        }
                    } else {
                        VStack(spacing: 12) {
                            ProgressView()
                                .tint(.white)
                            Text("Loading picture & question...")
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(0.8))
                        }
                    }
                }
        }
    }

    /// Uses the prefetched `PictureDescriptionPromptPayload` when present, or fetches a new one.
    @MainActor
    private func loadPictureAndQuestion() async {
        currentQuestionIndex = 0
        if let prefetched = state.prefetchedPictureDescription {
            payload = prefetched
            errorMessage = nil
            return
        }
        errorMessage = nil
        do {
            payload = try await state.getOrFetchPictureDescription()
        } catch {
            payload = nil
            errorMessage = error.localizedDescription
        }
    }

    private func completeCurrentDifficulty() {
        state.completePictureDescription()
    }
}

// MARK: - Picture Description Payload
/// Combined Unsplash photo metadata, downloaded `UIImage`, and generated speaking questions.
public struct PictureDescriptionPromptPayload {
    public let photo: UnsplashPhoto
    public let image: UIImage
    public let questionResult: ImageQuestionResult
}

// MARK: - Unsplash API Models & Service
/// Metadata for a random photo returned by the Unsplash `/photos/random` endpoint.
public struct UnsplashPhoto: Codable, Identifiable, Sendable {
    public let id: String
    public let description: String?
    public let altDescription: String?
    public let urls: UnsplashURLs
    public let user: UnsplashUser

    enum CodingKeys: String, CodingKey {
        case id
        case description
        case altDescription = "alt_description"
        case urls
        case user
    }
}

/// Image URLs at various resolutions returned by Unsplash.
public struct UnsplashURLs: Codable, Sendable {
    public let raw: String
    public let full: String
    public let regular: String
    public let small: String
    public let thumb: String
}

/// Photographer attribution returned by Unsplash.
public struct UnsplashUser: Codable, Sendable {
    public let name: String
    public let username: String
}

/// Errors raised while authenticating with or downloading from the Unsplash API.
enum UnsplashError: LocalizedError {
    case missingAPIKey
    case invalidURL
    case httpError(statusCode: Int, message: String)
    case invalidImageData

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Please set your Unsplash Access Key in UnsplashImageService.defaultAccessKey."
        case .invalidURL:
            return "Invalid Unsplash URL."
        case let .httpError(statusCode, message):
            return "Unsplash API error (HTTP \(statusCode)): \(message)"
        case .invalidImageData:
            return "Could not decode image data from Unsplash."
        }
    }
}

/// Lightweight client for fetching random everyday-scene photos from Unsplash.
final class UnsplashImageService {
    /// Reads `UNSPLASH_ACCESS_KEY` from process environment, bundled `.env`, Info.plist,
    /// or the local `.env` file when running in Simulator.
    static var defaultAccessKey: String {
        if let envKey = ProcessInfo.processInfo.environment["UNSPLASH_ACCESS_KEY"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !envKey.isEmpty {
            return envKey
        }

        if let bundledEnvURL = Bundle.main.url(forResource: ".env", withExtension: nil),
           let key = parseEnvKey("UNSPLASH_ACCESS_KEY", from: bundledEnvURL) {
            return key
        }

        if let plistKey = (Bundle.main.object(forInfoDictionaryKey: "UNSPLASH_ACCESS_KEY") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !plistKey.isEmpty {
            return plistKey
        }

        #if DEBUG && targetEnvironment(simulator)
        let localEnvURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent(".env")
        if let key = parseEnvKey("UNSPLASH_ACCESS_KEY", from: localEnvURL) {
            return key
        }
        #endif

        return ""
    }

    private static func parseEnvKey(_ key: String, from fileURL: URL) -> String? {
        guard let contents = try? String(contentsOf: fileURL, encoding: .utf8) else { return nil }
        for line in contents.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { continue }
            let parts = trimmed.split(separator: "=", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let name = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
            guard name == key else { continue }
            let value = parts[1]
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            if !value.isEmpty {
                return value
            }
        }
        return nil
    }

    private static let defaultSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 12
        return URLSession(configuration: config)
    }()

    private let accessKey: String
    private let session: URLSession

    init(
        accessKey: String = UnsplashImageService.defaultAccessKey,
        session: URLSession = UnsplashImageService.defaultSession
    ) {
        self.accessKey = accessKey
        self.session = session
    }

    private static let defaultSceneQueries: [String] = [
        "people talking coffee shop",
        "busy street market",
        "family cooking kitchen",
        "friends eating restaurant",
        "people walking city street",
        "bakery counter customer",
        "barista making coffee",
        "outdoor cafe people",
        "bookstore people browsing",
        "dog walker park",
        "grocery store shopping",
        "train station commuters"
    ]

    /// Fetch random photo metadata + downloaded UIImage from Unsplash.
    func fetchRandomPhoto(query: String? = nil) async throws -> (photo: UnsplashPhoto, image: UIImage) {
        guard !accessKey.isEmpty, accessKey != "YOUR_UNSPLASH_ACCESS_KEY" else {
            throw UnsplashError.missingAPIKey
        }

        var components = URLComponents(string: "https://api.unsplash.com/photos/random")!
        var queryItems = [
            URLQueryItem(name: "orientation", value: "landscape"),
            URLQueryItem(name: "content_filter", value: "high"),
        ]
        let trimmedQuery = query?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveQuery = (trimmedQuery?.isEmpty == false)
            ? trimmedQuery!
            : (Self.defaultSceneQueries.randomElement() ?? "city street")
        queryItems.append(URLQueryItem(name: "query", value: effectiveQuery))
        components.queryItems = queryItems

        guard let url = components.url else {
            throw UnsplashError.invalidURL
        }

        var request = URLRequest(url: url)
        request.setValue("Client-ID \(accessKey)", forHTTPHeaderField: "Authorization")
        request.setValue("v1", forHTTPHeaderField: "Accept-Version")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw UnsplashError.invalidURL
        }
        guard (200..<300).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw UnsplashError.httpError(statusCode: http.statusCode, message: msg)
        }

        let photo = try JSONDecoder().decode(UnsplashPhoto.self, from: data)
        guard let imageURL = URL(string: photo.urls.regular) else {
            throw UnsplashError.invalidURL
        }

        let (imageData, imageResponse) = try await session.data(from: imageURL)
        if let imgHTTP = imageResponse as? HTTPURLResponse, !(200..<300).contains(imgHTTP.statusCode) {
            throw UnsplashError.httpError(statusCode: imgHTTP.statusCode, message: "Failed to download image.")
        }
        guard let image = UIImage(data: imageData) else {
            throw UnsplashError.invalidImageData
        }
        return (photo, image)
    }
}

// MARK: - On-Device Vision + FoundationModels Image Question Generator
/// Output of on-device image analysis and speaking-question generation.
public struct ImageQuestionResult: Sendable {
    public let detectedLabels: [String]
    public let detectedText: [String]
    public let questions: [String]
    public let usedAppleFoundationModel: Bool

    public var question: String {
        questions.first ?? ""
    }
}

enum ImageAnalysisError: LocalizedError {
    case missingCGImage

    var errorDescription: String? {
        switch self {
        case .missingCGImage:
            return "Could not convert image for on-device Vision analysis."
        }
    }
}

/// Generates 3 grounded speaking questions for an image using Vision + Apple FoundationModels,
/// falling back to deterministic template questions if Apple Intelligence is unavailable.
final class OnDeviceImageQuestionGenerator {
    /// Runs Vision classification, OCR, and human detection on `image`, then generates 3 questions.
    func analyzeAndGenerateQuestion(
        image: UIImage,
        imageCaptionHint: String? = nil
    ) async throws -> ImageQuestionResult {
        guard let cgImage = image.cgImage else {
            throw ImageAnalysisError.missingCGImage
        }

        let (labels, texts, personCount) = await analyzeImageWithVision(cgImage: cgImage)

        if let aiQuestions = await generateQuestionsWithAppleFoundationModel(
            labels: labels,
            texts: texts,
            personCount: personCount,
            captionHint: imageCaptionHint
        ), !aiQuestions.isEmpty {
            return ImageQuestionResult(
                detectedLabels: labels,
                detectedText: texts,
                questions: aiQuestions,
                usedAppleFoundationModel: true
            )
        }

        let fallback = buildFallbackQuestions(
            labels: labels,
            personCount: personCount,
            captionHint: imageCaptionHint
        )
        return ImageQuestionResult(
            detectedLabels: labels,
            detectedText: texts,
            questions: fallback,
            usedAppleFoundationModel: false
        )
    }

    /// Extracts up to 6 scene labels (`confidence >= 0.35`), 4 OCR text snippets, and human count.
    private func analyzeImageWithVision(cgImage: CGImage) async -> ([String], [String], Int) {
        await Task.detached(priority: .userInitiated) {
            let classifyRequest = VNClassifyImageRequest()
            let textRequest = VNRecognizeTextRequest()
            textRequest.recognitionLevel = .fast
            let humanRequest = VNDetectHumanRectanglesRequest()

            // Force CPU execution on Simulator to avoid Espresso GPU context failures.
            #if targetEnvironment(simulator)
            classifyRequest.usesCPUOnly = true
            textRequest.usesCPUOnly = true
            humanRequest.usesCPUOnly = true
            #endif

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([classifyRequest, textRequest, humanRequest])
            } catch {
                // Simulator or restricted environments can fail to create an Espresso context;
                // fall back gracefully using the Unsplash caption hint.
                return ([], [], 0)
            }

            let labels = (classifyRequest.results ?? [])
                .filter { $0.confidence >= 0.35 }
                .prefix(6)
                .map { $0.identifier.replacingOccurrences(of: "_", with: " ") }

            let texts = (textRequest.results ?? [])
                .compactMap { $0.topCandidates(1).first?.string }
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                .prefix(4)

            let personCount = (humanRequest.results ?? []).count

            return (Array(labels), Array(texts), personCount)
        }.value
    }

    private static var isRunningInPreviews: Bool {
        ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }

    /// Prompts `LanguageModelSession` with strict fact-grounding rules so questions only
    /// reference objects, text, or people actually detected in the image.
    private func generateQuestionsWithAppleFoundationModel(
        labels: [String],
        texts: [String],
        personCount: Int,
        captionHint: String?
    ) async -> [String]? {
        guard !Self.isRunningInPreviews else { return nil }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let model = SystemLanguageModel.default
            guard model.isAvailable else {
                return nil
            }

            let labelsStr = labels.isEmpty ? "none" : labels.joined(separator: ", ")
            let textStr = texts.isEmpty ? "none" : texts.joined(separator: " | ")
            let hintStr = (captionHint?.isEmpty == false) ? captionHint! : "none"
            let peopleStr = personCount == 0 ? "no people detected" : "\(personCount) person(s) detected"

            let prompt = """
            Image analysis facts (stick strictly to these facts):
            - Photo description: \(hintStr)
            - Detected objects/scene: \(labelsStr)
            - People: \(peopleStr)
            - Visible text: \(textStr)

            Write 3 short speaking questions about this exact picture:
            1. A main question asking what is shown in the scene.
            2. A follow-up question asking about specific details or surroundings in the picture.
            3. A follow-up question asking what might happen next or how the scene feels.

            Put each question on its own line (3 lines total, no numbering or bullets).
            """

            do {
                let session = LanguageModelSession(
                    instructions: """
                    You are a speech-therapy coach running a picture-description exercise.
                    CRITICAL RULE: Only mention objects, people, or settings explicitly present in the provided image analysis facts.
                    Never invent time of day (e.g. night/evening), weather, people, or sounds that are not stated in the facts.
                    Output exactly 3 concise questions, one per line, with no numbering, bullets, or quotes.
                    """
                )
                let response = try await session.respond(to: prompt, options: GenerationOptions(temperature: 0.35))
                let lines = response.content
                    .components(separatedBy: .newlines)
                    .map {
                        $0.trimmingCharacters(in: .whitespacesAndNewlines)
                            .replacingOccurrences(of: #"^\d+[\.\)]\s*"#, with: "", options: .regularExpression)
                            .trimmingCharacters(in: CharacterSet(charactersIn: "\"“”•- "))
                    }
                    .filter { !$0.isEmpty }
                return lines.isEmpty ? nil : Array(lines.prefix(3))
            } catch {
                return nil
            }
        }
        #endif
        return nil
    }

    /// Builds 3 deterministic fallback questions when FoundationModels is unavailable.
    private func buildFallbackQuestions(
        labels: [String],
        personCount: Int,
        captionHint: String?
    ) -> [String] {
        let q1: String
        if let hint = captionHint, !hint.isEmpty {
            q1 = "Looking at this picture (\(hint)), can you describe the main scene?"
        } else if let first = labels.first {
            q1 = "Looking at the \(first) in this picture, what is the main thing you see?"
        } else {
            q1 = "What is the main scene shown in this picture?"
        }

        let q2: String
        if personCount > 0 {
            q2 = "What are the people doing, and what details do you notice around them?"
        } else if labels.count >= 2 {
            q2 = "How do the \(labels[0]) and \(labels[1]) fit into the surroundings?"
        } else {
            q2 = "What specific objects, colors, or details stand out in the background?"
        }

        let q3 = "If you were standing in this place right now, what would you notice first or do next?"
        return [q1, q2, q3]
    }
}

// MARK: - Live Speech-to-Text + Audio File Recorder
/// Captures microphone audio to a temporary `.wav` file while streaming buffers
/// to `SFSpeechAudioBufferRecognitionRequest` for live on-screen transcription.
@MainActor
private final class LiveSpeechRecorder {
    private var audioEngine = AVAudioEngine()
    private var audioFile: AVAudioFile?
    private var currentURL: URL?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var speechRecognizer = SFSpeechRecognizer(locale: Locale.current)
        ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))

    func start(onTranscript: @escaping @MainActor (String) -> Void) async throws {
        let micGranted = await AVAudioApplication.requestRecordPermission()
        guard micGranted else {
            throw NSError(
                domain: "LiveSpeechRecorder",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Microphone permission is required to record your speech."]
            )
        }

        let speechStatus = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }

        // Use .playAndRecord with .measurement so input gain is uncolored for WAV capture
        // and any background audio is ducked cleanly.
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .duckOthers])
        try session.setActive(true)

        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("picdesc-\(UUID().uuidString).wav")
        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        audioFile = file
        currentURL = url

        var request: SFSpeechAudioBufferRecognitionRequest?
        if speechStatus == .authorized, let recognizer = speechRecognizer, recognizer.isAvailable {
            let req = SFSpeechAudioBufferRecognitionRequest()
            req.shouldReportPartialResults = true
            request = req
            recognitionRequest = req
            recognitionTask = recognizer.recognitionTask(with: req) { result, _ in
                if let text = result?.bestTranscription.formattedString {
                    Task { @MainActor in
                        onTranscript(text)
                    }
                }
            }
        }

        // Single 1024-sample tap writes raw PCM to disk and feeds live speech recognition simultaneously.
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            try? file.write(from: buffer)
            request?.append(buffer)
        }

        audioEngine.prepare()
        try audioEngine.start()
    }

    func stop() -> URL? {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionRequest = nil
        recognitionTask = nil
        audioFile = nil
        let url = currentURL
        currentURL = nil
        return url
    }

    func cancel() {
        if let url = stop() {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
