import SwiftUI

// MARK: - Design tokens

/// Shared design tokens so every screen uses the same rhythm, radii and motion.
enum Metrics {
    static let gutter: CGFloat = 20
    static let cardRadius: CGFloat = 14
    static let controlRadius: CGFloat = 10
    static let readableWidth: CGFloat = 500
    /// Corner radius of glass panels on immersive scenes.
    static let glassRadius: CGFloat = 18
    /// Diameter of the circular primary button on scan screens.
    static let heroButton: CGFloat = 104
    /// Diameter of the large scan button on the Checkup screen.
    static let scanButton: CGFloat = 144
}

enum Motion {
    /// Quick, critically damped motion for state changes (selection, hover, phase).
    static let snappy = Animation.spring(response: 0.32, dampingFraction: 0.86)
    static let hover = Animation.easeOut(duration: 0.14)
    static let phase = Animation.easeInOut(duration: 0.22)
    static let appear = Animation.spring(response: 0.5, dampingFraction: 0.8)
    /// A springy press for large buttons.
    static let press = Animation.spring(response: 0.24, dampingFraction: 0.6)
    /// Slow, continuous rise and fall for glows on idle hero controls.
    static let breathe = Animation.easeInOut(duration: 2.4).repeatForever(autoreverses: true)
    /// Figures counting up to a new total.
    static let count = Animation.easeOut(duration: 0.9)
    /// Colours of a scene changing when the user switches areas.
    static let sceneChange = Animation.easeInOut(duration: 0.45)
}
