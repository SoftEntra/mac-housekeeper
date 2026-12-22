import SwiftUI
import CleanerKit

// MARK: - Icons and artwork

struct ModuleIcon: View {
    let module: Module
    var size: CGFloat = 22

    var body: some View {
        GlyphTile(symbol: module.tileSymbol, palette: module.palette, size: size)
    }
}

/// A gradient squircle holding a white glyph, in the style of System Settings: light from above,
/// a fine bevelled edge and a soft contact shadow, with the glyph fitted to a fixed optical box.
struct GlyphTile: View {
    let symbol: String
    let palette: TilePalette
    var size: CGFloat = 26

    init(symbol: String, tint: Color, size: CGFloat = 26) {
        self.init(symbol: symbol, palette: TilePalette(tint: tint), size: size)
    }

    init(symbol: String, palette: TilePalette, size: CGFloat = 26) {
        self.symbol = symbol
        self.palette = palette
        self.size = size
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.235, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: [palette.top, palette.bottom], startPoint: .top, endPoint: .bottom))
            // Soft light from above rather than a hard gloss band.
            shape.fill(RadialGradient(colors: [.white.opacity(0.22), .white.opacity(0)], center: UnitPoint(x: 0.5, y: -0.1),
                                      startRadius: 0, endRadius: size * 0.9))
            Image(systemName: symbol)
                .resizable()
                .scaledToFit()
                .fontWeight(size < 30 ? .bold : .semibold)
                .foregroundStyle(.white)
                .frame(width: size * 0.62, height: size * 0.62)
                .shadow(color: .black.opacity(0.22), radius: size * 0.02, y: size * 0.025)
            // Bevel: a bright top edge fading to a faint dark bottom edge.
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.08), .black.opacity(0.14)],
                                              startPoint: .top, endPoint: .bottom), lineWidth: max(0.5, size / 44))
        }
        .frame(width: size, height: size)
        .compositingGroup()
        .shadow(color: .black.opacity(0.14), radius: size * 0.03, y: size * 0.03)
        .accessibilityHidden(true)
    }
}

/// A static vector illustration. The display and the smaller module icons share a palette.
struct ModuleArtwork: View {
    let module: Module

    var body: some View {
        Group {
            if module == .smartCare {
                desktop
            } else {
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [module.hue.opacity(0.2), module.hue.opacity(0)], center: .center,
                                             startRadius: 30, endRadius: 82))
                        .frame(width: 164, height: 164)
                    Circle().strokeBorder(module.hue.opacity(0.16)).frame(width: 140, height: 140)
                    Circle().strokeBorder(module.hue.opacity(0.12), style: StrokeStyle(lineWidth: 1, dash: [2, 5]))
                        .frame(width: 114, height: 114)
                    ModuleIcon(module: module, size: 80)
                        .shadow(color: module.hue.opacity(0.3), radius: 12, y: 7)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private var desktop: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5)
                .fill(LinearGradient(colors: [.gray, .white, .gray], startPoint: .top, endPoint: .bottom))
                .frame(width: 52, height: 32).offset(y: 66)
            Capsule().fill(.linearGradient(colors: [.white, .gray], startPoint: .top, endPoint: .bottom))
                .frame(width: 82, height: 5).offset(y: 81)
            ZStack {
                LinearGradient(colors: [.cyan, .blue, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing)
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 72))
                    path.addCurve(to: CGPoint(x: 228, y: 34), control1: CGPoint(x: 108, y: 166), control2: CGPoint(x: 125, y: 10))
                    path.addLine(to: CGPoint(x: 228, y: 144))
                    path.addLine(to: CGPoint(x: 0, y: 144))
                    path.closeSubpath()
                }.fill(.linearGradient(colors: [.indigo, .purple], startPoint: .leading, endPoint: .trailing))
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 118))
                    path.addCurve(to: CGPoint(x: 228, y: 84), control1: CGPoint(x: 86, y: 26), control2: CGPoint(x: 151, y: 176))
                    path.addLine(to: CGPoint(x: 228, y: 144))
                    path.addLine(to: CGPoint(x: 0, y: 144))
                    path.closeSubpath()
                }.fill(.linearGradient(colors: [.cyan, .blue], startPoint: .leading, endPoint: .trailing))
                Image(systemName: "sparkles").font(.system(size: 62, weight: .medium))
                    .foregroundStyle(.white).shadow(color: .indigo.opacity(0.45), radius: 5, y: 3)
            }
            .frame(width: 228, height: 144)
            .clipShape(RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(.black.opacity(0.82), lineWidth: 6))
            .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(.white.opacity(0.65), lineWidth: 1))
            .offset(y: -11)
            Image(systemName: "sparkle").font(.title).foregroundStyle(.cyan).offset(x: -137, y: -39)
            Image(systemName: "sparkle").font(.largeTitle).foregroundStyle(.indigo).offset(x: 130, y: 24)
        }
        .frame(width: 308, height: 176)
        .shadow(color: .indigo.opacity(0.18), radius: 14, y: 9)
    }
}
