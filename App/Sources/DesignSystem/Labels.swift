import SwiftUI

// MARK: - Labels

/// Label on the left, value right-aligned: for figures listed inside cards.
struct SpreadLabeledContentStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.label.foregroundStyle(.secondary)
            Spacer(minLength: 8)
            configuration.content.monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

/// Small rounded label used for section titles inside scroll views.
struct SectionTitle: View {
    let title: String
    var symbol: String?
    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).foregroundStyle(.secondary) }
            Text(title).font(.headline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityAddTraits(.isHeader)
    }
}

/// List section header with an optional symbol and a trailing figure (usually a size).
struct GroupHeader: View {
    let title: String
    var symbol: String?
    var detail: String?

    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).foregroundStyle(.secondary).imageScale(.medium) }
            Text(title)
            Spacer()
            if let detail { Text(detail).monospacedDigit().foregroundStyle(.secondary) }
        }
        .font(.subheadline.weight(.semibold))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Compact capsule tag for statuses such as "Admin", "Recommended" or "Orphaned".
struct Tag: View {
    let text: String
    var tint: Color = .secondary
    var symbol: String?

    var body: some View {
        HStack(spacing: 3) {
            if let symbol { Image(systemName: symbol).imageScale(.small) }
            Text(text)
        }
        .font(.caption.weight(.medium))
        .lineLimit(1)
        .padding(.horizontal, 7).padding(.vertical, 2)
        .foregroundStyle(tint)
        .background(tint.opacity(0.11), in: Capsule())
        .overlay(Capsule().strokeBorder(tint.opacity(0.2), lineWidth: 0.5))
        .fixedSize()
    }
}

/// Small summary tile: coloured glyph, caption, figure and an optional accessory below.
struct StatTile<Accessory: View>: View {
    let title: String
    let symbol: String
    let tint: Color
    let value: String
    var detail: String?
    @ViewBuilder var accessory: Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                GlyphTile(symbol: symbol, tint: tint, size: 22)
                Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            }
            Text(value).font(.figure).lineLimit(1).minimumScaleFactor(0.75)
                .contentTransition(.numericText())
            accessory
            if let detail { Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .panel()
        .accessibilityElement(children: .combine)
    }
}

extension StatTile where Accessory == EmptyView {
    init(title: String, symbol: String, tint: Color, value: String, detail: String? = nil) {
        self.init(title: title, symbol: symbol, tint: tint, value: value, detail: detail) { EmptyView() }
    }
}
