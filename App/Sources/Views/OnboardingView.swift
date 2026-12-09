import SwiftUI
import CleanerKit

struct OnboardingView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var step = 0

    var body: some View {
        VStack(spacing: 20) {
            switch step {
            case 0: welcome
            case 1: fullDiskAccess
            default: helper
            }
            HStack {
                if step > 0 { Button("Back") { step -= 1 } }
                Spacer()
                Button(step < 2 ? "Continue" : "Get Started") {
                    if step < 2 { step += 1 } else {
                        state.settings.hasCompletedOnboarding = true
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(32)
        .frame(width: 560, height: 460)
    }

    private var welcome: some View {
        VStack(spacing: 14) {
            Image(systemName: "sparkles").font(.system(size: 56)).foregroundStyle(.tint)
            Text("Welcome to Cleaner").font(.largeTitle.weight(.semibold))
            Text("Free, open-source maintenance for your Mac.").font(.title3).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 10) {
                Label("Scans never change anything. You review everything first.", systemImage: "eye")
                Label("Items go to the Trash, and you can undo every cleanup.", systemImage: "arrow.uturn.backward")
                Label("No telemetry, no account. Nothing leaves your Mac.", systemImage: "lock")
            }
            .padding(.top, 8)
            Spacer()
        }
    }

    private var fullDiskAccess: some View {
        VStack(spacing: 14) {
            Image(systemName: state.hasFullDiskAccess ? "checkmark.shield.fill" : "lock.shield")
                .font(.system(size: 56)).foregroundStyle(state.hasFullDiskAccess ? Color.success : Color.warning)
            Text("Full Disk Access").font(.largeTitle.weight(.semibold))
            Text("macOS protects Mail, Safari, Messages and app containers. Cleaner needs Full Disk Access to scan them. Without it, everything else still works.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            if state.hasFullDiskAccess {
                Text("Granted").foregroundStyle(Color.success).font(.headline)
            } else {
                Text("Open System Settings, then switch on Cleaner under Privacy & Security → Full Disk Access.")
                    .font(.callout).multilineTextAlignment(.center)
                Button("Open System Settings") { Permissions.open(.fullDiskAccess) }
                Button("Check Again") { state.refreshEnvironment() }.buttonStyle(.link)
            }
            Spacer()
        }
    }

    private var helper: some View {
        VStack(spacing: 14) {
            Image(systemName: "person.badge.key").font(.system(size: 56)).foregroundStyle(.tint)
            Text("Admin Helper (Optional)").font(.largeTitle.weight(.semibold))
            Text("Some tasks need administrator rights: system caches and logs, flushing DNS, reindexing Spotlight and managing system launch daemons. The helper only runs a fixed list of tasks.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Text("Status: \(state.helperStatus.title)").font(.headline)
            if state.helperStatus != .enabled {
                Button("Install Helper") { state.installHelper() }
            }
            Text("You can install it later in Settings.").font(.caption).foregroundStyle(.secondary)
            Spacer()
        }
    }
}
