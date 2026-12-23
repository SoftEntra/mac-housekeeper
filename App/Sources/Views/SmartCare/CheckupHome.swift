import SwiftUI
import CleanerKit

/// The Checkup screen before a scan: headline and illustration, what the scan covers, and the status bar.
struct CheckupHome: View {
    let scan: () -> Void
    @Environment(AppState.self) private var state
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { geometry in
            screen(isShort: geometry.size.height < (state.hasFullDiskAccess ? 650 : 735))
        }
    }

    /// `isShort` uses the small artwork, so the scan button stays in view without scrolling.
    private func screen(isShort: Bool) -> some View {
        DockedScroll {
            VStack(alignment: .leading, spacing: 26) {
                ViewThatFits(in: .horizontal) {
                    if !isShort { top(headlineWidth: 420, artworkWidth: 408) }
                    top(headlineWidth: 366, artworkWidth: 270)
                }
                if !state.hasFullDiskAccess { AccessNotice().entrance(1) }
                HStack(spacing: 24) {
                    FeatureCards().entrance(1)
                    HeroActionButton(title: "Scan Now", size: Metrics.scanButton, symbol: "magnifyingglass", isProminent: true, action: scan)
                        .entrance(2)
                }
            }
            .frame(maxWidth: 1000)
            .padding(.horizontal, 28).padding(.top, 8).padding(.bottom, 24)
        } dock: {
            VStack(spacing: 12) {
                CheckupStatusBar().frame(maxWidth: 1000)
                Label("Nothing is removed until you choose", systemImage: "lock.shield")
                    .font(.callout).foregroundStyle(.sceneSecondary)
            }
            .padding(.horizontal, 28).padding(.bottom, 18)
            .entrance(3)
        }
    }

    private func top(headlineWidth: CGFloat, artworkWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            headline.frame(width: headlineWidth, alignment: .leading).entrance(0)
            Spacer(minLength: 16)
            LaptopScene(orbiting: CheckupLane.allCases.map(\.area))
                .frame(width: artworkWidth, height: artworkWidth * LaptopScene.orbitAspect)
                .accessibilityHidden(true)
        }
    }

    /// Blue to violet on the word "checkup"; plain white under Increase Contrast.
    private var accent: AnyShapeStyle {
        contrast == .increased
            ? AnyShapeStyle(.white)
            : AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x5CC4FF), Color(hex: 0xCFA0FF)], startPoint: .leading, endPoint: .trailing))
    }

    private var headline: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Give your Mac a \(Text("checkup").foregroundStyle(accent))").font(.display).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("One scan looks for junk, security risks, startup slowdowns, app problems and clutter.")
                .font(.title3).foregroundStyle(.sceneSecondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// What a checkup covers, as a grid of two by two cards. Each shows what the last checkup found there and opens the area.
private struct FeatureCards: View {
    var body: some View {
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            GridRow {
                FeatureCard(area: .cleanup, title: "Clear safe junk", detail: "Caches, logs and leftovers")
                FeatureCard(area: .protection, title: "Spot security risks", detail: "Adware and risky settings")
            }
            GridRow {
                FeatureCard(area: .performance, title: "Speed up startup", detail: "Login items and background apps")
                FeatureCard(area: .myFiles, title: "Manage storage", detail: "Large files and duplicates")
            }
        }
    }
}

private struct FeatureCard: View {
    let area: Area
    let title: String
    /// Shown until a checkup finds something.
    let detail: String
    @Environment(AppState.self) private var state

    private var finding: String? { state.badges[area]?.detail }

    var body: some View {
        Button { state.select(area) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.85)
                Text(finding ?? detail).font(.callout)
                    .foregroundStyle(finding == nil ? .sceneSecondary : .scenePrimary)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .buttonStyle(FeatureCardStyle(area: area))
        .accessibilityHint("Opens \(area.title)")
    }
}

/// A quiet, borderless card. On hover it lifts, takes on a little of the area's colour and shows a chevron.
private struct FeatureCardStyle: ButtonStyle {
    let area: Area

    func makeBody(configuration: Configuration) -> some View {
        CardBody(area: area, configuration: configuration)
    }

    private struct CardBody: View {
        let area: Area
        let configuration: ButtonStyleConfiguration
        @State private var hover = false
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.colorSchemeContrast) private var contrast

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
            HStack(spacing: 12) {
                GlyphTile(symbol: area.symbol, palette: area.palette, size: 38)
                    .shadow(color: area.palette.bottom.opacity(hover ? 0.9 : 0.4), radius: hover ? 11 : 7, y: 3)
                    .scaleEffect(hover && !reduceMotion ? 1.08 : 1)
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold)).foregroundStyle(.sceneSecondary)
                    .opacity(hover ? 1 : 0)
                    .offset(x: hover || reduceMotion ? 0 : -6)
                    .accessibilityHidden(true)
            }
            .padding(.leading, 14).padding(.trailing, 12).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 68, maxHeight: 84, alignment: .leading)
            .background {
                shape.fill(.white.opacity(configuration.isPressed ? 0.13 : hover ? 0.1 : 0.06))
                shape.fill(LinearGradient(colors: [area.palette.bottom.opacity(hover ? 0.4 : 0), area.palette.bottom.opacity(0)],
                                          startPoint: .leading, endPoint: .trailing))
            }
            .overlay {
                shape.strokeBorder(.white.opacity(contrast == .increased ? 0.75 : hover ? 0.2 : 0), lineWidth: contrast == .increased ? 1.5 : 1)
            }
            .contentShape(shape)
            .scaleEffect(reduceMotion ? 1 : configuration.isPressed ? 0.985 : hover ? 1.015 : 1)
            .onHover { hover = $0 }
            .animation(reduceMotion ? nil : Motion.snappy, value: hover)
            .animation(reduceMotion ? nil : Motion.press, value: configuration.isPressed)
        }
    }
}

private struct AccessNotice: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.lock.fill").font(.title3).foregroundStyle(Color.warning)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Full Disk Access is off").font(.headline)
                Text("Some places can't be checked without it.").font(.callout).foregroundStyle(.sceneSecondary)
            }
            Spacer(minLength: 8)
            Button("Turn On") { Permissions.open(.fullDiskAccess) }.buttonStyle(.glassPill)
                .accessibilityHint("Opens System Settings")
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .glassPanel(radius: 14, tint: Color.warning)
        .accessibilityElement(children: .contain)
    }
}
