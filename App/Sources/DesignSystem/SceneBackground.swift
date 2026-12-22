import SwiftUI
import AppKit
import DesignTokens

/// Full-window background of an immersive scene: a dark mesh of the scene's colours, slowly drifting light and
/// fine grain.
///
/// - macOS 15 and later draw a `MeshGradient`; macOS 14 layers linear and radial gradients of the same colours.
/// - The drifting light is a Core Animation layer (`DriftingSceneLight`), so an idle scene costs the app almost no
///   CPU. It holds still under Reduce Motion and while the window is inactive.
/// - Increase Contrast replaces the whole scene with its flat colour.
/// - Every layer only blends the scene's own colours, and grain is black only, so the scene is never lighter than its
///   lightest colour and text contrast measured against it still holds. Smooth mesh interpolation can overshoot those
///   colours slightly; every scene keeps a margin above 4.5:1 for secondary text (at least 6.2:1 on the scene and 5:1
///   on glass) to absorb that.
struct SceneBackground: View {
    let style: SceneStyle
    var drifts = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.legacyRendering) private var legacy

    var body: some View {
        ZStack {
            if contrast == .increased {
                style.flat
            } else {
                if legacy {
                    RadialSceneFallback(style: style)
                } else if #available(macOS 15, *) {
                    Rectangle().fill(MeshGradient(width: 3, height: 3, points: Self.points, colors: style.meshColors))
                } else {
                    RadialSceneFallback(style: style)
                }
                if drifts && !reduceMotion {
                    DriftingSceneLight(colors: [style.meshColors[1], style.meshColors[4]])
                }
                GrainOverlay()
            }
        }
        .animation(reduceMotion ? nil : Motion.sceneChange, value: style.key)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Mesh points, row by row. The centre sits a little high so the brightest light falls behind headlines.
    static let points: [SIMD2<Float>] = [
        [0, 0], [0.5, 0], [1, 0],
        [0, 0.5], [0.5, 0.45], [1, 0.5],
        [0, 1], [0.5, 1], [1, 1],
    ]
}

/// macOS 14 version of the scene: the mesh's left and right columns as vertical gradients, with the top and
/// centre colours as soft glows. Every layer only blends mesh colours, so it is never lighter than the mesh.
private struct RadialSceneFallback: View {
    let style: SceneStyle

    var body: some View {
        let colors = style.meshColors
        GeometryReader { geometry in
            let reach = max(geometry.size.width, geometry.size.height)
            ZStack {
                LinearGradient(colors: [colors[0], colors[3], colors[6]], startPoint: .top, endPoint: .bottom)
                LinearGradient(colors: [colors[2], colors[5], colors[8]], startPoint: .top, endPoint: .bottom)
                    .mask(LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing))
                RadialGradient(colors: [colors[1], colors[1].opacity(0)],
                               center: UnitPoint(x: 0.5, y: 0),
                               startRadius: 0, endRadius: reach * 0.6)
                RadialGradient(colors: [colors[4], colors[4].opacity(0)],
                               center: UnitPoint(x: 0.5, y: 0.45),
                               startRadius: 0, endRadius: reach * 0.45)
                RadialGradient(colors: [colors[7], colors[7].opacity(0)], center: .bottom, startRadius: 0, endRadius: reach * 0.5)
            }
        }
    }
}

/// Fine grain that keeps dark gradients from banding.
private struct GrainOverlay: View {
    var body: some View {
        if let image = Grain.tile {
            Image(decorative: image, scale: 2)
                .resizable(resizingMode: .tile)
        }
    }
}

@MainActor
private enum Grain {
    /// A 128×128 pixel tile of black specks at random opacity (up to 8%), from a fixed seed.
    static let tile: CGImage? = {
        let side = 128
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data else { return nil }
        let pixels = data.bindMemory(to: UInt8.self, capacity: side * side * 4)
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        for index in 0..<(side * side) {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let alpha = UInt8((seed >> 33) % 21)   // 0…20 of 255
            pixels[index * 4 + 3] = alpha          // premultiplied black: colour channels stay 0
        }
        return context.makeImage()
    }()
}

#Preview("Scenes") {
    LazyVGrid(columns: Array(repeating: GridItem(.fixed(220)), count: 3)) {
        ForEach(SceneKey.allCases, id: \.self) { key in
            Text(key.title).font(.sceneTitle)
                .frame(width: 220, height: 130)
                .immersiveScene(key)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }
    .padding()
}
