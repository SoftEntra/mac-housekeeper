import SwiftUI
import CleanerKit

/// The glass strip at the bottom of the Checkup home screen: free space, the last checkup and what it found.
struct CheckupStatusBar: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var totalFreed: Int64 = 0
    /// The storage bar fills from empty when the screen appears.
    @State private var isFilled = false

    var body: some View {
        HStack(spacing: 0) {
            if let disk = VolumeInfo.startup {
                storage(disk)
                divider
            }
            lastCheckup
            divider
            status
        }
        .padding(.vertical, 14)
        .fixedSize(horizontal: false, vertical: true)
        .glassPanel()
        .onAppear { withAnimation(.easeOut(duration: 0.9).delay(0.35)) { isFilled = true } }
        .task { totalFreed = HistoryStore.totalFreed() }
    }

    private var divider: some View {
        Rectangle().fill(.white.opacity(0.14)).frame(width: 1).accessibilityHidden(true)
    }

    // MARK: Cells

    private func storage(_ disk: VolumeInfo) -> some View {
        let used = Double(disk.used) / Double(max(disk.total, 1))
        return StatusCell(symbol: "internaldrive.fill", tint: .white, title: "Disk space",
                          value: "\(ByteFormat.string(disk.available)) free", detail: "of \(ByteFormat.string(disk.total))") {
            CapacityBar(fraction: isFilled || reduceMotion ? used : 0, tint: used > 0.9 ? Color.danger : .white, height: 5)
        }
        .help(disk.name)
    }

    private var lastCheckup: some View {
        StatusCell(symbol: "clock.arrow.circlepath", tint: .white, title: "Last checkup",
                   value: state.settings.lastSmartCare.map(\.relative) ?? "Not yet",
                   detail: totalFreed > 0 ? "\(ByteFormat.string(totalFreed)) cleaned so far" : "Nothing cleaned yet")
    }

    @ViewBuilder
    private var status: some View {
        switch state.checkupStatus {
        case .notChecked:
            // A scheduled background scan sets the last checkup's date without saving what it found.
            StatusCell(symbol: "questionmark.circle.fill", tint: .white, title: "Status",
                       value: state.settings.lastSmartCare == nil ? "Not checked yet" : "No results yet", detail: "Scan to see how your Mac is doing")
        case let .review(areas):
            StatusCell(symbol: "exclamationmark.circle.fill", tint: .sceneNotice, title: "Status", tintsValue: true,
                       value: "\(Plural.count(areas.count, "area")) to review",
                       detail: dated(areas.formatted(.list(type: .and))))
        case let .failed(areas):
            StatusCell(symbol: "exclamationmark.circle.fill", tint: .sceneNotice, title: "Status", tintsValue: true,
                       value: "Not fully checked", detail: dated("Couldn't check \(areas.formatted(.list(type: .and)))"))
        case .limitedAccess:
            StatusCell(symbol: "exclamationmark.circle.fill", tint: .sceneNotice, title: "Status", tintsValue: true,
                       value: "Not fully checked", detail: "Full Disk Access is off")
        case .good:
            StatusCell(symbol: "checkmark.circle.fill", tint: .sceneGood, title: "Status", tintsValue: true,
                       value: "All good", detail: dated("Nothing needs attention"))
        }
    }

    /// Adds the age of the findings when a scheduled scan has run since, because "Last checkup" then shows a newer date.
    private func dated(_ detail: String) -> String {
        guard let found = state.badges.date, let last = state.settings.lastSmartCare, last.timeIntervalSince(found) > 3600 else { return detail }
        return "\(detail) (\(found.relative))"
    }
}

private struct StatusCell<Accessory: View>: View {
    let symbol: String
    let tint: Color
    let title: String
    var tintsValue = false
    let value: String
    let detail: String
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 28)
                .padding(.top, 2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.sceneSecondary)
                Text(value).font(.headline).monospacedDigit().foregroundStyle(tintsValue ? tint : .white).lineLimit(1)
                Text(detail).font(.caption).foregroundStyle(.sceneSecondary).lineLimit(2)
                accessory
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(value), \(detail)")
    }
}

extension StatusCell where Accessory == EmptyView {
    init(symbol: String, tint: Color, title: String, tintsValue: Bool = false, value: String, detail: String) {
        self.init(symbol: symbol, tint: tint, title: title, tintsValue: tintsValue, value: value, detail: detail) { EmptyView() }
    }
}
