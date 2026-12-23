import SwiftUI

// =============================================================================
// MARK: - PROLONGED PRACTICE & ANALYSIS VIEWS
// Matches "prolonged easy level", "prolonged medium level", and "pro res" screenshots
// =============================================================================

// MARK: - 1. Prolonged Practice Screen (Supports Words, Sentences & Paragraphs)
/// A single Prolonged Speech prompt pairing its visually stretched display text
/// (e.g., `"Ssssweet"`) with the canonical target text sent to forced alignment.
public struct ProlongedSpeechPrompt: Sendable, Hashable {
    public let display: String
    public let canonical: String
}

/// Hosts the Prolonged Speech practice session for the selected difficulty (`Words`, `Sentences`, or `Paragraphs`).
/// Loads or consumes prefetched prompts, delegates recording/gating to `SpeakPracticeScreen`,
/// verifies initial-sound prolongation via `StutterDetectorClient`, and computes the 0–10 session score.
public struct ProlongedPracticeView: View {
    @Bindable public var state: AppState
    @State private var fetchedPrompts: [ProlongedSpeechPrompt] = []
    @State private var isLoading: Bool = true
    @State private var errorMessage: String?
    @State private var currentPromptAttempts: [Int: Int] = [:]
    @State private var earnedCredits: [Int: Double] = [:]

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
                    prompts: fetchedPrompts.map(\.display),
                    smallHeaderPrompts: fetchedPrompts.map(\.canonical),
                    allowsMultilinePrompt: isSentences || isParagraphs,
                    showBackgroundImages: true,
                    onBack: {
                        state.navigate(to: .prolongedSpeechDifficulty, forward: false)
                    },
                    onFinish: {
                        if state.selectedDifficulty == "Words" {
                            state.hasAttemptedProlongedEasy = true
                        }
                        // Score calculation: sum per-prompt credits (1.0 minus 0.15 per failed attempt,
                        // floored at 0.55), normalize across total prompts onto a 0–10 scale, and round to 1 decimal.
                        let total = max(fetchedPrompts.count, 1)
                        if !earnedCredits.isEmpty || !currentPromptAttempts.isEmpty {
                            let sumCredits = earnedCredits.values.reduce(0, +)
                            let score = min(10.0, max(0.0, (sumCredits / Double(total)) * 10.0))
                            state.lastProlongedScore = (score * 10.0).rounded() / 10.0
                            state.lastProlongedFeedback = "\(earnedCredits.count) of \(total) words spoken smoothly."
                        } else {
                            state.lastProlongedScore = 0.0
                            state.lastProlongedFeedback = "No words were spoken during this session."
                        }
                        state.navigate(to: .prolongedAnalysis)
                    },
                    onPromptRecorded: { index, _, audioURL in
                        let canonical = index < fetchedPrompts.count
                            ? fetchedPrompts[index].canonical
                            : ""
                        guard !canonical.isEmpty else { return (false, nil) }
                        do {
                            // Send the recorded WAV clip to the alignment backend to verify initial vowel/sound prolongation.
                            let res = try await StutterDetectorClient().alignProlongedAudio(
                                fileURL: audioURL,
                                targetText: canonical
                            )
                            if res.isProlonged {
                                // Reward smooth prolongation; each prior failed attempt reduces credit by 0.15 (min 0.55).
                                let fails = currentPromptAttempts[index, default: 0]
                                let credit = max(0.55, 1.0 - Double(fails) * 0.15)
                                earnedCredits[index] = credit
                            } else {
                                currentPromptAttempts[index, default: 0] += 1
                            }
                            return (res.isProlonged, "\(res.feedback) (\(Int(res.maxVowelMs))ms start)")
                        } catch {
                            return (false, "Alignment server offline — check stutter_api")
                        }
                    },
                    onPromptSkipped: { index, _ in
                        guard index < fetchedPrompts.count else { return }
                        // Track skipped prompt words as difficult words for future Beat Buddy / practice targeting.
                        let words = fetchedPrompts[index].canonical
                            .components(separatedBy: CharacterSet.alphanumerics.inverted)
                            .filter { !$0.isEmpty }
                        state.recordDifficultWords(words)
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

    /// Consumes prefetched prompts for the current level if available and triggers a background refill;
    /// otherwise fetches a fresh batch from `AppState`.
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

/// Fetches random words and quotes from public APIs and builds `ProlongedSpeechPrompt` items
/// with visually stretched initial letters to cue prolonged onset.
enum ProlongedSpeechAPIService {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    static func fetchPromptItems(for difficulty: String) async throws -> [ProlongedSpeechPrompt] {
        switch difficulty {
        case "Paragraphs", "Hard":
            let sentences = try await fetchRandomSentences(count: 5, preferLonger: true)
            return sentences.map {
                ProlongedSpeechPrompt(display: stretchInitialSound(in: $0, repeatCount: 3), canonical: $0)
            }
        case "Sentences", "Medium":
            let sentences = try await fetchRandomSentences(count: 6, preferLonger: false)
            return sentences.map {
                ProlongedSpeechPrompt(display: stretchInitialSound(in: $0, repeatCount: 3), canonical: $0)
            }
        default:
            let words = try await fetchRandomWords(count: 10)
            return words.map {
                ProlongedSpeechPrompt(display: stretchInitialSound(in: $0, repeatCount: 4), canonical: $0)
            }
        }
    }

    /// Stretches the opening character of each word (e.g. "Awkward" -> "Aaaawkward")
    /// to cue a slow progression into the initial sound.
    private static func stretchInitialSound(in text: String, repeatCount: Int) -> String {
        let words = text.split(separator: " ", omittingEmptySubsequences: false)
        return words.map { token -> String in
            guard let firstIndex = token.firstIndex(where: { $0.isLetter }) else {
                return String(token)
            }
            let prefix = token[..<firstIndex]
            let firstLetter = token[firstIndex]
            let rest = token[token.index(after: firstIndex)...]
            let stretched = String(firstLetter) + String(repeating: firstLetter.lowercased(), count: max(0, repeatCount - 1))
            return String(prefix) + stretched + String(rest)
        }.joined(separator: " ")
    }

    private struct DatamuseWordItem: Decodable {
        let word: String
        let tags: [String]?
    }

    /// Fetches 10 everyday words from Datamuse (frequency >= 15.0, 4–7 ASCII letters),
    /// falling back to `random-word-api` endpoints if Datamuse fails or returns no matches.
    static func fetchRandomWords(count: Int) async throws -> [String] {
        // 1. Prefer high-frequency everyday spoken words from Datamuse
        let everydayTopics = ["home", "food", "work", "family", "morning", "coffee", "travel", "music", "friend", "weather"]
        let topic = everydayTopics.randomElement() ?? "morning"
        if let datamuseURL = URL(string: "https://api.datamuse.com/words?ml=\(topic)&md=f&max=100") {
            do {
                let (data, response) = try await session.data(from: datamuseURL)
                if let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) {
                    let items = try JSONDecoder().decode([DatamuseWordItem].self, from: data)
                    let commonWords: [String] = items.compactMap { item in
                        let w = item.word.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard (4...7).contains(w.count),
                              w.allSatisfy({ $0.isASCII && $0.isLetter }) else {
                            return nil
                        }
                        let freq = item.tags?
                            .first(where: { $0.hasPrefix("f:") })
                            .flatMap { Double($0.dropFirst(2)) } ?? 0.0
                        guard freq >= 15.0 else { return nil }
                        return w.capitalized
                    }
                    if !commonWords.isEmpty {
                        return Array(commonWords.shuffled().prefix(count))
                    }
                }
            } catch {
                // Fall through to random-word-api fallback
            }
        }

        // 2. Fallback: random-word-api filtered to short simple words
        let fetchCount = max(count * 3, 20)
        let endpoints = [
            "https://random-word-api.vercel.app/api?words=\(fetchCount)",
            "https://random-word-api.herokuapp.com/word?number=\(fetchCount)"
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
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { (3...6).contains($0.count) && $0.allSatisfy({ $0.isASCII && $0.isLetter }) }
                    .map { $0.capitalized }
                if !cleaned.isEmpty {
                    return Array(cleaned.prefix(count))
                }
            } catch {
                continue
            }
        }
        throw ProlongedSpeechAPIError.emptyResults
    }

    /// Fetches random quotes from DummyJSON, trimming to the first sentence unless `preferLonger` is `true`.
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
/// Displays the 0–10 Prolonged Speech session score and persists it to `AppState` for the active difficulty.
public struct ProlongedAnalysisView: View {
    @Bindable public var state: AppState

    private var level: String {
        state.selectedDifficulty
    }

    public init(state: AppState) {
        self.state = state
    }

    private var scoreText: String {
        if let realScore = state.lastProlongedScore {
            return String(format: "%.1f", realScore)
        }
        return "0.0"
    }

    public var body: some View {
        ZStack(alignment: .top) {
            StamerleeTheme.backgroundDark.ignoresSafeArea()

            BackgroundImagesDecorationView()

            ExerciseAnalysisSkeletonView(
                scoreText: scoreText,
                maxScoreText: "/ 10",
                subtitle: state.lastProlongedFeedback ?? "No words were spoken during this session.",
                onDone: {
                    let score = Double(scoreText) ?? 0.0
                    state.recordProlongedScore(difficulty: level, score: score)
                    state.navigate(to: .homeDashboard)
                }
            )
            .onAppear {
                let score = Double(scoreText) ?? 0.0
                state.recordProlongedScore(difficulty: level, score: score)
            }
        }
    }
}
