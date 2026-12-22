import Foundation
import Vision
import ImageIO
import Photos
import CoreImage
import AppKit

/// A photo in a folder or the Photos library.
public struct PhotoRef: Identifiable, Sendable, Hashable {
    public enum Source: Sendable, Hashable { case file(URL), library(localIdentifier: String) }
    public let id: String
    public let source: Source
    public let date: Date?
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let isScreenshot: Bool
    public var sharpness: Float = 0
    public let byteSize: Int64

    public var pixels: Int { pixelWidth * pixelHeight }
}

public struct SimilarGroup: Identifiable, Sendable, Hashable {
    public let id = UUID()
    public var photos: [PhotoRef]
    /// The suggested photo to keep.
    public var best: PhotoRef? {
        photos.max { a, b in
            if a.isScreenshot != b.isScreenshot { return a.isScreenshot }
            if a.pixels != b.pixels { return a.pixels < b.pixels }
            return a.sharpness < b.sharpness
        }
    }
}

/// Finds visually similar images using Vision feature prints (docs/features/06).
public struct SimilarPhotosFinder: Sendable {
    public var folders: [URL]
    public var includePhotosLibrary: Bool
    /// Maximum feature-print distance to be "similar" (0.2 strict … 0.6 loose). Near-duplicate
    /// shots measure below ~0.35; different screenshots of the same app often fall around 0.4–0.5.
    public var threshold: Float
    /// Only compare photos taken within this time window.
    public var timeWindow: TimeInterval = 600

    public init(folders: [URL], includePhotosLibrary: Bool = false, threshold: Float = 0.35) {
        self.folders = folders; self.includePhotosLibrary = includePhotosLibrary; self.threshold = threshold
    }

    public static func requestLibraryAccess() async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        return status == .authorized || status == .limited
    }

    public func scan(progress: ProgressHandler? = nil) async -> [SimilarGroup] {
        progress?(0, "Collecting photos…")
        let files = folders.flatMap(Self.imageFiles(in:))
        // Each photo is analysed as soon as its thumbnail is loaded and the thumbnail is dropped right
        // away, so memory stays flat however many photos there are.
        var analyzed: [Analyzed] = []
        analyzed.reserveCapacity(files.count)
        let chunk = 32
        var index = 0
        while index < files.count {
            if Task.isCancelled { return [] }
            let batch = Array(files[index..<min(index + chunk, files.count)])
            let slots = UnsafeMutableBufferPointer<Analyzed?>.allocate(capacity: batch.count)
            slots.initialize(repeating: nil)
            nonisolated(unsafe) let out = slots.baseAddress
            DispatchQueue.concurrentPerform(iterations: batch.count) { i in
                out?[i] = autoreleasepool { Self.analyzeFile(batch[i]) }
            }
            analyzed += slots.compactMap { $0 }
            slots.deinitialize()
            slots.deallocate()
            index += batch.count
            progress?(0.05 + 0.85 * Double(index) / Double(max(files.count, 1)), "Analyzing photos…")
        }
        if includePhotosLibrary {
            if Task.isCancelled { return [] }
            analyzed += Self.loadLibrary()
        }
        analyzed.sort { ($0.ref.date ?? .distantPast) < ($1.ref.date ?? .distantPast) }

        progress?(1, "Done")
        let prints = analyzed.map(\.print)
        return Self.cluster(dates: analyzed.map(\.ref.date), threshold: threshold, timeWindow: timeWindow) { a, b in
            guard let pa = prints[a], let pb = prints[b] else { return .infinity }
            var d: Float = .infinity
            return (try? pa.computeDistance(&d, to: pb)) != nil ? d : .infinity
        }
            .map { SimilarGroup(photos: $0.map { analyzed[$0].ref }) }
            .sorted { $0.photos.count > $1.photos.count }
    }

    /// A photo with its feature print, ready for clustering (the thumbnail is no longer kept).
    struct Analyzed: @unchecked Sendable {
        var ref: PhotoRef
        let print: VNFeaturePrintObservation?
    }

    static func analyze(_ ref: PhotoRef, _ image: CGImage) -> Analyzed {
        var ref = ref
        ref.sharpness = sharpness(image)
        return Analyzed(ref: ref, print: featurePrint(image))
    }

    static func analyzeFile(_ url: URL) -> Analyzed? {
        guard let (ref, image) = loadFile(url) else { return nil }
        return analyze(ref, image)
    }

    /// Complete-linkage clustering: a photo joins a group only when it is within `threshold` of
    /// *every* member. Single linkage (union-find) chains A≈B≈C≈… and merges dozens of merely
    /// similar-looking images (for example screenshots of one app) into one group.
    /// Items are in date order; `distance` is infinite for items without a feature print.
    /// Returns groups of indices with at least two members.
    static func cluster(dates: [Date?], threshold: Float, timeWindow: TimeInterval,
                        distance: (Int, Int) -> Float) -> [[Int]] {
        var groups: [[Int]] = []
        var open: [Int] = []   // indices into `groups` still inside the time window
        for i in dates.indices {
            if let date = dates[i] {
                open.removeAll { g in
                    guard let first = dates[groups[g][0]] else { return false }
                    return date.timeIntervalSince(first) > timeWindow
                }
            } else if open.count > 50 {
                open.removeFirst(open.count - 50)
            }
            var best: (group: Int, worst: Float)?
            for g in open {
                var worst: Float = 0
                for member in groups[g] {
                    worst = max(worst, distance(i, member))
                    if worst > threshold { break }
                }
                if worst <= threshold, worst < (best?.worst ?? .infinity) { best = (g, worst) }
            }
            if let best { groups[best.group].append(i) } else { groups.append([i]); open.append(groups.count - 1) }
        }
        return groups.filter { $0.count > 1 }
    }

    // MARK: Loading

    static func imageFiles(in folder: URL) -> [URL] {
        let exts: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "webp", "dng", "cr2", "nef", "arw"]
        guard let e = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil,
                                                     options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        return e.compactMap { $0 as? URL }.filter { exts.contains($0.pathExtension.lowercased()) }
    }

    static func loadFile(_ url: URL) -> (PhotoRef, CGImage)? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 360,
                                        kCGImageSourceCreateThumbnailWithTransform: true]
        guard let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        var date: Date?
        if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any],
           let original = exif[kCGImagePropertyExifDateTimeOriginal] as? String {
            date = exifDateFormatter.date(from: original)
        }
        date = date ?? (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate
        let name = url.lastPathComponent.lowercased()
        let ref = PhotoRef(id: url.path, source: .file(url), date: date,
                           pixelWidth: props[kCGImagePropertyPixelWidth] as? Int ?? thumb.width,
                           pixelHeight: props[kCGImagePropertyPixelHeight] as? Int ?? thumb.height,
                           isScreenshot: name.hasPrefix("screenshot") || name.hasPrefix("screen shot"),
                           byteSize: FileSizer.allocatedSize(of: url))
        return (ref, thumb)
    }

    /// EXIF dates are fixed-format ASCII; without a POSIX locale and Gregorian calendar, parsing
    /// fails (or yields a wrong year) for users with other regional settings. Parsing is thread-safe.
    static let exifDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return f
    }()

    static func loadLibrary() -> [Analyzed] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        options.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
        let assets = PHAsset.fetchAssets(with: options)
        var results: [Analyzed] = []
        let manager = PHImageManager.default()
        let requestOptions = PHImageRequestOptions()
        requestOptions.isSynchronous = true
        requestOptions.deliveryMode = .fastFormat
        requestOptions.isNetworkAccessAllowed = false
        assets.enumerateObjects { asset, _, _ in
            var image: CGImage?
            manager.requestImage(for: asset, targetSize: CGSize(width: 360, height: 360), contentMode: .aspectFit,
                                 options: requestOptions) { nsImage, _ in
                image = nsImage?.cgImage(forProposedRect: nil, context: nil, hints: nil)
            }
            guard let image else { return }
            let ref = PhotoRef(id: asset.localIdentifier, source: .library(localIdentifier: asset.localIdentifier),
                               date: asset.creationDate, pixelWidth: asset.pixelWidth, pixelHeight: asset.pixelHeight,
                               isScreenshot: asset.mediaSubtypes.contains(.photoScreenshot), byteSize: 0)
            results.append(analyze(ref, image))
        }
        return results
    }

    // MARK: Analysis

    static func featurePrint(_ image: CGImage) -> VNFeaturePrintObservation? {
        let request = VNGenerateImageFeaturePrintRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try? handler.perform([request])
        return request.results?.first
    }

    /// Creating a Core Image context is expensive; one shared (thread-safe) context serves every photo.
    /// `nonisolated(unsafe)` because older SDKs (Xcode 16, used in CI) don't mark `CIContext` as `Sendable`.
    nonisolated(unsafe) static let ciContext = CIContext(options: [.workingColorSpace: NSNull()])

    /// Variance of a Laplacian-like edge response (higher = sharper).
    static func sharpness(_ image: CGImage) -> Float {
        let ci = CIImage(cgImage: image)
        guard let edges = CIFilter(name: "CIEdges", parameters: [kCIInputImageKey: ci, "inputIntensity": 1.0])?.outputImage,
              let avg = CIFilter(name: "CIAreaAverage", parameters: [kCIInputImageKey: edges,
                                                                    kCIInputExtentKey: CIVector(cgRect: ci.extent)])?.outputImage else { return 0 }
        var pixel = [UInt8](repeating: 0, count: 4)
        ciContext.render(avg, toBitmap: &pixel, rowBytes: 4,
                                                                   bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                                                                   format: .RGBA8, colorSpace: nil)
        return Float(pixel[0]) + Float(pixel[1]) + Float(pixel[2])
    }

    // MARK: Deletion

    /// Deletes Photos-library assets (they go to "Recently Deleted" after the system confirmation).
    public static func deleteLibraryAssets(_ identifiers: [String]) async throws {
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(assets)
        }
    }
}
