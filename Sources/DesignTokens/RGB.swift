import Foundation

/// An sRGB colour with components from 0 to 1. Design tokens are stored as plain values so they can be
/// unit-tested (contrast, luminance) without a UI framework.
public struct RGB: Equatable, Hashable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// A colour from a 24-bit hex value such as `0x0A6CFF`.
    public init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    public static let white = RGB(red: 1, green: 1, blue: 1)
    public static let black = RGB(red: 0, green: 0, blue: 0)

    /// Relative luminance as defined by WCAG 2.
    public var luminance: Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.040_45 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// This colour drawn at `opacity` over `background`, composited in sRGB as the window server does.
    public func composited(over background: RGB, opacity: Double) -> RGB {
        let alpha = min(max(opacity, 0), 1)
        return RGB(red: red * alpha + background.red * (1 - alpha),
                   green: green * alpha + background.green * (1 - alpha),
                   blue: blue * alpha + background.blue * (1 - alpha))
    }

    /// WCAG 2 contrast ratio between two opaque colours, from 1 to 21.
    public static func contrast(_ first: RGB, _ second: RGB) -> Double {
        let lighter = max(first.luminance, second.luminance)
        let darker = min(first.luminance, second.luminance)
        return (lighter + 0.05) / (darker + 0.05)
    }
}
