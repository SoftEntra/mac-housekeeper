import SwiftUI

/// A generic laptop seen from the front, drawn in the scene's colours. Decorative, so hidden from VoiceOver.
struct LaptopIllustration: View {
    var width: CGFloat = 180
    var isScanning = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var screenWidth: CGFloat { width * 0.8 }
    private var screenHeight: CGFloat { width * 0.52 }
    private var deckHeight: CGFloat { width * 0.085 }
    private var lipHeight: CGFloat { width * 0.028 }

    var body: some View {
        VStack(spacing: 0) {
            screen
            deck
            lip
        }
        .frame(width: width)
        .compositingGroup()
        .shadow(color: .black.opacity(0.35), radius: width * 0.05, y: width * 0.04)
        .accessibilityHidden(true)
    }

    private var screen: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: width * 0.04, bottomLeadingRadius: width * 0.012,
                                           bottomTrailingRadius: width * 0.012, topTrailingRadius: width * 0.04, style: .continuous)
        return wallpaper
            .clipShape(RoundedRectangle(cornerRadius: width * 0.02, style: .continuous))
            .padding(width * 0.022)
            .background(shape.fill(Color(hex: 0x0B0A1E)))
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.75), Color(hex: 0x9A94E8).opacity(0.5)],
                                                       startPoint: .top, endPoint: .bottom), lineWidth: max(1, width / 150)))
            .frame(width: screenWidth, height: screenHeight)
    }

    private var wallpaper: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x1B2A9E), Color(hex: 0x120C48)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Wave(start: 0.42, end: 0.12, bend: 0.5)
                .fill(LinearGradient(colors: [Color(hex: 0x2F9BFF), Color(hex: 0x5B4DFF)], startPoint: .leading, endPoint: .trailing))
            Wave(start: 0.66, end: 0.36, bend: 0.42)
                .fill(LinearGradient(colors: [Color(hex: 0x5A3DF0), Color(hex: 0xB45CFF)], startPoint: .leading, endPoint: .trailing))
            Wave(start: 0.95, end: 0.6, bend: 0.36)
                .fill(LinearGradient(colors: [Color(hex: 0x8A3DF0), Color(hex: 0xFF6FA8)], startPoint: .leading, endPoint: .trailing))
            // A faint reflection across the glass.
            LinearGradient(stops: [.init(color: .white.opacity(0.2), location: 0), .init(color: .white.opacity(0.04), location: 0.38),
                                   .init(color: .clear, location: 0.381)], startPoint: .topLeading, endPoint: .bottomTrailing)
            if isScanning {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: width * 0.17, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.4), radius: 4, y: 1)
                    .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
            }
        }
    }

    private var deck: some View {
        ZStack {
            Trapezoid(topInset: (width - screenWidth) / 2)
                .fill(LinearGradient(colors: [Color(hex: 0x8C87CC), Color(hex: 0xD9D7FA)], startPoint: .top, endPoint: .bottom))
            Trapezoid(topInset: width * 0.05)
                .fill(Color(hex: 0x1A1740).opacity(0.85))
                .frame(width: width * 0.8, height: deckHeight * 0.44)
                .offset(y: -deckHeight * 0.17)
            Trapezoid(topInset: width * 0.008)
                .fill(Color(hex: 0xA5A1DE))
                .frame(width: width * 0.22, height: deckHeight * 0.24)
                .offset(y: deckHeight * 0.27)
        }
        .frame(width: width, height: deckHeight)
    }

    private var lip: some View {
        UnevenRoundedRectangle(bottomLeadingRadius: lipHeight, bottomTrailingRadius: lipHeight, style: .continuous)
            .fill(LinearGradient(colors: [Color(hex: 0xF1F0FF), Color(hex: 0x6F69B4)], startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .top) {
                UnevenRoundedRectangle(bottomLeadingRadius: lipHeight * 0.5, bottomTrailingRadius: lipHeight * 0.5, style: .continuous)
                    .fill(Color(hex: 0x6F69B4))
                    .frame(width: width * 0.15, height: lipHeight * 0.45)
            }
            .frame(width: width, height: lipHeight)
    }
}

/// The part of a rectangle below an S-shaped line. Heights are fractions from the top.
private struct Wave: Shape {
    let start: CGFloat
    let end: CGFloat
    let bend: CGFloat

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * start))
            path.addCurve(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * end),
                          control1: CGPoint(x: rect.minX + rect.width * 0.38, y: rect.minY + rect.height * (start - bend)),
                          control2: CGPoint(x: rect.minX + rect.width * 0.58, y: rect.minY + rect.height * (end + bend)))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

/// A rectangle whose top edge is shorter by `topInset` on each side.
private struct Trapezoid: Shape {
    let topInset: CGFloat

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX + topInset, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - topInset, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

#Preview("Laptop") {
    HStack(spacing: 40) {
        LaptopIllustration(width: 260)
        LaptopIllustration(width: 120, isScanning: true)
    }
    .padding(60)
    .immersiveScene(.smartCare)
}
