import Foundation
import IOKit
import IOBluetooth
import AppKit

/// A connected peripheral.
public struct ConnectedDevice: Identifiable, Sendable, Hashable {
    public enum Kind: String, Sendable { case bluetooth = "Bluetooth", drive = "Drive" }
    public var id: String { "\(kind.rawValue)|\(identifier)" }
    public let kind: Kind
    public let name: String
    public let identifier: String
    public let batteryPercent: Int?
    public let volumeURL: URL?
    public let detail: String?
}

public enum DevicesMonitor {
    /// Connected Bluetooth devices and mounted external drives.
    public static func devices() -> [ConnectedDevice] {
        bluetooth() + drives()
    }

    static func bluetooth() -> [ConnectedDevice] {
        let batteries = bluetoothBatteries()
        guard let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] else { return [] }
        return paired.filter { $0.isConnected() }.map { device in
            let address = device.addressString ?? UUID().uuidString
            let name = device.name ?? "Bluetooth Device"
            return ConnectedDevice(kind: .bluetooth, name: name, identifier: address,
                                   batteryPercent: batteries[address.lowercased().replacingOccurrences(of: ":", with: "-")] ?? batteries[name],
                                   volumeURL: nil, detail: nil)
        }
    }

    /// Battery levels published in the IORegistry by HID devices (keyboards, mice, trackpads).
    static func bluetoothBatteries() -> [String: Int] {
        var result: [String: Int] = [:]
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleDeviceManagementHIDEventService"), &iterator) == KERN_SUCCESS else { return result }
        defer { IOObjectRelease(iterator) }
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            guard let percent = IORegistryEntryCreateCFProperty(service, "BatteryPercent" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? Int else { continue }
            if let address = IORegistryEntryCreateCFProperty(service, "DeviceAddress" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? String { result[address.lowercased()] = percent }
            if let product = IORegistryEntryCreateCFProperty(service, "Product" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? String { result[product] = percent }
        }
        return result
    }

    static func drives() -> [ConnectedDevice] {
        let keys: [URLResourceKey] = [.volumeIsRemovableKey, .volumeIsEjectableKey, .volumeIsInternalKey, .volumeLocalizedNameKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []
        return urls.compactMap { url in
            guard let v = try? url.resourceValues(forKeys: Set(keys)), v.volumeIsInternal == false || v.volumeIsEjectable == true,
                  url.path != "/" else { return nil }
            let info = VolumeInfo.of(url)
            return ConnectedDevice(kind: .drive, name: v.volumeLocalizedName ?? url.lastPathComponent, identifier: url.path,
                                   batteryPercent: nil, volumeURL: url,
                                   detail: info.map { "\(ByteFormat.string($0.available)) free of \(ByteFormat.string($0.total))" })
        }
    }

    @MainActor
    public static func eject(_ device: ConnectedDevice) throws {
        guard let url = device.volumeURL else { return }
        try NSWorkspace.shared.unmountAndEjectDevice(at: url)
    }
}

/// Internet speed test using macOS's built-in `networkQuality` (no third-party servers).
public enum SpeedTest {
    public struct Result: Sendable, Hashable {
        public let downloadMbps: Double
        public let uploadMbps: Double
        public let responsivenessRPM: Int?
        public let latencyMs: Double?
        public let interface: String?
    }

    public enum SpeedTestError: Error, LocalizedError {
        case failed(String)
        public var errorDescription: String? { if case let .failed(m) = self { return m }; return nil }
    }

    public static func run() async throws -> Result {
        let output = try await Shell.run("networkQuality", ["-c"], timeout: 120)
        guard output.succeeded, let data = output.output.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SpeedTestError.failed(output.error.isEmpty ? "Speed test failed" : output.error)
        }
        let dl = (json["dl_throughput"] as? Double) ?? 0
        let ul = (json["ul_throughput"] as? Double) ?? 0
        let rpm = (json["responsiveness"] as? Double) ?? (json["dl_responsiveness"] as? Double)
        let latency = json["base_rtt"] as? Double
        return Result(downloadMbps: dl / 1_000_000, uploadMbps: ul / 1_000_000,
                      responsivenessRPM: rpm.map { Int($0) }, latencyMs: latency, interface: json["interface_name"] as? String)
    }
}
