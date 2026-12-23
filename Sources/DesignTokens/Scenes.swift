/// The full-window backgrounds of the immersive design (docs/design/ui-redesign-plan.md, Phase 1).
/// One scene per area of the app, plus `success` for completed cleanups.
public enum SceneKey: String, CaseIterable, Sendable {
    case smartCare, cleanup, protection, performance, applications, myFiles, spaceLens, history, success
}

/// Colours of one scene. Scenes are dark-based: the area hue appears as glow, never as bright full-bleed
/// colour, so white text keeps its contrast everywhere on the scene (see `TextRole`).
public struct ScenePalette: Equatable, Sendable {
    /// 3×3 mesh, row by row from the top-left corner. The background only blends these colours (and darkens
    /// them with grain), so no pixel of it is lighter than the lightest of them.
    public let mesh: [RGB]
    /// Flat background used instead of the mesh under Increase Contrast.
    public let flat: RGB
    /// Top and bottom of the primary button's gradient.
    public let accentTop: RGB
    public let accentBottom: RGB
    /// Glow around the primary button and illustrations.
    public let glow: RGB
    /// Opaque panel colour used instead of glass under Reduce Transparency.
    public let solidPanel: RGB

    init(mesh: [UInt32], accent: (top: UInt32, bottom: UInt32), glow: UInt32, flat: UInt32, solidPanel: UInt32) {
        precondition(mesh.count == 9, "A scene mesh has 3×3 colours")
        self.mesh = mesh.map(RGB.init(hex:))
        self.flat = RGB(hex: flat)
        accentTop = RGB(hex: accent.top)
        accentBottom = RGB(hex: accent.bottom)
        self.glow = RGB(hex: glow)
        self.solidPanel = RGB(hex: solidPanel)
    }

    /// The lightest colour the background can show: text contrast is measured against it.
    public var lightest: RGB {
        mesh.max { $0.luminance < $1.luminance } ?? flat
    }

    /// The middle of the primary button's gradient, where its label sits.
    public var accentMiddle: RGB {
        RGB(red: (accentTop.red + accentBottom.red) / 2, green: (accentTop.green + accentBottom.green) / 2,
            blue: (accentTop.blue + accentBottom.blue) / 2)
    }

    public static func palette(for key: SceneKey) -> ScenePalette {
        switch key {
        case .smartCare:
            ScenePalette(mesh: [0x0F0B33, 0x23207A, 0x3A1C78, 0x0B1A52, 0x2A1B6E, 0x1A0F45, 0x070A24, 0x0C1440, 0x120A2E],
                         accent: (0x7E6BFF, 0x4B2FD6), glow: 0x8A6CFF, flat: 0x0E0B2C, solidPanel: 0x241C52)
        case .cleanup:
            ScenePalette(mesh: [0x042621, 0x054A3C, 0x0A3F4A, 0x053A2E, 0x084638, 0x06302C, 0x031915, 0x05271F, 0x041C1C],
                         accent: (0x2CC08A, 0x0B7F5A), glow: 0x2EE6A0, flat: 0x04201B, solidPanel: 0x0F3A31)
        case .protection:
            ScenePalette(mesh: [0x2A0718, 0x6A1434, 0x4A1048, 0x3A0A22, 0x5C1238, 0x2C0A30, 0x17040E, 0x240818, 0x1A0618],
                         accent: (0xF0567F, 0xB81F4C), glow: 0xFF5A8A, flat: 0x22061A, solidPanel: 0x45142C)
        case .performance:
            ScenePalette(mesh: [0x2A1204, 0x633006, 0x5A1E10, 0x3A1A06, 0x5A2A08, 0x331208, 0x170A03, 0x261005, 0x1C0A06],
                         accent: (0xF59A2A, 0xB24E06), glow: 0xFFA640, flat: 0x221006, solidPanel: 0x46240E)
        case .applications:
            ScenePalette(mesh: [0x061636, 0x0E3A86, 0x182C7A, 0x0A2458, 0x123E80, 0x0E1E5A, 0x040C22, 0x081838, 0x0A1230],
                         accent: (0x4C9BFF, 0x1A5FD8), glow: 0x55A8FF, flat: 0x07142E, solidPanel: 0x16305E)
        case .myFiles:
            ScenePalette(mesh: [0x03222C, 0x054552, 0x0A3A5C, 0x05323E, 0x064A56, 0x082E48, 0x021619, 0x042630, 0x05182A],
                         accent: (0x25B5C6, 0x087585), glow: 0x36E0F0, flat: 0x041E26, solidPanel: 0x0E3C46)
        case .spaceLens:
            ScenePalette(mesh: [0x120A36, 0x2C1A80, 0x0E3270, 0x1A1050, 0x30208A, 0x10265E, 0x0A0622, 0x140C3E, 0x081430],
                         accent: (0x8C7CFF, 0x5038E0), glow: 0x7A9CFF, flat: 0x110A30, solidPanel: 0x261C5C)
        case .history:
            ScenePalette(mesh: [0x10161F, 0x26344A, 0x1E2A40, 0x161E2A, 0x2A3850, 0x18202E, 0x0A0E14, 0x121822, 0x0E121A],
                         accent: (0x8A9BB8, 0x51627E), glow: 0x9AB0D0, flat: 0x10151D, solidPanel: 0x26303F)
        case .success:
            ScenePalette(mesh: [0x03261C, 0x054C34, 0x08404A, 0x04382A, 0x07432F, 0x063A36, 0x021A12, 0x042A1E, 0x03201C],
                         accent: (0x2CBF7E, 0x0B7A4B), glow: 0x3CF0A0, flat: 0x04221A, solidPanel: 0x0F3D2F)
        }
    }
}

/// The large scan button on the Checkup screen: blue to violet, dark enough at both ends for its white label.
public enum ScanButtonTokens {
    public static let leading = RGB(hex: 0x2478E8)
    public static let trailing = RGB(hex: 0x7A35E0)
    /// White light on the button's upper half, where the symbol sits.
    public static let highlight = 0.12
}

/// White text on a scene, at three levels of emphasis.
public enum TextRole: CaseIterable, Sendable {
    /// Headlines, figures and labels.
    case primary
    /// Descriptions and supporting text.
    case secondary
    /// Hints, placeholders and decoration. Never the only place important information appears.
    case tertiary

    public func opacity(increasedContrast: Bool) -> Double {
        switch self {
        case .primary: 1
        case .secondary: increasedContrast ? 0.86 : 0.74
        case .tertiary: increasedContrast ? 0.7 : 0.54
        }
    }

    /// The contrast each role must keep on every scene and on glass over it.
    public var minimumContrast: Double {
        switch self {
        case .primary: 7
        case .secondary: 4.5
        case .tertiary: 3
        }
    }
}

public enum GlassTokens {
    /// How much a glass panel lightens the scene behind it, as white at this opacity. Contrast on glass is
    /// checked against the lightest scene colour lifted by this much.
    public static let lift = 0.1
}
