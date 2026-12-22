import SwiftUI
import CleanerKit
import DesignTokens

/// The top-level areas of the redesigned navigation (decision D2 in docs/design/ui-redesign-plan.md).
/// Each area has its own scene and holds one or more tools; the sidebar lists areas and a tab strip switches tools.
enum Area: String, CaseIterable, Identifiable {
    case smartCare, cleanup, protection, performance, applications, myFiles, spaceLens, history

    var id: String { rawValue }

    var title: String {
        switch self {
        case .smartCare: "Checkup"
        case .cleanup: "Cleanup"
        case .protection: "Protection"
        case .performance: "Performance"
        case .applications: "Applications"
        case .myFiles: "My Files"
        case .spaceLens: "Storage Map"
        case .history: Module.history.title
        }
    }

    /// One short line under the title in the sidebar: what the area holds. Kept under about 22 characters so it
    /// fits beside a badge figure without truncating.
    var subtitle: String {
        switch self {
        case .smartCare: "Scan everything at once"
        case .cleanup: "Junk and cloud files"
        case .protection: "Security and privacy"
        case .performance: "Startup and upkeep"
        case .applications: "Remove and update apps"
        case .myFiles: "Large and duplicate files"
        case .spaceLens: "What fills your disk"
        case .history: "Undo past cleanups"
        }
    }

    /// Tools in the order their tabs appear.
    var tools: [Module] {
        switch self {
        case .smartCare: [.smartCare]
        case .cleanup: [.junk, .cloud]
        case .protection: [.security, .privacy, .permissions]
        case .performance: [.loginItems, .maintenance, .monitor]
        case .applications: [.uninstaller, .updater, .extensions]
        case .myFiles: [.largeFiles, .duplicates, .similarPhotos]
        case .spaceLens: [.spaceLens]
        case .history: [.history]
        }
    }

    var scene: SceneKey {
        switch self {
        case .smartCare: .smartCare
        case .cleanup: .cleanup
        case .protection: .protection
        case .performance: .performance
        case .applications: .applications
        case .myFiles: .myFiles
        case .spaceLens: .spaceLens
        case .history: .history
        }
    }

    /// Placeholder glyph for the area icon until the illustrated set (task A.3) exists.
    var symbol: String {
        switch self {
        case .smartCare: "sparkle"
        case .cleanup: "bubbles.and.sparkles.fill"
        case .protection: "checkmark.shield.fill"
        case .performance: "gauge.with.dots.needle.67percent"
        case .applications: "square.grid.2x2.fill"
        case .myFiles: "folder.fill"
        case .spaceLens: "chart.pie.fill"
        case .history: "clock.arrow.circlepath"
        }
    }

    /// The areas listed in the sidebar's main group, in order. History is pinned below them.
    static let sidebarAreas: [Area] = [.smartCare, .cleanup, .protection, .performance, .applications, .myFiles, .spaceLens]

    /// The tool an area opens when the user hasn't picked one yet.
    var defaultTool: Module { tools[0] }

    /// Icon tile colours, taken from the scene's accent so icon and scene always match.
    var palette: TilePalette {
        let scene = ScenePalette.palette(for: scene)
        return TilePalette(top: Color(rgb: scene.accentTop), bottom: Color(rgb: scene.accentBottom))
    }

    /// The area that holds each module. Built once from `tools`, so the two can never disagree.
    fileprivate static let byModule: [Module: Area] = {
        var map: [Module: Area] = [:]
        for area in Area.allCases {
            for tool in area.tools {
                assert(map[tool] == nil, "\(tool) is listed in two areas")
                map[tool] = area
            }
        }
        assert(Set(map.keys) == Set(Module.allCases), "Every module needs an area")
        return map
    }()
}

extension Module {
    var area: Area { Area.byModule[self] ?? .smartCare }
}

extension TilePalette {
    init(top: Color, bottom: Color) {
        self.top = top
        self.bottom = bottom
    }
}
