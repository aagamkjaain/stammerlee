import SwiftUI

enum ProfileAvatarSlot {
    case home
    case profile
}

private struct ProfileAvatarFrameReporterKey: EnvironmentKey {
    static let defaultValue: ((ProfileAvatarSlot, CGRect) -> Void)? = nil
}

private struct HeaderNamespaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

extension EnvironmentValues {
    var profileAvatarFrameReporter: ((ProfileAvatarSlot, CGRect) -> Void)? {
        get { self[ProfileAvatarFrameReporterKey.self] }
        set { self[ProfileAvatarFrameReporterKey.self] = newValue }
    }

    public var headerNamespace: Namespace.ID? {
        get { self[HeaderNamespaceKey.self] }
        set { self[HeaderNamespaceKey.self] = newValue }
    }
}
 
// MARK: - Root Content View
/// Master container managing transitions across all onboarding, exploration, and practice screens.
public struct ContentView: View {
    @Namespace private var headerNamespace
    @State private var appState = AppState()
    @State private var homeAvatarFrame: CGRect = .zero
    @State private var profileAvatarFrame: CGRect = .zero
    @State private var avatarHeroFrame: CGRect = .zero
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
                case .dailyGoal:
                    DailyGoalView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .exploreActivities:
                    ExploreActivitiesView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .homeDashboard:
                    HomeDashboardView(state: appState)
                        .transition(
                            appState.isProfileTransition
                                ? .identity
                                : slideTransition(for: appState.navigationDirection)
                        )
                case .profile:
                    HomeDashboardView(state: appState)
                        .zIndex(1)
                        .transition(.identity)
                case .fluencyLapIntro:
                    FluencyLapIntroView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .fluencyLap:
                    FluencyLapView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .fluencyLapCountdown:
                    FluencyLapIntroView(state: appState, startsWithCountdown: true)
                        .transition(.opacity)
                case .fluencyLapPractice:
                    FluencyLapPracticeView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .prolongedSpeechIntro:
                    ProlongedSpeechIntroView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .prolongedSpeechDifficulty:
                    ProlongedSpeechDifficultyView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .prolongedPractice:
                    ProlongedPracticeView(state: appState)
                        .transition(.opacity)
                case .prolongedAnalysis:
                    ProlongedAnalysisView(state: appState)
                        .transition(.opacity)
                case .pictureDescriptionIntro:
                    PictureDescriptionIntroView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .pictureDescriptionDifficulty, .pictureDescriptionPractice:
                    PictureDescriptionEasyView(state: appState)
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
                case .narrationDifficulty, .narrationPractice:
                    NarrationPracticeView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .beatBuddyIntro:
                    BeatBuddyIntroView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .beatBuddyBPM:
                    BeatBuddyBPMView(state: appState)
                        .transition(slideTransition(for: appState.navigationDirection))
                case .beatBuddyPractice:
                    BeatBuddyPracticeView(state: appState)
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

            if appState.currentScreen == .profile {
                ProfileView(state: appState)
                    .zIndex(2)
                    .transition(.opacity)
            }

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

            guard isProfileAvatarTransition else {
                avatarHeroVisible = false
                appState.heroAvatarHiddenSlot = nil
                appState.isHeroAvatarTransitionActive = false
                return
            }

            let sourceSlot: ProfileAvatarSlot = oldScreen == .homeDashboard ? .home : .profile
            let sourceFrame = sourceSlot == .home ? homeAvatarFrame : profileAvatarFrame
            let destinationSlot: ProfileAvatarSlot = newScreen == .profile ? .profile : .home

            guard sourceFrame != .zero else { return }

            avatarHeroFrame = sourceFrame
            avatarHeroVisible = true

            animateAvatarHero(to: destinationSlot)
        }
    }

    private func animateAvatarHero(to destinationSlot: ProfileAvatarSlot) {
        let targetFrame = destinationSlot == .home ? homeAvatarFrame : profileAvatarFrame

        if targetFrame == .zero {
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
            appState.heroAvatarHiddenSlot = nil
            appState.isHeroAvatarTransitionActive = false
        }
    }
    
    // MARK: - Directional Slide Transition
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
