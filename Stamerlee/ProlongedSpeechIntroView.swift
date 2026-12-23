import SwiftUI

// MARK: - Prolonged Speech Interactive Cloud Experience
// 4-Step Animated Flow with Confetti Celebration, Glass Buttons & Direct Redirection:
// 1. "Let's start with Prolonged Speech" with lowered cloud, centered text & glass button
// 2. "✦ Great! Now let's try saying a few words" with drifting clouds
// 3. Word practice ("sweet" with sound stretching) + billowing cloud banks & purple mic
// 4. "Well done!" celebration with Confetti particle explosion, radiant starburst & automatic redirection to Words / Sentences / Paragraphs screen

/// The four sequential stages of the Prolonged Speech interactive onboarding flow.
public enum ProlongedFlowStep: Int, CaseIterable {
    case intro = 1
    case encouragement = 2
    case practice = 3
    case wellDone = 4
}

/// Interactive 4-step cloud onboarding experience for Prolonged Speech.
/// Guides the user through an intro, a quick demo prompt (`"Ssssweet"`), live microphone recording
/// with forced-alignment verification, and a confetti celebration before entering difficulty selection.
public struct ProlongedSpeechIntroView: View {
    @Bindable public var state: AppState

    @State private var step: ProlongedFlowStep = .intro
    @State private var isListening: Bool = false
    @State private var pulseMic: Bool = false
    @State private var floatAnim: Bool = false
    @State private var confettiCounter: Int = 0
    @State private var wellDoneBurst: Bool = false
    @State private var speakTask: Task<Void, Never>? = nil
    @State private var recordingStartTask: Task<Void, Never>? = nil
    @State private var audioRecorder = SpeechAudioRecorder()
    @State private var spokenProgress: Double = 0.0
    @State private var alignmentFeedback: String? = nil
    @State private var isCheckingAlignment: Bool = false
    @State private var failedAttempts: Int = 0

    // Pure yellow palette for ConfettiSwiftUI celebration particles
    private let yellowConfettiColors: [Color] = [
        Color.yellow,
        Color(red: 255 / 255, green: 215 / 255, blue: 0 / 255),    // Bright Gold
        Color(red: 255 / 255, green: 238 / 255, blue: 88 / 255),   // Radiant Sunshine Yellow
        Color(red: 255 / 255, green: 249 / 255, blue: 196 / 255),  // Soft Pastel Yellow
        Color(red: 255 / 255, green: 179 / 255, blue: 0 / 255)     // Warm Amber Gold
    ]

    // Demonstration word: "Sweet" practiced with real forced alignment
    private let demoCanonicalWord = "Sweet"
    private let demoStretchedDisplay = "Ssssweet"

    public init(state: AppState) {
        self.state = state
    }

    public var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                // Midnight Sky Background (#0A0D1F)
                Color(red: 10 / 255, green: 13 / 255, blue: 31 / 255)
                    .ignoresSafeArea()

                // Twinkling Starfield & Motes Layer
                twinklingStarsLayer(w: w, h: h)
                    .allowsHitTesting(false)

                // Animated Clouds Layer with Edge-to-Edge Bleed & Lowered Bottom Cloud
                cloudsLayer(w: w, h: h)
                    .allowsHitTesting(false)

                // Subtle Yellow Confetti Effect using ConfettiSwiftUI (Step 4: Well done!)
                Color.clear
                    .frame(width: 1, height: 1)
                    .confettiCannon(
                        counter: $confettiCounter,
                        num: 26,
                        confettis: [
                            .shape(.circle),
                            .shape(.triangle),
                            .shape(.square)
                        ],
                        colors: yellowConfettiColors,
                        confettiSize: 7.5,
                        rainHeight: 480.0,
                        opacity: 0.85,
                        openingAngle: .degrees(0),
                        closingAngle: .degrees(360),
                        radius: 200.0
                    )
                    .position(x: w * 0.5, y: h * 0.44)
                    .allowsHitTesting(false)
                    .zIndex(10)

                // Foreground Content for Active Step
                VStack(spacing: 0) {
                    // Top Navigation Bar (Back button on all steps instead of cross icon)
                    topBar
                        .padding(.horizontal, 24)
                        .padding(.top, 14)

                    Spacer(minLength: 0)

                    // Step Content
                    Group {
                        switch step {
                        case .intro:
                            introContent(w: w, h: h)
                        case .encouragement:
                            encouragementContent(w: w, h: h)
                        case .practice:
                            practiceContent(w: w, h: h)
                        case .wellDone:
                            wellDoneContent(w: w, h: h)
                        }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))

                    Spacer(minLength: 0)
                }
                .zIndex(20)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) {
                floatAnim = true
            }
        }
        .onDisappear {
            speakTask?.cancel()
        }
    }

    // MARK: - Top Navigation Bar (Back button and glass close button)
    private var topBar: some View {
        HStack {
            if step != .wellDone {
                BackNavButton {
                    state.navigate(to: .homeDashboard, forward: false)
                }
            }
            Spacer()

            GlassCloseButton {
                redirectToDifficulty()
            }
            .accessibilityLabel("Skip Demo")
        }
    }

    // MARK: - Step 1: Intro Screen (Text near middle, cloud lowered & glass button)
    private func introContent(w: CGFloat, h: CGFloat) -> some View {
        VStack(spacing: 0) {
            Spacer()

            // Heading positioned near the middle of the screen
            VStack(spacing: 8) {
                Text("Let's start with")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                Text("Prolonged Speech")
                    .font(.system(size: 33, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .multilineTextAlignment(.center)
            .padding(.bottom, h * 0.12)

            Spacer()

            // CTA Button
            VStack(spacing: 16) {
                // Purple Glass Effect CTA Button
                GlassActionButton(title: "Begin") {
                    goToStep(.encouragement)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
    }

    // MARK: - Step 2: Encouragement Screen
    private func encouragementContent(w: CGFloat, h: CGFloat) -> some View {
        VStack(spacing: 16) {
            Spacer()
            TwinklingStarView(assetName: "Sparkle-2", size: 28, delay: 0.1, duration: 1.0)

            Text("Quick Demo")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("Let's see how stretching\nsounds works")
                .font(.system(size: 21, weight: .medium, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineSpacing(4)

            Text("We'll try with the word sweet")
                .font(.system(size: 15, weight: .regular, design: .rounded))
                .foregroundStyle(Color(red: 195 / 255, green: 185 / 255, blue: 230 / 255))
                .padding(.top, 4)

            Spacer()
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            goToStep(.practice)
        }
    }

    // MARK: - Step 3: Practice Word & Purple Microphone Screen (Real Forced Alignment Demo)
    /// Interactive demo step for `"Ssssweet"`.
    /// Highlights the stretched characters proportionally to `spokenProgress`, shows alignment feedback,
    /// and reveals a `"Skip Demo"` escape hatch after 4 failed attempts.
    private func practiceContent(w: CGFloat, h: CGFloat) -> some View {
        let prompt = demoStretchedDisplay
        let highlightedCount: Int = {
            guard !prompt.isEmpty else { return 0 }
            if spokenProgress > 0 {
                return min(prompt.count, max(1, Int(round(spokenProgress * Double(prompt.count)))))
            }
            return 1
        }()

        return VStack(spacing: 0) {
            Spacer()

            Text("Ease slowly into the start of the word")
                .font(.system(size: 14.5, weight: .medium, design: .rounded))
                .foregroundStyle(Color(red: 210 / 255, green: 205 / 255, blue: 240 / 255))
                .padding(.bottom, 24)

            VStack(spacing: 8) {
                Text(demoCanonicalWord)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)

                (
                    Text(String(prompt.prefix(highlightedCount)))
                        .foregroundStyle(StamerleeTheme.accentPurpleLight)
                    + Text(String(prompt.dropFirst(highlightedCount)))
                        .foregroundStyle(.white)
                )
                .font(.system(size: 50, weight: .bold, design: .rounded))
                .shadow(color: StamerleeTheme.primaryBlue.opacity(0.45), radius: 14)
                .animation(.linear(duration: 0.1), value: highlightedCount)
            }

            if isCheckingAlignment {
                HStack(spacing: 8) {
                    ProgressView()
                        .scaleEffect(0.85)
                        .tint(.white)
                    Text("Checking vowel stretch...")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .padding(.top, 14)
            } else if let alignmentFeedback {
                Text(alignmentFeedback)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.14))
                    .clipShape(Capsule())
                    .padding(.top, 14)
            }

            if failedAttempts >= 4, !isCheckingAlignment {
                Button {
                    withAnimation(.spring(response: 0.65, dampingFraction: 0.8)) {
                        goToStep(.wellDone)
                    }
                } label: {
                    Text("Skip Demo")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(StamerleeTheme.accentPurpleLight)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.1))
                        .clipShape(Capsule())
                }
                .padding(.top, 8)
            }

            Spacer()

            UniversalMicrophoneButton(isListening: isListening, disabled: isCheckingAlignment) {
                if isListening {
                    speakTask?.cancel()
                    stopDemoRecordingAndCheck()
                } else {
                    startDemoListening()
                }
            }

            Text(isCheckingAlignment ? "Checking your speech..." : (isListening ? "Listening... tap mic when done" : "Tap mic to speak"))
                .font(.system(size: 14, weight: .regular, design: .rounded))
                .foregroundStyle(Color(red: 195 / 255, green: 190 / 255, blue: 220 / 255))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
                .padding(.top, 16)
                .padding(.bottom, 48)
        }
        .onDisappear {
            speakTask?.cancel()
            recordingStartTask?.cancel()
            isListening = false
            _ = audioRecorder.stopRecording()
        }
    }

    // MARK: - Step 4: Well Done! Screen with Confetti & Direct Redirection
    private func wellDoneContent(w: CGFloat, h: CGFloat) -> some View {
        VStack(spacing: 0) {
            Spacer()

            // Visual layout matching shared screenshot: Starburst + Well done! + Accents
            ZStack {
                VStack(spacing: 12) {
                    // Celebration Sparkle Asset
                    assetImage("celebration")
                        .frame(width: 68, height: 62)
                        .scaleEffect(wellDoneBurst ? 1.0 : 0.3)
                        .opacity(wellDoneBurst ? 1.0 : 0.0)
                        .shadow(color: Color(red: 255 / 255, green: 215 / 255, blue: 100 / 255).opacity(0.6), radius: 12)

                    // Bold "Well done!" Headline
                    Text("Well done!")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)

                    Text("Let's start practicing")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(red: 195 / 255, green: 185 / 255, blue: 230 / 255))
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                }

                // Decorative Accent Motes & Stars from Screenshot
                // 1. Left yellow star
                assetImage("Sparkle")
                    .frame(width: 22, height: 22)
                    .offset(x: -w * 0.32, y: -8)

                // 2. Left cyan ring mote
                Circle()
                    .stroke(Color(red: 90 / 255, green: 210 / 255, blue: 255 / 255), lineWidth: 2)
                    .frame(width: 8, height: 8)
                    .offset(x: -w * 0.34, y: 24)

                // 3. Right cyan ring mote
                Circle()
                    .stroke(Color(red: 90 / 255, green: 210 / 255, blue: 255 / 255), lineWidth: 2)
                    .frame(width: 8, height: 8)
                    .offset(x: w * 0.33, y: -18)

                // 4. Right yellow star
                assetImage("Sparkle")
                    .frame(width: 20, height: 20)
                    .offset(x: w * 0.31, y: 16)

                // 5. Right cyan dot mote
                Circle()
                    .fill(Color(red: 120 / 255, green: 215 / 255, blue: 255 / 255))
                    .frame(width: 4.5, height: 4.5)
                    .offset(x: w * 0.26, y: 44)
            }

            Spacer()

            // Glass Action Button to proceed immediately (or auto-redirects after celebration)
            GlassActionButton(title: "Continue") {
                redirectToDifficulty()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            redirectToDifficulty()
        }
        .onAppear {
            confettiCounter += 1
            withAnimation(.spring(response: 0.6, dampingFraction: 0.7)) {
                wellDoneBurst = true
            }
        }
    }

    /// Marks the Prolonged Speech intro as seen and navigates to the difficulty selection screen.
    // Redirect to the "Words, Sentences, Paragraphs" screen
    private func redirectToDifficulty() {
        state.hasSeenProlongedSpeechIntro = true
        state.hasAttemptedProlongedEasy = true
        state.navigate(to: .prolongedSpeechDifficulty)
    }

    // MARK: - Animated Clouds Layer (Edge-to-Edge with Lowered Screen 1 Cloud)
    @ViewBuilder
    private func cloudsLayer(w: CGFloat, h: CGFloat) -> some View {
        ZStack {
            // 1. Top-Left Floating Cloud (Hugging left edge cleanly)
            assetImage(step == .encouragement ? "Drifting cloud" : "Cloud-2")
                .scaledToFit()
                .frame(width: step == .encouragement ? 150 : 140)
                .position(topLeftCloudPosition(w: w, h: h))
                .offset(y: floatAnim ? -4 : 4)
                .animation(.spring(response: 0.75, dampingFraction: 0.8), value: step)

            // 2. Top-Right Floating Cloud (Hugging right edge cleanly)
            assetImage("Cloud")
                .scaledToFit()
                .frame(width: 140)
                .position(topRightCloudPosition(w: w, h: h))
                .opacity(step == .encouragement ? 0.0 : 1.0)
                .offset(y: floatAnim ? 3 : -3)
                .animation(.spring(response: 0.75, dampingFraction: 0.8), value: step)

            // 3. Mid-Right Drifting Cloud (Offsets 18px transparent margin)
            assetImage("Drifting cloud-3")
                .scaledToFit()
                .frame(width: 115)
                .position(midRightCloudPosition(w: w, h: h))
                .opacity((step == .intro || step == .encouragement || step == .practice) ? 1.0 : 0.0)
                .offset(y: floatAnim ? -5 : 5)
                .animation(.spring(response: 0.75, dampingFraction: 0.8), value: step)

            // 4. Bottom-Left Drifting Cloud (Bleeds off left edge)
            assetImage("Drifting cloud-2")
                .scaledToFit()
                .frame(width: 142)
                .position(x: w * 0.10, y: step == .wellDone ? h * 0.88 : (step == .encouragement ? h * 0.90 : h * 1.25))
                .opacity((step == .intro || step == .practice) ? 0.0 : 1.0)
                .offset(y: floatAnim ? 4 : -4)
                .animation(.spring(response: 0.75, dampingFraction: 0.8), value: step)

            // 5. Cloud Landscape Bank
            assetImage("Cloud landscape")
                .scaledToFill()
                .frame(width: w * 1.08)
                .position(x: w * 0.5, y: h + 350)
                .opacity(0.0)
                .animation(.spring(response: 0.82, dampingFraction: 0.82), value: step)

            // 6. Bottom Billowing Cloud Bank 1 (Screen 1, Screen 3 & Screen 4: Hugs bottom-right edge)
            assetImage("Cloud bank")
                .scaledToFit()
                .frame(width: w * 0.70)
                .position(bottomBankRightPosition(w: w, h: h))
                .opacity((step == .intro || step == .practice || step == .wellDone) ? 1.0 : 0.0)
                .offset(y: floatAnim ? -3 : 3)
                .animation(.spring(response: 0.8, dampingFraction: 0.8), value: step)

            // 7. Bottom Billowing Cloud Bank 2 (Screen 1, Screen 3 & Screen 4: Hugs bottom-left edge)
            assetImage("Cloud bank-2")
                .scaledToFit()
                .frame(width: w * 0.66)
                .position(bottomBankLeftPosition(w: w, h: h))
                .opacity((step == .intro || step == .practice || step == .wellDone) ? 1.0 : 0.0)
                .offset(y: floatAnim ? 3 : -3)
                .animation(.spring(response: 0.8, dampingFraction: 0.8), value: step)
        }
        .allowsHitTesting(false)
    }

    // Dynamic Cloud Positions for each step
    private func topLeftCloudPosition(w: CGFloat, h: CGFloat) -> CGPoint {
        switch step {
        case .intro, .practice: return CGPoint(x: w * 0.06, y: h * 0.08)
        case .encouragement: return CGPoint(x: w * 0.06, y: h * 0.08)
        case .wellDone: return CGPoint(x: w * -0.06, y: h * 0.08)
        }
    }

    private func topRightCloudPosition(w: CGFloat, h: CGFloat) -> CGPoint {
        switch step {
        case .intro, .practice: return CGPoint(x: w * 0.94, y: h * 0.18)
        case .encouragement: return CGPoint(x: w * 1.15, y: h * 0.065)
        case .wellDone: return CGPoint(x: w * 1.06, y: h * 0.10)
        }
    }

    private func midRightCloudPosition(w: CGFloat, h: CGFloat) -> CGPoint {
        switch step {
        case .intro, .practice: return CGPoint(x: w * 1.08, y: h * 0.26)
        case .encouragement: return CGPoint(x: w * 0.96, y: h * 0.28)
        case .wellDone: return CGPoint(x: w * 1.25, y: h * 0.30)
        }
    }

    private func bottomBankLeftPosition(w: CGFloat, h: CGFloat) -> CGPoint {
        switch step {
        case .intro, .practice: return CGPoint(x: w * 0.20, y: h * 0.88)
        case .encouragement: return CGPoint(x: w * 0.1, y: h * 1.25)
        case .wellDone: return CGPoint(x: w * 0.05, y: h * 0.88)
        }
    }

    private func bottomBankRightPosition(w: CGFloat, h: CGFloat) -> CGPoint {
        switch step {
        case .intro, .practice: return CGPoint(x: w * 0.82, y: h * 0.86)
        case .encouragement: return CGPoint(x: w * 0.9, y: h * 1.25)
        case .wellDone: return CGPoint(x: w * 0.95, y: h * 0.86)
        }
    }

    // MARK: - Natural Twinkling Stars & Motes Layer
    @ViewBuilder
    private func twinklingStarsLayer(w: CGFloat, h: CGFloat) -> some View {
        ZStack {
            // Screen 1 Hero Twinkling Star (Matching shared photo position)
            TwinklingStarView(assetName: "Sparkle", size: 28, delay: 0.0, duration: 1.1)
                .position(x: w * 0.32, y: h * 0.07)

            if step != .intro && step != .wellDone {
                // Secondary Twinkling Sparkle (Upper right)
                TwinklingStarView(assetName: "Sparkle", size: 24, delay: 0.4, duration: 1.35)
                    .position(x: w * 0.74, y: h * 0.14)

                // Mid-left Mote
                TwinklingStarView(assetName: "Floating mote", size: 10, delay: 0.2, duration: 0.95)
                    .position(x: w * 0.18, y: h * 0.58)

                // Center-right Sparkle
                TwinklingStarView(assetName: "Sparkle-2", size: 26, delay: 0.6, duration: 1.2)
                    .position(x: w * 0.84, y: h * 0.62)

                // Lower-mid Mote
                TwinklingStarView(assetName: "Floating mote", size: 10, delay: 0.8, duration: 1.4)
                    .position(x: w * 0.35, y: h * 0.68)
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: - Asset Image Loader Helper
    @ViewBuilder
    private func assetImage(_ name: String) -> some View {
        if let uiImage = UIImage(named: name) ?? UIImage(contentsOfFile: Bundle.main.path(forResource: name, ofType: "png") ?? "") {
            Image(uiImage: uiImage)
                .resizable()
        } else {
            Image(name)
                .resizable()
        }
    }

    // MARK: - Step Helpers
    /// Transitions to `next` with a spring animation and fires confetti when reaching `.wellDone`.
    private func goToStep(_ next: ProlongedFlowStep) {
        withAnimation(.spring(response: 0.72, dampingFraction: 0.8)) {
            step = next
        }
        if next == .wellDone {
            confettiCounter += 1
        }
    }

    /// Starts microphone recording for the demo word and monitors RMS power every 100ms.
    /// Speech above `-38.0 dB` advances `spokenProgress`; once speech is detected, 8 consecutive
    /// silent ticks (~0.8s) automatically stop recording and trigger forced-alignment verification.
    private func startDemoListening() {
        guard !isCheckingAlignment, !isListening, step == .practice else { return }
        speakTask?.cancel()
        recordingStartTask?.cancel()
        spokenProgress = 0.0
        isListening = true
        pulseMic = true

        recordingStartTask = Task { @MainActor in
            do {
                _ = try await audioRecorder.startRecording()
                guard !Task.isCancelled, isListening, step == .practice else { return }
                speakTask = Task { @MainActor in
                    var hasDetectedSpeech = false
                    var silentTicks = 0

                    while !Task.isCancelled && isListening && step == .practice {
                        try? await Task.sleep(for: .milliseconds(100))
                        guard !Task.isCancelled, isListening, step == .practice else { return }

                        if let db = audioRecorder.averagePowerDecibels() {
                            if db > -38.0 {
                                // Active speech detected: reset silence counter and advance visual highlight.
                                hasDetectedSpeech = true
                                silentTicks = 0
                                spokenProgress = min(1.0, spokenProgress + 0.045)
                            } else if hasDetectedSpeech {
                                // Post-speech silence gating: auto-stop after ~0.8s (8 x 100ms).
                                silentTicks += 1
                                if silentTicks >= 8 {
                                    break
                                }
                            }
                        }
                    }

                    guard !Task.isCancelled, isListening, step == .practice else { return }
                    stopDemoRecordingAndCheck()
                }
            } catch {
                isListening = false
                pulseMic = false
                failedAttempts += 1
                alignmentFeedback = error.localizedDescription
            }
        }
    }

    /// Awaits any in-flight recorder startup, stops recording, and sends the WAV clip to
    /// `StutterDetectorClient().alignProlongedAudio` to verify initial-sound prolongation.
    @MainActor
    private func stopDemoRecordingAndCheck() {
        let pendingStart = recordingStartTask
        recordingStartTask = nil
        isListening = false
        pulseMic = false

        Task { @MainActor in
            // Ensure `startRecording()` finishes before calling `stopRecording()`.
            await pendingStart?.value
            guard let recordedURL = audioRecorder.stopRecording() else {
                return
            }
            isCheckingAlignment = true
            defer {
                try? FileManager.default.removeItem(at: recordedURL)
                isCheckingAlignment = false
            }

            do {
                let res = try await StutterDetectorClient().alignProlongedAudio(
                    fileURL: recordedURL,
                    targetText: demoCanonicalWord
                )
                spokenProgress = 0.0
                if res.isProlonged {
                    failedAttempts = 0
                    withAnimation(.spring(response: 0.65, dampingFraction: 0.8)) {
                        goToStep(.wellDone)
                    }
                } else {
                    failedAttempts += 1
                    alignmentFeedback = "\(res.feedback) (\(Int(res.maxVowelMs))ms start)"
                }
            } catch {
                failedAttempts += 1
                alignmentFeedback = "Alignment server offline — check stutter_api"
            }
        }
    }
}

// MARK: - Glass Action Button
/// Frosted translucent capsule/rounded CTA button using native `.glass` on iOS 26+
/// and a material + purple gradient fallback on earlier OS versions.
public struct GlassActionButton: View {
    public let title: String
    public let icon: String?
    public let action: () -> Void

    public init(title: String, icon: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.action = action
    }

    public var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                Button(action: action) { content }
                    .buttonStyle(.glass(.regular.tint(StamerleeTheme.primaryBlue).interactive()))
                    .buttonBorderShape(.capsule)
                    .frame(width: 356, height: 42)
            } else {
                Button(action: action) { content }
                    .buttonStyle(PopSpringButtonStyle(isEnabled: true))
                    .frame(width: 356, height: 42)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private var content: some View {
        HStack(spacing: 8) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 14.5, weight: .bold))
            }
            Text(title)
                .font(.system(size: 15.5, weight: .bold, design: .rounded))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .center)
        .frame(height: 42)
        .background {
            if #available(iOS 26.0, *) {
                Color.clear
            } else {
                ZStack {
                    // Ultra thin translucent material blur
                    RoundedRectangle(cornerRadius: 21, style: .continuous)
                        .fill(.ultraThinMaterial)

                    // Purple glass tint
                    RoundedRectangle(cornerRadius: 21, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 155 / 255, green: 125 / 255, blue: 255 / 255).opacity(0.88),
                                    StamerleeTheme.primaryBlueDark.opacity(0.92)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )

                    // Gloss shine highlight on top rim
                    RoundedRectangle(cornerRadius: 21, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.70),
                                    Color.white.opacity(0.20),
                                    StamerleeTheme.primaryBlue.opacity(0.40)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.2
                        )
                }
            }
        }
        .shadow(color: StamerleeTheme.primaryBlue.opacity(0.35), radius: 10, x: 0, y: 4)
    }
}

// MARK: - Natural Star Twinkle Component
/// Renders a star or mote asset that continuously pulses scale, opacity, and glow after an initial delay.
public struct TwinklingStarView: View {
    public let assetName: String
    public let size: CGFloat
    public let delay: Double
    public let duration: Double

    @State private var isTwinkling = false

    public init(assetName: String, size: CGFloat, delay: Double = 0.0, duration: Double = 1.0) {
        self.assetName = assetName
        self.size = size
        self.delay = delay
        self.duration = duration
    }

    public var body: some View {
        Group {
            if let uiImage = UIImage(named: assetName) ?? UIImage(contentsOfFile: Bundle.main.path(forResource: assetName, ofType: "png") ?? "") {
                Image(uiImage: uiImage)
                    .resizable()
            } else {
                Image(assetName)
                    .resizable()
            }
        }
        .scaledToFit()
        .frame(width: size, height: size)
        .scaleEffect(isTwinkling ? 1.18 : 0.75)
        .opacity(isTwinkling ? 1.0 : 0.36)
        .shadow(
            color: Color(red: 255 / 255, green: 225 / 255, blue: 120 / 255).opacity(isTwinkling ? 0.85 : 0.12),
            radius: isTwinkling ? 7 : 1
        )
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                withAnimation(
                    .easeInOut(duration: duration)
                    .repeatForever(autoreverses: true)
                ) {
                    isTwinkling = true
                }
            }
        }
    }
}
