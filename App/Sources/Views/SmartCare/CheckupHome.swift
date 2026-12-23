import SwiftUI
import CleanerKit

/// The Checkup screen before a scan: headline and illustration, what the scan covers, and the status bar.
struct CheckupHome: View {
    let scan: () -> Void
    @Environment(AppState.self) private var state

    var body: some View {
        DockedScroll {
            VStack(alignment: .leading, spacing: 26) {
                HStack(spacing: 24) {
                    headline.frame(maxWidth: 460, alignment: .leading)
                    Spacer(minLength: 0)
                    ViewThatFits(in: .horizontal) {
                        CheckupOrb(size: 300)
                        CheckupOrb(size: 230)
                    }
                }
                if !state.hasFullDiskAccess { AccessNotice() }
                FeatureCards()
            }
            .frame(maxWidth: 1000)
            .padding(.horizontal, 28).padding(.top, 8).padding(.bottom, 24)
        } dock: {
            VStack(spacing: 0) {
                ActionDock(center: {
                    HeroActionButton(title: "Scan", action: scan)
                    Label("Nothing is removed until you choose", systemImage: "lock.shield")
                        .font(.callout).foregroundStyle(.sceneSecondary)
                })
                CheckupStatusBar()
                    .frame(maxWidth: 1000)
                    .padding(.horizontal, 28).padding(.bottom, 24)
            }
        }
    }

    private var headline: some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow("Checkup")
            Text("Give your Mac a checkup").font(.display).fixedSize(horizontal: false, vertical: true)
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
                Text(title).font(.headline).lineLimit(1)
                Text(detail).font(.callout).foregroundStyle(.sceneSecondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 68, maxHeight: .infinity, alignment: .leading)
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
