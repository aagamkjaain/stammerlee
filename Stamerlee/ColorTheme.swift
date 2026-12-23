import SwiftUI

// MARK: - App Color Theme
/// Curated color palette matching the Stamerlee design system.
public enum StamerleeTheme {
    /// Deep midnight background: #0B0C1E
    public static let backgroundDark = Color(red: 11 / 255, green: 12 / 255, blue: 30 / 255)
    
    /// Slightly lighter navy for cards or overlays
    public static let cardDark = Color(red: 19 / 255, green: 21 / 255, blue: 44 / 255)
    
    /// Light periwinkle / lavender sheet background: #ECEFF9
    public static let sheetBackground = Color(red: 236 / 255, green: 239 / 255, blue: 249 / 255)
    
    /// Pure white for cards and buttons
    public static let cardLight = Color.white
    
    /// Vibrant primary brand purple: #8b70f5
    public static let primaryPurple = Color(red: 139 / 255, green: 112 / 255, blue: 245 / 255)
    /// Darker shade of primary brand purple for pressed or high-contrast states.
    public static let primaryPurpleDark = Color(red: 118 / 255, green: 90 / 255, blue: 228 / 255)
    /// Deep purple surface used for TipKit walkthrough popovers.
    public static let tipPurpleDark = Color(red: 56 / 255, green: 42 / 255, blue: 108 / 255)
    
    /// Vibrant primary brand purple used for all primary action buttons, highlights, and interactive states: #8b70f5
    public static let primaryBlue = Color(red: 139 / 255, green: 112 / 255, blue: 245 / 255)
    
    /// Deep interactive purple for pressed states
    public static let primaryBlueDark = Color(red: 118 / 255, green: 90 / 255, blue: 228 / 255)
    
    /// Accent purple gradient for headline highlights
    public static let accentPurpleLight = Color(red: 192 / 255, green: 132 / 255, blue: 252 / 255)
    /// Mid-tone lavender accent for active underlines, icons, and avatar styles.
    public static let accentPurple = Color(red: 167 / 255, green: 139 / 255, blue: 250 / 255)
    
    /// Primary white text color for dark-mode surfaces.
    public static let textPrimaryDark = Color.white
    /// Muted cool-gray text color for secondary labels on dark surfaces.
    public static let textSecondaryDark = Color(red: 160 / 255, green: 168 / 255, blue: 188 / 255)
    
    /// High-contrast dark ink for primary text on light cards and sheets.
    public static let textPrimaryLight = Color(red: 22 / 255, green: 24 / 255, blue: 35 / 255)
    /// Muted slate text color for captions and subtitles on light cards and sheets.
    public static let textSecondaryLight = Color(red: 110 / 255, green: 115 / 255, blue: 132 / 255)
    
    /// Subtle border & separator colors for light and dark surfaces.
    public static let dividerLight = Color(red: 218 / 255, green: 222 / 255, blue: 235 / 255)
    public static let subtleBorder = Color.white.opacity(0.12)
    
    /// Illustration accent colors used in onboarding and empty-state artwork.
    public static let illustrationLilac = Color(red: 202 / 255, green: 206 / 255, blue: 244 / 255)
    public static let illustrationPurple = Color(red: 147 / 255, green: 140 / 255, blue: 220 / 255)
    public static let illustrationCardBg = Color(red: 24 / 255, green: 30 / 255, blue: 68 / 255)

    /// Profile card color shared with the homepage's light lavender cards.
    public static let profileCard = Color(red: 238 / 255, green: 240 / 255, blue: 250 / 255)
    /// Base navy gradient stop for the curved Profile header.
    public static let profileHeaderBase = Color(red: 13 / 255, green: 14 / 255, blue: 32 / 255)
    /// Highlight navy stop for the curved Profile header.
    public static let profileHeaderHighlight = Color(red: 29 / 255, green: 31 / 255, blue: 60 / 255)
    /// Deep backdrop behind the Profile header arc.
    public static let profileArcDark = Color(red: 7 / 255, green: 8 / 255, blue: 22 / 255)
    /// Default dark slate fill for the avatar silhouette when no photo is set.
    public static let profileAvatarDark = Color(red: 43 / 255, green: 45 / 255, blue: 66 / 255)
}

// MARK: - Color Hex Initializer Extension
extension Color {
    /// Creates an sRGB `Color` from a 3-, 6-, or 8-character hexadecimal string (with or without `#`).
    /// Falls back to transparent black when the string length is unsupported.
    init(hex: String) {
        // Strip non-alphanumeric prefixes such as "#" before scanning hex digits.
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            // Unsupported hex length yields fully transparent black.
            (a, r, g, b) = (1, 1, 1, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}
