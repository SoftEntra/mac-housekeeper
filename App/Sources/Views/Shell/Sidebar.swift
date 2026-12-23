import SwiftUI
import CleanerKit

/// The main window's navigation: a floating glass panel listing the areas, History pinned below them and a status
/// card at the bottom (mockup 7 in docs/design/mockups). Collapsed, it becomes a narrow rail of icon tiles.
///
/// ↑ and ↓ move between areas once the sidebar has keyboard focus (Tab, or a click on it), like a system sidebar.
struct Sidebar: View {
    var collapsed: Bool
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var namespace
    @FocusState private var focused: Bool
    /// The focus ring is for keyboard users only: focus from a click, or the window's initial focus at launch,
    /// doesn't draw it.
    @State private var showsFocusRing = false

    static let expandedWidth: CGFloat = 236
    /// Wide enough to hold the window's traffic lights, which sit over the top of the rail.
    static let collapsedWidth: CGFloat = 76

    private var selected: Area { (state.selection ?? .smartCare).area }
    private var order: [Area] { Area.sidebarAreas + [.history] }

    var body: some View {
        VStack(spacing: collapsed ? 6 : 2) {
            ForEach(Area.sidebarAreas) { row($0) }
            Spacer(minLength: 12)
            row(.history)
            if collapsed {
                StorageRing(size: 30).padding(.top, 6).padding(.bottom, 2)
            } else {
                SidebarStatusCard().padding(.top, 8)
            }
        }
        // Room for the window's traffic lights, which sit over the top of the panel.
        .padding(.top, 46)
        .padding(.horizontal, collapsed ? 18 : 10)
        .padding(.bottom, 10)
        .frame(width: collapsed ? Self.collapsedWidth : Self.expandedWidth)
        .frame(maxHeight: .infinity)
        .glassPanel(radius: 18)
        .animation(reduceMotion ? nil : Motion.snappy, value: selected)
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onChange(of: focused) { _, isFocused in
            showsFocusRing = isFocused && NSApp.currentEvent?.type == .keyDown
        }
        .onMoveCommand { direction in
            switch direction {
            case .up: move(by: -1)
            case .down: move(by: 1)
            default: break
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Areas")
    }

    private func row(_ area: Area) -> some View {
        SidebarRow(area: area, badge: state.badges[area], isSelected: area == selected, collapsed: collapsed,
                   showsFocusRing: showsFocusRing && focused && area == selected, namespace: namespace) {
            showsFocusRing = false
            state.select(area)
        }
    }

    private func move(by delta: Int) {
        guard let index = order.firstIndex(of: selected) else { return }
        showsFocusRing = true
        state.select(order[min(max(index + delta, 0), order.count - 1)])
    }
}

// MARK: - Row

private struct SidebarRow: View {
    let area: Area
    let badge: AreaBadge?
    let isSelected: Bool
    let collapsed: Bool
    let showsFocusRing: Bool
    let namespace: Namespace.ID
    let action: () -> Void
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Group {
                if collapsed { compact } else { full }
            }
            .frame(height: collapsed ? 38 : 48)
            .background { background }
            .overlay {
                if showsFocusRing {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color(hex: 0xB4A6FF), lineWidth: 2)
                        .padding(-1)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .onHover { hover = $0 }
        .animation(reduceMotion ? nil : Motion.hover, value: hover)
        .help(collapsed ? [area.title, badge?.detail].compactMap { $0 }.joined(separator: ": ") : badge?.detail ?? "")
        .accessibilityLabel(area.title)
        .accessibilityValue(accessibilityValue)
        .accessibilityHint(area.subtitle)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var full: some View {
        HStack(spacing: 10) {
            GlyphTile(symbol: area.symbol, palette: area.palette, size: 28)
            // The badge sits on the title line so the subtitle keeps the row's full width.
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(area.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.scenePrimary)
                        .layoutPriority(1)
                    Spacer(minLength: 4)
                    if badge?.needsAttention == true { AttentionDot() }
                    if let text = badge?.text {
                        Text(text)
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .foregroundStyle(supporting)
                    }
                }
                Text(area.subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(supporting)
            }
            .lineLimit(1)
        }
        .padding(.horizontal, 10)
    }

    /// Full white on the coloured selection pill, where secondary text would fall below 4.5:1.
    private var supporting: SceneText { isSelected ? .scenePrimary : .sceneSecondary }

    private var compact: some View {
        GlyphTile(symbol: area.symbol, palette: area.palette, size: 26)
            .frame(width: 40)
            .overlay(alignment: .topTrailing) {
                if badge?.needsAttention == true || badge?.text != nil {
                    // In the rail a figure becomes a dot; the tooltip and VoiceOver still give the figure.
                    AttentionDot(muted: badge?.needsAttention != true).offset(x: -3, y: 4)
                }
            }
    }

    @ViewBuilder
    private var background: some View {
        if isSelected {
            SelectionPill(palette: area.palette).matchedGeometryEffect(id: "selection", in: namespace)
        } else if hover {
            RoundedRectangle(cornerRadius: 11, style: .continuous).fill(.white.opacity(0.07))
        }
    }

    private var accessibilityValue: String {
        var parts: [String] = []
        if let detail = badge?.detail ?? badge?.text { parts.append(detail) }
        if badge?.needsAttention == true { parts.append("Needs attention") }
        return parts.joined(separator: ", ")
    }
}

/// The pill behind the selected row, in the area's colour. White text keeps 4.5:1 on it because `palette.bottom` is
/// the contrast-tested end of the scene's accent. Increase Contrast draws a plain pill with solid edges instead.
private struct SelectionPill: View {
    let palette: TilePalette
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        let increased = contrast == .increased
        shape
            .fill(increased ? AnyShapeStyle(.white.opacity(0.2)) : AnyShapeStyle(fill))
            .overlay(shape.strokeBorder(.white.opacity(increased ? 1 : 0.22), lineWidth: increased ? 1.5 : 1))
            .shadow(color: palette.bottom.opacity(increased || reduceTransparency ? 0 : 0.45), radius: 8, y: 3)
    }

    private var fill: LinearGradient {
        LinearGradient(colors: [palette.bottom, palette.bottom.blended(with: .black, fraction: 0.28)], startPoint: .leading, endPoint: .trailing)
    }
}

/// The rose "needs attention" dot. `muted` is the plain white dot the collapsed rail uses for a figure.
private struct AttentionDot: View {
    var muted = false
    @Environment(\.sceneStyle) private var scene

    var body: some View {
        Circle()
            .fill(muted ? Color.white.opacity(0.85) : Color(hex: 0xFF7FA0))
            .frame(width: 8, height: 8)
            .overlay(Circle().strokeBorder((scene?.solidPanel ?? .black).opacity(muted ? 0.9 : 0), lineWidth: 1.5).padding(-1.5))
            .shadow(color: muted ? .clear : Color(hex: 0xFF5A8A), radius: 4)
            .accessibilityHidden(true)
    }
}

// MARK: - Status card

/// Startup disk, Full Disk Access and helper status, at the foot of the sidebar.
private struct SidebarStatusCard: View {
    @Environment(AppState.self) private var state
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let disk = VolumeInfo.startup {
                HStack(spacing: 10) {
                    StorageRing(size: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(disk.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                        Text("\(ByteFormat.string(disk.available)) free of \(ByteFormat.string(disk.total))")
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(.sceneSecondary)
                            .lineLimit(1)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Startup disk")
                .accessibilityValue("\(ByteFormat.string(disk.available)) free of \(ByteFormat.string(disk.total))")
            }
            if state.hasFullDiskAccess {
                StatusLine(title: "Full Disk Access", value: "On", tone: .good)
            } else {
                Button { Permissions.open(.fullDiskAccess) } label: {
                    StatusLine(title: "Full Disk Access", value: "Off", tone: .warning, disclosure: true)
                }
                .buttonStyle(.plain)
                .help("Some files can't be scanned without Full Disk Access. Opens System Settings.")
                .accessibilityHint("Opens System Settings")
            }
            StatusLine(title: "Helper", value: helperValue.text, tone: helperValue.tone)
                .help(state.helperStatus.title)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
            shape.fill(.white.opacity(0.06))
                .overlay(shape.strokeBorder(.white.opacity(contrast == .increased ? 0.75 : 0.1)))
        }
    }

    private var helperValue: (text: String, tone: StatusLine.Tone) {
        switch state.helperStatus {
        case .enabled: ("Installed", .good)
        case .requiresApproval: ("Needs approval", .warning)
        case .notRegistered: ("Not installed", .neutral)
        case .notFound: ("Unavailable", .neutral)
        }
    }
}

private struct StatusLine: View {
    enum Tone { case good, warning, neutral }

    let title: String
    let value: String
    let tone: Tone
    var disclosure = false

    var body: some View {
        HStack(spacing: 4) {
            Text(title).foregroundStyle(.sceneSecondary)
            Spacer(minLength: 6)
            Text(value).fontWeight(.semibold).foregroundStyle(color)
            if disclosure {
                Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold)).foregroundStyle(color)
            }
        }
        .font(.system(size: 11))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var color: AnyShapeStyle {
        switch tone {
        case .good: AnyShapeStyle(Color(hex: 0x7CF5C0))
        case .warning: AnyShapeStyle(Color(hex: 0xFFC982))
        case .neutral: AnyShapeStyle(.sceneSecondary)
        }
    }
}

/// A small ring showing how full the startup disk is, in the scene's accent (amber when space is low).
private struct StorageRing: View {
    var size: CGFloat
    @Environment(\.sceneStyle) private var scene

    var body: some View {
        if let disk = VolumeInfo.startup {
            let used = Double(disk.used) / Double(max(disk.total, 1))
            let low = Double(disk.available) / Double(max(disk.total, 1)) < 0.1
            let tint = low ? Color(hex: 0xFFC982) : (scene?.accentTop ?? .accentColor).blended(with: .white, fraction: 0.3)
            ZStack {
                Circle().stroke(.white.opacity(0.16), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: max(0.02, min(used, 1)))
                    .stroke(tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .padding(2)
            .frame(width: size, height: size)
            .help("\(disk.name): \(ByteFormat.string(disk.available)) free of \(ByteFormat.string(disk.total))")
            .accessibilityLabel("Startup disk")
            .accessibilityValue("\(Int((used * 100).rounded())) percent used")
        }
    }
}
