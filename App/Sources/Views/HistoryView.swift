import SwiftUI
import CleanerKit

struct HistoryView: View {
    @Environment(AppState.self) private var state
    @State private var confirmClear = false
    @State private var events: [HistoryEvent] = []
    @State private var undoable = Set<String>()

    var body: some View {
        VStack(spacing: 0) {
            let freed = events.reduce(Int64(0)) { $0 + $1.effectiveFreedBytes }
            ModuleHeader(title: freed > 0 ? "\(ByteFormat.string(freed)) freed in total" : "Activity",
                         subtitle: "Your activity stays on this Mac.") {
                Button("Clear History", role: .destructive) { confirmClear = true }
                    .disabled(events.isEmpty)
            }
            if events.isEmpty {
                ContentUnavailableView {
                    Label("No activity yet", systemImage: "clock.arrow.circlepath")
                } description: {
                    Text("Cleanups you run appear here, with Undo for anything moved to the Trash.")
                } actions: {
                    Button("Run a Checkup") { state.selection = .smartCare }
                }
            } else {
                List(events) { event in
                    HStack(spacing: 12) {
                        ModuleIcon(module: event.module, size: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(event.summary).fontWeight(.medium)
                            Text("\(event.date.formatted(date: .abbreviated, time: .shortened))\(event.itemCount > 0 ? " · \(Plural.count(event.itemCount, "item"))" : "")")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if event.isUndone {
                            Tag(text: "Undone", symbol: "arrow.uturn.backward")
                        } else if event.freedBytes > 0 {
                            Text(ByteFormat.string(event.freedBytes)).font(.body.weight(.semibold).monospacedDigit())
                        }
                        if let session = event.session, undoable.contains(session) {
                            Button {
                                Task {
                                    let r = await Journal.shared.undo(session: session)
                                    state.show("Restored \(Plural.count(r.restored, "item")).")
                                    load()
                                }
                            } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                            .help("Restore these items from the Trash")
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .navigationTitle("History")
        .confirmationDialog("Clear all activity history?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear History", role: .destructive) { HistoryStore.clear(); load() }
        }
        .onAppear(perform: load)
    }

    private func load() {
        events = HistoryStore.load()
        Task {
            var set = Set<String>()
            for s in await Journal.shared.sessions() where await Journal.shared.entries(session: s).contains(where: { [.trashed, .quarantined].contains($0.kind) }) {
                set.insert(s)
            }
            undoable = set
        }
    }
}
