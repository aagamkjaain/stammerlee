import SwiftUI

// MARK: - Fluency Lap Intro & Countdown Experience

/// Steps in the Fluency Lap pre-practice flow: either an immediate 3-2-1 countdown
/// (for returning users) or an encouragement/prep card (for first-time users).
public enum FluencyLapFlowStep: Int, CaseIterable {
    case countdown = 0
    case encouragement = 1
}

/// Animated night-sky intro and countdown screen that precedes `FluencyLapPracticeView`.
/// Prefetches the initial word pool on appear and transitions into the 60-second challenge.
public struct FluencyLapIntroView: View {
    @Bindable public var state: AppState

    @State private var step: FluencyLapFlowStep
    @State private var countdownTask: Task<Void, Never>? = nil
    @State private var countdownValue = 3
    @State private var isCountdownNumberVisible = false
    @State private var floatAnim: Bool = false

    public init(state: AppState, startsWithCountdown: Bool = false) {
        self.state = state
        _step = State(initialValue: startsWithCountdown ? .countdown : .encouragement)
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

                // Animated Clouds Layer with Edge-to-Edge Bleed
                cloudsLayer(w: w, h: h)

                // Foreground Content for Active Step
                VStack(spacing: 0) {
                    if step != .countdown {
                        // Top Navigation Bar (Glass close button only, no back button)
                        topBar
                            .padding(.horizontal, 24)
                            .padding(.top, 14)
                    }

                    Spacer(minLength: 0)

                    // Step Content
                    Group {
                        switch step {
                        case .countdown:
                            countdownContent
                        case .encouragement:
                            encouragementContent(w: w, h: h)
                        }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))

                    Spacer(minLength: 0)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) {
                floatAnim = true
            }
            // Prefetch Fluency Lap words so the 60s session can start immediately.
            state.prefetchFluencyLapWords()
            if step == .countdown {
                startCountdown()
            }
        }
        .onDisappear {
            countdownTask?.cancel()
        }
    }

    // MARK: - Top Navigation Bar
    private var topBar: some View {
        HStack {
            Spacer()

            GlassCloseButton {
                redirectToFluencyLap()
            }
            .accessibilityLabel("Close")
        }
    }

    /// Displays the animated 3-2-1 countdown before the 60-second challenge begins.
    private var countdownContent: some View {
        VStack(spacing: 12) {
            Text("Starting in")
                .font(.system(size: 22, weight: .medium, design: .rounded))
                .foregroundStyle(Color(red: 194 / 255, green: 192 / 255, blue: 218 / 255))

            Text("\(countdownValue)")
                .font(.system(size: 96, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .scaleEffect(isCountdownNumberVisible ? 1 : 0.55)
                .opacity(isCountdownNumberVisible ? 1 : 0)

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
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Step 1: Encouragement & Prep Screen
    private func encouragementContent(w: CGFloat, h: CGFloat) -> some View {
        VStack(spacing: 16) {
            Spacer()

            TwinklingStarView(assetName: "Sparkle-2", size: 30, delay: 0.1, duration: 1.0)

            Text("Daily challenge")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("Speak as many words as you comfortably can\nwithin 60 seconds.")
                .font(.system(size: 19, weight: .medium, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineSpacing(4)

            Spacer()

            VStack {
                GlassActionButton(title: "Begin") {
                    redirectToFluencyLap()
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Animated Cloud System
    @ViewBuilder
    private func cloudsLayer(w: CGFloat, h: CGFloat) -> some View {
        ZStack {
            // Top-Left Drifting Cloud
            assetImage("Drifting cloud")
                .scaledToFit()
                .frame(width: 130)
                .position(x: w * 0.06, y: h * 0.08)
                .offset(y: floatAnim ? -4 : 4)

            // Top-Right Drifting Cloud
            assetImage("Cloud")
                .scaledToFit()
                .frame(width: 125)
                .position(x: w * 0.94, y: h * 0.16)
                .offset(y: floatAnim ? 3 : -3)

            // Mid-Right Drifting Cloud
            assetImage("Drifting cloud-3")
                .scaledToFit()
                .frame(width: 115)
                .position(x: w * 1.08, y: h * 0.26)
                .offset(y: floatAnim ? -5 : 5)

            // Bottom-Left Drifting Cloud
            assetImage("Drifting cloud-2")
                .scaledToFit()
                .frame(width: 140)
                .position(x: w * 0.10, y: h * 0.88)
                .offset(y: floatAnim ? 4 : -4)

            // Bottom Billowing Cloud Bank 1 (Right edge)
            assetImage("Cloud bank")
                .scaledToFit()
                .frame(width: w * 0.70)
                .position(x: w * 0.82, y: h * 0.86)
                .offset(y: floatAnim ? -3 : 3)

            // Bottom Billowing Cloud Bank 2 (Left edge)
            assetImage("Cloud bank-2")
                .scaledToFit()
                .frame(width: w * 0.66)
                .position(x: w * 0.20, y: h * 0.88)
                .offset(y: floatAnim ? 3 : -3)
        }
        .allowsHitTesting(false)
    }

    // MARK: - Natural Twinkling Stars & Motes Layer
    @ViewBuilder
    private func twinklingStarsLayer(w: CGFloat, h: CGFloat) -> some View {
        ZStack {
            TwinklingStarView(assetName: "Sparkle", size: 28, delay: 0.0, duration: 1.1)
                .position(x: w * 0.32, y: h * 0.07)

            TwinklingStarView(assetName: "Sparkle", size: 24, delay: 0.4, duration: 1.35)
                .position(x: w * 0.74, y: h * 0.14)

            TwinklingStarView(assetName: "Floating mote", size: 10, delay: 0.2, duration: 0.95)
                .position(x: w * 0.18, y: h * 0.58)

            TwinklingStarView(assetName: "Sparkle-2", size: 26, delay: 0.6, duration: 1.2)
                .position(x: w * 0.84, y: h * 0.62)

            TwinklingStarView(assetName: "Floating mote", size: 10, delay: 0.8, duration: 1.4)
                .position(x: w * 0.35, y: h * 0.68)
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

    // MARK: - Navigation & Countdown Flow
    /// Runs a 3-to-1 countdown (820ms spring-in + 180ms fade-out per beat) and navigates to practice.
    private func startCountdown() {
        countdownTask?.cancel()
        countdownTask = Task { @MainActor in
            for value in stride(from: 3, through: 1, by: -1) {
                countdownValue = value
                withAnimation(.spring(response: 0.42, dampingFraction: 0.56)) {
                    isCountdownNumberVisible = true
                }

                try? await Task.sleep(nanoseconds: 820_000_000)
                guard !Task.isCancelled else { return }

                withAnimation(.easeOut(duration: 0.18)) {
                    isCountdownNumberVisible = false
                }

                try? await Task.sleep(nanoseconds: 180_000_000)
                guard !Task.isCancelled else { return }
            }

            state.navigate(to: .fluencyLapPractice)
        }
    }

    /// Marks the intro as completed and navigates forward to `FluencyLapPracticeView`.
    private func redirectToFluencyLap() {
        state.hasCompletedFluencyLapIntro = true
        state.navigate(to: .fluencyLapPractice, forward: true)
    }
}

