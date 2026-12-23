import SwiftUI
import UIKit

// MARK: - Exercise Progress Detail View
/// Detailed progress analytics screen for an individual exercise (Picture Description, Prolonged Speech, Dial Scene, Narration).
///
/// Displays a dark gradient header, exercise icon and title, a High Score trophy card,
/// and a Weekly Average bar chart backed by `AppState.weeklyAverageBuckets(for:)`.
public struct ExerciseProgressDetailView: View {
    /// Shared observable application state providing scores and navigation.
    @Bindable public var state: AppState
    /// Tracks whether the view's entrance animation has been triggered.
    @State private var didAppearContent = false
    /// Index of the currently highlighted week bar in `WeeklyBarChart`.
    @State private var selectedWeekIndex: Int? = 0
    
    /// Creates the detail view bound to the shared `AppState`.
    public init(state: AppState) {
        self.state = state
    }
    
    /// The exercise currently selected on the Profile Summary grid.
    private var exercise: ExerciseDetailType {
        state.selectedExerciseDetail
    }
    
    /// Highest recorded score for this exercise, checking `recentScores`, `lastScore`,
    /// and `prolongedEasyScore` (for Prolonged Speech) before defaulting to `0.0`.
    private var highScore: Double {
        let recent = state.recentScores(for: exercise)
        if let maxRecent = recent.max() {
            return maxRecent
        }
        if let last = state.lastScore(for: exercise) {
            return last
        }
        if exercise == .prolongedSpeech, let easy = state.prolongedEasyScore {
            return easy
        }
        return 0.0
    }
    
    /// Ordered weekly average buckets `(label, average)` computed by `AppState` for `exercise`.
    private var weeklyBuckets: [(label: String, average: Double?)] {
        state.weeklyAverageBuckets(for: exercise)
    }
    
    public var body: some View {
        ZStack(alignment: .top) {
            StamerleeTheme.backgroundDark
                .ignoresSafeArea()
            
            // Header Background Illustration
            headerImageView
                .ignoresSafeArea(edges: .top)
            
            ScrollView {
                VStack(spacing: 0) {
                    // Top Bar (Back Button)
                    topBar
                        .padding(.top, 14)
                        .padding(.horizontal, 24)
                    
                    // Header Info (Icon + Title)
                    headerSection
                        .padding(.horizontal, 24)
                        .padding(.top, 16)
                        .padding(.bottom, 22)
                    
                    // Content Cards
                    VStack(spacing: 20) {
                        // 1. High Score Card
                        highScoreCard

                        // 2. Exercise Progress Card (Line Chart)
                        exerciseProgressCard
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 36)
                }
            }
            .scrollIndicators(.hidden)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            // Pre-select the week with the highest average score before animating in.
            updateSelectedWeek()
            withAnimation(.spring(response: 0.52, dampingFraction: 0.82)) {
                didAppearContent = true
            }
        }
    }
    
    // MARK: - Top Header Image
    /// Decorative header banner with asset fallbacks and a bottom gradient fade into `backgroundDark`.
    @ViewBuilder
    private var headerImageView: some View {
        Group {
            if let uiImage = UIImage(named: "Header") ?? UIImage(named: "header") ?? UIImage(named: "header 1") {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
            } else {
                Image("Header")
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity)
        .clipped()
        .overlay(
            LinearGradient(
                colors: [
                    Color.clear,
                    StamerleeTheme.backgroundDark.opacity(0.35),
                    StamerleeTheme.backgroundDark
                ],
                startPoint: .init(x: 0.5, y: 0.55),
                endPoint: .bottom
            )
        )
    }
    
    // MARK: - Top Bar
    /// Top navigation row with a back button returning to `ProfileView`.
    private var topBar: some View {
        HStack {
            Button {
                state.navigate(to: .profile, forward: false)
            } label: {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.16))
                        .frame(width: 40, height: 40)
                    Image(systemName: "arrow.left")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .buttonStyle(PopSpringButtonStyle(pressedScale: 0.92))
            .accessibilityLabel("Go back to summary")
            
            Spacer()
        }
    }
    
    // MARK: - Header Info
    /// Displays the selected exercise's 3D icon and title below the back bar.
    private var headerSection: some View {
        HStack(alignment: .center, spacing: 16) {
            Group {
                if let uiImage = UIImage(named: exercise.iconName) ?? UIImage(contentsOfFile: Bundle.main.path(forResource: exercise.iconName, ofType: "png") ?? "") {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(exercise.iconName)
                        .resizable()
                        .scaledToFit()
                }
            }
            .frame(width: 64, height: 64)
            .shadow(color: Color.black.opacity(0.2), radius: 8, x: 0, y: 4)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(exercise.title)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    
    /// Selects the week bucket index with the highest non-nil average score, or `0` if none exist.
    private func updateSelectedWeek() {
        let buckets = weeklyBuckets
        if let best = buckets.enumerated().compactMap({ idx, item in item.average.map { (idx, $0) } }).max(by: { $0.1 < $1.1 }) {
            selectedWeekIndex = best.0
        } else {
            selectedWeekIndex = 0
        }
    }

    // MARK: - 1. High Score Card
    /// Glass-styled card highlighting the user's all-time high score for the selected exercise.
    private var highScoreCard: some View {
        HStack(alignment: .center, spacing: 14) {
            trophyIconView
                .frame(width: 44, height: 44)

            Text("High Score")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(Color(red: 25 / 255, green: 22 / 255, blue: 45 / 255))

            Spacer()

            HStack(alignment: .lastTextBaseline, spacing: 2) {
                Text(String(format: "%.1f", highScore))
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(red: 20 / 255, green: 15 / 255, blue: 40 / 255))
                Text("/10")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 139 / 255, green: 112 / 255, blue: 245 / 255))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 7)
            .background(Color(red: 236 / 255, green: 228 / 255, blue: 254 / 255))
            .clipShape(Capsule())
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(glassCardBackground(cornerRadius: 22))
    }

    @ViewBuilder
    private var trophyIconView: some View {
        if let uiImage = loadTrophyImage() {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFit()
        } else {
            Image("trophy")
                .resizable()
                .scaledToFit()
        }
    }
    
    /// Loads the trophy asset via asset catalog, bundle resources, or `#filePath` preview fallback.
    private func loadTrophyImage() -> UIImage? {
        if let image = UIImage(named: "trophy") ?? UIImage(named: "trophy.png") {
            return image
        }
        if let path = Bundle.main.path(forResource: "trophy", ofType: "png"),
           let image = UIImage(contentsOfFile: path) {
            return image
        }
        if let path = Bundle.main.path(forResource: "pictures/trophy", ofType: "png"),
           let image = UIImage(contentsOfFile: path) {
            return image
        }
        if let url = Bundle.main.url(forResource: "trophy", withExtension: "png"),
           let data = try? Data(contentsOf: url),
           let image = UIImage(data: data) {
            return image
        }
        
        // Direct local disk fallback for Xcode Previews & Canvas
        let fileUrl = URL(fileURLWithPath: #filePath)
        let projectDir = fileUrl.deletingLastPathComponent()
        let directPath = projectDir.appendingPathComponent("trophy.png").path
        if let image = UIImage(contentsOfFile: directPath) {
            return image
        }
        let picturesPath = projectDir.appendingPathComponent("pictures/trophy.png").path
        if let image = UIImage(contentsOfFile: picturesPath) {
            return image
        }
        
        return nil
    }
    
    
    // MARK: - 2. Exercise Progress Card (Bar Chart)
    /// Card containing the "Weekly Average" header and interactive `WeeklyBarChart`.
    private var exerciseProgressCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Weekly Average")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 25 / 255, green: 22 / 255, blue: 45 / 255))
                
                Spacer()
            }
            
            WeeklyBarChart(
                scores: weeklyBuckets.map(\.average),
                labels: weeklyBuckets.map(\.label),
                selectedIndex: $selectedWeekIndex
            )
            .padding(.top, 4)
            .padding(.bottom, 2)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(glassCardBackground(cornerRadius: 22))
    }
    
    // MARK: - Glass Card Styling Helper
    /// Frosted light card background with a subtle diagonal white border gradient and drop shadow.
    private func glassCardBackground(cornerRadius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(Color(red: 248 / 255, green: 249 / 255, blue: 255 / 255).opacity(0.94))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white,
                                Color.white.opacity(0.4)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.2
                    )
            )
            .shadow(color: Color.black.opacity(0.06), radius: 8, x: 0, y: 3)
    }
}
    
    
// MARK: - Weekly Bar Chart (Dynamic score-based gradient intensity)
/// Interactive vertical bar chart rendering weekly average scores (`0...10`) with
/// tap-to-select highlighting and score-scaled purple gradients.
private struct WeeklyBarChart: View {
    let scores: [Double?]
    let labels: [String]
    @Binding var selectedIndex: Int?
    
    /// Maximum rendered height (in points) for a perfect `10.0` score bar.
    private let maxBarHeight: CGFloat = 130
    
    var body: some View {
        HStack(alignment: .bottom, spacing: 14) {
            ForEach(0..<min(scores.count, labels.count), id: \.self) { index in
                let score = scores[index]
                let isSelected = selectedIndex == index
                let barHeight = computeBarHeight(score: score)
                
                VStack(spacing: 8) {
                    // 1. Score above bar
                    Text(score.map { String(format: "%.1f", $0) } ?? "—")
                        .font(.system(size: 16, weight: isSelected ? .heavy : .bold, design: .rounded))
                        .foregroundStyle(
                            score == nil
                            ? Color(red: 150 / 255, green: 145 / 255, blue: 175 / 255)
                            : Color(red: 25 / 255, green: 22 / 255, blue: 45 / 255)
                        )
                    
                    // 2. Rounded Vertical Bar (color intensity scales low to high according to the score)
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(barGradient(for: score))
                            .frame(height: barHeight)
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(
                                        Color.white.opacity(isSelected ? 0.5 : 0),
                                        lineWidth: 1.5
                                    )
                            )
                            .shadow(
                                color: Color(red: 130 / 255, green: 50 / 255, blue: 240 / 255).opacity(isSelected ? 0.3 : 0),
                                radius: 8,
                                x: 0,
                                y: 3
                            )
                    }
                    .frame(height: maxBarHeight, alignment: .bottom)
                    .frame(maxWidth: .infinity)
                    
                    // 3. Week Label
                    Text(labels[index])
                        .font(.system(size: 13, weight: isSelected ? .bold : .medium, design: .rounded))
                        .foregroundStyle(
                            isSelected
                            ? Color(red: 30 / 255, green: 20 / 255, blue: 60 / 255)
                            : Color(red: 115 / 255, green: 110 / 255, blue: 148 / 255)
                        )
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .onTapGesture {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                        selectedIndex = index
                    }
                }
            }
        }
    }
    
    /// Maps `score` from light lavender (low score) to deep vibrant purple (high score),
    /// using a muted neutral lavender gradient when `score` is `nil`.
    private func barGradient(for score: Double?) -> LinearGradient {
        guard let score else {
            return LinearGradient(
                colors: [
                    Color(red: 228 / 255, green: 226 / 255, blue: 245 / 255),
                    Color(red: 215 / 255, green: 212 / 255, blue: 238 / 255)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        let validScores = scores.compactMap { $0 }
        let minScore = validScores.min() ?? 0.0
        let maxScore = validScores.max() ?? 10.0
        let scoreRange = max(maxScore - minScore, 0.4)
        
        let relFactor = CGFloat(max(0.0, min(1.0, (score - minScore) / scoreRange)))
        let absFactor = CGFloat(max(0.0, min(1.0, score / 10.0)))
        
        // Blend 65% relative (to ensure distinct shades within the window) and 35% absolute
        let t = 0.35 * absFactor + 0.65 * relFactor
        
        // Light (t = 0.0): gentle soft lavender
        // Dark  (t = 1.0): rich deep violet purple
        let topR = 230.0 + (168.0 - 230.0) * Double(t)
        let topG = 220.0 + (96.0 - 220.0) * Double(t)
        let topB = 255.0 + (255.0 - 255.0) * Double(t)
        
        let botR = 212.0 + (130.0 - 212.0) * Double(t)
        let botG = 196.0 + (48.0 - 196.0) * Double(t)
        let botB = 252.0 + (242.0 - 252.0) * Double(t)
        
        return LinearGradient(
            colors: [
                Color(red: topR / 255, green: topG / 255, blue: topB / 255),
                Color(red: botR / 255, green: botG / 255, blue: botB / 255)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
    
    /// Computes bar height in points: `24` for unattempted (`nil`) weeks, otherwise scaled
    /// linearly between `40` and `maxBarHeight` (`130`) across scores `0...10`.
    private func computeBarHeight(score: Double?) -> CGFloat {
        guard let score else { return 24 }
        let minH: CGFloat = 40
        let factor = CGFloat(max(0.0, min(1.0, score / 10.0)))
        return minH + (maxBarHeight - minH) * factor
    }
}

