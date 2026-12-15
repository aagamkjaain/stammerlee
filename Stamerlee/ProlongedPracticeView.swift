import SwiftUI

// =============================================================================
// MARK: - PROLONGED PRACTICE & ANALYSIS VIEWS
// Matches "prolonged easy level", "prolonged medium level", and "pro res" screenshots
// =============================================================================

// MARK: - 1. Prolonged Practice Screen (Supports Words, Sentences & Paragraphs)
public struct ProlongedPracticeView: View {
    @Bindable public var state: AppState
    @State private var fetchedPrompts: [String] = []
    @State private var isLoading: Bool = true
    @State private var errorMessage: String?

    private var isSentences: Bool {
        state.selectedDifficulty == "Sentences"
    }

    private var isParagraphs: Bool {
        state.selectedDifficulty == "Paragraphs"
    }

    private var level: String {
        state.selectedDifficulty
    }

    public init(state: AppState) {
        self.state = state
    }

    public var body: some View {
        Group {
            if isLoading {
                loadingView
            } else if let errorMessage {
                errorView(message: errorMessage)
            } else {
                SpeakPracticeScreen(
                    prompts: fetchedPrompts,
                    allowsMultilinePrompt: isSentences || isParagraphs,
                    showBackgroundImages: true,
                    onBack: {
                        state.navigate(to: .prolongedSpeechDifficulty, forward: false)
                    },
                    onFinish: {
                        if state.selectedDifficulty == "Words" {
                            state.hasAttemptedProlongedEasy = true
                        }
                        state.navigate(to: .prolongedAnalysis)
                    }
                )
            }
        }
        .task(id: level) {
            await loadPrompts()
        }
    }

    private var loadingView: some View {
        ZStack(alignment: .top) {
            StamerleeTheme.backgroundDark.ignoresSafeArea()
            BackgroundImagesDecorationView()

            VStack(spacing: 0) {
                HStack {
                    BackNavButton {
                        state.navigate(to: .prolongedSpeechDifficulty, forward: false)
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
                    Text("Fetching random \(level.lowercased())...")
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
                        state.navigate(to: .prolongedSpeechDifficulty, forward: false)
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
                        Task { await loadPrompts() }
                    }
                    .padding(.horizontal, 48)
                }

                Spacer()
            }
        }
        .preferredColorScheme(.dark)
    }

    @MainActor
    private func loadPrompts() async {
        if let cached = state.prefetchedProlongedPrompts[level], !cached.isEmpty {
            fetchedPrompts = cached
            errorMessage = nil
            isLoading = false
            state.prefetchedProlongedPrompts[level] = nil
            state.prefetchProlongedPrompts(for: level, force: true)
            return
        }
        isLoading = true
        errorMessage = nil
        do {
            let prompts = try await state.getOrFetchProlongedPrompts(for: level)
            fetchedPrompts = prompts
        } catch {
            fetchedPrompts = []
            errorMessage = "Could not load random \(level.lowercased()) right now. Please check your internet connection and try again."
        }
        isLoading = false
    }
}

// MARK: - Free Random API Service for Prolonged Speech
private enum ProlongedSpeechAPIError: Error {
    case invalidURL
    case invalidResponse
    case emptyResults
}

private struct DummyJSONQuote: Decodable {
    let quote: String
}

enum ProlongedSpeechAPIService {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    static func fetchPrompts(for difficulty: String) async throws -> [String] {
        switch difficulty {
        case "Paragraphs", "Hard":
            let sentences = try await fetchRandomSentences(count: 5, preferLonger: true)
            return sentences.map { stretchVowels(in: $0, repeatCount: 2) }
        case "Sentences", "Medium":
            let sentences = try await fetchRandomSentences(count: 6, preferLonger: false)
            return sentences.map { stretchVowels(in: $0, repeatCount: 2) }
        default:
            let words = try await fetchRandomWords(count: 8)
            return words.map { stretchVowels(in: $0, repeatCount: 3) }
        }
    }

    /// Stretches vowels in each word (e.g. "Name" -> "Naaameee") to cue prolonged speech.
    private static func stretchVowels(in text: String, repeatCount: Int) -> String {
        let vowels: Set<Character> = ["a", "e", "i", "o", "u", "A", "E", "I", "O", "U"]
        var result = ""
        result.reserveCapacity(text.count * 2)

        let chars = Array(text)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if vowels.contains(ch) {
                // Consume any consecutive identical vowel so "ee" becomes "eee" rather than "eeeeee".
                var runEnd = i + 1
                while runEnd < chars.count, chars[runEnd].lowercased() == ch.lowercased() {
                    runEnd += 1
                }
                let runLength = runEnd - i
                let targetLength = max(runLength, repeatCount)
                result.append(ch)
                for _ in 1..<targetLength {
                    result.append(ch.lowercased())
                }
                i = runEnd
            } else {
                result.append(ch)
                i += 1
            }
        }
        return result
    }

    static func fetchRandomWords(count: Int) async throws -> [String] {
        let endpoints = [
            "https://random-word-api.vercel.app/api?words=\(count)",
            "https://random-word-api.herokuapp.com/word?number=\(count)"
        ]

        for endpoint in endpoints {
            guard let url = URL(string: endpoint) else { continue }
            do {
                let (data, response) = try await session.data(from: url)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    continue
                }
                let rawWords = try JSONDecoder().decode([String].self, from: data)
                let cleaned = rawWords
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).capitalized }
                    .filter { !$0.isEmpty }
                if !cleaned.isEmpty {
                    return cleaned
                }
            } catch {
                continue
            }
        }
        throw ProlongedSpeechAPIError.emptyResults
    }

    private static func fetchRandomSentences(count: Int, preferLonger: Bool) async throws -> [String] {
        guard let url = URL(string: "https://dummyjson.com/quotes/random/\(count)") else {
            throw ProlongedSpeechAPIError.invalidURL
        }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ProlongedSpeechAPIError.invalidResponse
        }
        let quotes = try JSONDecoder().decode([DummyJSONQuote].self, from: data)
        let cleaned: [String] = quotes.compactMap { item in
            let text = item.quote.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            if !preferLonger, let firstPeriod = text.firstIndex(of: ".") {
                let firstSentence = String(text[...firstPeriod]).trimmingCharacters(in: .whitespacesAndNewlines)
                return firstSentence.isEmpty ? text : firstSentence
            }
            return text
        }
        guard !cleaned.isEmpty else {
            throw ProlongedSpeechAPIError.emptyResults
        }
        return cleaned
    }
}

// MARK: - 2. Analysis / Results Screen ("pro res" / "prolonged speech blocks...")
public struct ProlongedAnalysisView: View {
    @Bindable public var state: AppState

    private var level: String {
        state.selectedDifficulty
    }

    public init(state: AppState) {
        self.state = state
    }

    private var scoreText: String {
        switch level {
        case "Paragraphs":
            return "7.9"
        case "Sentences":
            return "8.5"
        default:
            return "8.8"
        }
    }

    public var body: some View {
        ZStack(alignment: .top) {
            StamerleeTheme.backgroundDark.ignoresSafeArea()

            BackgroundImagesDecorationView()

            ExerciseAnalysisSkeletonView(
                scoreText: scoreText,
                maxScoreText: "/ 10",
                subtitle: "Great job completing your prolonged speech session!",
                onDone: {
                    let score = Double(scoreText) ?? 8.8
                    state.recordProlongedScore(difficulty: level, score: score)
                    state.navigate(to: .homeDashboard)
                }
            )
            .onAppear {
                let score = Double(scoreText) ?? 8.8
                state.recordProlongedScore(difficulty: level, score: score)
            }
        }
    }
}
