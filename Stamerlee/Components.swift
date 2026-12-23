import SwiftUI

// MARK: - Haptic Button Style
/// Native button style that plays a haptic when the button is pressed and optionally
/// scales the label while pressed. Uses `configuration.isPressed` and `.sensoryFeedback`
/// instead of UIKit feedback generators or custom drag gestures.
public struct HapticButtonStyle: ButtonStyle {
    public var weight: SensoryFeedback.Weight
    public var pressedScale: CGFloat

    public init(weight: SensoryFeedback.Weight = .light, pressedScale: CGFloat = 1) {
        self.weight = weight
        self.pressedScale = pressedScale
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .animation(.easeInOut(duration: 0.15), value: configuration.isPressed)
            .sensoryFeedback(trigger: configuration.isPressed) { _, isPressed in
                isPressed ? .impact(weight: weight) : nil
            }
    }
}

public extension ButtonStyle where Self == HapticButtonStyle {
    /// Light haptic on press, no scaling (drop-in replacement for `.plain`).
    static var haptic: HapticButtonStyle { HapticButtonStyle() }

    static func haptic(weight: SensoryFeedback.Weight = .light, pressedScale: CGFloat = 1) -> HapticButtonStyle {
        HapticButtonStyle(weight: weight, pressedScale: pressedScale)
    }
}

// MARK: - Pop Spring Button Style
/// Tactile bouncy button style that scales down on press with a spring animation and haptic feedback
public struct PopSpringButtonStyle: ButtonStyle {
    public var isEnabled: Bool
    public var pressedScale: CGFloat

    public init(isEnabled: Bool = true, pressedScale: CGFloat = 0.96) {
        self.isEnabled = isEnabled
        self.pressedScale = pressedScale
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && isEnabled ? pressedScale : 1.0)
            .animation(.spring(response: 0.26, dampingFraction: 0.58), value: configuration.isPressed)
            .sensoryFeedback(trigger: configuration.isPressed) { _, isPressed in
                isPressed && isEnabled ? .impact(weight: .medium) : nil
            }
    }
}

public extension ButtonStyle where Self == PopSpringButtonStyle {
    static var popSpring: PopSpringButtonStyle { PopSpringButtonStyle() }
    static func popSpring(isEnabled: Bool = true, pressedScale: CGFloat = 0.96) -> PopSpringButtonStyle {
        PopSpringButtonStyle(isEnabled: isEnabled, pressedScale: pressedScale)
    }
}

// MARK: - Primary Action Button
/// Vibrant purple pill button with glass effect, availability-awareness (#available), and spring pop effect.
/// Uses native `.glass` styling on iOS 26+ and falls back to an `.ultraThinMaterial` gradient capsule on earlier OS versions.
public struct PrimaryActionButton: View {
    public let title: String
    public let icon: String?
    public let isEnabled: Bool
    public let isLoading: Bool
    public let compact: Bool
    public let action: () -> Void

    public init(
        title: String,
        icon: String? = nil,
        isEnabled: Bool = true,
        isLoading: Bool = false,
        compact: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.icon = icon
        self.isEnabled = isEnabled
        self.isLoading = isLoading
        self.compact = compact
        self.action = action
    }

    public var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                Button {
                    AppSoundEffectPlayer.shared.play("normalclick")
                    action()
                } label: { label }
                    .buttonStyle(.glass(.regular.tint(StamerleeTheme.primaryBlue).interactive()))
                    .buttonBorderShape(.capsule)
                    .frame(width: compact ? 300 : 356, height: compact ? 36 : 42)
                    .disabled(!isEnabled || isLoading)
            } else {
                Button {
                    AppSoundEffectPlayer.shared.play("normalclick")
                    action()
                } label: { label }
                    .buttonStyle(PopSpringButtonStyle(isEnabled: isEnabled && !isLoading))
                    .frame(width: compact ? 300 : 356, height: compact ? 36 : 42)
                    .disabled(!isEnabled || isLoading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private var label: some View {
        HStack(spacing: compact ? 6 : 8) {
            if isLoading {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    .scaleEffect(compact ? 0.75 : 0.85)
            } else {
                if let icon = icon {
                    Image(systemName: icon)
                        .font(.system(size: compact ? 12 : 14.5, weight: .bold))
                }
                Text(title)
                    .font(.system(size: compact ? 14 : 15.5, weight: .bold, design: .rounded))
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .center)
        .frame(height: compact ? 36 : 42)
        .background {
            if #available(iOS 26.0, *) {
                Color.clear
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: compact ? 18 : 21, style: .continuous)
                        .fill(.ultraThinMaterial)

                    RoundedRectangle(cornerRadius: compact ? 18 : 21, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 155 / 255, green: 125 / 255, blue: 255 / 255).opacity(isEnabled ? 0.88 : 0.35),
                                    StamerleeTheme.primaryBlueDark.opacity(isEnabled ? 0.92 : 0.40)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )

                    RoundedRectangle(cornerRadius: compact ? 18 : 21, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(isEnabled ? 0.70 : 0.25),
                                    Color.white.opacity(isEnabled ? 0.20 : 0.08),
                                    StamerleeTheme.primaryBlue.opacity(isEnabled ? 0.40 : 0.15)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.2
                        )
                }
            }
        }
        .shadow(color: isEnabled ? StamerleeTheme.primaryBlue.opacity(0.35) : .clear, radius: 10, x: 0, y: 4)
    }
}

// MARK: - Social Auth Button Style
/// Supported third-party sign-in providers rendered by `SocialAuthRow`.
public enum SocialAuthType {
    case apple
    case google

    var title: String {
        switch self {
        case .apple: return "Continue with Apple"
        case .google: return "Continue with Google"
        }
    }
}

// MARK: - Social Auth Button
/// Full-width authentication row with provider icon, label, and trailing chevron.
public struct SocialAuthRow: View {
    public let type: SocialAuthType
    public let action: () -> Void

    public init(type: SocialAuthType, action: @escaping () -> Void) {
        self.type = type
        self.action = action
    }

    public var body: some View {
        if #available(iOS 26.0, *) {
            Button(action: action) { rowContent }
                .buttonStyle(.glass(.regular.tint(StamerleeTheme.cardLight).interactive()))
                .buttonBorderShape(.roundedRectangle(radius: 14))
                .frame(maxWidth: .infinity)
        } else {
            Button(action: action) { rowContent }
                .buttonStyle(.haptic(pressedScale: 0.98))
        }
    }

    private var rowContent: some View {
        HStack(spacing: 14) {
            // Leading Icon
            iconView
                .frame(width: 24, height: 24)

            // Title
            Text(type.title)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(StamerleeTheme.textPrimaryLight)

            Spacer()

            // Trailing Chevron
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.gray.opacity(0.6))
        }
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, minHeight: 65, alignment: .leading)
        .background {
            if #available(iOS 26.0, *) {
                Color.clear
            } else {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(StamerleeTheme.cardLight)
                    .shadow(color: Color.black.opacity(0.04), radius: 6, x: 0, y: 3)
            }
        }
    }
    
    @ViewBuilder
    private var iconView: some View {
        switch type {
        case .apple:
            Image(systemName: "applelogo")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.black)
        case .google:
            Image("googlesvg")
                .resizable()
                .frame(width: 20, height: 20)
        }
    }
}

// MARK: - Back Navigation Button
/// Circular translucent back button with click sound and light haptic feedback.
public struct BackNavButton: View {
    public let action: () -> Void
    
    public init(action: @escaping () -> Void) {
        self.action = action
    }
    
    public var body: some View {
        Button {
            AppSoundEffectPlayer.shared.play("normalclick")
            action()
        } label: {
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.14))
                    .frame(width: 38, height: 38)
                
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .buttonStyle(.haptic)
        .accessibilityLabel("Go Back")
    }
}

// MARK: - Universal Difficulty Card
/// Lavender selection card used on difficulty-picker screens, showing a lock or chevron indicator.
public struct DifficultyCard: View {
    public let title: String
    public let isLocked: Bool
    public let isCompleted: Bool
    public let action: () -> Void

    public init(
        title: String,
        isLocked: Bool,
        isCompleted: Bool,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.isLocked = isLocked
        self.isCompleted = isCompleted
        self.action = action
    }

    public var body: some View {
        Button {
            action()
        } label: {
            ZStack {
                Text(title)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(StamerleeTheme.textPrimaryLight)

                HStack {
                    badge
                    Spacer()
                    if isLocked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color.gray.opacity(0.7))
                            .frame(width: 30, alignment: .trailing)
                    } else {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.gray.opacity(0.5))
                            .frame(width: 30, alignment: .trailing)
                    }
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 72)
            .background(Color(red: 238 / 255, green: 240 / 255, blue: 250 / 255))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: Color.black.opacity(0.04), radius: 4, x: 0, y: 2)
        }
        .buttonStyle(.haptic)
    }

    /// Invisible leading spacer matching the trailing icon width so the centered `title` stays visually balanced.
    @ViewBuilder
    private var badge: some View {
        Color.clear
            .frame(width: 30, height: 30)
    }
}

// MARK: - Universal Microphone Button (Matches Prolonged Speech Reference)
/// Three-ring purple microphone/stop button with outer ripple, dark halo, and glowing gradient core.
public struct UniversalMicrophoneButton: View {
    public let isListening: Bool
    public var isBeating: Bool = false
    public var disabled: Bool = false
    public let action: () -> Void

    public init(
        isListening: Bool,
        isBeating: Bool = false,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.isListening = isListening
        self.isBeating = isBeating
        self.disabled = disabled
        self.action = action
    }

    public var body: some View {
        Button {
            AppSoundEffectPlayer.shared.play("normalclick")
            action()
        } label: {
            ZStack {
                // Outer audio wave ripple
                Circle()
                    .stroke(StamerleeTheme.primaryBlue.opacity(isListening ? 0.5 : (isBeating ? 0.35 : 0.22)), lineWidth: 1.5)
                    .frame(width: 120, height: 120)

                // Deep navy purple back ring
                Circle()
                    .fill(Color(red: 32 / 255, green: 26 / 255, blue: 58 / 255))
                    .frame(width: 90, height: 90)

                // Core Purple Glass Button
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 160 / 255, green: 130 / 255, blue: 255 / 255),
                                StamerleeTheme.primaryBlueDark
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 68, height: 68)
                    .overlay(
                        Circle()
                            .stroke(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.7), Color.white.opacity(0.1)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.2
                            )
                    )
                    .shadow(
                        color: StamerleeTheme.primaryBlue.opacity(isListening ? 0.9 : (isBeating ? 0.7 : 0.5)),
                        radius: isListening ? 16 : 10
                    )

                if #available(iOS 17.0, *) {
                    Image(systemName: isListening ? "square.fill" : "mic.fill")
                        .font(.system(size: isListening ? 22 : 26, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .contentTransition(.symbolEffect(.replace))
                } else {
                    Image(systemName: isListening ? "square.fill" : "mic.fill")
                        .font(.system(size: isListening ? 22 : 26, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 124, height: 124)
            .contentShape(Circle())
        }
        .buttonStyle(.haptic(weight: .medium, pressedScale: 0.96))
        .disabled(disabled)
        .accessibilityLabel(isListening ? "Stop recording" : "Record")
    }
}

// MARK: - Pulsing Microphone Button
/// Convenience wrapper around `UniversalMicrophoneButton` accepting a `Binding<Bool>` for `isListening`.
public struct PulsingMicrophoneButton: View {
    @Binding public var isListening: Bool
    public var isBeating: Bool = false
    public var disabled: Bool = false
    public let action: () -> Void

    public init(
        isListening: Binding<Bool>,
        isBeating: Bool = false,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self._isListening = isListening
        self.isBeating = isBeating
        self.disabled = disabled
        self.action = action
    }

    public var body: some View {
        UniversalMicrophoneButton(
            isListening: isListening,
            isBeating: isBeating,
            disabled: disabled,
            action: action
        )
    }
}

// MARK: - Glass Effect Close (X) Button
/// Translucent circular dismiss button with subtle gradient stroke and click sound feedback.
public struct GlassCloseButton: View {
    public let action: () -> Void

    public init(action: @escaping () -> Void) {
        self.action = action
    }

    public var body: some View {
        Button {
            AppSoundEffectPlayer.shared.play("normalclick")
            action()
        } label: {
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.14))
                Circle()
                    .stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(0.45), Color.white.opacity(0.12)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 36, height: 36)
            .contentShape(Circle())
            .shadow(color: Color.black.opacity(0.2), radius: 6, x: 0, y: 2)
        }
        .buttonStyle(.haptic(weight: .light, pressedScale: 0.92))
        .accessibilityLabel("Close")
    }
}

// MARK: - Exercise Analysis Skeleton View
/// Standardized result/analysis screen matching the Prolonged Speech design for all exercises.
/// Supports both numeric 0–10 scores and custom unit displays (e.g. Fluency Lap word counts),
/// plus an optional selectable grid of detected words to queue for Beat Buddy practice.
public struct ExerciseAnalysisSkeletonView: View {
    public let scoreText: String
    public let maxScoreText: String
    public let scoreUnitText: String?
    public let highScoreText: String?
    public let subtitle: String
    public let affirmation: String?
    public let wordsList: [String]
    @Binding public var selectedWords: Set<String>
    public let onDone: () -> Void

    @State private var showAllWordsSheet: Bool = false
    @State private var starAppeared: Bool = false

    public init(
        scoreText: String,
        maxScoreText: String = "/ 10",
        scoreUnitText: String? = nil,
        highScoreText: String? = nil,
        subtitle: String = "Tap words you want Beat Buddy to revisit",
        affirmation: String? = nil,
        wordsList: [String],
        selectedWords: Binding<Set<String>>,
        onDone: @escaping () -> Void
    ) {
        self.scoreText = scoreText
        self.maxScoreText = maxScoreText
        self.scoreUnitText = scoreUnitText
        self.highScoreText = highScoreText
        self.subtitle = subtitle
        self.affirmation = affirmation
        // Deduplicate words case-insensitively while preserving their first-seen display casing and order.
        var seenWords = Set<String>()
        self.wordsList = wordsList.filter { word in
            let key = word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty, !seenWords.contains(key) else { return false }
            seenWords.insert(key)
            return true
        }
        self._selectedWords = selectedWords
        self.onDone = onDone
    }

    public init(
        scoreText: String,
        maxScoreText: String = "/ 10",
        scoreUnitText: String? = nil,
        highScoreText: String? = nil,
        subtitle: String = "Here's a summary of this exercise.",
        affirmation: String? = nil,
        onDone: @escaping () -> Void
    ) {
        self.init(
            scoreText: scoreText,
            maxScoreText: maxScoreText,
            scoreUnitText: scoreUnitText,
            highScoreText: highScoreText,
            subtitle: subtitle,
            affirmation: affirmation,
            wordsList: [],
            selectedWords: .constant([]),
            onDone: onDone
        )
    }

    public init(
        scoreText: String,
        maxScoreText: String = "/ 10",
        subtitle: String = "Here's a summary of this exercise.",
        affirmation: String? = nil,
        onDone: @escaping () -> Void
    ) {
        self.init(
            scoreText: scoreText,
            maxScoreText: maxScoreText,
            scoreUnitText: nil,
            highScoreText: nil,
            subtitle: subtitle,
            affirmation: affirmation,
            wordsList: [],
            selectedWords: .constant([]),
            onDone: onDone
        )
    }

    /// Selects an encouraging headline based on `affirmation` override or numeric `scoreText` tiers (≥8.5, ≥7.5, <7.5).
    private var computedAffirmation: String {
        if let custom = affirmation, !custom.isEmpty {
            return custom
        }
        let clean = scoreText.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)
        let value = Double(clean) ?? 8.0
        if value >= 8.5 {
            return "You did great today!!"
        } else if value >= 7.5 {
            return "Great progress today!"
        } else {
            return "You can improve, keep practicing!"
        }
    }

    private var selectedInListCount: Int {
        wordsList.filter { selectedWords.contains($0) }.count
    }

    private var isAllSelected: Bool {
        !wordsList.isEmpty && wordsList.allSatisfy { selectedWords.contains($0) }
    }

    private func toggleSelectAll() {
        withAnimation(.easeInOut(duration: 0.2)) {
            if isAllSelected {
                selectedWords.subtract(wordsList)
            } else {
                selectedWords.formUnion(wordsList)
            }
        }
    }

    public var body: some View {
        ZStack {
            VStack(spacing: 0) {
                Spacer()

                // Centered Analysis Block: Stars, Blots, Affirmation, Score & Details
                VStack(spacing: 0) {
                    // One Main Yellow Star, Two Small Yellow Stars & Blots (No Glow)
                    starsAndBlotsView
                        .padding(.bottom, 22)

                    // Affirmation Title ("You did great today!!")
                    Text(computedAffirmation)
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)

                    // "YOU SCORED" label
                    Text("YOU SCORED")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(red: 175 / 255, green: 170 / 255, blue: 215 / 255))
                        .tracking(1.5)
                        .padding(.top, 14)

                    if let scoreUnitText = scoreUnitText, !scoreUnitText.isEmpty {
                        // Custom Score Display (e.g. "40 WORDS" with optional "HIGH SCORE: 56 WORDS")
                        VStack(spacing: 12) {
                            Text("\(scoreText) \(scoreUnitText)")
                                .font(.system(size: 44, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .textCase(.uppercase)

                            if let highScoreText = highScoreText, !highScoreText.isEmpty {
                                Text(highScoreText)
                                    .font(.system(size: 16, weight: .bold, design: .rounded))
                                    .foregroundStyle(Color(red: 220 / 255, green: 215 / 255, blue: 245 / 255))
                                    .textCase(.uppercase)
                                    .tracking(0.8)
                            }
                        }
                        .padding(.top, 10)
                    } else {
                        // Score Display ("8.8 /10")
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(scoreText)
                                .font(.system(size: 64, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)

                            if !maxScoreText.isEmpty {
                                Text(maxScoreText.trimmingCharacters(in: .whitespaces))
                                    .font(.system(size: 26, weight: .bold, design: .rounded))
                                    .foregroundStyle(Color(red: 200 / 255, green: 195 / 255, blue: 230 / 255))
                            }
                        }
                        .padding(.top, 6)
                    }

                    // Instructions / Subtitle ("Great job completing your prolonged speech session!")
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 14, weight: .regular, design: .rounded))
                            .foregroundStyle(Color(red: 165 / 255, green: 160 / 255, blue: 195 / 255))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                            .padding(.top, 16)
                    }

                    // Words list details (shifted into the middle with the details)
                    if !wordsList.isEmpty {
                        wordsSectionView
                            .padding(.top, 24)
                    }
                }
                .frame(maxWidth: .infinity)

                Spacer()

                // Bottom CTA Button ("Done")
                PrimaryActionButton(title: "Done", action: onDone)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
            }
        }
        .sensoryFeedback(.selection, trigger: selectedWords)
        .sheet(isPresented: $showAllWordsSheet) {
            wordsSheetView
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(StamerleeTheme.backgroundDark)
                .ignoresSafeArea()
        }
        .onAppear {
            AppSoundEffectPlayer.shared.play("analysissound")
            withAnimation(.spring(response: 0.55, dampingFraction: 0.8)) {
                starAppeared = true
            }
        }
    }

    // MARK: - Celebration Star, Small Yellow Stars & Blots
    private var starsAndBlotsView: some View {
        let starYellow = Color(red: 255 / 255, green: 218 / 255, blue: 60 / 255)
        let blotYellow = Color(red: 255 / 255, green: 220 / 255, blue: 90 / 255)

        return ZStack {
            // 1. Main Celebration Star (celebration.png)
            Image("celebration")
                .resizable()
                .scaledToFit()
                .frame(width: 68, height: 62)
                .scaleEffect(starAppeared ? 1.0 : 0.4)
                .opacity(starAppeared ? 1.0 : 0.0)

            // 2. Left Small Yellow Star (without glowing effect)
            starAssetOrShape("Sparkle", size: 20, color: starYellow)
                .offset(x: -56, y: 12)
                .scaleEffect(starAppeared ? 1.0 : 0.5)
                .opacity(starAppeared ? 1.0 : 0.0)

            // 3. Right Small Yellow Star (without glowing effect)
            starAssetOrShape("Sparkle", size: 19, color: starYellow)
                .offset(x: 52, y: 14)
                .scaleEffect(starAppeared ? 1.0 : 0.5)
                .opacity(starAppeared ? 1.0 : 0.0)

            // Accent Decorative Blots / Motes
            Circle()
                .fill(blotYellow.opacity(0.85))
                .frame(width: 3.5, height: 3.5)
                .offset(x: -28, y: -6)
                .scaleEffect(starAppeared ? 1.0 : 0.2)
                .opacity(starAppeared ? 0.9 : 0.0)

            Circle()
                .fill(blotYellow.opacity(0.85))
                .frame(width: 3.5, height: 3.5)
                .offset(x: 28, y: -4)
                .scaleEffect(starAppeared ? 1.0 : 0.2)
                .opacity(starAppeared ? 0.9 : 0.0)

            Circle()
                .fill(blotYellow.opacity(0.75))
                .frame(width: 2.5, height: 2.5)
                .offset(x: 72, y: 5)
                .scaleEffect(starAppeared ? 1.0 : 0.2)
                .opacity(starAppeared ? 0.8 : 0.0)
        }
        .frame(height: 64)
    }

    // MARK: - Word Selection Section in Middle
    @ViewBuilder
    private var wordsSectionView: some View {
        VStack(spacing: 12) {
            // Action Row: Counter + Single "Select all / Deselect all" Toggle Button
            HStack {
                Text("\(selectedInListCount) selected")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(StamerleeTheme.textSecondaryDark)

                Spacer()

                Button(isAllSelected ? "Deselect all" : "Select all") {
                    toggleSelectAll()
                }
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(StamerleeTheme.primaryBlue)
            }
            .padding(.horizontal, 24)

            // 2-Column Word Grid (capped at 6 pills inline; overflow opens the full sheet)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(Array(wordsList.prefix(6)), id: \.self) { word in
                    let isSelected = selectedWords.contains(word)
                    wordButton(word: word, isSelected: isSelected) {
                        toggleWordSelection(word)
                    }
                }
            }
            .padding(.horizontal, 24)

            // Hyperlink-style "View more" button
            if wordsList.count > 6 {
                Button {
                    showAllWordsSheet = true
                } label: {
                    HStack(spacing: 4) {
                        Text("View more")
                            .underline()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(StamerleeTheme.primaryBlue)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 4)
            }
        }
    }

    @ViewBuilder
    private func starAssetOrShape(_ name: String, size: CGFloat, color: Color = Color(red: 255 / 255, green: 218 / 255, blue: 60 / 255)) -> some View {
        Group {
            if let uiImage = UIImage(named: name) ?? UIImage(named: "pictures/\(name).png") ?? UIImage(contentsOfFile: Bundle.main.path(forResource: name, ofType: "png") ?? "") {
                Image(uiImage: uiImage)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(color)
            } else {
                FourPointSparkleStar()
                    .fill(color)
            }
        }
        .frame(width: size, height: size)
    }

    private var wordsSheetView: some View {
        NavigationStack {
            ZStack {
                StamerleeTheme.backgroundDark
                    .ignoresSafeArea()

                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Text("\(selectedInListCount) of \(wordsList.count) selected")
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(StamerleeTheme.textSecondaryDark)

                            Spacer()

                            Button(isAllSelected ? "Deselect all" : "Select all") {
                                toggleSelectAll()
                            }
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(StamerleeTheme.primaryBlue)
                        }
                        .padding(.horizontal, 24)
                        .padding(.top, 12)

                        LazyVGrid(
                            columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                            spacing: 12
                        ) {
                            ForEach(wordsList, id: \.self) { word in
                                let isSelected = selectedWords.contains(word)
                                wordButton(word: word, isSelected: isSelected) {
                                    toggleWordSelection(word)
                                }
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.bottom, 32)
                    }
                }
            }
            .navigationTitle("Practice Words")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(StamerleeTheme.backgroundDark, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        showAllWordsSheet = false
                    }
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(StamerleeTheme.primaryBlue)
                }
            }
        }
        .ignoresSafeArea()
    }

    private func toggleWordSelection(_ word: String) {
        withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
            if selectedWords.contains(word) {
                selectedWords.remove(word)
            } else {
                selectedWords.insert(word)
            }
        }
    }

    // MARK: - Word Selection Pill (Older clean capsule design)
    private func wordButton(word: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(word)
                .font(.system(size: 13.5, weight: isSelected ? .bold : .medium, design: .rounded))
                .foregroundStyle(isSelected ? .white : StamerleeTheme.textSecondaryDark)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(
                    Group {
                        if isSelected {
                            Color(red: 20 / 255, green: 45 / 255, blue: 105 / 255)
                        } else {
                            Color(red: 16 / 255, green: 18 / 255, blue: 36 / 255)
                        }
                    }
                )
                .overlay(
                    Capsule()
                        .stroke(
                            isSelected ? StamerleeTheme.primaryBlue : Color.white.opacity(0.06),
                            lineWidth: isSelected ? 2 : 1
                        )
                )
                .clipShape(Capsule())
        }
        .buttonStyle(.haptic)
    }
}

// MARK: - 4-Point Sparkle Star Shape
/// Vector fallback for sparkle accents using four quadratic Bézier curves meeting at sharp points.
public struct FourPointSparkleStar: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        let cx = rect.midX
        let cy = rect.midY
        let rx = rect.width / 2
        let ry = rect.height / 2
        let innerRx = rx * 0.18
        let innerRy = ry * 0.18

        path.move(to: CGPoint(x: cx, y: cy - ry))
        path.addQuadCurve(to: CGPoint(x: cx + rx, y: cy), control: CGPoint(x: cx + innerRx, y: cy - innerRy))
        path.addQuadCurve(to: CGPoint(x: cx, y: cy + ry), control: CGPoint(x: cx + innerRx, y: cy + innerRy))
        path.addQuadCurve(to: CGPoint(x: cx - rx, y: cy), control: CGPoint(x: cx - innerRx, y: cy + innerRy))
        path.addQuadCurve(to: CGPoint(x: cx, y: cy - ry), control: CGPoint(x: cx - innerRx, y: cy - innerRy))
        path.closeSubpath()
        return path
    }
}

// MARK: - Reusable Profile Avatar
/// Circular user avatar rendered on a fixed 84pt design canvas and scaled proportionally to `size`.
/// Displays uploaded photo `imageData` when present, or a themed silhouette matching `style`.
public struct ProfileAvatar: View {
    public let style: Int
    public let imageData: Data?
    public var size: CGFloat

    public init(style: Int, imageData: Data?, size: CGFloat = 84) {
        self.style = style
        self.imageData = imageData
        self.size = size
    }

    public var body: some View {
        avatarArtwork
            .scaleEffect(size / 84.0)
            .frame(width: size, height: size)
            .contentShape(Circle())
    }

    private var avatarArtwork: some View {
        ZStack {
            if let imageData, let image = UIImage(data: imageData) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Circle()
                    .fill(backgroundColor)
                    .padding(8)

                Circle()
                    .fill(foregroundColor)
                    .frame(width: 22, height: 22)
                    .offset(y: -13)

                Capsule()
                    .fill(foregroundColor)
                    .frame(width: 59, height: 33)
                    .offset(y: 25)
            }
        }
        .frame(width: 84, height: 84)
        .background(Color.black)
        .clipShape(Circle())
        .overlay(
            Circle()
                .stroke(StamerleeTheme.profileCard, lineWidth: 2)
        )
        .shadow(color: Color.black.opacity(0.18), radius: 4, x: 0, y: 2)
    }

    private var backgroundColor: Color {
        switch style {
        case 1: return StamerleeTheme.accentPurple
        case 2: return StamerleeTheme.primaryBlue
        default: return StamerleeTheme.profileAvatarDark
        }
    }

    private var foregroundColor: Color {
        style == 2 ? StamerleeTheme.profileCard : StamerleeTheme.backgroundDark
    }
}

// MARK: - Avatar Interactive Button Style
public struct AvatarInteractiveButtonStyle: ButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.90 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.68), value: configuration.isPressed)
    }
}

// MARK: - Bouncy Card Button Style
public struct BouncyCardButtonStyle: ButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(.spring(response: 0.24, dampingFraction: 0.64), value: configuration.isPressed)
    }
}

// MARK: - Matched Geometry View Helper
extension View {
    /// Conditionally applies `matchedGeometryEffect` only when a `Namespace.ID` is provided,
    /// allowing child views to render safely in isolated previews without a parent namespace.
    @ViewBuilder
    public func matchedGeometryEffectIfPresent<ID: Hashable>(
        id: ID,
        in namespace: Namespace.ID?,
        properties: MatchedGeometryProperties = .frame,
        anchor: UnitPoint = .center,
        isSource: Bool = true
    ) -> some View {
        if let namespace {
            self.matchedGeometryEffect(id: id, in: namespace, properties: properties, anchor: anchor, isSource: isSource)
        } else {
            self
        }
    }
}

// MARK: - Top & Bottom Background Images Decoration
/// Non-interactive full-bleed top and bottom decorative artwork shared across dark practice screens.
public struct BackgroundImagesDecorationView: View {
    public var opacity: Double = 1.0

    public init(opacity: Double = 1.0) {
        self.opacity = opacity
    }

    public var body: some View {
        ZStack {
            // Top Background Image
            VStack(spacing: 0) {
                topImageItem
                    .scaledToFit()
                    .frame(maxWidth: .infinity, alignment: .top)
                    .opacity(opacity)

                Spacer()
            }

            // Bottom Background Image
            VStack(spacing: 0) {
                Spacer()

                bottomImageItem
                    .scaledToFit()
                    .frame(maxWidth: .infinity, alignment: .bottom)
                    .opacity(opacity)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var topImageItem: some View {
        if let uiImage = UIImage(named: "topimage") ?? UIImage(named: "pictures/topimage.png") ?? UIImage(contentsOfFile: Bundle.main.path(forResource: "topimage", ofType: "png") ?? "") {
            Image(uiImage: uiImage)
                .resizable()
        } else {
            Image("topimage")
                .resizable()
        }
    }

    @ViewBuilder
    private var bottomImageItem: some View {
        if let uiImage = UIImage(named: "bottomimage") ?? UIImage(named: "pictures/bottomimage.png") ?? UIImage(contentsOfFile: Bundle.main.path(forResource: "bottomimage", ofType: "png") ?? "") {
            Image(uiImage: uiImage)
                .resizable()
        } else {
            Image("bottomimage")
                .resizable()
        }
    }
}

// MARK: - Pre-Exercise 3-2-1 Countdown Wrapper
/// Displays a 3, 2, 1 countdown with a quiet-environment prompt and soft audio ticks before showing `content`.
public struct ExerciseWithCountdown<Content: View>: View {
    @ViewBuilder private let content: () -> Content
    @State private var isReady = false
    @State private var countdownValue = 3
    @State private var isNumberVisible = false
    @State private var countdownTask: Task<Void, Never>?

    public init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    public var body: some View {
        Group {
            if isReady {
                content()
                    .transition(.opacity)
            } else {
                ZStack {
                    StamerleeTheme.backgroundDark
                        .ignoresSafeArea()

                    BackgroundImagesDecorationView()

                    VStack(spacing: 16) {
                        Spacer()

                        Text("Starting in")
                            .font(.system(size: 20, weight: .medium, design: .rounded))
                            .foregroundStyle(Color(red: 194 / 255, green: 192 / 255, blue: 218 / 255))

                        Text("\(countdownValue)")
                            .font(.system(size: 96, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .scaleEffect(isNumberVisible ? 1 : 0.55)
                            .opacity(isNumberVisible ? 1 : 0)

                        HStack(spacing: 8) {
                            Image(systemName: "ear.and.waveform")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(StamerleeTheme.accentPurpleLight)
                            Text("Sit in a quiet place for better results")
                                .font(.system(size: 14.5, weight: .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.08), in: Capsule())
                        .padding(.top, 12)

                        Spacer()
                    }
                    .padding(.horizontal, 24)
                }
                .preferredColorScheme(.dark)
                .onAppear {
                    startCountdown()
                }
                .onDisappear {
                    countdownTask?.cancel()
                }
            }
        }
    }

    /// Runs the 3 → 2 → 1 spring-pop sequence; exits early if the view disappears and cancels `countdownTask`.
    private func startCountdown() {
        countdownTask?.cancel()
        countdownTask = Task { @MainActor in
            for value in stride(from: 3, through: 1, by: -1) {
                countdownValue = value
                withAnimation(.spring(response: 0.42, dampingFraction: 0.56)) {
                    isNumberVisible = true
                }

                try? await Task.sleep(nanoseconds: 820_000_000)
                guard !Task.isCancelled else { return }

                withAnimation(.easeOut(duration: 0.18)) {
                    isNumberVisible = false
                }

                try? await Task.sleep(nanoseconds: 180_000_000)
                guard !Task.isCancelled else { return }
            }

            withAnimation(.easeInOut(duration: 0.25)) {
                isReady = true
            }
        }
    }
}
