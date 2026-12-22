import SwiftUI
import CleanerKit

struct OnboardingView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = 0
    @State private var forward = true
    private let steps = 3

    var body: some View {
        VStack(spacing: 0) {
            CenteredScroll {
                Group {
                    switch step {
                    case 0: welcome
                    case 1: fullDiskAccess
                    default: helper
                    }
                }
                .padding(.horizontal, 40).padding(.top, 30)
            }
            .id(step)
            .transition(reduceMotion ? .opacity : .asymmetric(
                insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
            footer
        }
        .frame(width: 600, height: 500)
        .clipped()
        .background(IntroBackdrop(hue: step == 1 ? (state.hasFullDiskAccess ? .green : .orange) : .blue))
        .animation(reduceMotion ? nil : Motion.snappy, value: step)
    }

    private var footer: some View {
        HStack {
            Button("Back") { go(-1) }
                .opacity(step > 0 ? 1 : 0)
                .disabled(step == 0)
            Spacer()
            HStack(spacing: 7) {
                ForEach(0..<steps, id: \.self) { index in
                    Capsule()
                        .fill(index == step ? Color.accentColor : Color.primary.opacity(0.18))
                        .frame(width: index == step ? 18 : 7, height: 7)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Step \(step + 1) of \(steps)")
            Spacer()
            Button(step < steps - 1 ? "Continue" : "Get Started") {
                if step < steps - 1 { go(1) } else {
                    state.settings.hasCompletedOnboarding = true
                    dismiss()
                }
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .keyboardShortcut(.defaultAction)
        }
        .controlSize(.large)
        .padding(.horizontal, 24).padding(.vertical, 16)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    private func go(_ delta: Int) {
        forward = delta > 0
        step = min(max(step + delta, 0), steps - 1)
    }

    private var welcome: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 104, height: 104)
                .shadow(color: .black.opacity(0.15), radius: 10, y: 5)
                .accessibilityHidden(true)
            Text("Welcome to Mac Housekeeper").font(.hero).multilineTextAlignment(.center)
            Text("Free, open-source maintenance for your Mac.").font(.title3).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 12) {
                FeatureRow(symbol: "eye.fill", tint: .blue, title: "You stay in control",
                           detail: "Scans never change anything. You review everything first.")
                FeatureRow(symbol: "arrow.uturn.backward", tint: .orange, title: "Undo anytime",
                           detail: "Restore items moved to the Trash from History.")
                FeatureRow(symbol: "lock.fill", tint: .green, title: "Private by design",
                           detail: "Scans run locally. No account or telemetry.")
            }
            .padding(.top, 10)
            .frame(maxWidth: 420)
        }
    }

    private var fullDiskAccess: some View {
        VStack(spacing: 14) {
            GlyphTile(symbol: state.hasFullDiskAccess ? "checkmark.shield.fill" : "lock.shield.fill",
                      tint: state.hasFullDiskAccess ? .green : .orange, size: 84)
                .shadow(color: (state.hasFullDiskAccess ? Color.green : .orange).opacity(0.3), radius: 12, y: 6)
            Text("Full Disk Access").font(.hero)
            Text("macOS protects Mail, Safari, Messages and app containers. Mac Housekeeper needs Full Disk Access to scan them. Without it, everything else still works.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 460)
                .fixedSize(horizontal: false, vertical: true)
            if state.hasFullDiskAccess {
                Tag(text: "Granted", tint: .success, symbol: "checkmark")
            } else {
                Text("Open System Settings, then switch on Mac Housekeeper under Privacy & Security → Full Disk Access.")
                    .font(.callout).multilineTextAlignment(.center).frame(maxWidth: 440)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button("Open System Settings") { Permissions.open(.fullDiskAccess) }
                        .buttonBorderShape(.capsule)
                    Button("Check Again") { state.refreshEnvironment() }.buttonStyle(.link)
                }
                .controlSize(.large)
            }
        }
    }

    private var helper: some View {
        VStack(spacing: 14) {
            GlyphTile(symbol: "person.badge.key.fill", tint: .indigo, size: 84)
                .shadow(color: Color.indigo.opacity(0.3), radius: 12, y: 6)
            Text("Admin Helper").font(.hero)
            Tag(text: "Optional", tint: .secondary)
            Text("Some tasks need administrator rights: system caches and logs, flushing DNS, reindexing Spotlight and managing system launch daemons. The helper only runs a fixed list of tasks.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 460)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Text("Status: \(state.helperStatus.title)").font(.headline)
                if state.helperStatus != .enabled {
                    Button("Install Helper") { state.installHelper() }
                        .buttonBorderShape(.capsule).controlSize(.large)
                }
            }
            Text("You can install it later in Settings.").font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct FeatureRow: View {
    let symbol: String
    let tint: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            GlyphTile(symbol: symbol, tint: tint, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
