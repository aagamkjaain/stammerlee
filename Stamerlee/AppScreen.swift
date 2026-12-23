
import Foundation
import SwiftUI
import Observation
import UserNotifications
import AVFoundation
import TipKit
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - Navigation Screens
/// All top-level destinations managed by `ContentView` via `AppState.currentScreen`.
public enum AppScreen: Hashable, CaseIterable {
    case launch
    case welcome
    case onboarding1
    case onboarding2
    case login
    case nameInput
    case exploreActivities
    case homeDashboard
    case profile
    case fluencyLapIntro
    case fluencyLapCountdown
    case fluencyLapPractice
    case prolongedSpeechIntro
    case prolongedSpeechDifficulty
    case prolongedPractice
    case prolongedAnalysis
    case pictureDescriptionIntro
    case pictureDescriptionPractice
    case dialSceneIntro
    case dialScene
    case narrationIntro
    case narrationPractice
    case beatBuddyIntro
    case beatBuddyBPM
    case beatBuddyPractice
    case exerciseProgressDetail
}

// MARK: - Exercise Detail Type
/// Exercises that have dedicated analytics/progress detail views and score history tracking.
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
}

// MARK: - App State (Modern @Observable)
/// Central observable store for navigation, authentication, exercise progression,
/// UserDefaults persistence, streak calculation, background prefetching, and stutter-word personalization.
@Observable
public final class AppState {
    public var currentScreen: AppScreen = .launch
    public var previousScreen: AppScreen? = nil
    /// Edge from which incoming views slide in (`trailing` for forward, `leading` for back).
    public var navigationDirection: Edge = .trailing
    /// True while `ContentView` is animating the shared avatar between Home and Profile.
    public var isHeroAvatarTransitionActive = false
    
    /// Indicates whether the current transition is strictly between `.homeDashboard` and `.profile`.
    public var isProfileTransition: Bool {
        (currentScreen == .profile && previousScreen == .homeDashboard) ||
        (currentScreen == .homeDashboard && previousScreen == .profile)
    }
    
    // Auth State (default test user signed in; deleting account resets to onboarding)
    public private(set) var userEmail: String = "testuser@stamerlee.app"
    public private(set) var isAuthenticated: Bool = true
    public private(set) var authMethod: String? = "Test User"
    
    // Dashboard State
    public var hasCompletedFluencyLap: Bool = false
    public var hasCompletedFluencyLapIntro: Bool = false
    public var fluencyLapPreviousWordCount: Int = 0
    public var fluencyLapPersonalBest: Int = 0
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
    public var hasSeenDialSceneIntro: Bool = false
    public var hasSeenNarrationIntro: Bool = false
    public var hasSeenBeatBuddyIntro: Bool = false
    public var hasCompletedBeatBuddy: Bool = false
    public var selectedNarrationDifficulty: String = "Easy"
    public var completedNarrationDifficulties: Set<String> = []
    public var selectedExerciseDetail: ExerciseDetailType = .pictureDescription
    public var walkthroughStep: Int = 1

    // MARK: - Progressive Unlock (Level by Level)
    /// Prolonged Speech is always unlocked as the entry-level exercise.
    public var isProlongedSpeechUnlocked: Bool {
        true
    }

    public var isProlongedSpeechCompleted: Bool {
        !completedProlongedDifficulties.isEmpty || hasAttemptedProlongedEasy || hasReceivedProlongedEasyScore
    }

    /// Picture Description unlocks once the user has completed or attempted Prolonged Speech.
    public var isPictureDescriptionUnlocked: Bool {
        isProlongedSpeechCompleted
    }

    public var isPictureDescriptionCompleted: Bool {
        hasCompletedPictureDescription || !completedPictureDescriptionDifficulties.isEmpty
    }

    /// Beat Buddy unlocks as soon as any core exercise has been completed.
    public var isBeatBuddyUnlocked: Bool {
        isProlongedSpeechCompleted || isPictureDescriptionCompleted || hasCompletedDialScene || !completedNarrationDifficulties.isEmpty || hasCompletedFluencyLap
    }

    /// Dial Scene unlocks once Picture Description has been attempted or completed.
    public var isDialSceneUnlocked: Bool {
        hasAttemptedPictureDescription || isPictureDescriptionCompleted
    }

    public var isDialSceneCompleted: Bool {
        hasCompletedDialScene || hasAttemptedDialScene
    }

    /// Mirror Narration unlocks after Dial Scene is completed.
    public var isNarrationUnlocked: Bool {
        isDialSceneCompleted
    }

    /// Returns `true` when every core exercise and the Daily Challenge (Fluency Lap) have been completed at least once.
    public var hasCompletedAllExercises: Bool {
        isProlongedSpeechCompleted
            && hasCompletedFluencyLap
            && isPictureDescriptionCompleted
            && hasCompletedBeatBuddy
            && isDialSceneCompleted
            && !completedNarrationDifficulties.isEmpty
    }

    public var beatBuddySelectedWords: Set<String> = ["Water", "University"]
    public var beatBuddyPracticeWords: [String] = []
    public var detectedStutterWords: [String] = []
    public var generatedPracticeSentences: [String: String] = [:]
    public var beatBuddySoundCategory: String = "Randomized"
    public var beatBuddyBPM: Int = 120
    public var beatBuddySoundEnabled: Bool = true
    public var beatBuddyVibrationEnabled: Bool = true

    // Reminder Notification State
    public var reminderEnabled: Bool = true
    public var reminderTime: Date = Calendar.current.date(from: DateComponents(hour: 20, minute: 0)) ?? Date()

    /// Records the authenticated provider and optional email, then persists progress.
    public func signIn(method: String, email: String = "") {
        authMethod = method
        userEmail = email
        isAuthenticated = true
        saveProgressState()
    }

    /// Signs out and resets all local progress back to onboarding.
    public func logout() {
        resetAccountAndProgress()
    }

    /// Deletes local user data and resets the app to the initial onboarding flow.
    public func deleteAccount() {
        resetAccountAndProgress()
    }

    /// Clears in-memory progress, UserDefaults keys, TipKit datastore, and pending notifications,
    /// then navigates back to `.welcome`.
    private func resetAccountAndProgress() {
        isAuthenticated = false
        userEmail = ""
        authMethod = nil
        profileAvatarData = nil
        profileAvatarStyle = 0
        profileName = "New User"
        userName = ""
        currentStreakDays = 0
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
        hasAttemptedProlongedEasy = false
        hasReceivedProlongedEasyScore = false
        prolongedEasyScore = nil
        prolongedSpeechScores.removeAll()
        hasCompletedFluencyLap = false
        fluencyLapPreviousWordCount = 0
        fluencyLapPersonalBest = 0
        detectedStutterWords.removeAll()
        generatedPracticeSentences.removeAll()
        beatBuddyPracticeWords.removeAll()
        beatBuddySelectedWords.removeAll()
        reminderEnabled = false
        lastPracticeDateKey = nil
        lastExerciseScores.removeAll()
        exerciseScoreHistory.removeAll()
        UserDefaults.standard.removeObject(forKey: "stamerlee_streak_days")
        UserDefaults.standard.removeObject(forKey: "stamerlee_last_practice_day")
        UserDefaults.standard.removeObject(forKey: Self.lastScoresKey)
        UserDefaults.standard.removeObject(forKey: Self.scoreHistoryKey)
        UserDefaults.standard.removeObject(forKey: Self.timestampedScoreHistoryKey)
        UserDefaults.standard.removeObject(forKey: Self.installDateKey)
        UserDefaults.standard.removeObject(forKey: Self.persistedProgressKey)
        timestampedScoreHistory = [:]
        appInstallDate = Calendar.current.startOfDay(for: Date())
        UserDefaults.standard.set(appInstallDate.timeIntervalSince1970, forKey: Self.installDateKey)
        walkthroughStep = 1
        saveProgressState()
        try? Tips.resetDatastore()
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        navigate(to: .welcome, forward: false)
    }

    public init() {
        loadStreakState()
        loadProgressState()
    }

    private static let streakDaysKey = "stamerlee_streak_days"
    private static let lastPracticeDayKey = "stamerlee_last_practice_day"
    private static let lastScoresKey = "stamerlee_last_exercise_scores"
    private static let scoreHistoryKey = "stamerlee_exercise_score_history"
    private static let timestampedScoreHistoryKey = "stamerlee_timestamped_score_history"
    private static let installDateKey = "stamerlee_install_date"
    private static let persistedProgressKey = "stamerlee_persisted_progress"

    public struct ExerciseScoreEntry: Codable, Sendable {
        public let date: Date
        public let score: Double
    }

    public var appInstallDate: Date = Calendar.current.startOfDay(for: Date())
    public var timestampedScoreHistory: [String: [ExerciseScoreEntry]] = [:]

    private struct PersistedAppProgress: Codable {
        var isAuthenticated: Bool?
        var userEmail: String?
        var authMethod: String?
        var profileAvatarStyle: Int?
        var profileAvatarData: Data?
        var profileName: String
        var userName: String
        var fluencyLapPreviousWordCount: Int
        var fluencyLapPersonalBest: Int
        var hasCompletedFluencyLap: Bool
        var hasCompletedFluencyLapIntro: Bool
        var hasSeenProlongedSpeechIntro: Bool
        var hasSeenPictureDescriptionIntro: Bool
        var hasSeenDialSceneIntro: Bool
        var hasSeenNarrationIntro: Bool
        var hasSeenBeatBuddyIntro: Bool
        var completedProlongedDifficulties: [String]
        var hasAttemptedProlongedEasy: Bool
        var hasReceivedProlongedEasyScore: Bool
        var prolongedEasyScore: Double?
        var prolongedSpeechScores: [String: Double]
        var hasCompletedPictureDescription: Bool
        var hasAttemptedPictureDescription: Bool
        var completedPictureDescriptionDifficulties: [String]
        var hasCompletedDialScene: Bool
        var hasAttemptedDialScene: Bool
        var hasCompletedBeatBuddy: Bool
        var completedNarrationDifficulties: [String]
        var detectedStutterWords: [String]
        var generatedPracticeSentences: [String: String]
        var walkthroughStep: Int
    }

    /// Encodes a `PersistedAppProgress` JSON snapshot into `UserDefaults`.
    public func saveProgressState() {
        let snapshot = PersistedAppProgress(
            isAuthenticated: isAuthenticated,
            userEmail: userEmail,
            authMethod: authMethod,
            profileAvatarStyle: profileAvatarStyle,
            profileAvatarData: profileAvatarData,
            profileName: profileName,
            userName: userName,
            fluencyLapPreviousWordCount: fluencyLapPreviousWordCount,
            fluencyLapPersonalBest: fluencyLapPersonalBest,
            hasCompletedFluencyLap: hasCompletedFluencyLap,
            hasCompletedFluencyLapIntro: hasCompletedFluencyLapIntro,
            hasSeenProlongedSpeechIntro: hasSeenProlongedSpeechIntro,
            hasSeenPictureDescriptionIntro: hasSeenPictureDescriptionIntro,
            hasSeenDialSceneIntro: hasSeenDialSceneIntro,
            hasSeenNarrationIntro: hasSeenNarrationIntro,
            hasSeenBeatBuddyIntro: hasSeenBeatBuddyIntro,
            completedProlongedDifficulties: Array(completedProlongedDifficulties),
            hasAttemptedProlongedEasy: hasAttemptedProlongedEasy,
            hasReceivedProlongedEasyScore: hasReceivedProlongedEasyScore,
            prolongedEasyScore: prolongedEasyScore,
            prolongedSpeechScores: prolongedSpeechScores,
            hasCompletedPictureDescription: hasCompletedPictureDescription,
            hasAttemptedPictureDescription: hasAttemptedPictureDescription,
            completedPictureDescriptionDifficulties: Array(completedPictureDescriptionDifficulties),
            hasCompletedDialScene: hasCompletedDialScene,
            hasAttemptedDialScene: hasAttemptedDialScene,
            hasCompletedBeatBuddy: hasCompletedBeatBuddy,
            completedNarrationDifficulties: Array(completedNarrationDifficulties),
            detectedStutterWords: detectedStutterWords,
            generatedPracticeSentences: generatedPracticeSentences,
            walkthroughStep: walkthroughStep
        )
        if let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data, forKey: Self.persistedProgressKey)
        }
    }

    /// Restores the saved `PersistedAppProgress` snapshot from `UserDefaults` and rebuilds Beat Buddy word lists.
    public func loadProgressState() {
        guard let data = UserDefaults.standard.data(forKey: Self.persistedProgressKey),
              let saved = try? JSONDecoder().decode(PersistedAppProgress.self, from: data) else {
            return
        }
        if let savedAuth = saved.isAuthenticated {
            isAuthenticated = savedAuth
        }
        if let savedEmail = saved.userEmail {
            userEmail = savedEmail
        }
        authMethod = saved.authMethod
        if let savedAvatarStyle = saved.profileAvatarStyle {
            profileAvatarStyle = savedAvatarStyle
        }
        profileAvatarData = saved.profileAvatarData
        profileName = saved.profileName
        userName = saved.userName
        fluencyLapPreviousWordCount = saved.fluencyLapPreviousWordCount
        fluencyLapPersonalBest = saved.fluencyLapPersonalBest
        hasCompletedFluencyLap = saved.hasCompletedFluencyLap
        hasCompletedFluencyLapIntro = saved.hasCompletedFluencyLapIntro
        hasSeenProlongedSpeechIntro = saved.hasSeenProlongedSpeechIntro
        hasSeenPictureDescriptionIntro = saved.hasSeenPictureDescriptionIntro
        hasSeenDialSceneIntro = saved.hasSeenDialSceneIntro
        hasSeenNarrationIntro = saved.hasSeenNarrationIntro
        hasSeenBeatBuddyIntro = saved.hasSeenBeatBuddyIntro
        completedProlongedDifficulties = Set(saved.completedProlongedDifficulties)
        hasAttemptedProlongedEasy = saved.hasAttemptedProlongedEasy
        hasReceivedProlongedEasyScore = saved.hasReceivedProlongedEasyScore
        prolongedEasyScore = saved.prolongedEasyScore
        prolongedSpeechScores = saved.prolongedSpeechScores
        hasCompletedPictureDescription = saved.hasCompletedPictureDescription
        hasAttemptedPictureDescription = saved.hasAttemptedPictureDescription
        completedPictureDescriptionDifficulties = Set(saved.completedPictureDescriptionDifficulties)
        hasCompletedDialScene = saved.hasCompletedDialScene
        hasAttemptedDialScene = saved.hasAttemptedDialScene
        hasCompletedBeatBuddy = saved.hasCompletedBeatBuddy
        completedNarrationDifficulties = Set(saved.completedNarrationDifficulties)
        detectedStutterWords = saved.detectedStutterWords
        generatedPracticeSentences = saved.generatedPracticeSentences
        walkthroughStep = hasCompletedAllExercises ? 7 : saved.walkthroughStep
        if !detectedStutterWords.isEmpty {
            let prioritized = buildBeatBuddyWords()
            beatBuddyPracticeWords = prioritized
            beatBuddySelectedWords = Set(prioritized)
        }
    }

    /// Formats a date as a local calendar `yyyy-MM-dd` key for streak comparisons.
    private static func dayKey(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar.current
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    /// Loads streak, score history, and `appInstallDate` from `UserDefaults`,
    /// resetting `currentStreakDays` to 0 if the last practice was neither today nor yesterday.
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
        let savedInstall = UserDefaults.standard.double(forKey: Self.installDateKey)
        if savedInstall > 0 {
            appInstallDate = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: savedInstall))
        } else {
            let todayStart = Calendar.current.startOfDay(for: Date())
            appInstallDate = todayStart
            UserDefaults.standard.set(todayStart.timeIntervalSince1970, forKey: Self.installDateKey)
        }
        if let data = UserDefaults.standard.data(forKey: Self.timestampedScoreHistoryKey),
           let decoded = try? JSONDecoder().decode([String: [ExerciseScoreEntry]].self, from: data) {
            timestampedScoreHistory = decoded
        }
    }

    /// Records a normalized 0–10 exercise score and appends a timestamped entry for weekly analytics.
    public func recordExerciseScore(_ type: ExerciseDetailType, score: Double) {
        let clamped = (min(10.0, max(0.0, score)) * 10.0).rounded() / 10.0
        lastExerciseScores[type.rawValue] = clamped
        var history = exerciseScoreHistory[type.rawValue] ?? []
        history.append(clamped)
        if history.count > 20 {
            history = Array(history.suffix(20))
        }
        exerciseScoreHistory[type.rawValue] = history
        var dated = timestampedScoreHistory[type.rawValue] ?? []
        dated.append(ExerciseScoreEntry(date: Date(), score: clamped))
        if dated.count > 200 {
            dated = Array(dated.suffix(200))
        }
        timestampedScoreHistory[type.rawValue] = dated
        UserDefaults.standard.set(lastExerciseScores, forKey: Self.lastScoresKey)
        UserDefaults.standard.set(exerciseScoreHistory, forKey: Self.scoreHistoryKey)
        if let encoded = try? JSONEncoder().encode(timestampedScoreHistory) {
            UserDefaults.standard.set(encoded, forKey: Self.timestampedScoreHistoryKey)
        }
    }

    /// Returns the zero-based 7-day week index elapsed since `appInstallDate`.
    public func weekIndexSinceInstall(for date: Date = Date()) -> Int {
        let cal = Calendar.current
        let start = cal.startOfDay(for: appInstallDate)
        let target = cal.startOfDay(for: date)
        let days = max(0, cal.dateComponents([.day], from: start, to: target).day ?? 0)
        return days / 7
    }

    /// Returns the 7 short weekday labels starting from the weekday of `appInstallDate`.
    public var dailyChallengeWeekdays: [String] {
        let symbols = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        let weekdayIndex = max(0, min(symbols.count - 1, Calendar.current.component(.weekday, from: appInstallDate) - 1))
        return (0..<7).map { offset in
            symbols[(weekdayIndex + offset) % 7]
        }
    }

    /// Computes the average score for `type` within the current week since app install.
    public func currentWeekAverageScore(for type: ExerciseDetailType) -> Double? {
        let currentWeek = weekIndexSinceInstall()
        let entries = (timestampedScoreHistory[type.rawValue] ?? []).filter {
            weekIndexSinceInstall(for: $0.date) == currentWeek
        }
        guard !entries.isEmpty else { return nil }
        let avg = entries.map(\.score).reduce(0, +) / Double(entries.count)
        return (avg * 10.0).rounded() / 10.0
    }

    /// Builds up to four 7-day weekly average buckets ending at the current week since install.
    public func weeklyAverageBuckets(for type: ExerciseDetailType) -> [(label: String, average: Double?)] {
        let currentWeek = weekIndexSinceInstall()
        let startWeek = max(0, currentWeek - 3)
        let entries = timestampedScoreHistory[type.rawValue] ?? []
        var grouped: [Int: [Double]] = [:]
        for entry in entries {
            let w = weekIndexSinceInstall(for: entry.date)
            grouped[w, default: []].append(entry.score)
        }
        return (startWeek...(startWeek + 3)).map { weekIdx in
            let label = "Week \(weekIdx + 1)"
            if let scores = grouped[weekIdx], !scores.isEmpty {
                let avg = scores.reduce(0, +) / Double(scores.count)
                return (label: label, average: (avg * 10.0).rounded() / 10.0)
            } else if weekIdx == currentWeek, let fallback = lastScore(for: type) {
                return (label: label, average: fallback)
            }
            return (label: label, average: nil)
        }
    }

    public func lastScore(for type: ExerciseDetailType) -> Double? {
        lastExerciseScores[type.rawValue]
    }

    public func recentScores(for type: ExerciseDetailType) -> [Double] {
        exerciseScoreHistory[type.rawValue] ?? []
    }

    /// Marks today as practiced, incrementing the streak if the previous practice was yesterday or starting at 1.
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

    // MARK: - Navigation Actions
    /// Transitions `currentScreen` with a directional slide and enables the hero avatar flight for home ↔ profile.
    public func navigate(to screen: AppScreen, forward: Bool = true) {
        let sourceScreen = self.currentScreen
        if (sourceScreen == .homeDashboard && screen == .profile) || (sourceScreen == .profile && screen == .homeDashboard) {
            self.isHeroAvatarTransitionActive = true
        } else {
            self.isHeroAvatarTransitionActive = false
        }

        withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) {
            self.previousScreen = sourceScreen
            self.navigationDirection = forward ? .trailing : .leading
            self.currentScreen = screen
        }
        saveProgressState()
    }

    /// Advances the TipKit walkthrough step sequentially, or jumps to step 7 (done) once all exercises are complete.
    public func advanceWalkthrough(afterCompleting completedStep: Int) {
        if hasCompletedAllExercises {
            if walkthroughStep != 7 {
                walkthroughStep = 7
                saveProgressState()
            }
            return
        }
        if walkthroughStep == completedStep {
            walkthroughStep = completedStep + 1
            saveProgressState()
        }
    }

    public func completeFluencyLap() {
        hasCompletedFluencyLap = true
        advanceWalkthrough(afterCompleting: 2)
        recordPracticeActivity()
        saveProgressState()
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
        saveProgressState()
    }

    @MainActor
    public func completePictureDescription() {
        hasCompletedPictureDescription = true
        hasAttemptedPictureDescription = true
        completedPictureDescriptionDifficulties.insert("Completed")
        advanceWalkthrough(afterCompleting: 3)
        recordPracticeActivity()
        saveProgressState()
        prefetchedPictureDescription = nil
        pictureDescriptionPrefetchTask?.cancel()
        pictureDescriptionPrefetchTask = nil
        prefetchPictureDescription(force: true)
    }

    public func attemptPictureDescription() {
        hasAttemptedPictureDescription = true
        saveProgressState()
    }

    public func completeBeatBuddy() {
        hasCompletedBeatBuddy = true
        advanceWalkthrough(afterCompleting: 4)
        recordPracticeActivity()
        saveProgressState()
    }

    public func completeDialScene() {
        hasAttemptedDialScene = true
        hasCompletedDialScene = true
        advanceWalkthrough(afterCompleting: 5)
        recordPracticeActivity()
        saveProgressState()
    }

    @MainActor
    public func completeNarration() {
        completedNarrationDifficulties.insert("Completed")
        advanceWalkthrough(afterCompleting: 6)
        recordPracticeActivity()
        saveProgressState()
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

    /// Pre-generates a Mirror Narration prompt for `selectedNarrationDifficulty` unless one is already cached or in flight.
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

    /// Returns the prefetched Narration question for the current difficulty, awaiting an in-flight task or generating on demand.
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

    /// Consumes the cached Prolonged Speech prompts for `difficulty` and immediately triggers a background refetch for the next round.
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

        let priorityWords = buildTopStutterAndSimilarWords(limit: 8)
            .filter { $0.count >= 3 && !Self.functionWordsNeedingSentence.contains($0.lowercased()) }
        let neededRandom = max(7, 15 - priorityWords.count)

        let task = Task<[String], Error> {
            let randomWords = (try? await ProlongedSpeechAPIService.fetchRandomWords(count: neededRandom)) ?? []
            var combined: [String] = []
            var seen = Set<String>()
            for word in priorityWords + randomWords {
                let cleaned = word.trimmingCharacters(in: .whitespacesAndNewlines)
                let key = cleaned.lowercased()
                guard cleaned.count >= 3, !Self.functionWordsNeedingSentence.contains(key) else { continue }
                if !seen.contains(key) {
                    seen.insert(key)
                    combined.append(cleaned)
                }
            }
            if combined.isEmpty {
                combined = Self.fallbackBeatBuddyPool
            }
            let finalWords = Array(combined.prefix(15)).shuffled()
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
            return try await ProlongedSpeechAPIService.fetchRandomWords(count: 15)
        }
        let words = try await task.value
        prefetchedFluencyLapWords = nil
        prefetchFluencyLapWords(force: true)
        return words
    }

    private static let functionWordsNeedingSentence: Set<String> = [
        "i", "me", "my", "mine", "we", "us", "our", "ours",
        "you", "your", "yours", "he", "him", "his", "she", "her", "hers",
        "they", "them", "their", "theirs", "it", "its",
        "is", "am", "are", "was", "were", "be", "been", "being",
        "have", "has", "had", "do", "does", "did",
        "will", "would", "can", "could", "shall", "should", "may", "might", "must",
        "the", "a", "an", "and", "or", "but", "so", "to", "of", "in", "on", "at", "for", "with", "by", "from", "as", "that", "this"
    ]

    /// Extracts unique stuttered words from `StutterAnalysisResult`, persists them,
    /// refreshes Beat Buddy & Fluency Lap word pools, and triggers on-device sentence generation for short function words.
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
                    // Prefer the word with the longest duration inside the event window (typical for blocks/prolongations)
                    let longest = event.words.max { a, b in
                        (a.end - a.start) < (b.end - b.start)
                    }
                    rawCandidates = longest.map { [$0.word] } ?? []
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
                let key = cleaned.lowercased()
                guard !cleaned.isEmpty else { continue }
                let formatted = cleaned.prefix(1).uppercased() + cleaned.dropFirst().lowercased()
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
            saveProgressState()
            prefetchFluencyLapWords(force: true)
            let wordsSnapshot = detectedStutterWords
            Task { @MainActor [weak self] in
                await self?.generateShortSentencesIfNeeded(for: wordsSnapshot)
            }
        }
        return newlyExtracted
    }

    /// Uses Apple Intelligence (`FoundationModels`) on iOS 26+ to wrap isolated function words
    /// (e.g. "I", "he", "the") in natural 3–4 word Beat Buddy practice sentences.
    @MainActor
    public func generateShortSentencesIfNeeded(for words: [String]) async {
        let targets = words.filter { word in
            let key = word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return Self.functionWordsNeedingSentence.contains(key) && generatedPracticeSentences[key] == nil
        }
        guard !targets.isEmpty else { return }

        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            guard SystemLanguageModel.default.isAvailable else { return }
            let session = LanguageModelSession(
                instructions: """
                You create ultra-short speech-therapy practice sentences for small function words (pronouns, helping verbs, articles).
                Rules:
                - Output ONLY ONE grammatically natural, complete sentence with STRICTLY 3 or 4 words total (maximum 4 words, never 5+).
                - Examples: "I am ready." / "He is a boy." / "She likes music." / "They are coming." / "It is good." / "The dog runs."
                - Never use broken grammar like "He is boy."
                - No quotes, no explanations, no extra text.
                """
            )

            var updated = false
            for word in targets {
                let key = word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard generatedPracticeSentences[key] == nil else { continue }
                let prompt = "Write one natural 3-word sentence using \"\(word)\" (strictly 3 to 4 words max)."
                if let response = try? await session.respond(
                    to: prompt,
                    options: GenerationOptions(temperature: 0.3, maximumResponseTokens: 14)
                ) {
                    var sentence = response.content
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .trimmingCharacters(in: CharacterSet(charactersIn: "\"“”'"))
                    var wordCount = sentence.split(whereSeparator: \.isWhitespace).count

                    // If model exceeded 4 words, retry once with stricter instruction
                    if wordCount > 4 {
                        if let retry = try? await session.respond(
                            to: "Make it shorter: strictly 3 words using \"\(word)\", e.g. \"He is a boy.\"",
                            options: GenerationOptions(temperature: 0.2, maximumResponseTokens: 12)
                        ) {
                            let candidate = retry.content
                                .trimmingCharacters(in: .whitespacesAndNewlines)
                                .trimmingCharacters(in: CharacterSet(charactersIn: "\"“”'"))
                            let retryCount = candidate.split(whereSeparator: \.isWhitespace).count
                            if (2...4).contains(retryCount) {
                                sentence = candidate
                                wordCount = retryCount
                            }
                        }
                    }

                    if (2...4).contains(wordCount) {
                        generatedPracticeSentences[key] = sentence
                        updated = true
                    }
                }
            }

            if updated {
                let prioritized = buildBeatBuddyWords()
                beatBuddyPracticeWords = prioritized
                beatBuddySelectedWords = Set(prioritized)
                saveProgressState()
            }
        }
        #endif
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
            saveProgressState()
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
                if Self.functionWordsNeedingSentence.contains(key),
                   let sentence = generatedPracticeSentences[key] {
                    result.append(sentence)
                } else {
                    result.append(word)
                }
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

        // Break count ties alphabetically so Dictionary hash randomization never reorders words across renders.
        let rankedSounds = soundCounts
            .sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
            .map(\.key)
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

/// HTTP client communicating with the FastAPI speech-analysis and TTS backend.
public final class StutterDetectorClient: @unchecked Sendable {
    /// Resolves the backend base URL from process environment, bundled `.env`,
    /// local source `.env` (in `DEBUG` simulator builds), or `http://127.0.0.1:8000`.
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

    /// Uploads an audio recording to the FastAPI `/analyze` endpoint for stutter detection and word alignment.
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
/// Records mono 16kHz AAC `.m4a` audio to a temporary file with live decibel metering enabled.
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
/// Caches and plays short bundled sound effects while preserving an active `.playAndRecord` audio session.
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
        // Avoid overriding `.playAndRecord` while a speech recording session is active.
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
/// One-time TipKit configuration helper ensuring the walkthrough datastore is initialized once per launch.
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
        Text("Great job on Prolonged Speech! Take a 60-second Daily Challenge to build your streak.")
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

