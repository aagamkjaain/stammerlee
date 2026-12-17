import SwiftUI
import UIKit
import Vision
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - Picture Description Practice
/// Picture-description practice fetching a random Unsplash image and generating
/// an on-device Vision + Apple FoundationModels speaking question about it.
public struct PictureDescriptionEasyView: View {
    @Bindable public var state: AppState
    @State private var isAnalysisVisible = false
    @State private var isListening = false
    @State private var isAnalyzingSpeech = false
    @State private var recordedAudioURL: URL?
    @State private var detectedWordsInSession: [String] = []
    @State private var computedScoreText: String?
    @State private var speechAnalysisSubtitle: String?
    @State private var audioRecorder = SpeechAudioRecorder()
    @State private var payload: PictureDescriptionPromptPayload?
    @State private var errorMessage: String?

    private var difficulty: String {
        state.selectedPictureDescriptionDifficulty
    }

    public init(state: AppState) {
        self.state = state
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
            audioRecorder.cancelRecording()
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

            if let question = payload?.questionResult.question {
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
                    .padding(.horizontal, 24)
                    .padding(.top, 14)
            }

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
                    Task { await finishAndAnalyze() }
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
    }

    private var scoreText: String {
        switch difficulty {
        case "Hard":
            return "6.8"
        case "Medium":
            return "7.5"
        default:
            return "8.3"
        }
    }

    private var analysisView: some View {
        ExerciseAnalysisSkeletonView(
            scoreText: computedScoreText ?? scoreText,
            maxScoreText: "/ 10",
            subtitle: speechAnalysisSubtitle ?? "Great job completing your picture description session!",
            wordsList: detectedWordsInSession,
            selectedWords: $state.beatBuddySelectedWords,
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
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    @MainActor
    private func finishAndAnalyze() async {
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
                let calculated = max(4.0, min(9.8, 9.6 - Double(result.summary.stutterEvents) * 0.4))
                computedScoreText = String(format: "%.1f", calculated)
                if !newWords.isEmpty {
                    speechAnalysisSubtitle = "Stuttered words detected (added to BeatBuddy):"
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

    @MainActor
    private func loadPictureAndQuestion() async {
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
public struct PictureDescriptionPromptPayload {
    public let photo: UnsplashPhoto
    public let image: UIImage
    public let questionResult: ImageQuestionResult
}

// MARK: - Unsplash API Models & Service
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

public struct UnsplashURLs: Codable, Sendable {
    public let raw: String
    public let full: String
    public let regular: String
    public let small: String
    public let thumb: String
}

public struct UnsplashUser: Codable, Sendable {
    public let name: String
    public let username: String
}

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
        "street market",
        "coffee shop people",
        "city street",
        "park picnic",
        "kitchen cooking",
        "farmers market",
        "train station",
        "beach people",
        "hiking trail",
        "dog park",
        "harbor boats",
        "bakery",
        "bookstore",
        "outdoor dining",
        "bicycle street",
        "travel adventure"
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
public struct ImageQuestionResult: Sendable {
    public let detectedLabels: [String]
    public let detectedText: [String]
    public let question: String
    public let usedAppleFoundationModel: Bool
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

final class OnDeviceImageQuestionGenerator {
    func analyzeAndGenerateQuestion(
        image: UIImage,
        imageCaptionHint: String? = nil
    ) async throws -> ImageQuestionResult {
        guard let cgImage = image.cgImage else {
            throw ImageAnalysisError.missingCGImage
        }

        let (labels, texts) = await analyzeImageWithVision(cgImage: cgImage)

        if let aiQuestion = await generateQuestionWithAppleFoundationModel(
            labels: labels,
            texts: texts,
            captionHint: imageCaptionHint
        ) {
            return ImageQuestionResult(
                detectedLabels: labels,
                detectedText: texts,
                question: aiQuestion,
                usedAppleFoundationModel: true
            )
        }

        let fallback = buildFallbackQuestion(labels: labels, captionHint: imageCaptionHint)
        return ImageQuestionResult(
            detectedLabels: labels,
            detectedText: texts,
            question: fallback,
            usedAppleFoundationModel: false
        )
    }

    private func analyzeImageWithVision(cgImage: CGImage) async -> ([String], [String]) {
        await Task.detached(priority: .userInitiated) {
            let classifyRequest = VNClassifyImageRequest()
            let textRequest = VNRecognizeTextRequest()
            textRequest.recognitionLevel = .fast

            #if targetEnvironment(simulator)
            classifyRequest.usesCPUOnly = true
            textRequest.usesCPUOnly = true
            #endif

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([classifyRequest, textRequest])
            } catch {
                // Simulator or restricted environments can fail to create an Espresso context;
                // fall back gracefully using the Unsplash caption hint.
                return ([], [])
            }

            let labels = (classifyRequest.results ?? [])
                .filter { $0.confidence >= 0.25 }
                .prefix(8)
                .map { $0.identifier.replacingOccurrences(of: "_", with: " ") }

            let texts = (textRequest.results ?? [])
                .compactMap { $0.topCandidates(1).first?.string }
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                .prefix(5)

            return (Array(labels), Array(texts))
        }.value
    }

    private static var isRunningInPreviews: Bool {
        ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }

    private func generateQuestionWithAppleFoundationModel(
        labels: [String],
        texts: [String],
        captionHint: String?
    ) async -> String? {
        guard !Self.isRunningInPreviews else { return nil }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let model = SystemLanguageModel.default
            guard model.isAvailable else {
                return nil
            }

            let labelsStr = labels.isEmpty ? "general scene" : labels.joined(separator: ", ")
            let textStr = texts.isEmpty ? "none" : texts.joined(separator: " | ")
            let hintStr = (captionHint?.isEmpty == false) ? captionHint! : "none"

            let prompt = """
            An image was analyzed on-device with these details:
            - Visual elements: \(labelsStr)
            - Visible text: \(textStr)
            - Caption hint: \(hintStr)

            Generate one fresh, engaging open-ended question about this picture so the user can speak for 15–30 seconds describing it.
            """

            do {
                let session = LanguageModelSession(
                    instructions: """
                    You are a supportive speech-therapy coach running a picture-description exercise.
                    Ask ONE clear, engaging open-ended question based on the provided image details.
                    Return only the question text with no quotes, numbering, or preamble.
                    """
                )
                let response = try await session.respond(to: prompt, options: GenerationOptions(temperature: 0.9))
                let trimmed = response.content
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\"“”"))
                return trimmed.isEmpty ? nil : trimmed
            } catch {
                return nil
            }
        }
        #endif
        return nil
    }

    private func buildFallbackQuestion(labels: [String], captionHint: String?) -> String {
        if let first = labels.first {
            if labels.count >= 2 {
                return "I see \(first) and \(labels[1]) in this picture. Can you describe what is happening in the scene and what stands out to you most?"
            }
            return "Looking at the \(first) in this picture, can you describe what is happening and what story this scene tells?"
        }
        if let hint = captionHint, !hint.isEmpty {
            return "Looking at this scene (\(hint)), can you describe what you see in detail?"
        }
        return "Can you describe what you see in this picture, including the main objects, setting, and mood?"
    }
}
