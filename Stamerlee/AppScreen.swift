
import Foundation
import SwiftUI
import Observation
import UserNotifications
import AVFoundation
import TipKit

public enum AvatarHeroSlot: String, Hashable {
    case home
    case profile
}

// MARK: - App Tabs
public enum AppTab: Int, CaseIterable, Hashable {
    case home
    case summary

    public var title: String {
        switch self {
        case .home: return "Home"
        case .summary: return "Summary"
        }
    }

    public var systemImage: String {
        switch self {
        case .home: return "house.fill"
        case .summary: return "chart.bar.fill"
        }
    }
}

// MARK: - Navigation Screens
public enum AppScreen: Hashable, CaseIterable {
    case launch
    case welcome
    case onboarding1
    case onboarding2
    case login
    case nameInput
    case dailyGoal
    case exploreActivities
    case homeDashboard
    case profile
    case fluencyLapIntro
    case fluencyLap
    case fluencyLapCountdown
    case fluencyLapPractice
    case prolongedSpeechIntro
    case prolongedSpeechDifficulty
    case prolongedPractice
    case prolongedAnalysis
    case pictureDescriptionIntro
    case pictureDescriptionDifficulty
    case pictureDescriptionPractice
    case dialSceneIntro
    case dialScene
    case narrationIntro
    case narrationDifficulty
    case narrationPractice
    case beatBuddyIntro
    case beatBuddyBPM
    case beatBuddyPractice
    case exerciseProgressDetail
}

// MARK: - Exercise Detail Type
public enum ExerciseDetailType: String, CaseIterable, Identifiable, Hashable {
    case pictureDescription = "picture_desc"
    case prolongedSpeech = "prolonged_speech"
    case dialScene = "dial_scene"
    case narration = "narration"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .pictureDescription: return "Picture Description"
        case .prolongedSpeech: return "Prolonged Speech"
        case .dialScene: return "Dial Scene"
        case .narration: return "Narration"
        }
    }

    public var subtitle: String {
        switch self {
        case .pictureDescription:
            return "Describe a picture in your own words and build fluency."
        case .prolongedSpeech:
            return "Stretch vowel sounds smoothly to overcome blocks."
        case .dialScene:
            return "Practice realistic phone call conversations with pacing."
        case .narration:
            return "Read aloud and narrate stories with steady cadence."
        }
    }

    public var iconName: String {
        switch self {
        case .pictureDescription: return "IconPictureDesc"
        case .prolongedSpeech: return "IconProlongedSpeech"
        case .dialScene: return "IconDialScene"
        case .narration: return "IconMirrorNarration"
        }
    }

    public var defaultHighScore: Double {
        switch self {
        case .pictureDescription: return 9.6
        case .prolongedSpeech: return 8.5
        case .dialScene: return 7.8
        case .narration: return 8.9
        }
    }

    public var weeklyScores: [Double] {
        switch self {
        case .pictureDescription:
            return [6.8, 8.0, 7.0, 8.2, 7.6, 7.4, 9.6]
        case .prolongedSpeech:
            return [6.2, 7.1, 7.5, 7.0, 8.1, 7.9, 8.5]
        case .dialScene:
            return [5.5, 6.0, 6.4, 6.2, 7.0, 7.3, 7.8]
        case .narration:
            return [6.5, 7.0, 7.2, 7.8, 8.0, 8.4, 8.9]
        }
    }

    public var monthlyWeekScores: [Double] {
        switch self {
        case .pictureDescription:
            return [7.4, 8.2, 9.6, 8.8]
        case .prolongedSpeech:
            return [7.0, 7.8, 8.5, 8.2]
        case .dialScene:
            return [6.2, 7.0, 7.8, 7.4]
        case .narration:
            return [7.8, 8.6, 9.1, 8.9]
        }
    }

    public var overviewTitle: String {
        switch self {
        case .pictureDescription: return "Great effort this month!"
        case .prolongedSpeech: return "Smooth airflow achieved!"
        case .dialScene: return "Phone confidence growing!"
        case .narration: return "Exceptional cadence & tone!"
        }
    }

    public var overviewSubtitle: String {
        switch self {
        case .pictureDescription:
            return "Your progress has been solid — keep pushing and keep the rhythm going."
        case .prolongedSpeech:
            return "Consistent phonation and relaxed vocal cords are reducing blocks significantly."
        case .dialScene:
            return "Responses are flowing faster with fewer hesitations during scenario prompts."
        case .narration:
            return "Story pacing and rhythmic cadence are in sync across your readings."
        }
    }

    public func aiInsight(forWeekIndex weekIndex: Int) -> (title: String, insight: String, tip: String) {
        let week = weekIndex + 1
        switch self {
        case .pictureDescription:
            switch week {
            case 1:
                return (
                    "Initial Image Parsing",
                    "AI vocal analysis detected brief hesitations before complex scene vocabulary. Pacing remained consistent at 112 WPM.",
                    "Breathe gently into vowel-starting words to maintain smooth momentum."
                )
            case 2:
                return (
                    "Descriptive Fluency Gain",
                    "Acoustic tracking observed a 16% reduction in syllable repetitions during object descriptions.",
                    "Anchor your breath before switching between foreground and background details."
                )
            case 3:
                return (
                    "Peak Visual Narration",
                    "Exceptional speech flow! AI detected zero hard block episodes and 94% fluid phonation across descriptive sentences.",
                    "Keep this relaxed jaw position when expanding descriptions in real life."
                )
            default:
                return (
                    "Steady Cadence Maintained",
                    "Linguistic fluency metrics show 91% smooth speech transitions with steady diaphragmatic breath support.",
                    "Maintain your calm pre-speech visualization before complex phrases."
                )
            }
        case .prolongedSpeech:
            switch week {
            case 1:
                return (
                    "Airflow Foundation",
                    "Acoustic model recorded steady vowel elongations with initial tension on plosive consonants.",
                    "Focus on continuous voicing across word boundaries."
                )
            case 2:
                return (
                    "Continuous Phonation",
                    "Vocal fold vibration sensors detected smooth transitions with block durations dropping by 0.35s.",
                    "Use light articulatory contacts on 'b', 'd', and 'p' sounds."
                )
            case 3:
                return (
                    "Peak Glottal Flow",
                    "Outstanding vowel stretching! Neural speech analyzer recorded 93% airflow continuity and zero involuntary arrests.",
                    "Carry this relaxed airflow naturally into regular-tempo conversations."
                )
            default:
                return (
                    "Sustained Phonation Control",
                    "Airflow sensors indicate relaxed laryngeal tension and smooth voluntary sound stretching.",
                    "Practice transitioning from 2-second stretches into spontaneous conversation."
                )
            }
        case .dialScene:
            switch week {
            case 1:
                return (
                    "Call Scenario Baseline",
                    "AI speech monitor noted natural greeting cadence with mild hesitation on unexpected question turns.",
                    "Take a silent diaphragmatic pause before answering scenario questions."
                )
            case 2:
                return (
                    "Turn-Taking Confidence",
                    "Response latency decreased by 24%. Acoustic pacing held steady at 120 WPM throughout the scenario.",
                    "Speak at your own chosen pace without rushing to fill the silence."
                )
            case 3:
                return (
                    "Simulated Phone Mastery",
                    "Conversational fluency score peaked at 7.8! AI detected clean articulatory onsets under scenario pressure.",
                    "Apply this confident cadence when placing real-life phone calls."
                )
            default:
                return (
                    "Consistent Call Flow",
                    "Dialogue exchange shows smooth communicative flow and 88% block-free speech during phone simulation.",
                    "Keep steady vocal energy from the opening greeting to the call sign-off."
                )
            }
        case .narration:
            switch week {
            case 1:
                return (
                    "Mirror Cadence Baseline",
                    "AI detected consistent syllable timing with mild vocal cord tension on opening paragraph phrases.",
                    "Maintain eye contact with your reflection to foster speech confidence."
                )
            case 2:
                return (
                    "Cadence Stabilization",
                    "Rhythm analysis shows an 18% improvement in syllable pacing and smoother breath resets between sentences.",
                    "Soften your articulators on starting words like 'where' and 'that'."
                )
            case 3:
                return (
                    "Peak Expressive Fluency",
                    "Flawless narrative delivery! Neural audio evaluation verified zero stuttering blocks and a remarkable 9.1 fluency score.",
                    "Celebrate this peak! Your vocal cords were completely relaxed and in rhythm."
                )
            default:
                return (
                    "Mastered Narrative Delivery",
                    "Story cadence analysis confirms excellent rhythmic symmetry, natural pausing, and steady pitch modulation.",
                    "Use this smooth, expressive storytelling cadence in daily conversations."
                )
            }
        }
    }

    public func targetScreen(for state: AppState) -> AppScreen {
        switch self {
        case .pictureDescription:
            return state.hasSeenPictureDescriptionIntro ? .pictureDescriptionPractice : .pictureDescriptionIntro
        case .prolongedSpeech:
            return state.hasSeenProlongedSpeechIntro ? .prolongedSpeechDifficulty : .prolongedSpeechIntro
        case .dialScene:
            return state.hasSeenDialSceneIntro ? .dialScene : .dialSceneIntro
        case .narration:
            return state.hasSeenNarrationIntro ? .narrationPractice : .narrationIntro
        }
    }
}

// MARK: - Custom Dial Scene Scenario
/// A scenario the user created themselves in Dial Scene.
public struct CustomDialScenario: Identifiable, Hashable {
    public let id: UUID
    public var title: String
    public var details: String
    public var iconName: String

    public init(id: UUID = UUID(), title: String, details: String, iconName: String) {
        self.id = id
        self.title = title
        self.details = details
        self.iconName = iconName
    }
}

// MARK: - App State (Modern @Observable)
@Observable
public final class AppState {
    public var currentScreen: AppScreen = .launch
    public var previousScreen: AppScreen? = nil
    public var navigationDirection: Edge = .trailing
    public var heroAvatarHiddenSlot: AvatarHeroSlot? = nil
    public var isHeroAvatarTransitionActive = false
    
    public var isProfileTransition: Bool {
        (currentScreen == .profile && previousScreen == .homeDashboard) ||
        (currentScreen == .homeDashboard && previousScreen == .profile)
    }
    
    // Auth State (default test user signed in; deleting account resets to onboarding)
    public private(set) var userEmail: String = "testuser@stamerlee.app"
    public private(set) var isAuthenticated: Bool = true
    public private(set) var authMethod: String? = "Test User"
    
    // Dashboard & Tab State
    public var selectedTab: AppTab = .home
    public var fluencyLapWordCount: Int = 15
    public var hasCompletedFluencyLap: Bool = false
    public var hasCompletedFluencyLapIntro: Bool = false
    public var fluencyLapPreviousWordCount: Int = 42
    public var fluencyLapPersonalBest: Int = 56
    public var dailyPracticeMinutes: Int = 10
    public var currentStreakDays: Int = 0
    public var lastPracticeDateKey: String? = nil
    public var profileName: String = "Test User"
    public var userName: String = "Test User"
    /// Drives the glass sign-in overlay that pops up over Onboarding 2.
    public var isSigningIn: Bool = false
    public var profileAvatarStyle: Int = 0
    public var profileAvatarData: Data?
    
    // Practice & Difficulty State
    public var selectedDifficulty: String = "Words"
    public var completedProlongedDifficulties: Set<String> = []
    public var hasAttemptedProlongedEasy: Bool = false
    public var hasReceivedProlongedEasyScore: Bool = false
    public var prolongedEasyScore: Double? = nil
    public var prolongedSpeechScores: [String: Double] = [:]
    public var lastExerciseScores: [String: Double] = [:]
    public var exerciseScoreHistory: [String: [Double]] = [:]
    public var lastProlongedScore: Double? = nil
    public var lastProlongedFeedback: String? = nil
    public var hasSeenProlongedSpeechIntro: Bool = false
    public var hasSeenPictureDescriptionIntro: Bool = false
    public var hasCompletedPictureDescription: Bool = false
    public var hasAttemptedPictureDescription: Bool = false
    public var selectedPictureDescriptionDifficulty: String = "Easy"
    public var completedPictureDescriptionDifficulties: Set<String> = []
    public var hasCompletedDialScene: Bool = false
    public var hasAttemptedDialScene: Bool = false
    public var customDialScenarios: [CustomDialScenario] = []
    public var hasSeenDialSceneIntro: Bool = false
    public var hasSeenNarrationIntro: Bool = false
    public var hasSeenBeatBuddyIntro: Bool = false
    public var hasCompletedBeatBuddy: Bool = false
    public var selectedNarrationDifficulty: String = "Easy"
    public var completedNarrationDifficulties: Set<String> = []
    public var selectedExerciseDetail: ExerciseDetailType = .pictureDescription
    public var walkthroughStep: Int = 1

    // MARK: - Progressive Unlock (Level by Level)
    /// Fluency Lap is always open
    public var isFluencyLapUnlocked: Bool {
        true
    }

    /// Level 1: Prolonged Speech is open from the start
    public var isProlongedSpeechUnlocked: Bool {
        true
    }

    public var isProlongedSpeechCompleted: Bool {
        !completedProlongedDifficulties.isEmpty || hasAttemptedProlongedEasy || hasReceivedProlongedEasyScore
    }

    /// Level 2: Picture Description unlocks after completing Prolonged Speech
    public var isPictureDescriptionUnlocked: Bool {
        isProlongedSpeechCompleted
    }

    public var isPictureDescriptionCompleted: Bool {
        hasCompletedPictureDescription || !completedPictureDescriptionDifficulties.isEmpty
    }

    /// Level 3: Beat Buddy unlocks if user has attempted Prolonged Speech even once
    public var isBeatBuddyUnlocked: Bool {
        hasAttemptedProlongedEasy || hasReceivedProlongedEasyScore || !completedProlongedDifficulties.isEmpty || isProlongedSpeechCompleted || isPictureDescriptionCompleted || hasCompletedDialScene || !completedNarrationDifficulties.isEmpty || hasCompletedFluencyLap
    }

    public var isBeatBuddyCompleted: Bool {
        hasCompletedBeatBuddy
    }

    /// Dial Scene unlocks after an attempt of Picture Description
    public var isDialSceneUnlocked: Bool {
        hasAttemptedPictureDescription || isPictureDescriptionCompleted
    }

    public var isDialSceneCompleted: Bool {
        hasCompletedDialScene || hasAttemptedDialScene
    }

    /// Level 5: Narration unlocks after completing Dial Scene
    public var isNarrationUnlocked: Bool {
        isDialSceneCompleted
    }

    public var isNarrationCompleted: Bool {
        !completedNarrationDifficulties.isEmpty
    }
    public var beatBuddySelectedWords: Set<String> = ["Water", "University"]
    public var beatBuddyPracticeWords: [String] = []
    public var detectedStutterWords: [String] = []
    public var beatBuddySoundCategory: String = "Randomized"
    public var beatBuddyWordCount: Int = 10
    public var beatBuddyUsesCustomWordCount: Bool = false
    public var beatBuddyBPM: Int = 120
    public var beatBuddyDurationMinutes: Int = 2
    public var beatBuddySoundEnabled: Bool = true
    public var beatBuddyVibrationEnabled: Bool = true
    public var isAudioPracticing: Bool = false
    public var practiceAudioSeconds: Int = 0
    public var showPracticeModal: Bool = false

    // Reminder Notification State
    public var reminderEnabled: Bool = true
    public var reminderTime: Date = Calendar.current.date(from: DateComponents(hour: 20, minute: 0)) ?? Date()

    public func signIn(method: String, email: String = "") {
        authMethod = method
        userEmail = email
        isAuthenticated = true
    }

    public func logout() {
        isAuthenticated = false
        userEmail = ""
        authMethod = nil
        navigate(to: .login, forward: false)
    }

    public func deleteAccount() {
        isAuthenticated = false
        userEmail = ""
        authMethod = nil
        profileAvatarData = nil
        profileName = "New User"
        userName = ""
        currentStreakDays = 0
        practiceAudioSeconds = 0
        hasCompletedFluencyLapIntro = false
        hasSeenProlongedSpeechIntro = false
        hasSeenPictureDescriptionIntro = false
        hasSeenDialSceneIntro = false
        hasSeenNarrationIntro = false
        hasSeenBeatBuddyIntro = false
        completedProlongedDifficulties.removeAll()
        hasCompletedPictureDescription = false
        hasAttemptedPictureDescription = false
        completedPictureDescriptionDifficulties.removeAll()
        completedNarrationDifficulties.removeAll()
        hasCompletedDialScene = false
        hasAttemptedDialScene = false
        hasCompletedBeatBuddy = false
        customDialScenarios.removeAll()
        hasAttemptedProlongedEasy = false
        hasReceivedProlongedEasyScore = false
        prolongedEasyScore = nil
        prolongedSpeechScores.removeAll()
        hasCompletedFluencyLap = false
        fluencyLapPreviousWordCount = 42
        fluencyLapPersonalBest = 56
        reminderEnabled = false
        lastPracticeDateKey = nil
        lastExerciseScores.removeAll()
        exerciseScoreHistory.removeAll()
        UserDefaults.standard.removeObject(forKey: "stamerlee_streak_days")
        UserDefaults.standard.removeObject(forKey: "stamerlee_last_practice_day")
        UserDefaults.standard.removeObject(forKey: Self.lastScoresKey)
        UserDefaults.standard.removeObject(forKey: Self.scoreHistoryKey)
        walkthroughStep = 1
        try? Tips.resetDatastore()
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        navigate(to: .welcome, forward: false)
    }

    public init() {
        loadStreakState()
    }

    private static let streakDaysKey = "stamerlee_streak_days"
    private static let lastPracticeDayKey = "stamerlee_last_practice_day"
    private static let lastScoresKey = "stamerlee_last_exercise_scores"
    private static let scoreHistoryKey = "stamerlee_exercise_score_history"

    private static func dayKey(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar.current
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    public func loadStreakState() {
        let savedStreak = UserDefaults.standard.integer(forKey: Self.streakDaysKey)
        let savedDay = UserDefaults.standard.string(forKey: Self.lastPracticeDayKey)
        lastPracticeDateKey = savedDay

        let todayKey = Self.dayKey(for: Date())
        let yesterdayDate = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
        let yesterdayKey = Self.dayKey(for: yesterdayDate)

        if let savedDay, savedDay == todayKey || savedDay == yesterdayKey {
            currentStreakDays = max(savedStreak, 0)
        } else {
            currentStreakDays = 0
            UserDefaults.standard.set(0, forKey: Self.streakDaysKey)
        }

        if let savedScores = UserDefaults.standard.dictionary(forKey: Self.lastScoresKey) as? [String: Double] {
            lastExerciseScores = savedScores
        }
        if let savedHistory = UserDefaults.standard.dictionary(forKey: Self.scoreHistoryKey) as? [String: [Double]] {
            exerciseScoreHistory = savedHistory
        }
    }

    public func recordExerciseScore(_ type: ExerciseDetailType, score: Double) {
        let clamped = (min(10.0, max(0.0, score)) * 10.0).rounded() / 10.0
        lastExerciseScores[type.rawValue] = clamped
        var history = exerciseScoreHistory[type.rawValue] ?? []
        history.append(clamped)
        if history.count > 20 {
            history = Array(history.suffix(20))
        }
        exerciseScoreHistory[type.rawValue] = history
        UserDefaults.standard.set(lastExerciseScores, forKey: Self.lastScoresKey)
        UserDefaults.standard.set(exerciseScoreHistory, forKey: Self.scoreHistoryKey)
    }

    public func lastScore(for type: ExerciseDetailType) -> Double? {
        lastExerciseScores[type.rawValue]
    }

    public func recentScores(for type: ExerciseDetailType) -> [Double] {
        exerciseScoreHistory[type.rawValue] ?? []
    }

    public func recordPracticeActivity() {
        let todayKey = Self.dayKey(for: Date())
        if lastPracticeDateKey == todayKey {
            return
        }

        let yesterdayDate = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
        let yesterdayKey = Self.dayKey(for: yesterdayDate)

        if lastPracticeDateKey == yesterdayKey {
            currentStreakDays = max(currentStreakDays, 0) + 1
        } else {
            currentStreakDays = 1
        }
        lastPracticeDateKey = todayKey
        UserDefaults.standard.set(currentStreakDays, forKey: Self.streakDaysKey)
        UserDefaults.standard.set(todayKey, forKey: Self.lastPracticeDayKey)
    }

    public func selectTab(_ tab: AppTab) {
        withAnimation(.easeInOut(duration: 0.22)) {
            selectedTab = tab
        }
    }
    
    // MARK: - Navigation Actions
    public func navigate(to screen: AppScreen, forward: Bool = true) {
        let sourceScreen = self.currentScreen
        if (sourceScreen == .homeDashboard && screen == .profile) || (sourceScreen == .profile && screen == .homeDashboard) {
            self.heroAvatarHiddenSlot = sourceScreen == .homeDashboard ? .home : .profile
            self.isHeroAvatarTransitionActive = true
        } else {
            self.heroAvatarHiddenSlot = nil
            self.isHeroAvatarTransitionActive = false
        }

        withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) {
            self.previousScreen = sourceScreen
            self.navigationDirection = forward ? .trailing : .leading
            self.currentScreen = screen
        }
    }
    
    public func completeProlongedDifficulty(_ difficulty: String) {
        completedProlongedDifficulties.insert(difficulty)
    }

    public func advanceWalkthrough(afterCompleting completedStep: Int) {
        if walkthroughStep == completedStep {
            walkthroughStep = completedStep + 1
        }
    }

    public func completeFluencyLap() {
        hasCompletedFluencyLap = true
        advanceWalkthrough(afterCompleting: 2)
        recordPracticeActivity()
    }

    public func recordProlongedScore(difficulty: String, score: Double) {
        prolongedSpeechScores[difficulty] = score
        completedProlongedDifficulties.insert(difficulty)
        if difficulty == "Words" || difficulty == "Easy" {
            hasAttemptedProlongedEasy = true
            hasReceivedProlongedEasyScore = true
            prolongedEasyScore = score
        }
        recordExerciseScore(.prolongedSpeech, score: score)
        advanceWalkthrough(afterCompleting: 1)
        recordPracticeActivity()
    }

    @MainActor
    public func completePictureDescription() {
        hasCompletedPictureDescription = true
        hasAttemptedPictureDescription = true
        completedPictureDescriptionDifficulties.insert("Completed")
        advanceWalkthrough(afterCompleting: 3)
        recordPracticeActivity()
        prefetchedPictureDescription = nil
        pictureDescriptionPrefetchTask?.cancel()
        pictureDescriptionPrefetchTask = nil
        prefetchPictureDescription(force: true)
    }

    public func attemptPictureDescription() {
        hasAttemptedPictureDescription = true
    }

    public func completeBeatBuddy() {
        hasCompletedBeatBuddy = true
        advanceWalkthrough(afterCompleting: 4)
        recordPracticeActivity()
    }

    public func completeDialScene() {
        hasAttemptedDialScene = true
        hasCompletedDialScene = true
        advanceWalkthrough(afterCompleting: 5)
        recordPracticeActivity()
    }

    @MainActor
    public func completeNarration() {
        completedNarrationDifficulties.insert("Completed")
        advanceWalkthrough(afterCompleting: 6)
        recordPracticeActivity()
        prefetchedNarrationQuestion = nil
        narrationPrefetchTask?.cancel()
        narrationPrefetchTask = nil
        prefetchNarrationQuestion(force: true)
    }

    // MARK: - Seamless Background Prefetching
    public var prefetchedNarrationQuestion: String? = nil
    private var narrationPrefetchTask: Task<String, Error>? = nil
    private var narrationPrefetchDifficulty: String? = nil

    public var prefetchedProlongedPrompts: [String: [ProlongedSpeechPrompt]] = [:]
    private var prolongedPrefetchTasks: [String: Task<[ProlongedSpeechPrompt], Error>] = [:]

    @MainActor
    public func prefetchNarrationQuestion(force: Bool = false) {
        let difficulty = selectedNarrationDifficulty
        if !force {
            if narrationPrefetchDifficulty == difficulty,
               (prefetchedNarrationQuestion != nil || narrationPrefetchTask != nil) {
                return
            }
        }
        narrationPrefetchTask?.cancel()
        narrationPrefetchDifficulty = difficulty
        if force {
            prefetchedNarrationQuestion = nil
        }

        let task = Task<String, Error> {
            let question = try await NarrationQuestionGenerator.generateQuestion(difficulty: difficulty)
            await MainActor.run {
                if self.narrationPrefetchDifficulty == difficulty {
                    self.prefetchedNarrationQuestion = question
                    self.narrationPrefetchTask = nil
                }
            }
            return question
        }
        narrationPrefetchTask = task
    }

    @MainActor
    public func getOrGenerateNarrationQuestion() async throws -> String {
        let difficulty = selectedNarrationDifficulty
        if narrationPrefetchDifficulty == difficulty, let cached = prefetchedNarrationQuestion {
            return cached
        }
        if narrationPrefetchDifficulty != difficulty || narrationPrefetchTask == nil {
            prefetchNarrationQuestion(force: true)
        }
        guard let task = narrationPrefetchTask else {
            return try await NarrationQuestionGenerator.generateQuestion(difficulty: difficulty)
        }
        return try await task.value
    }

    @MainActor
    public func prefetchUnlockedProlongedLevels() {
        prefetchProlongedPrompts(for: "Words")
        if completedProlongedDifficulties.contains("Words") {
            prefetchProlongedPrompts(for: "Sentences")
        }
        if completedProlongedDifficulties.contains("Sentences") {
            prefetchProlongedPrompts(for: "Paragraphs")
        }
    }

    @MainActor
    public func prefetchProlongedPrompts(for difficulty: String, force: Bool = false) {
        if !force {
            if prefetchedProlongedPrompts[difficulty] != nil || prolongedPrefetchTasks[difficulty] != nil {
                return
            }
        }
        prolongedPrefetchTasks[difficulty]?.cancel()
        if force {
            prefetchedProlongedPrompts[difficulty] = nil
        }

        let task = Task<[ProlongedSpeechPrompt], Error> {
            let prompts = try await ProlongedSpeechAPIService.fetchPromptItems(for: difficulty)
            await MainActor.run {
                self.prefetchedProlongedPrompts[difficulty] = prompts
                self.prolongedPrefetchTasks[difficulty] = nil
            }
            return prompts
        }
        prolongedPrefetchTasks[difficulty] = task
    }

    @MainActor
    public func getOrFetchProlongedPrompts(for difficulty: String) async throws -> [ProlongedSpeechPrompt] {
        if let cached = prefetchedProlongedPrompts[difficulty], !cached.isEmpty {
            prefetchedProlongedPrompts[difficulty] = nil
            prefetchProlongedPrompts(for: difficulty, force: true)
            return cached
        }
        if prolongedPrefetchTasks[difficulty] == nil {
            prefetchProlongedPrompts(for: difficulty, force: true)
        }
        guard let task = prolongedPrefetchTasks[difficulty] else {
            return try await ProlongedSpeechAPIService.fetchPromptItems(for: difficulty)
        }
        let prompts = try await task.value
        prefetchedProlongedPrompts[difficulty] = nil
        prefetchProlongedPrompts(for: difficulty, force: true)
        return prompts
    }

    public var prefetchedPictureDescription: PictureDescriptionPromptPayload? = nil
    private var pictureDescriptionPrefetchTask: Task<PictureDescriptionPromptPayload, Error>? = nil

    @MainActor
    public func prefetchPictureDescription(force: Bool = false) {
        if !force {
            if prefetchedPictureDescription != nil || pictureDescriptionPrefetchTask != nil {
                return
            }
        }
        pictureDescriptionPrefetchTask?.cancel()
        if force {
            prefetchedPictureDescription = nil
        }

        let task = Task<PictureDescriptionPromptPayload, Error> {
            let unsplash = UnsplashImageService()
            let generator = OnDeviceImageQuestionGenerator()
            let (photo, image) = try await unsplash.fetchRandomPhoto()
            let questionResult = try await generator.analyzeAndGenerateQuestion(
                image: image,
                imageCaptionHint: photo.altDescription ?? photo.description
            )
            let result = PictureDescriptionPromptPayload(
                photo: photo,
                image: image,
                questionResult: questionResult
            )
            await MainActor.run {
                self.prefetchedPictureDescription = result
                self.pictureDescriptionPrefetchTask = nil
            }
            return result
        }
        pictureDescriptionPrefetchTask = task
    }

    @MainActor
    public func getOrFetchPictureDescription() async throws -> PictureDescriptionPromptPayload {
        if let cached = prefetchedPictureDescription {
            return cached
        }
        if pictureDescriptionPrefetchTask == nil {
            prefetchPictureDescription(force: true)
        }
        guard let task = pictureDescriptionPrefetchTask else {
            let unsplash = UnsplashImageService()
            let generator = OnDeviceImageQuestionGenerator()
            let (photo, image) = try await unsplash.fetchRandomPhoto()
            let questionResult = try await generator.analyzeAndGenerateQuestion(
                image: image,
                imageCaptionHint: photo.altDescription ?? photo.description
            )
            return PictureDescriptionPromptPayload(photo: photo, image: image, questionResult: questionResult)
        }
        return try await task.value
    }

    public var prefetchedFluencyLapWords: [String]? = nil
    private var fluencyLapPrefetchTask: Task<[String], Error>? = nil

    @MainActor
    public func prefetchFluencyLapWords(force: Bool = false) {
        if !force {
            if prefetchedFluencyLapWords != nil || fluencyLapPrefetchTask != nil {
                return
            }
        }
        fluencyLapPrefetchTask?.cancel()
        if force {
            prefetchedFluencyLapWords = nil
        }

        let priorityWords = buildTopStutterAndSimilarWords(limit: 15)
        let neededRandom = max(10, 30 - priorityWords.count)

        let task = Task<[String], Error> {
            let randomWords = (try? await ProlongedSpeechAPIService.fetchRandomWords(count: neededRandom)) ?? []
            var combined: [String] = []
            var seen = Set<String>()
            for word in priorityWords + randomWords {
                let key = word.lowercased()
                if !seen.contains(key) {
                    seen.insert(key)
                    combined.append(word)
                }
            }
            if combined.isEmpty {
                combined = Self.fallbackBeatBuddyPool
            }
            let finalWords = Array(combined.prefix(30)).shuffled()
            await MainActor.run {
                self.prefetchedFluencyLapWords = finalWords
                self.fluencyLapPrefetchTask = nil
            }
            return finalWords
        }
        fluencyLapPrefetchTask = task
    }

    @MainActor
    public func getOrFetchFluencyLapWords() async throws -> [String] {
        if let cached = prefetchedFluencyLapWords, !cached.isEmpty {
            prefetchedFluencyLapWords = nil
            prefetchFluencyLapWords(force: true)
            return cached
        }
        if fluencyLapPrefetchTask == nil {
            prefetchFluencyLapWords(force: true)
        }
        guard let task = fluencyLapPrefetchTask else {
            return try await ProlongedSpeechAPIService.fetchRandomWords(count: 30)
        }
        let words = try await task.value
        prefetchedFluencyLapWords = nil
        prefetchFluencyLapWords(force: true)
        return words
    }

    @MainActor
    @discardableResult
    public func recordDetectedStutterWords(from result: StutterAnalysisResult) -> [String] {
        var newlyExtracted: [String] = []
        var seen = Set<String>(detectedStutterWords.map { $0.lowercased() })

        for event in result.events {
            let rawCandidates: [String]
            if !event.words.isEmpty {
                if event.source == "transcript_repetition" || event.words.count == 1 {
                    rawCandidates = [event.words[0].word]
                } else {
                    // Pick the single word closest to the event's midpoint rather than every word in the 3s window
                    let mid = (event.startSec + event.endSec) / 2.0
                    let closest = event.words.min { a, b in
                        abs(((a.start + a.end) / 2.0) - mid) < abs(((b.start + b.end) / 2.0) - mid)
                    }
                    rawCandidates = closest.map { [$0.word] } ?? []
                }
            } else if let nextWord = event.nearestWords?.next?.word {
                rawCandidates = [nextWord]
            } else if let prevWord = event.nearestWords?.prev?.word {
                rawCandidates = [prevWord]
            } else {
                rawCandidates = []
            }

            for raw in rawCandidates {
                let cleaned = raw
                    .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
                guard !cleaned.isEmpty else { continue }
                let formatted = cleaned.prefix(1).uppercased() + cleaned.dropFirst().lowercased()
                let key = formatted.lowercased()
                if !seen.contains(key) {
                    seen.insert(key)
                    detectedStutterWords.append(formatted)
                    newlyExtracted.append(formatted)
                }
            }
        }

        if !detectedStutterWords.isEmpty {
            let prioritized = buildBeatBuddyWords()
            beatBuddyPracticeWords = prioritized
            beatBuddySelectedWords = Set(prioritized)
            prefetchFluencyLapWords(force: true)
        }
        return newlyExtracted
    }

    @MainActor
    public func recordDifficultWords(_ words: [String]) {
        var seen = Set<String>(detectedStutterWords.map { $0.lowercased() })
        var addedAny = false
        for raw in words {
            let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            guard !cleaned.isEmpty else { continue }
            let formatted = cleaned.prefix(1).uppercased() + cleaned.dropFirst().lowercased()
            let key = formatted.lowercased()
            if !seen.contains(key) {
                seen.insert(key)
                detectedStutterWords.append(formatted)
                addedAny = true
            }
        }
        if addedAny {
            let prioritized = buildBeatBuddyWords()
            beatBuddyPracticeWords = prioritized
            beatBuddySelectedWords = Set(prioritized)
            prefetchFluencyLapWords(force: true)
        }
    }

    /// Returns Beat Buddy words with detected stuttered/difficult words first,
    /// filled to at least 10 words using same-initial-sound words (no upper cap).
    public func buildBeatBuddyWords() -> [String] {
        var result: [String] = []
        var seen = Set<String>()

        for word in detectedStutterWords {
            let key = word.lowercased()
            if !seen.contains(key) {
                seen.insert(key)
                result.append(word)
            }
        }

        if result.count < 10 {
            let soundMatches = buildTopStutterAndSimilarWords(limit: 20, excludeStuttered: true)
            for word in soundMatches {
                guard result.count < 10 else { break }
                let key = word.lowercased()
                if !seen.contains(key) {
                    seen.insert(key)
                    result.append(word)
                }
            }
        }

        if result.count < 10 {
            for word in Self.fallbackBeatBuddyPool {
                guard result.count < 10 else { break }
                let key = word.lowercased()
                if !seen.contains(key) {
                    seen.insert(key)
                    result.append(word)
                }
            }
        }

        return result
    }

    /// Builds words prioritized by the initial sounds the user stuttered on most.
    public func buildTopStutterAndSimilarWords(limit: Int, excludeStuttered: Bool = false) -> [String] {
        var result: [String] = []
        var seen = Set<String>()

        if !excludeStuttered {
            for word in detectedStutterWords {
                let key = word.lowercased()
                if !seen.contains(key) {
                    seen.insert(key)
                    result.append(word)
                }
            }
        } else {
            seen = Set(detectedStutterWords.map { $0.lowercased() })
        }

        var soundCounts: [Character: Int] = [:]
        for word in detectedStutterWords {
            if let first = word.lowercased().first(where: { $0.isLetter }) {
                soundCounts[first, default: 0] += 1
            }
        }

        let rankedSounds = soundCounts.sorted { $0.value > $1.value }.map(\.key)
        for sound in rankedSounds {
            let candidates = Self.similarSoundWordBank[sound] ?? []
            for candidate in candidates {
                guard result.count < limit else { return result }
                let key = candidate.lowercased()
                if !seen.contains(key) {
                    seen.insert(key)
                    result.append(candidate)
                }
            }
        }

        return Array(result.prefix(limit))
    }

    private static let fallbackBeatBuddyPool: [String] = [
        "Water", "University", "Breaking", "Computer", "Morning",
        "Coffee", "Please", "Breathe", "Gentle", "Together",
        "Pacing", "Speech", "Natural", "Freedom", "Balance",
        "Progress", "Connection", "Confidence", "Story", "Clarity"
    ]

    private static let similarSoundWordBank: [Character: [String]] = [
        "a": ["Always", "Amazing", "Answer", "Apple", "Arrival", "Articulate", "Attention", "Awkward"],
        "b": ["Balance", "Beginning", "Belief", "Better", "Breathe", "Bridge", "Bright", "Building"],
        "c": ["Calmly", "Candle", "Careful", "Center", "Clarity", "Coffee", "Computer", "Courage"],
        "d": ["Daily", "Dancing", "Decision", "Deliver", "Detail", "Diamond", "Digital", "Distance"],
        "e": ["Earlier", "Easy", "Effort", "Element", "Emotion", "Energy", "Evening", "Example"],
        "f": ["Family", "Feeling", "Focus", "Follow", "Forward", "Freedom", "Friendly", "Future"],
        "g": ["Garden", "Gather", "Gentle", "Genuine", "Giving", "Golden", "Grateful", "Growth"],
        "h": ["Habit", "Happy", "Harbor", "Harmony", "Healthy", "Helpful", "History", "Horizon"],
        "i": ["Idea", "Imagine", "Impact", "Improve", "Include", "Insight", "Inspire", "Interest"],
        "j": ["Jacket", "January", "Jasmine", "Journey", "Joyful", "Justice", "Jumble", "Junior"],
        "k": ["Keep", "Keynote", "Kindness", "Kitchen", "Kite", "Knowledge", "Keeper", "Kernel"],
        "l": ["Language", "Lantern", "Laptop", "Laughter", "Learning", "Level", "Listen", "Living"],
        "m": ["Manage", "Market", "Master", "Meaning", "Memory", "Message", "Moment", "Morning"],
        "n": ["Natural", "Nature", "Navigate", "Nearby", "Network", "Neutral", "Normal", "Notice"],
        "o": ["Object", "Observe", "Ocean", "Office", "Openly", "Opinion", "Optimal", "Orange"],
        "p": ["Pacing", "Paper", "Partner", "Patience", "Pattern", "Peaceful", "People", "Practice"],
        "q": ["Quality", "Quarter", "Question", "Quickly", "Quiet", "Quietly", "Quota", "Quiver"],
        "r": ["Rainbow", "Reading", "Ready", "Reason", "Relaxed", "Remember", "Rhythm", "River"],
        "s": ["Sample", "Silence", "Silver", "Simple", "Smooth", "Speaking", "Steady", "Story"],
        "t": ["Table", "Target", "Teacher", "Today", "Together", "Tomorrow", "Topic", "Travel"],
        "u": ["Umbrella", "Understand", "Uniform", "Unique", "United", "University", "Update", "Useful"],
        "v": ["Valley", "Value", "Variety", "Venture", "Vibrant", "Victory", "Village", "Voice"],
        "w": ["Walking", "Water", "Weather", "Welcome", "Window", "Winner", "Winter", "Wonder"],
        "x": ["Xenon", "Xerox", "Xylophone", "Xray", "Extra", "Exact", "Example", "Explore"],
        "y": ["Yellow", "Yesterday", "Yield", "Younger", "Yourself", "Youthful", "Yonder", "Yearly"],
        "z": ["Zebra", "Zero", "Zenith", "Zigzag", "Zipper", "Zodiac", "Zombie", "Zone"]
    ]

    /// Computes a 0.0–10.0 fluency ("smooth") score from stuttered words / total words spoken.
    public static func smoothScore(stutteredWordCount: Int, totalWordsSpoken: Int) -> Double {
        guard totalWordsSpoken > 0 else { return 0.0 }
        let ratio = Double(stutteredWordCount) / Double(totalWordsSpoken)
        let raw = (1.0 - min(1.0, max(0.0, ratio))) * 10.0
        return (raw * 10.0).rounded() / 10.0
    }
}

// MARK: - Stutter Detection Client (from dataset/ios/StutterDetectorClient.swift)
public struct StutterAnalysisResult: Codable, Sendable {
    public let file: String
    public let durationSec: Double
    public let summary: StutterSummary
    public let events: [StutterEvent]
    public let transcript: [TranscriptWord]

    enum CodingKeys: String, CodingKey {
        case file
        case durationSec = "duration_sec"
        case summary
        case events
        case transcript
    }
}

public struct StutterSummary: Codable, Sendable {
    public let stutterEvents: Int
    public let stutterRatePerMin: Double
    public let byType: [String: Int]

    enum CodingKeys: String, CodingKey {
        case stutterEvents = "stutter_events"
        case stutterRatePerMin = "stutter_rate_per_min"
        case byType = "by_type"
    }
}

public struct StutterEvent: Codable, Identifiable, Sendable {
    public var id: String { "\(type)-\(startSec)-\(endSec)" }
    public let type: String
    public let startSec: Double
    public let endSec: Double
    public let confidence: Double
    public let words: [TranscriptWord]
    public let nearestWords: NearestWords?
    public let note: String?
    public let source: String?

    enum CodingKeys: String, CodingKey {
        case type
        case startSec = "start_sec"
        case endSec = "end_sec"
        case confidence
        case words
        case nearestWords = "nearest_words"
        case note
        case source
    }
}

public struct NearestWords: Codable, Sendable {
    public let prev: TranscriptWord?
    public let next: TranscriptWord?
}

public struct TranscriptWord: Codable, Identifiable, Sendable {
    public var id: String { "\(word)-\(start)-\(end)" }
    public let word: String
    public let start: Double
    public let end: Double
}

public struct ProlongedAlignmentResult: Codable, Sendable {
    public let targetText: String
    public let wordCount: Int
    public let totalWordMs: Double
    public let maxVowelMs: Double
    public let avgVowelMs: Double
    public let isProlonged: Bool
    public let score: Double
    public let feedback: String

    enum CodingKeys: String, CodingKey {
        case targetText = "target_text"
        case wordCount = "word_count"
        case totalWordMs = "total_word_ms"
        case maxVowelMs = "max_vowel_ms"
        case avgVowelMs = "avg_vowel_ms"
        case isProlonged = "is_prolonged"
        case score
        case feedback
    }
}

public enum StutterDetectorError: LocalizedError {
    case invalidResponse
    case serverError(statusCode: Int, message: String)

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Invalid response from stutter detection server."
        case let .serverError(statusCode, message):
            return "Server returned HTTP \(statusCode): \(message)"
        }
    }
}

public final class StutterDetectorClient: @unchecked Sendable {
    public static var defaultBaseURL: URL {
        if let envURL = ProcessInfo.processInfo.environment["STUTTER_API_URL"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           let url = URL(string: envURL), !envURL.isEmpty {
            return url
        }
        if let bundledEnvURL = Bundle.main.url(forResource: ".env", withExtension: nil),
           let urlString = parseEnvValue("STUTTER_API_URL", from: bundledEnvURL),
           let url = URL(string: urlString) {
            return url
        }
        #if DEBUG && targetEnvironment(simulator)
        let localEnvURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent(".env")
        if let urlString = parseEnvValue("STUTTER_API_URL", from: localEnvURL),
           let url = URL(string: urlString) {
            return url
        }
        #endif
        return URL(string: "http://127.0.0.1:8000")!
    }

    private static func parseEnvValue(_ key: String, from fileURL: URL) -> String? {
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

    private let baseURL: URL
    private let session: URLSession

    public init(baseURL: URL = StutterDetectorClient.defaultBaseURL, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    public func analyzeAudio(fileURL: URL) async throws -> StutterAnalysisResult {
        let endpoint = baseURL.appendingPathComponent("analyze")
        let boundary = "Boundary-\(UUID().uuidString)"

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 120

        let audioData = try Data(contentsOf: fileURL)
        let filename = fileURL.lastPathComponent.isEmpty ? "recording.m4a" : fileURL.lastPathComponent
        let mimeType = Self.mimeType(for: fileURL.pathExtension)

        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
        body.append(audioData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        request.httpBody = body

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw StutterDetectorError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? "Unknown server error"
            throw StutterDetectorError.serverError(statusCode: http.statusCode, message: msg)
        }

        return try JSONDecoder().decode(StutterAnalysisResult.self, from: data)
    }

    public func alignProlongedAudio(fileURL: URL, targetText: String) async throws -> ProlongedAlignmentResult {
        let endpoint = baseURL.appendingPathComponent("align-prolonged")
        let boundary = "Boundary-\(UUID().uuidString)"

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30

        let audioData = try Data(contentsOf: fileURL)
        let filename = fileURL.lastPathComponent.isEmpty ? "recording.m4a" : fileURL.lastPathComponent
        let mimeType = Self.mimeType(for: fileURL.pathExtension)

        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"target_text\"\r\n\r\n".data(using: .utf8)!)
        body.append("\(targetText)\r\n".data(using: .utf8)!)
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
        body.append(audioData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        request.httpBody = body

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw StutterDetectorError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? "Unknown server error"
            throw StutterDetectorError.serverError(statusCode: http.statusCode, message: msg)
        }

        return try JSONDecoder().decode(ProlongedAlignmentResult.self, from: data)
    }

    public func synthesizeSpeech(text: String, voice: String = "af_heart", speed: Double = 1.0) async throws -> Data {
        let endpoint = baseURL.appendingPathComponent("tts")
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 15

        let payload: [String: Any] = [
            "text": text,
            "voice": voice,
            "speed": speed
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw StutterDetectorError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode), !data.isEmpty else {
            let msg = String(data: data, encoding: .utf8) ?? "TTS synthesis error"
            throw StutterDetectorError.serverError(statusCode: http.statusCode, message: msg)
        }
        return data
    }

    private static func mimeType(for ext: String) -> String {
        switch ext.lowercased() {
        case "wav": return "audio/wav"
        case "mp3": return "audio/mpeg"
        case "ogg": return "audio/ogg"
        case "opus": return "audio/opus"
        case "aac": return "audio/aac"
        case "flac": return "audio/flac"
        default: return "audio/mp4"
        }
    }
}

// MARK: - Shared Audio Recorder for Speech Analysis
@MainActor
public final class SpeechAudioRecorder {
    private var recorder: AVAudioRecorder?
    private var currentURL: URL?

    public init() {}

    public func startRecording() async throws -> URL {
        let granted = await AVAudioApplication.requestRecordPermission()
        guard granted else {
            throw NSError(
                domain: "SpeechAudioRecorder",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Microphone permission is required to analyze your speech."]
            )
        }

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try session.setActive(true)

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("stamerlee-\(UUID().uuidString).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 16000,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]
        let audioRecorder = try AVAudioRecorder(url: url, settings: settings)
        audioRecorder.isMeteringEnabled = true
        audioRecorder.record()
        recorder = audioRecorder
        currentURL = url
        return url
    }

    public func averagePowerDecibels() -> Float? {
        guard let recorder, recorder.isRecording else { return nil }
        recorder.updateMeters()
        return recorder.averagePower(forChannel: 0)
    }

    public func stopRecording() -> URL? {
        recorder?.stop()
        recorder = nil
        return currentURL
    }

    public func cancelRecording() {
        recorder?.stop()
        recorder = nil
        if let url = currentURL {
            try? FileManager.default.removeItem(at: url)
        }
        currentURL = nil
    }
}

// MARK: - Shared UI & Analysis Sound Effects
@MainActor
public final class AppSoundEffectPlayer {
    public static let shared = AppSoundEffectPlayer()
    private var players: [String: AVAudioPlayer] = [:]

    private init() {}

    public func play(_ resourceName: String, withExtension ext: String = "mp3") {
        let key = "\(resourceName).\(ext)"
        if let cached = players[key] {
            cached.currentTime = 0
            cached.play()
            return
        }

        let url = Bundle.main.url(forResource: resourceName, withExtension: ext)
            ?? Bundle.main.url(forResource: resourceName, withExtension: ext, subdirectory: "Stamerlee")
        guard let soundURL = url else { return }

        let session = AVAudioSession.sharedInstance()
        if session.category != .playAndRecord {
            try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try? session.setActive(true)
        }

        if let player = try? AVAudioPlayer(contentsOf: soundURL) {
            player.prepareToPlay()
            players[key] = player
            player.play()
        }
    }
}

// MARK: - TipKit Walkthrough (Prolonged Speech -> Daily Challenge -> Picture Description -> Beat Buddy)
public enum TipKitBootstrap {
    private static var isConfigured = false

    @MainActor
    public static func configureIfNeeded() {
        guard !isConfigured else { return }
        isConfigured = true
        // Reset before configure so TipKit's disk datastore always starts in sync
        // with AppState's in-memory exercise completion flags on each app launch.
        try? Tips.resetDatastore()
        try? Tips.configure([
            .displayFrequency(.immediate),
            .datastoreLocation(.applicationDefault)
        ])
    }
}

public struct ExercisesWalkthroughTip: Tip {
    public var id: String { "v6.prolonged" }
    public init() {}

    public var title: Text {
        Text("1. Start with Prolonged Speech")
    }

    public var message: Text? {
        Text("Practice easing slowly into each word to unlock the next exercises.")
    }
}

public struct DailyChallengeWalkthroughTip: Tip {
    public var id: String { "v6.dailyChallenge" }
    public init() {}

    public var title: Text {
        Text("2. Try the Daily Challenge")
    }

    public var message: Text? {
        Text("Great job on Prolonged Speech! Take a 60-second Fluency Lap to build your streak.")
    }
}

public struct PictureDescriptionWalkthroughTip: Tip {
    public var id: String { "v6.pictureDescription" }
    public init() {}

    public var title: Text {
        Text("3. Describe a Picture")
    }

    public var message: Text? {
        Text("Next, describe real scenes and answer follow-up questions while we detect any stuttered words.")
    }
}

public struct BeatBuddyWalkthroughTip: Tip {
    public var id: String { "v6.beatBuddy" }
    public init() {}

    public var title: Text {
        Text("4. Practice with Beat Buddy")
    }

    public var message: Text? {
        Text("Revisit the words you stuttered on to a steady metronome beat.")
    }
}

public struct DialSceneWalkthroughTip: Tip {
    public var id: String { "v6.dialScene" }
    public init() {}

    public var title: Text {
        Text("5. Try Dial Scene")
    }

    public var message: Text? {
        Text("Practice real-life phone call scenarios with an interactive partner.")
    }
}

public struct NarrationWalkthroughTip: Tip {
    public var id: String { "v6.narration" }
    public init() {}

    public var title: Text {
        Text("6. Mirror Narration")
    }

    public var message: Text? {
        Text("Finish your walkthrough by speaking freely on a topic in front of the mirror.")
    }
}

