import SwiftUI
import CleanerKit

struct HistoryView: View {
    @Environment(AppState.self) private var state
    @State private var events: [HistoryEvent] = []
    @State private var undoable = Set<String>()

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(title: "\(ByteFormat.string(events.reduce(0) { $0 + $1.effectiveFreedBytes })) freed in total",
                         subtitle: "Your activity stays on this Mac.") {
                Button("Clear History", role: .destructive) { HistoryStore.clear(); load() }
                    .disabled(events.isEmpty)
            }
            if events.isEmpty {
                ContentUnavailableView("No activity yet", systemImage: "clock", description: Text("Cleanups you run appear here."))
            } else {
                List(events) { event in
                    HStack {
                        Image(systemName: event.module.symbol).frame(width: 24).foregroundStyle(.tint)
                        VStack(alignment: .leading) {
                            Text(event.summary)
                            Text("\(event.date.formatted(date: .abbreviated, time: .shortened))\(event.itemCount > 0 ? " · \(Plural.count(event.itemCount, "item"))" : "")")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if event.isUndone {
                            Text("Undone").font(.caption).foregroundStyle(.secondary)
                                .padding(.horizontal, 6).padding(.vertical, 2).background(.quaternary, in: Capsule())
                        } else if event.freedBytes > 0 {
                            Text(ByteFormat.string(event.freedBytes)).monospacedDigit()
                        }
                        if let session = event.session, undoable.contains(session) {
                            Button("Undo") {
                                Task {
                                    let r = await Journal.shared.undo(session: session)
                                    state.show("Restored \(Plural.count(r.restored, "item")).")
                                    load()
                                }
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .navigationTitle("History")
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
