import SwiftUI
import CleanerKit

/// The main window's navigation: a floating glass panel listing the areas, History pinned below them and a status
/// card at the bottom (mockup 7 in docs/design/mockups). Collapsed, it becomes a narrow rail of icon tiles.
///
/// The rows share the panel's height (`SidebarLayout`), so a tall window gets larger rows instead of a gap.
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

    static let expandedWidth: CGFloat = 252
    /// Wide enough to hold the window's traffic lights, which sit over the top of the rail.
    static let collapsedWidth: CGFloat = 76

    private var selected: Area { (state.selection ?? .smartCare).area }
    private var order: [Area] { Area.sidebarAreas + [.history] }

    var body: some View {
        GeometryReader { geometry in
            content(SidebarLayout(height: geometry.size.height, collapsed: collapsed, rows: order.count))
        }
        .frame(width: collapsed ? Self.collapsedWidth : Self.expandedWidth)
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

    private func content(_ layout: SidebarLayout) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: layout.spacing) {
                ForEach(Area.sidebarAreas) { row($0, layout) }
            }
            Spacer(minLength: 0)
            Hairline().frame(height: SidebarLayout.separator)
            row(.history, layout)
            Group {
                if collapsed { StorageRing(size: 32) } else { SidebarStatusCard(showsLiveStats: layout.showsLiveStats) }
            }
            .frame(height: layout.footer)
            .padding(.top, SidebarLayout.footerGap)
        }
        .padding(.top, SidebarLayout.titleBand)
        .padding(.horizontal, collapsed ? 18 : 10)
        .padding(.bottom, SidebarLayout.bottom)
    }

    private func row(_ area: Area, _ layout: SidebarLayout) -> some View {
        SidebarRow(area: area, badge: state.badges[area], isSelected: area == selected, collapsed: collapsed, layout: layout,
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

// MARK: - Layout

/// Divides the panel's height between the rows and the footer. Everything fits at the window's minimum height of
/// 640 pt; extra height goes to the rows first, then to the space between them.
private struct SidebarLayout {
    /// Room for the window's traffic lights, which sit over the top of the panel.
    static let titleBand: CGFloat = 46
    static let bottom: CGFloat = 10
    static let footerGap: CGFloat = 10
    /// Height of the strip that holds the line above History.
    static let separator: CGFloat = 13
    static let liveStatsHeight: CGFloat = 38
    /// Height CPU and memory add to the status card, with the space above them.
    static let liveStats = liveStatsHeight + 10

    let rowHeight: CGFloat
    let spacing: CGFloat
    let footer: CGFloat
    let tile: CGFloat
    /// Whether the rows have room for the larger text sizes.
    let isRoomy: Bool
    /// Whether the status card also shows CPU and memory. They give way first when the window is short.
    let showsLiveStats: Bool

    init(height: CGFloat, collapsed: Bool, rows: Int) {
        let range: ClosedRange<CGFloat> = collapsed ? 38...56 : 46...72
        let gaps = CGFloat(rows - 2)
        let base: CGFloat = collapsed ? 32 : 120
        let free = height - Self.titleBand - Self.bottom - Self.footerGap - Self.separator - base
        showsLiveStats = !collapsed && free - Self.liveStats - gaps * 2 >= 56 * CGFloat(rows)
        footer = base + (showsLiveStats ? Self.liveStats : 0)
        let available = free - (showsLiveStats ? Self.liveStats : 0)
        let share = ((available - gaps * 2) / CGFloat(rows)).rounded(.down)
        rowHeight = min(max(share, range.lowerBound), range.upperBound)
        spacing = min(max(((available - rowHeight * CGFloat(rows)) / gaps).rounded(.down), 2), collapsed ? 18 : 10)
        tile = collapsed ? min((rowHeight * 0.68).rounded(), 34) : min((rowHeight * 0.6).rounded(), 38)
        isRoomy = rowHeight >= 55
    }
}

/// A line that fades out at both ends.
private struct Hairline: View {
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        LinearGradient(colors: [.white.opacity(0), .white.opacity(contrast == .increased ? 0.75 : 0.2), .white.opacity(0)],
                       startPoint: .leading, endPoint: .trailing)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

// MARK: - Row

private struct SidebarRow: View {
    let area: Area
    let badge: AreaBadge?
    let isSelected: Bool
    let collapsed: Bool
    let layout: SidebarLayout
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
            .frame(height: layout.rowHeight)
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
            AreaTile(area: area, size: layout.tile, isSelected: isSelected, isHovered: hover)
            // The badge sits on the title line so the subtitle keeps the row's full width.
            VStack(alignment: .leading, spacing: layout.isRoomy ? 2 : 1) {
                HStack(spacing: 0) {
                    Text(area.title)
                        .font(.system(size: layout.isRoomy ? 14 : 13, weight: .semibold))
                        .foregroundStyle(.scenePrimary)
                        .layoutPriority(1)
                    Spacer(minLength: 4)
                    if badge?.needsAttention == true { AttentionDot(onColour: isSelected) }
                    if let text = badge?.text { BadgeChip(text: text, isSelected: isSelected) }
                }
                Text(area.subtitle)
                    .font(.system(size: layout.isRoomy ? 12 : 11))
                    .foregroundStyle(supporting)
            }
            .lineLimit(1)
        }
        .padding(.horizontal, 10)
    }

    /// Full white on the coloured selection pill, where secondary text would fall below 4.5:1.
    private var supporting: SceneText { isSelected ? .scenePrimary : .sceneSecondary }

    private var compact: some View {
        AreaTile(area: area, size: layout.tile, isSelected: isSelected, isHovered: hover)
            .frame(width: 40)
            .overlay(alignment: .topTrailing) {
                if badge?.needsAttention == true || badge?.text != nil {
                    // In the rail a figure becomes a dot; the tooltip and VoiceOver still give the figure.
                    AttentionDot(muted: badge?.needsAttention != true, onColour: badge?.needsAttention == true).offset(x: -3, y: 4)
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

/// The area's icon tile. It glows in the area's colour, and turns white with a coloured glyph on the selected row, where
/// a coloured tile would disappear into the pill.
private struct AreaTile: View {
    let area: Area
    let size: CGFloat
    let isSelected: Bool
    let isHovered: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            if isSelected { selected } else { GlyphTile(symbol: area.symbol, palette: area.palette, size: size) }
        }
        .shadow(color: glow, radius: isHovered ? 9 : 6, y: 3)
        .scaleEffect(isHovered && !isSelected && !reduceMotion ? 1.06 : 1)
    }

    private var glow: Color {
        if reduceTransparency { return .clear }
        return isSelected ? .black.opacity(0.25) : area.palette.bottom.opacity(isHovered ? 0.8 : 0.5)
    }

    private var selected: some View {
        RoundedRectangle(cornerRadius: size * 0.235, style: .continuous)
            .fill(LinearGradient(colors: [.white, area.palette.top.blended(with: .white, fraction: 0.82)], startPoint: .top, endPoint: .bottom))
            .overlay {
                Image(systemName: area.symbol)
                    .resizable()
                    .scaledToFit()
                    .fontWeight(size < 30 ? .bold : .semibold)
                    .foregroundStyle(area.palette.bottom)
                    .frame(width: size * 0.62, height: size * 0.62)
            }
            .frame(width: size, height: size)
            .compositingGroup()
            .accessibilityHidden(true)
    }
}

/// A figure from the last checkup, in a small capsule. It darkens the selection pill instead of lightening it, so its
/// white text keeps 4.5:1.
private struct BadgeChip: View {
    let text: String
    let isSelected: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold).monospacedDigit())
            .foregroundStyle(.scenePrimary)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 6)
            .frame(height: 18)
            .background(isSelected ? Color.black.opacity(0.24) : .white.opacity(0.12), in: Capsule())
            .overlay { if contrast == .increased { Capsule().strokeBorder(.white.opacity(0.75)) } }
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
            // Light from the icon's corner. It fades out before the text, which needs the plain colour for contrast.
            .overlay(alignment: .leading) {
                if !increased {
                    RadialGradient(colors: [palette.top.opacity(0.9), palette.top.opacity(0)], center: .topLeading, startRadius: 0, endRadius: 56)
                        .clipShape(shape)
                }
            }
            .overlay(shape.strokeBorder(edge(increased), lineWidth: increased ? 1.5 : 1))
            .shadow(color: palette.bottom.opacity(increased || reduceTransparency ? 0 : 0.6), radius: 12, y: 4)
    }

    /// Lit from above, like the glass panels.
    private func edge(_ increased: Bool) -> LinearGradient {
        LinearGradient(colors: increased ? [.white, .white] : [.white.opacity(0.5), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom)
    }

    private var fill: LinearGradient {
        LinearGradient(colors: [palette.bottom, palette.bottom.blended(with: .black, fraction: 0.28)], startPoint: .leading, endPoint: .trailing)
    }
}

/// The rose "needs attention" dot. `muted` is the plain white dot the collapsed rail uses for a figure.
private struct AttentionDot: View {
    var muted = false
    /// On the selection pill or a tile, which can be rose too, the dot gets a white edge.
    var onColour = false
    @Environment(\.sceneStyle) private var scene

    var body: some View {
        Circle()
            .fill(muted ? Color.white.opacity(0.85) : Color(hex: 0xFF7FA0))
            .frame(width: 8, height: 8)
            .overlay(Circle().strokeBorder((scene?.solidPanel ?? .black).opacity(muted ? 0.9 : 0), lineWidth: 1.5).padding(-1.5))
            .overlay { if onColour { Circle().strokeBorder(.white, lineWidth: 1.5).padding(-1.5) } }
            .shadow(color: muted ? .clear : Color(hex: 0xFF5A8A), radius: 4)
            .accessibilityHidden(true)
    }
}

// MARK: - Status card

/// Startup disk, live CPU and memory, Full Disk Access and helper status, at the foot of the sidebar.
private struct SidebarStatusCard: View {
    let showsLiveStats: Bool
    @Environment(AppState.self) private var state
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let disk = VolumeInfo.startup {
                HStack(spacing: 9) {
                    StorageRing(size: 42, showsPercent: true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(disk.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        Text("\(short(disk.available)) free of \(short(disk.total))")
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(.sceneSecondary)
                            .lineLimit(1)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Startup disk")
                .accessibilityValue("\(ByteFormat.string(disk.available)) free of \(ByteFormat.string(disk.total))")
            }
            if showsLiveStats { LiveStats() }
            if state.hasFullDiskAccess {
                StatusLine(symbol: "lock.shield.fill", title: "Full Disk Access", value: "On", tone: .good)
            } else {
                Button { Permissions.open(.fullDiskAccess) } label: {
                    StatusLine(symbol: "lock.trianglebadge.exclamationmark.fill", title: "Full Disk Access", value: "Off", tone: .warning, disclosure: true)
                }
                .buttonStyle(.plain)
                .help("Some files can't be scanned without Full Disk Access. Opens System Settings.")
                .accessibilityHint("Opens System Settings")
            }
            StatusLine(symbol: "wrench.and.screwdriver.fill", title: "Helper", value: helperValue.text, tone: helperValue.tone)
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

    /// Whole gigabytes from 100 GB up, where decimals only make the line longer. The tooltip has the exact figures.
    private func short(_ bytes: Int64) -> String {
        let gigabyte: Int64 = 1_000_000_000
        return ByteFormat.string(bytes < 100 * gigabyte ? bytes : (bytes + gigabyte / 2) / gigabyte * gigabyte)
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

/// CPU and memory in use right now. A click opens the System Monitor.
private struct LiveStats: View {
    @Environment(AppState.self) private var state
    @Environment(\.appearsActive) private var appearsActive
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Its own sampler: CPU load is measured since the previous sample, so sharing one with the System Monitor would
    /// shorten both their intervals.
    @State private var monitor = SystemMonitor()
    @State private var snapshot: SystemSnapshot?
    @State private var hover = false

    var body: some View {
        Button { state.selection = .monitor } label: {
            HStack(spacing: 14) {
                meter("CPU", snapshot?.cpuTotal, isHigh: (snapshot?.cpuTotal ?? 0) > 0.9)
                meter("Memory", snapshot.map { Double($0.memoryUsed) / Double(max($0.memoryTotal, 1)) },
                      isHigh: snapshot.map { $0.memoryPressure != .normal } ?? false)
            }
            .padding(.horizontal, 8)
            .frame(height: SidebarLayout.liveStatsHeight)
            .background(.white.opacity(hover ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(reduceMotion ? nil : Motion.hover, value: hover)
        .help("Open System Monitor")
        .accessibilityHint("Opens System Monitor")
        .task(id: appearsActive) { await watch() }
    }

    /// Samples every 3 seconds, and every 15 while the window is in the background.
    private func watch() async {
        // CPU load needs two samples, so the first one only sets the starting point.
        _ = await monitor.sample(includeProcesses: false)
        try? await Task.sleep(for: .milliseconds(500))
        while !Task.isCancelled {
            let sample = await monitor.sample(includeProcesses: false)
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.5)) { snapshot = sample }
            try? await Task.sleep(for: .seconds(appearsActive ? 3 : 15))
        }
    }

    private func meter(_ title: String, _ fraction: Double?, isHigh: Bool) -> some View {
        let tint = isHigh ? Color.sceneNotice : .white
        return VStack(spacing: 5) {
            HStack(spacing: 4) {
                Text(title).foregroundStyle(.sceneSecondary)
                Spacer(minLength: 0)
                Text(fraction.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "–")
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(tint)
            }
            .font(.system(size: 11))
            .lineLimit(1)
            CapacityBar(fraction: fraction ?? 0, tint: tint, height: 4)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct StatusLine: View {
    enum Tone { case good, warning, neutral }

    let symbol: String
    let title: String
    let value: String
    let tone: Tone
    var disclosure = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 16)
                .padding(.trailing, 2)
                .accessibilityHidden(true)
            Text(title).foregroundStyle(.sceneSecondary)
            Spacer(minLength: 6)
            Text(value).fontWeight(.semibold).foregroundStyle(color)
            if disclosure {
                Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold)).foregroundStyle(color)
            }
        }
        .font(.system(size: 11))
        .frame(height: 16)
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

/// A small glowing ring showing how full the startup disk is, in the scene's accent (amber when space is low).
private struct StorageRing: View {
    var size: CGFloat
    /// Writes how full the disk is inside the ring, when it is large enough.
    var showsPercent = false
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
                    .stroke(LinearGradient(colors: [tint.blended(with: .white, fraction: 0.35), tint], startPoint: .trailing, endPoint: .leading),
                            style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: tint.opacity(0.5), radius: 4)
                if showsPercent {
                    Text(used, format: .percent.precision(.fractionLength(0)))
                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                        .foregroundStyle(.scenePrimary)
                        .minimumScaleFactor(0.8)
                        .padding(5)
                }
            }
            .padding(2)
            .frame(width: size, height: size)
            .help("\(disk.name): \(ByteFormat.string(disk.available)) free of \(ByteFormat.string(disk.total))")
            .accessibilityLabel("Startup disk")
            .accessibilityValue("\(Int((used * 100).rounded())) percent used")
        }
    }
}
