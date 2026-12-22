import SwiftUI
import CleanerKit

@MainActor
@Observable
final class SimilarPhotosModel {
    var phase: ScanPhase = .intro
    var folders: [URL] = [PathUtils.home.appendingPathComponent("Pictures"), PathUtils.home.appendingPathComponent("Desktop")]
    var includeLibrary = false
    var sensitivity = 0.35
    var groups: [SimilarGroup] = []
    var selection = Set<String>()
    private var task: Task<Void, Never>?

    func scan(state: AppState) {
        phase = .scanning(progress: 0, message: "")
        task = Task {
            if includeLibrary, !(await SimilarPhotosFinder.requestLibraryAccess()) {
                state.show("Mac Housekeeper has no access to your Photos library. Scanning folders only.", isError: true)
            }
            let finder = SimilarPhotosFinder(folders: folders, includePhotosLibrary: includeLibrary, threshold: Float(sensitivity))
            groups = await finder.scan { f, m in Task { @MainActor in self.phase = .scanning(progress: f, message: m) } }
            guard !Task.isCancelled else { return }
            selection = Set(groups.flatMap { group in group.photos.filter { $0 != group.best }.map(\.id) })
            phase = .results
        }
    }

    func cancel() { task?.cancel(); phase = .intro }

    func toggle(_ photo: PhotoRef, in group: SimilarGroup) {
        if selection.contains(photo.id) { selection.remove(photo.id); return }
        if group.photos.contains(where: { $0 != photo && !selection.contains($0.id) }) { selection.insert(photo.id) }
    }

    func remove(state: AppState) {
        let photos = groups.flatMap(\.photos).filter { selection.contains($0.id) }
        var files: [FileItem] = []
        var assets: [String] = []
        for photo in photos {
            switch photo.source {
            case let .file(url): if let item = FileItem.make(url) { files.append(item) }
            case let .library(id): assets.append(id)
            }
        }
        phase = .working("Removing photos…")
        Task {
            var report = await CleanupExecutor().execute([CleanupRequest(items: files, ruleID: "similar-photos")], label: "similar-photos")
            if !assets.isEmpty {
                do {
                    try await SimilarPhotosFinder.deleteLibraryAssets(assets)
                    report.removedCount += assets.count
                } catch {
                    state.show("Photos were not deleted: \(error.localizedDescription)", isError: true)
                }
            }
            state.finished(report, module: .similarPhotos, summary: "Removed similar photos")
            phase = .done(freed: report.freedBytes, count: report.removedCount, failures: report.failures.count, session: report.session)
        }
    }
}

struct SimilarPhotosView: View {
    @Environment(AppState.self) private var state
    @State private var model = SimilarPhotosModel()
    @State private var confirming = false

    var body: some View {
        Group {
            switch model.phase {
            case .intro: intro
            case let .scanning(p, m): ScanningView(title: "Looking for similar photos…", progress: p, message: m) { model.cancel() }
            case let .working(m): ScanningView(title: m, progress: nil, message: "")
            case let .done(freed, count, failures, session):
                DoneView(freed: freed, count: count, failures: failures, session: session, verb: "Removed") { model.scan(state: state) }
            case .results: results
            }
        }
        .phaseTransition(model.phase)
        .navigationTitle("Similar Photos")
    }

    private var intro: some View {
        @Bindable var model = model
        return ModuleIntro(module: .similarPhotos, headline: "Find similar photos",
                           detail: "Group bursts, near-duplicates and edited copies. The best shot of each group is kept. Analysis runs on your Mac.",
                           extra: AnyView(VStack(spacing: 10) {
                               FolderPicker(roots: $model.folders)
                               Toggle("Include Photos library (deleted photos go to Recently Deleted)", isOn: $model.includeLibrary)
                               HStack {
                                   Text("Strict")
                                   Slider(value: $model.sensitivity, in: 0.2...0.6).accessibilityLabel("Similarity threshold").frame(width: 200)
                                   Text("Loose")
                               }.font(.caption)
                           })) { model.scan(state: state) }
    }

    private var results: some View {
        let selectedCount = model.selection.count
        let bytes = model.groups.flatMap(\.photos).filter { model.selection.contains($0.id) }.reduce(Int64(0)) { $0 + $1.byteSize }
        return VStack(spacing: 0) {
            ModuleHeader(title: "\(Plural.count(model.groups.count, "group")) of similar photos", subtitle: "The suggested best photo of each group is kept.") {
                Button("New Scan") { model.phase = .intro }
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    ForEach(model.groups) { group in
                        VStack(alignment: .leading, spacing: 10) {
                            GroupHeader(title: "\(group.photos.count) similar photos", symbol: "photo.stack",
                                        detail: group.photos.first?.date.map { $0.formatted(date: .abbreviated, time: .shortened) })
                            ScrollView(.horizontal) {
                                LazyHStack(spacing: 12) {
                                    ForEach(group.photos) { photo in
                                        PhotoTile(photo: photo, selected: model.selection.contains(photo.id), isBest: photo == group.best) {
                                            model.toggle(photo, in: group)
                                        }
                                    }
                                }
                                .padding(4)
                            }
                            .scrollIndicators(.never)
                        }
                        .padding(14)
                        .panel()
                    }
                }
                .padding(Metrics.gutter)
            }
            .overlay { if model.groups.isEmpty { ContentUnavailableView("No similar photos found", systemImage: "photo.on.rectangle") } }
            ActionBar(selectedBytes: bytes, selectedCount: selectedCount, actionTitle: "Remove") { confirming = true }
        }
        .confirmRemoval(isPresented: $confirming, count: selectedCount, bytes: bytes) { model.remove(state: state) }
    }
}

private struct PhotoTile: View {
    let photo: PhotoRef
    let selected: Bool
    let isBest: Bool
    let action: () -> Void
    @State private var image: NSImage?
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let image { Image(nsImage: image).resizable().scaledToFill() } else { Color.secondary.opacity(0.15) }
                }
                .frame(width: 150, height: 150).clipped()
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    if selected {
                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.danger.opacity(0.14))
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(selected ? Color.danger : (isBest ? Color.success : Color.primary.opacity(hover ? 0.3 : 0.1)),
                                  lineWidth: selected || isBest ? 3 : 1))
                Image(systemName: selected ? "trash.circle.fill" : (isBest ? "star.circle.fill" : "circle"))
                    .font(.title2).symbolRenderingMode(.palette)
                    .foregroundStyle(selected || isBest ? Color.white : Color.secondary,
                                     selected ? Color.danger : (isBest ? Color.success : Color.clear))
                    .background(Circle().fill(.regularMaterial))
                    .padding(7)
                    .contentTransition(.symbolEffect(.replace))
                if isBest {
                    Tag(text: "Best", tint: .success)
                        .background(Capsule().fill(.regularMaterial))
                        .padding(7)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                }
            }
            .frame(width: 150, height: 150)
            .scaleEffect(hover && !reduceMotion ? 1.03 : 1)
            .shadow(color: .black.opacity(hover ? 0.15 : 0.05), radius: hover ? 8 : 2, y: hover ? 4 : 1)
            .animation(reduceMotion ? nil : Motion.hover, value: hover)
            .animation(reduceMotion ? nil : Motion.snappy, value: selected)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityLabel("\(isBest ? "Best shot. " : "")\(selected ? "Selected for removal" : "Kept")")
        .contextMenu { if case let .file(url) = photo.source { FileActions(url: url) } }
        .task {
            if case let .file(url) = photo.source {
                image = await Task.detached { NSImage(contentsOf: url).flatMap { $0.resized(to: 300) } }.value
            }
        }
    }
}

extension NSImage {
    func resized(to maxSide: CGFloat) -> NSImage {
        let scale = maxSide / max(size.width, size.height, 1)
        guard scale < 1 else { return self }
        let newSize = NSSize(width: size.width * scale, height: size.height * scale)
        let image = NSImage(size: newSize)
        image.lockFocus()
        draw(in: NSRect(origin: .zero, size: newSize))
        image.unlockFocus()
        return image
    }
}
