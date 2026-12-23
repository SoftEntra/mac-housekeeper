import Testing
@testable import DesignTokens

@Suite("Scene contrast")
struct SceneContrastTests {
    @Test("Contrast maths matches WCAG reference values")
    func reference() {
        #expect(abs(RGB.contrast(.white, .black) - 21) < 0.001)
        #expect(abs(RGB.contrast(.white, .white) - 1) < 0.001)
        // #767676 is the classic lightest grey that keeps 4.5:1 on white.
        #expect(RGB.contrast(.white, RGB(hex: 0x767676)) >= 4.5)
        #expect(RGB.contrast(.white, RGB(hex: 0x777777)) < 4.5)
    }

    @Test("White text keeps its contrast on every scene", arguments: SceneKey.allCases)
    func textOnScene(_ key: SceneKey) {
        let palette = ScenePalette.palette(for: key)
        for role in TextRole.allCases {
            for increased in [false, true] {
                let opacity = role.opacity(increasedContrast: increased)
                for background in palette.mesh + [palette.flat] {
                    let text = RGB.white.composited(over: background, opacity: opacity)
                    let ratio = RGB.contrast(text, background)
                    #expect(ratio >= role.minimumContrast, "\(key) \(role) on \(background): \(ratio)")
                }
            }
        }
    }

    @Test("White text keeps its contrast on glass over every scene", arguments: SceneKey.allCases)
    func textOnGlass(_ key: SceneKey) {
        let palette = ScenePalette.palette(for: key)
        let glass = RGB.white.composited(over: palette.lightest, opacity: GlassTokens.lift)
        for role in TextRole.allCases {
            let text = RGB.white.composited(over: glass, opacity: role.opacity(increasedContrast: false))
            let ratio = RGB.contrast(text, glass)
            #expect(ratio >= role.minimumContrast, "\(key) \(role) on glass: \(ratio)")
        }
        let solid = RGB.white.composited(over: palette.solidPanel, opacity: TextRole.secondary.opacity(increasedContrast: false))
        #expect(RGB.contrast(solid, palette.solidPanel) >= TextRole.secondary.minimumContrast)
    }

    /// The primary button's label is large (about 20 pt semibold), so 3:1 applies where it sits;
    /// the darker end must still pass the body-text level.
    @Test("The primary button label is readable", arguments: SceneKey.allCases)
    func buttonLabel(_ key: SceneKey) {
        let palette = ScenePalette.palette(for: key)
        #expect(RGB.contrast(.white, palette.accentMiddle) >= 3)
        #expect(RGB.contrast(.white, palette.accentBottom) >= 4.5)
    }

    /// The symbol and title need 3:1 as large graphics and text; the title sits below the highlight.
    @Test("The large scan button is readable at both ends", arguments: [ScanButtonTokens.leading, ScanButtonTokens.trailing])
    func scanButton(_ color: RGB) {
        #expect(RGB.contrast(.white, RGB.white.composited(over: color, opacity: ScanButtonTokens.highlight)) >= 3)
        #expect(RGB.contrast(.white, color) >= 4)
    }

    @Test("Every scene has a 3×3 mesh")
    func meshShape() {
        for key in SceneKey.allCases {
            #expect(ScenePalette.palette(for: key).mesh.count == 9)
        }
    }
}
