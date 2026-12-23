import SwiftUI
import UIKit
import TipKit

// MARK: - Home Dashboard View (Screenshot 2: "Welcome")
/// Main application hub displaying the Daily Challenge (Fluency Lap) card,
/// progressive Exercise modules, Practice modules, and an elastic overscroll header.
///
/// Coordinates TipKit walkthrough popovers (`walkthroughStep` 1–6), staggered card
/// entrance animations, and background prefetching of exercise content on appear.
public struct HomeDashboardView: View {
    /// Shared observable application state driving navigation, unlocks, and streaks.
    @Bindable public var state: AppState
    /// Namespace used for matched-geometry transitions of the top header banner.
    @Environment(\.headerNamespace) private var headerNamespace
    
    /// Controls presentation of the locked-exercise prerequisite alert.
    @State private var showLockedAlert: Bool = false
    /// Title displayed in the locked-exercise alert.
    @State private var lockedAlertTitle: String = "Exercise Locked"
    /// Descriptive unlock requirement message shown in the locked-exercise alert.
    @State private var lockedAlertMessage: String = ""
    /// Drives the staggered spring entrance animation for dashboard sections.
    @State private var cardsAppeared: Bool = true
    /// Tracks positive downward pull-to-overscroll distance (in points) for elastic header scaling.
    @State private var scrollOverscroll: CGFloat = 0
    /// TipKit tips for each sequential walkthrough step (steps 1–6).
    private let exercisesTip = ExercisesWalkthroughTip()
    private let dailyChallengeTip = DailyChallengeWalkthroughTip()
    private let pictureDescriptionTip = PictureDescriptionWalkthroughTip()
    private let beatBuddyTip = BeatBuddyWalkthroughTip()
    private let dialSceneTip = DialSceneWalkthroughTip()
    private let narrationTip = NarrationWalkthroughTip()

    /// Returns the currently active TipKit walkthrough step (`1...6`), or `nil` when
    /// all exercises are completed or the walkthrough step is outside the active range.
    private var activeWalkthroughStep: Int? {
        guard !state.hasCompletedAllExercises, state.walkthroughStep >= 1, state.walkthroughStep <= 6 else {
            return nil
        }
        return state.walkthroughStep
    }
    
    /// Creates the home dashboard bound to the shared `AppState`.
    public init(state: AppState) {
        self.state = state
    }
    
    public var body: some View {
       
        ZStack(alignment: .top) {
            // Dark Background
            StamerleeTheme.backgroundDark
                .ignoresSafeArea()
            
            VStack(alignment: .leading, spacing: 0) {
                // Top Header Banner: scales proportionally from its top edge on downward overscroll.
                headerImageView
                    .scaleEffect(1.0 + max(0, scrollOverscroll) / 220.0, anchor: .top)
                    .animation(.interactiveSpring(response: 0.25, dampingFraction: 0.82), value: scrollOverscroll)

                // Header Bar: "Welcome" title + Profile avatar button with subtle downward parallax.
                HStack {
                    Text("Welcome")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(StamerleeTheme.textPrimaryDark)

                    Spacer()

                    Button {
                        state.navigate(to: .profile)
                    } label: {
                        ProfileAvatar(
                            style: state.profileAvatarStyle,
                            imageData: state.profileAvatarData,
                            size: 38
                        )
                        // Hide the static avatar while the hero transition overlay is in flight.
                        .opacity(state.isHeroAvatarTransitionActive ? 0 : 1)
                        .reportProfileAvatarFrame(.home)
                    }
                    .buttonStyle(AvatarInteractiveButtonStyle())
                    .accessibilityLabel("Open profile")

                }
                .padding(.horizontal, 24)
                .padding(.top, -48)
                .padding(.bottom, 10)
                // Parallax shift (28% of overscroll) keeps the header bar aligned with the stretched banner.
                .offset(y: max(0, scrollOverscroll) * 0.28)
                .animation(.interactiveSpring(response: 0.25, dampingFraction: 0.82), value: scrollOverscroll)

                // Scrollable Body Content
                ScrollViewReader { scrollProxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            // Zero-height geometry probe measuring pull-down overscroll in the "homeScroll" space.
                            Color.clear
                                .frame(height: 0)
                                .onGeometryChange(for: CGFloat.self) { proxy in
                                    proxy.frame(in: .named("homeScroll")).minY
                                } action: { minY in
                                    scrollOverscroll = max(0, minY)
                                }

                            // Fluency Lap (Daily Challenge) Card — TipKit walkthrough step 2.
                            fluencyLapCard
                                .id("dailyChallengeSection")
                                .overlay(alignment: .bottom) {
                                    if activeWalkthroughStep == 2 {
                                        FloatingBelowTipView(tip: dailyChallengeTip)
                                    }
                                }
                                // Elevate zIndex when step 2 is active so the floating tip renders above sibling sections.
                                .zIndex(activeWalkthroughStep == 2 ? 60 : 10)
                                .offset(y: cardsAppeared ? 0 : 36)
                                .scaleEffect(cardsAppeared ? 1.0 : 0.94)
                                .opacity(cardsAppeared ? 1 : 0)
                                .animation(
                                    .spring(response: 0.52, dampingFraction: 0.65).delay(0.04),
                                    value: cardsAppeared
                                )
                        
                            // Exercises Section
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Exercises")
                                    .font(.system(size: 17, weight: .bold, design: .rounded))
                                    .foregroundStyle(StamerleeTheme.textPrimaryDark)
                                
                                // 1. Prolonged Speech (UNLOCKED from start - Level 1)
                                exerciseRow(
                                    title: "Prolonged Speech",
                                    subtitle: "Gently stretch sounds while speaking slowly.",
                                    isLocked: !state.isProlongedSpeechUnlocked,
                                    iconName: "IconProlongedSpeech"
                                ) {
                                    AppSoundEffectPlayer.shared.play("normalclick")
                                    state.navigate(
                                        to: state.hasSeenProlongedSpeechIntro
                                            ? .prolongedSpeechDifficulty
                                            : .prolongedSpeechIntro
                                    )
                                }
                                .overlay(alignment: .top) {
                                    if activeWalkthroughStep == 1 {
                                        FloatingAboveTipView(tip: exercisesTip)
                                    }
                                }
                                .zIndex(activeWalkthroughStep == 1 ? 50 : 1)

                                // 2. Picture Description (Level 2 - Unlocks after Prolonged Speech)
                                exerciseRow(
                                    title: "Picture Description",
                                    subtitle: "Practice by describing pictures in detail",
                                    isLocked: !state.isPictureDescriptionUnlocked,
                                    iconName: "IconPictureDesc"
                                ) {
                                    AppSoundEffectPlayer.shared.play("normalclick")
                                    state.navigate(
                                        to: state.hasSeenPictureDescriptionIntro
                                            ? .pictureDescriptionPractice
                                            : .pictureDescriptionIntro
                                    )
                                }
                                .id("pictureDescSection")
                                .overlay(alignment: .top) {
                                    if activeWalkthroughStep == 3 {
                                        FloatingAboveTipView(tip: pictureDescriptionTip)
                                    }
                                }
                                .zIndex(activeWalkthroughStep == 3 ? 50 : 2)
                                
                                // 3. Dial Scene (Level 4 - Unlocks after Beat Buddy)
                                exerciseRow(
                                    title: "Dial Scene",
                                    subtitle: "Mimic speaking in different scenarios through interactive phone calls",
                                    isLocked: !state.isDialSceneUnlocked,
                                    iconName: "IconDialScene"
                                ) {
                                    AppSoundEffectPlayer.shared.play("normalclick")
                                    state.navigate(
                                        to: state.hasSeenDialSceneIntro
                                            ? .dialScene
                                            : .dialSceneIntro
                                    )
                                }
                                .id("dialSceneSection")
                                .overlay(alignment: .top) {
                                    if activeWalkthroughStep == 5 {
                                        FloatingAboveTipView(tip: dialSceneTip)
                                    }
                                }
                                .zIndex(activeWalkthroughStep == 5 ? 50 : 3)
                                
                                // 4. Narration (Level 5 - Unlocks after Dial Scene)
                                exerciseRow(
                                    title: "Narration",
                                    subtitle: "Speak about different topics infront of the mirror",
                                    isLocked: !state.isNarrationUnlocked,
                                    iconName: "IconMirrorNarration"
                                ) {
                                    AppSoundEffectPlayer.shared.play("normalclick")
                                    state.navigate(
                                        to: state.hasSeenNarrationIntro
                                            ? .narrationPractice
                                            : .narrationIntro
                                    )
                                }
                                .id("narrationSection")
                                .overlay(alignment: .top) {
                                    if activeWalkthroughStep == 6 {
                                        FloatingAboveTipView(tip: narrationTip)
                                    }
                                }
                                .zIndex(activeWalkthroughStep == 6 ? 50 : 4)
                            }
                            .zIndex([1, 3, 5, 6].contains(activeWalkthroughStep ?? 0) ? 60 : 20)
                            .offset(y: cardsAppeared ? 0 : 40)
                            .scaleEffect(cardsAppeared ? 1.0 : 0.94)
                            .opacity(cardsAppeared ? 1 : 0)
                            .animation(
                                .spring(response: 0.54, dampingFraction: 0.67).delay(0.08),
                                value: cardsAppeared
                            )
                            
                            // Practice Section
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Practice")
                                    .font(.system(size: 17, weight: .bold, design: .rounded))
                                    .foregroundStyle(StamerleeTheme.textPrimaryDark)
                                
                                // Beat Buddy (Level 3 - Unlocks after Picture Description)
                                exerciseRow(
                                    title: "Beat Buddy",
                                    subtitle: "Build your pace by speaking at every beat",
                                    isLocked: !state.isBeatBuddyUnlocked,
                                    iconName: "BeatBuddyLogo"
                                ) {
                                    AppSoundEffectPlayer.shared.play("normalclick")
                                    state.navigate(
                                        to: state.hasSeenBeatBuddyIntro
                                            ? .beatBuddyBPM
                                            : .beatBuddyIntro
                                    )
                                }
                                .id("beatBuddySection")
                                .overlay(alignment: .top) {
                                    if activeWalkthroughStep == 4 {
                                        FloatingAboveTipView(tip: beatBuddyTip)
                                    }
                                }
                                .zIndex(50)
                            }
                            .zIndex(activeWalkthroughStep == 4 ? 60 : 30)
                        .offset(y: cardsAppeared ? 0 : 44)
                        .scaleEffect(cardsAppeared ? 1.0 : 0.94)
                        .opacity(cardsAppeared ? 1 : 0)
                        .animation(
                            .spring(response: 0.56, dampingFraction: 0.69).delay(0.12),
                            value: cardsAppeared
                        )
                        
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 36)
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
                .coordinateSpace(name: "homeScroll")
                .zIndex(20)
                .onAppear {
                    // Briefly defer auto-scrolling so layout settles before centering the active TipKit target.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        withAnimation(.easeInOut(duration: 0.35)) {
                            switch activeWalkthroughStep {
                            case 2:
                                scrollProxy.scrollTo("dailyChallengeSection", anchor: .top)
                            case 4:
                                scrollProxy.scrollTo("beatBuddySection", anchor: .bottom)
                            case 5:
                                scrollProxy.scrollTo("dialSceneSection", anchor: .center)
                            case 6:
                                scrollProxy.scrollTo("narrationSection", anchor: .bottom)
                            default:
                                break
                            }
                        }
                    }
                }
                }
            }
        }
        .onAppear {
            // Configure TipKit once, ensure cards are visible, and warm up exercise assets/data.
            TipKitBootstrap.configureIfNeeded()
            cardsAppeared = true
            state.prefetchUnlockedProlongedLevels()
            state.prefetchNarrationQuestion()
            state.prefetchPictureDescription()
            state.prefetchFluencyLapWords()
        }
        .alert(lockedAlertTitle, isPresented: $showLockedAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(lockedAlertMessage)
        }
    }
    
    // MARK: - Top Header Image
    /// Renders the top decorative header banner with asset-name fallbacks and matched-geometry support.
    @ViewBuilder
    private var headerImageView: some View {
        Group {
            if let uiImage = UIImage(named: "Header") ?? UIImage(named: "header") ?? UIImage(named: "header 1") {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .ignoresSafeArea(edges: .top)
            } else {
                Image("Header")
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .ignoresSafeArea(edges: .top)
            }
        }
        .matchedGeometryEffectIfPresent(id: "headerBanner", in: headerNamespace)
    }

    // MARK: - Fluency Lap Card (with integrated Streak)
    /// Daily Challenge card displaying the mascot illustration, current streak pill,
    /// 7-day weekday completion tracker, and Start CTA.
    private var fluencyLapCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Top Section: Illustration + Title + Streak Badge + Subtitle
            HStack(alignment: .center, spacing: 14) {
                Group {
                    if let uiImage = UIImage(named: "hey1") ?? UIImage(contentsOfFile: Bundle.main.path(forResource: "hey1", ofType: "png") ?? "") {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFit()
                    } else {
                        Image("hey1")
                            .resizable()
                            .scaledToFit()
                    }
                }
                .frame(width: 66, height: 66)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .center) {
                        Text("Daily Challenge")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(red: 20 / 255, green: 22 / 255, blue: 35 / 255))

                        Spacer()

                        // Streak Pill Badge
                        HStack(spacing: 4) {
                            if let uiImage = UIImage(named: "fire") ?? UIImage(contentsOfFile: Bundle.main.path(forResource: "fire", ofType: "png") ?? "") {
                                Image(uiImage: uiImage)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 16, height: 16)
                            } else {
                                Image(systemName: "flame.fill")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(Color(red: 255 / 255, green: 130 / 255, blue: 60 / 255))
                            }
                            Text("\(max(state.currentStreakDays, 0))")
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(Color(red: 110 / 255, green: 65 / 255, blue: 215 / 255))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color(red: 236 / 255, green: 228 / 255, blue: 254 / 255), in: Capsule())
                    }

                    Text("Challenge yourself with a timed session and beat your score")
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .foregroundStyle(StamerleeTheme.textSecondaryLight)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            // 7-Day Practice Streak Row (starts from the weekday the account was created)
            HStack(spacing: 4) {
                ForEach(Array(state.dailyChallengeWeekdays.enumerated()), id: \.offset) { index, day in
                    let completedDays = min(max(state.currentStreakDays, 0), 7)
                    let isCurrent = completedDays > 0 && index == completedDays - 1

                    VStack(spacing: 6) {
                        Text(day)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color(red: 35 / 255, green: 30 / 255, blue: 55 / 255))

                        if index < completedDays {
                            ZStack {
                                Circle()
                                    .fill(Color(red: 76 / 255, green: 175 / 255, blue: 80 / 255))
                                    .frame(width: 24, height: 24)
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        } else {
                            Circle()
                                .stroke(Color(red: 205 / 255, green: 200 / 255, blue: 232 / 255), lineWidth: 1.8)
                                .frame(width: 24, height: 24)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        isCurrent ? Color(red: 228 / 255, green: 222 / 255, blue: 252 / 255) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 2)

            Button {
                // Play feedback, dismiss the Daily Challenge TipKit step, and route to intro or countdown.
                AppSoundEffectPlayer.shared.play("normalclick")
                dailyChallengeTip.invalidate(reason: .actionPerformed)
                if state.hasCompletedFluencyLapIntro {
                    state.navigate(to: .fluencyLapCountdown)
                } else {
                    state.navigate(to: .fluencyLapIntro)
                }
            } label: {
                Text("Start")
                    .font(.system(size: 15.5, weight: .bold, design: .rounded))
                    .foregroundStyle(StamerleeTheme.textPrimaryDark)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(StamerleeTheme.backgroundDark, in: Capsule())
            }
            .buttonStyle(.popSpring)
        }
        .padding(18)
        .background(Color(red: 238 / 255, green: 240 / 255, blue: 250 / 255), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .shadow(color: Color.black.opacity(0.06), radius: 7, x: 0, y: 3)
    }
    
    /// Wraps `ExerciseRowCard` with lock gating: unlocked rows run `action`, while locked rows
    /// trigger haptic feedback and present an alert explaining the prerequisite.
    private func exerciseRow(
        title: String,
        subtitle: String,
        isLocked: Bool,
        iconName: String? = nil,
        action: @escaping () -> Void
    ) -> some View {
        ExerciseRowCard(
            title: title,
            subtitle: subtitle,
            isLocked: isLocked,
            iconName: iconName,
            action: {
                if isLocked {
                    triggerLockedAlert(title: title)
                } else {
                    action()
                }
            }
        )
    }
    
    /// Triggers a warning haptic and populates the locked-exercise alert for the tapped module.
    private func triggerLockedAlert(title: String) {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        switch title {
        case "Picture Description":
            lockedAlertTitle = "Picture Description Locked"
            lockedAlertMessage = "Complete a Prolonged Speech session first to unlock Picture Description!"
        case "Beat Buddy":
            lockedAlertTitle = "Beat Buddy Locked"
            lockedAlertMessage = "Attempt any one exercise at least once to unlock!"
        case "Dial Scene":
            lockedAlertTitle = "Dial Scene Locked"
            lockedAlertMessage = "Attempt a Picture Description exercise first to unlock Dial Scene!"
        case "Narration":
            lockedAlertTitle = "Narration Locked"
            lockedAlertMessage = "Complete a Dial Scene exercise first to unlock Narration!"
        default:
            lockedAlertTitle = "Exercise Locked"
            lockedAlertMessage = "\(title) will unlock as you progress level by level!"
        }
        showLockedAlert = true
    }
}

// MARK: - Exercise Row Card
/// Card that keeps the original lavender look but gains the native iOS 26 glass
/// "bumpy" press physics via .buttonStyle(.glass). Falls back to BouncyCardButtonStyle
/// on iOS < 26 so the card colour is always identical.
private struct ExerciseRowCard: View {
    let title: String
    let subtitle: String
    let isLocked: Bool
    let iconName: String?
    let action: () -> Void

    // The original card colour that matches every other card in the app
    private let cardColor = Color(red: 238 / 255, green: 240 / 255, blue: 250 / 255)

    var body: some View {
        Button(action: action) {
            cardContent
        }
        .buttonStyle(PopSpringButtonStyle(pressedScale: 0.97))
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var cardContent: some View {
        HStack(alignment: .center, spacing: 14) {
            // Leading Icon — kept vibrant as it was before
            Group {
                if let iconName {
                    Image(iconName)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: iconName == "BeatBuddyLogo" ? 60 : 68, height: iconName == "BeatBuddyLogo" ? 60 : 68)
                }
            }
            .frame(width: 68, height: 68)

            // Title + Subtitle — explicitly left-aligned and expanding
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(StamerleeTheme.textPrimaryLight)
                    .multilineTextAlignment(.leading)
                Text(subtitle)
                    .font(.system(size: 12.5, weight: .regular, design: .rounded))
                    .foregroundStyle(StamerleeTheme.textSecondaryLight)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Trailing Chevron / Lock Icon — lock ONLY on the trailing side
            if isLocked {
                Image(systemName: "lock.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.gray.opacity(0.6))
            } else {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.gray.opacity(0.5))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
        .background(
            cardColor,
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Color.black.opacity(0.04), radius: 5, x: 0, y: 2)
    }
}




/// TipKit popover positioned above its anchor card without shifting surrounding layout.
/// Uses a background `GeometryReader` to track `tipHeight` dynamically and offset upward.
private struct FloatingAboveTipView<T: Tip>: View {
    let tip: T
    /// Measured height of the rendered `TipView`, initialized to a safe default estimate.
    @State private var tipHeight: CGFloat = 112

    var body: some View {
        TipView(tip, arrowEdge: .bottom)
            .tipBackground(StamerleeTheme.tipPurpleDark)
            .environment(\.colorScheme, .dark)
            .shadow(color: .black.opacity(0.45), radius: 14, x: 0, y: 6)
            .fixedSize(horizontal: false, vertical: true)
            .background(
                GeometryReader { geo in
                    Color.clear
                        .onAppear {
                            if geo.size.height > 10 {
                                tipHeight = geo.size.height
                            }
                        }
                        .onChange(of: geo.size.height) { _, newHeight in
                            if newHeight > 10 {
                                tipHeight = newHeight
                            }
                        }
                }
            )
            .offset(y: -(tipHeight + 8))
    }
}

/// TipKit popover positioned below its anchor card without shifting surrounding layout.
/// Uses a background `GeometryReader` to track `tipHeight` dynamically and offset downward.
private struct FloatingBelowTipView<T: Tip>: View {
    let tip: T
    /// Measured height of the rendered `TipView`, initialized to a safe default estimate.
    @State private var tipHeight: CGFloat = 112

    var body: some View {
        TipView(tip, arrowEdge: .top)
            .tipBackground(StamerleeTheme.tipPurpleDark)
            .environment(\.colorScheme, .dark)
            .shadow(color: .black.opacity(0.45), radius: 14, x: 0, y: 6)
            .fixedSize(horizontal: false, vertical: true)
            .background(
                GeometryReader { geo in
                    Color.clear
                        .onAppear {
                            if geo.size.height > 10 {
                                tipHeight = geo.size.height
                            }
                        }
                        .onChange(of: geo.size.height) { _, newHeight in
                            if newHeight > 10 {
                                tipHeight = newHeight
                            }
                        }
                }
            )
            .offset(y: tipHeight + 8)
    }
}
