import SwiftUI

/// Identifies which screen owns a reported profile avatar frame for hero transitions.
enum ProfileAvatarSlot {
    case home
    case profile
}

/// Environment key used by `HomeDashboardView` and `ProfileView` to report their avatar's global `CGRect`.
private struct ProfileAvatarFrameReporterKey: EnvironmentKey {
    static let defaultValue: ((ProfileAvatarSlot, CGRect) -> Void)? = nil
}

/// Environment key carrying a shared `Namespace.ID` for matched-geometry header transitions.
private struct HeaderNamespaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

extension EnvironmentValues {
    /// Callback invoked when the Home or Profile avatar updates its global layout frame.
    var profileAvatarFrameReporter: ((ProfileAvatarSlot, CGRect) -> Void)? {
        get { self[ProfileAvatarFrameReporterKey.self] }
        set { self[ProfileAvatarFrameReporterKey.self] = newValue }
    }

    /// Shared `Namespace.ID` for coordinating matched-geometry effects across root views.
    public var headerNamespace: Namespace.ID? {
        get { self[HeaderNamespaceKey.self] }
        set { self[HeaderNamespaceKey.self] = newValue }
    }
}
 
// MARK: - Root Content View
/// Master container managing transitions across all onboarding, exploration, and practice screens.
/// Keeps `HomeDashboardView` mounted beneath `ProfileView` and overlays a floating `ProfileAvatar`
/// during home ↔ profile transitions to create a seamless hero-avatar animation.
public struct ContentView: View {
    @Namespace private var headerNamespace
    @State private var appState = AppState()
    /// Global frame of the avatar in `HomeDashboardView`, updated via `profileAvatarFrameReporter`.
    @State private var homeAvatarFrame: CGRect = .zero
    /// Global frame of the avatar in `ProfileView`, updated via `profileAvatarFrameReporter`.
    @State private var profileAvatarFrame: CGRect = .zero
    /// Current animated frame of the floating hero avatar overlay.
    @State private var avatarHeroFrame: CGRect = .zero
    /// Controls visibility of the floating hero avatar overlay while the spring flight is active.
    @State private var avatarHeroVisible = false
    
    public init() {}
    
    public var body: some View {
        ZStack(alignment: .top) {
            // Active Screen with directional transition
            Group {
                switch appState.currentScreen {
                case .launch:
                    LaunchView(state: appState)
                        .transition(
                            .asymmetric(
                                insertion: .opacity,
                                removal: .opacity.combined(with: .scale(scale: 1.04))
                            )
                        )
                case .welcome:
                    WelcomeView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .login:
                    LoginView(state: appState, blurBackground: false)
                        .transition(
                            .asymmetric(
                                insertion: .opacity,
                                removal: slideTransition(for: appState.navigationDirection)
                            )
                        )
                case .nameInput:
                    OnboardingNameView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .onboarding1:
                    OnboardingStepOneView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .onboarding2:
                    OnboardingStepTwoView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .exploreActivities:
                    ExploreActivitiesView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .homeDashboard, .profile:
                    HomeDashboardView(state: appState)
                        .zIndex(1)
                        .transition(
                            appState.isProfileTransition
                                ? .identity
                                : slideTransition(for: appState.navigationDirection)
                        )
                case .fluencyLapIntro:
                    FluencyLapIntroView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .fluencyLapCountdown:
                    FluencyLapIntroView(state: appState, startsWithCountdown: true)
                        .transition(.opacity)
                case .fluencyLapPractice:
                    if appState.previousScreen == .fluencyLapCountdown {
                        FluencyLapPracticeView(state: appState)
                            .transition(slideTransition(for: appState.navigationDirection))
                    } else {
                        ExerciseWithCountdown {
                            FluencyLapPracticeView(state: appState)
                        }
                        .transition(slideTransition(for: appState.navigationDirection))
                    }
                case .prolongedSpeechIntro:
                    ProlongedSpeechIntroView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .prolongedSpeechDifficulty:
                    ProlongedSpeechDifficultyView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .prolongedPractice:
                    ExerciseWithCountdown {
                        ProlongedPracticeView(state: appState)
                    }
                    .transition(.opacity)
                case .prolongedAnalysis:
                    ProlongedAnalysisView(state: appState)
                        .transition(.opacity)
                case .pictureDescriptionIntro:
                    PictureDescriptionIntroView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .pictureDescriptionPractice:
                    ExerciseWithCountdown {
                        PictureDescriptionEasyView(state: appState)
                    }
                    .transition(slideTransition(for: appState.navigationDirection))
                case .dialSceneIntro:
                    DialSceneIntroView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .dialScene:
                    DialSceneView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .narrationIntro:
                    NarrationIntroView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .narrationPractice:
                    ExerciseWithCountdown {
                        NarrationPracticeView(state: appState)
                    }
                    .transition(slideTransition(for: appState.navigationDirection))
                case .beatBuddyIntro:
                    BeatBuddyIntroView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .beatBuddyBPM:
                    BeatBuddyBPMView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .beatBuddyPractice:
                    ExerciseWithCountdown {
                        BeatBuddyPracticeView(state: appState)
                    }
                    .transition(slideTransition(for: appState.navigationDirection))
                case .exerciseProgressDetail:
                    ExerciseProgressDetailView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                }
            }
            .animation(
                appState.isProfileTransition
                    ? .spring(response: 0.44, dampingFraction: 0.82)
                    : .spring(response: 0.45, dampingFraction: 0.88),
                value: appState.currentScreen
            )

            // Keep HomeDashboardView mounted beneath ProfileView so scroll and animation state survive transitions
            Group {
                if appState.currentScreen == .profile {
                    ProfileView(state: appState)
                        .transition(.opacity)
                }
            }
            .zIndex(2)
            .animation(.easeInOut(duration: 0.28), value: appState.currentScreen)

            // Non-interactive floating avatar overlay that flies between home and profile slots.
            if avatarHeroVisible, avatarHeroFrame != .zero {
                GeometryReader { proxy in
                    ProfileAvatar(
                        style: appState.profileAvatarStyle,
                        imageData: appState.profileAvatarData,
                        size: avatarHeroFrame.width
                    )
                    .frame(
                        width: avatarHeroFrame.width,
                        height: avatarHeroFrame.height
                    )
                    // Convert global coordinates into this GeometryReader's local coordinate space.
                    .position(
                        x: avatarHeroFrame.midX - proxy.frame(in: .global).minX,
                        y: avatarHeroFrame.midY - proxy.frame(in: .global).minY
                    )
                    .allowsHitTesting(false)
                }
                .zIndex(10)
            }
        }
        .environment(\.profileAvatarFrameReporter) { slot, frame in
            switch slot {
            case .home:
                homeAvatarFrame = frame
            case .profile:
                profileAvatarFrame = frame
            }
        }
        .environment(\.headerNamespace, headerNamespace)
        .preferredColorScheme(.dark)
        .onChange(of: appState.currentScreen) { oldScreen, newScreen in
            guard oldScreen != newScreen else { return }

            let isProfileAvatarTransition = (oldScreen == .homeDashboard && newScreen == .profile) ||
                (oldScreen == .profile && newScreen == .homeDashboard)

            // Cancel any active hero overlay when navigating to or from any other screen.
            guard isProfileAvatarTransition else {
                avatarHeroVisible = false
                appState.isHeroAvatarTransitionActive = false
                return
            }

            let sourceSlot: ProfileAvatarSlot = oldScreen == .homeDashboard ? .home : .profile
            let sourceFrame = sourceSlot == .home ? homeAvatarFrame : profileAvatarFrame
            let destinationSlot: ProfileAvatarSlot = newScreen == .profile ? .profile : .home

            // Skip the hero flight if the source avatar hasn't reported a valid layout frame yet.
            guard sourceFrame != .zero else {
                avatarHeroVisible = false
                appState.isHeroAvatarTransitionActive = false
                return
            }

            avatarHeroFrame = sourceFrame
            avatarHeroVisible = true

            animateAvatarHero(to: destinationSlot)
        }
    }

    // MARK: - Hero Avatar Transition
    /// Animates the shared profile avatar smoothly between the Home Dashboard and Profile header slots.
    /// Polls on the next frame (~16ms) if the destination view hasn't reported its target frame yet.
    private func animateAvatarHero(to destinationSlot: ProfileAvatarSlot) {
        let targetFrame = destinationSlot == .home ? homeAvatarFrame : profileAvatarFrame

        if targetFrame == .zero {
            // Wait one display frame for the newly mounted destination view to report its avatar frame.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.016) {
                animateAvatarHero(to: destinationSlot)
            }
            return
        }

        withAnimation(
            .spring(response: 0.52, dampingFraction: 0.82),
            completionCriteria: .logicallyComplete
        ) {
            avatarHeroFrame = targetFrame
        } completion: {
            avatarHeroVisible = false
            appState.isHeroAvatarTransitionActive = false
        }
    }
    
    // MARK: - Directional Slide Transition
    /// Builds an asymmetric horizontal slide+fade transition aligned with forward (`.trailing`) or back (`.leading`) navigation.
    private func slideTransition(for edge: Edge) -> AnyTransition {
        let oppositeEdge: Edge = (edge == .trailing ? .leading : .trailing)
        return .asymmetric(
            insertion: .move(edge: edge)
                .combined(with: .opacity),
            removal: .move(edge: oppositeEdge)
                .combined(with: .opacity)
        )
    }
}

#Preview {
    ContentView()
}
