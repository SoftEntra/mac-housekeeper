import SwiftUI
import AppKit
import CleanerKit

// MARK: - Module identity

extension Module {
    /// The module's colour for washes, rings and shadows: the deep end of its icon gradient.
    var hue: Color { palette.bottom }

    /// Hand-tuned two-stop gradient for the module's icon tile, lighter at the top, in the style of System Settings.
    /// Neighbours in the sidebar get clearly different hues so the list scans at a glance.
    var palette: TilePalette {
        switch self {
        case .smartCare: TilePalette(0xA07CFF, 0x5A2FE6)
        case .junk: TilePalette(0xFFAB40, 0xFF6A00)
        case .security: TilePalette(0x4ADE6E, 0x12B03F)
        case .privacy: TilePalette(0x52AEFF, 0x0A6CFF)
        case .permissions: TilePalette(0x918BFF, 0x4B3BEA)
        case .monitor: TilePalette(0x35DCD2, 0x00A3A8)
        case .maintenance: TilePalette(0xAEB8C6, 0x5E6878)
        case .loginItems: TilePalette(0xFFCF3F, 0xFF9500)
        case .uninstaller: TilePalette(0xFF6E87, 0xF0244B)
        case .updater: TilePalette(0x3EE0AE, 0x00A878)
        case .extensions: TilePalette(0xC98CFF, 0x8B35F0)
        case .spaceLens: TilePalette(0x43D0FF, 0x0088D6)
        case .largeFiles: TilePalette(0xFFC35A, 0xE67E00)
        case .duplicates: TilePalette(0x8095FF, 0x3B4EEA)
        case .similarPhotos: TilePalette(0xFF85C2, 0xE62A85)
        case .cloud: TilePalette(0x6CCBFF, 0x1C82F5)
        case .history: TilePalette(0xA6ABB4, 0x5A606A)
        }
    }

    /// Solid glyph for the icon tile. Outline symbols read as thin and washed out on a coloured squircle,
    /// so tiles use filled variants (or a sturdier symbol where no filled one exists).
    var tileSymbol: String {
        switch self {
        case .smartCare: "sparkles"
        case .junk: "trash.fill"
        case .uninstaller: "xmark.bin.fill"
        case .updater: "arrow.triangle.2.circlepath"
        case .spaceLens: "circle.hexagongrid.fill"
        case .largeFiles: "archivebox.fill"
        case .duplicates: "doc.on.doc.fill"
        case .similarPhotos: "photo.on.rectangle.angled.fill"
        case .cloud: "icloud.fill"
        case .privacy: "hand.raised.fill"
        case .permissions: "lock.shield.fill"
        case .security: "checkmark.shield.fill"
        case .loginItems: "power"
        case .maintenance: "wrench.and.screwdriver.fill"
        case .extensions: "puzzlepiece.extension.fill"
        case .monitor: "waveform.path.ecg"
        case .history: "clock.arrow.circlepath"
        }
    }
}

/// Top and bottom colours of an icon tile's gradient.
struct TilePalette {
    let top: Color
    let bottom: Color

    init(_ top: UInt32, _ bottom: UInt32) {
        self.top = Color(hex: top)
        self.bottom = Color(hex: bottom)
    }

    /// Derives a gradient from a single tint: a lifted top and a slightly deepened bottom.
    init(tint: Color) {
        let base = NSColor(tint).usingColorSpace(.sRGB) ?? .systemBlue
        top = Color(nsColor: base.blended(withFraction: 0.28, of: .white) ?? base)
        bottom = Color(nsColor: base.blended(withFraction: 0.1, of: .black) ?? base)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}
