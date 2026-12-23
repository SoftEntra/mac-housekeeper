import Foundation
import CleanerKit

/// What the sidebar shows next to an area: a figure from the last checkup and whether it needs attention.
struct AreaBadge: Codable, Equatable {
    var text: String?
    var needsAttention = false
    /// Read by VoiceOver and shown as the row's tooltip, e.g. "3 items worth a look".
    var detail: String?
}

/// The sidebar badges from the last checkup, saved so they survive a relaunch.
struct AreaBadges: Codable, Equatable {
    var date: Date?
    private var badges: [String: AreaBadge] = [:]
    /// Areas whose check failed or timed out, and areas with any finding. The sidebar marks only the main findings, so
    /// a badge alone can't tell whether an area is clear. Optional so that badges saved by earlier versions still load.
    private var failed: [String]?
    private var found: [String]?

    var failedAreas: [Area] { (failed ?? []).compactMap(Area.init(rawValue:)) }

    /// Areas with something to review, in sidebar order.
    var areasToReview: [Area] {
        Area.sidebarAreas.filter { area in
            found?.contains(area.rawValue) ?? false || badges[area.rawValue].map { $0.text != nil || $0.needsAttention } ?? false
        }
    }

    /// Drops an area's figure and finding after the user cleaned there. The attention dot stays until the next checkup.
    mutating func clearFigure(for area: Area) {
        badges[area.rawValue]?.text = nil
        badges[area.rawValue]?.detail = nil
        found?.removeAll { $0 == area.rawValue }
    }

    subscript(area: Area) -> AreaBadge? {
        get { badges[area.rawValue] }
        set { badges[area.rawValue] = newValue }
    }

    /// Derives the badges from a checkup. Only real findings get one, so a healthy Mac shows a quiet sidebar.
    init(results: [CheckResult], date: Date = Date()) {
        self.date = date
        for result in results {
            guard let lane = CheckupLane(checkID: result.checkID) else { continue }
            guard result.error == nil else {
                failed = (failed ?? []) + [lane.area.rawValue]
                continue
            }
            if result.hasFindings { found = (found ?? []) + [lane.area.rawValue] }
            switch lane {
            case .junk where result.reclaimableBytes > 0:
                let size = ByteFormat.string(result.reclaimableBytes)
                self[.cleanup] = AreaBadge(text: size, detail: "\(size) of safe junk")
            case .security where result.recommendations.contains { $0.severity >= .warning }:
                self[.protection] = AreaBadge(needsAttention: true, detail: result.headline)
            case .performance:
                let count = result.recommendations.reduce(0) { $0 + $1.count }
                if count > 0 {
                    self[.performance] = AreaBadge(text: "\(count)", detail: "\(Plural.count(count, "item")) worth a look")
                }
            case .apps:
                let updates = result.recommendations.filter { $0.module == .updater }.reduce(0) { $0 + $1.count }
                if updates > 0 {
                    let text = Plural.count(updates, "update")
                    self[.applications] = AreaBadge(text: text, detail: "\(text) available")
                }
            case .clutter:
                let bytes = result.recommendations.reduce(Int64(0)) { $0 + $1.bytes }
                if bytes > 0 {
                    let size = ByteFormat.string(bytes)
                    self[.myFiles] = AreaBadge(text: size, detail: "\(size) of large and duplicate files to review")
                }
            default:
                break
            }
        }
    }

    init() {}

    // MARK: Storage

    private static let key = "AreaBadges"

    static func load() -> AreaBadges {
        guard let data = UserDefaults.standard.data(forKey: key),
              let badges = try? JSONDecoder().decode(AreaBadges.self, from: data) else { return AreaBadges() }
        return badges
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}
