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
                if !state.hasFullDiskAccess { AccessNotice() }
                HStack(spacing: 24) {
                    FeatureCards()
                    HeroActionButton(title: "Scan Now", size: Metrics.scanButton, symbol: "magnifyingglass", isProminent: true, action: scan)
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
        }
    }

    private func top(headlineWidth: CGFloat, artworkWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            headline.frame(width: headlineWidth, alignment: .leading)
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
            Eyebrow("Checkup")
            Text("Give your Mac a \(Text("checkup").foregroundStyle(accent))").font(.display).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("One scan looks for junk, security risks, startup slowdowns, app problems and clutter.")
                .font(.title3).foregroundStyle(.sceneSecondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// What a checkup covers, as a grid of two by two cards.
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
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            GlyphTile(symbol: area.symbol, palette: area.palette, size: 38)
                .shadow(color: area.palette.bottom.opacity(0.5), radius: 8, y: 3)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.85)
                Text(detail).font(.callout).foregroundStyle(.sceneSecondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 68, maxHeight: 84, alignment: .leading)
        .glassPanel(radius: 16)
        .accessibilityElement(children: .combine)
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
