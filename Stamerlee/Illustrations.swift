import SwiftUI

// MARK: - Onboarding Step 1 Hero Image
/// Decorative hero illustration for Onboarding Step 1 (girl with headphones and mic badge,
/// loaded from asset catalog `OnboardingHero1`). Applies a gentle continuous breathing scale.
public struct OnboardingStepOneIllustration: View {
    /// Drives the continuous subtle breathing scale animation after appearance.
    @State private var floatBadge: Bool = false
    
    public init() {}
    
    public var body: some View {
        Image("OnboardingHero1")
            .resizable()
            .scaledToFit()
            .frame(maxHeight: 230)
            .shadow(color: Color.black.opacity(0.35), radius: 20, x: 0, y: 10)
            .scaleEffect(floatBadge ? 1.015 : 0.985)
            .animation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true), value: floatBadge)
            // Fixed outer frame prevents layout shifts during the breathing scale animation.
            .frame(height: 245)
            .accessibilityHidden(true)
            .onAppear {
                floatBadge = true
            }
    }
}

// MARK: - Onboarding Step 2 Hero Image
/// Decorative hero illustration for Onboarding Step 2 (coach video call card with speech bubble,
/// loaded from asset catalog `OnboardingHero2`). Applies a gentle vertical float.
public struct OnboardingStepTwoIllustration: View {
    /// Drives the continuous vertical bobbing animation after appearance.
    @State private var subtleFloat: Bool = false
    
    public init() {}
    
    public var body: some View {
        Image("OnboardingHero2")
            .resizable()
            .scaledToFit()
            .frame(maxHeight: 250)
            .shadow(color: Color.black.opacity(0.38), radius: 22, x: 0, y: 11)
            .offset(y: subtleFloat ? -4 : 4)
            .animation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true), value: subtleFloat)
            // Extra vertical headroom accommodates the ±4pt float without clipping.
            .frame(height: 265)
            .accessibilityHidden(true)
            .onAppear {
                subtleFloat = true
            }
    }
}
