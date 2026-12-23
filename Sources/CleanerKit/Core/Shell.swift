import Foundation

/// Output of a finished process.
public struct ShellResult: Sendable {
    public let status: Int32
    public let output: String
    public let error: String
    public var succeeded: Bool { status == 0 }
    public var combined: String { error.isEmpty ? output : output + (output.isEmpty ? "" : "\n") + error }
}

public enum ShellError: Error, LocalizedError {
    case notFound(String)
    case timedOut(String)
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case let .failed(message): message
        case let .notFound(tool): "\(tool) is not installed"
        case let .timedOut(tool): "\(tool) timed out"
        }
    }
}

/// Runs external tools with an argument array (never through a shell).
public enum Shell {
    @discardableResult
    public static func run(_ executable: String, _ arguments: [String] = [], timeout: TimeInterval = 120,
                           environment: [String: String]? = nil) async throws -> ShellResult {
        guard let path = PathUtils.which(executable) else { throw ShellError.notFound(executable) }
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    continuation.resume(returning: try runSync(path, arguments, timeout: timeout, environment: environment))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Blocking variant for code that is already off the main thread.
    public static func runSync(_ executable: String, _ arguments: [String] = [], timeout: TimeInterval = 120,
                               environment: [String: String]? = nil) throws -> ShellResult {
        guard let path = PathUtils.which(executable) else { throw ShellError.notFound(executable) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        env["HOMEBREW_NO_AUTO_UPDATE"] = "1"
        environment?.forEach { env[$0] = $1 }
        process.environment = env
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        process.standardInput = FileHandle.nullDevice

        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        try process.run()

        // Drain pipes concurrently to avoid deadlocks on large output. Started only after a successful
        // launch: if `run()` throws, nobody ever closes the pipes and the readers would block forever.
        // They get their own threads: when callers block every Swift concurrency thread, as on a 3-core CI
        // runner, blocks queued on a global dispatch queue may never start, and this would wait forever.
        let outBox = DataBox(), errBox = DataBox()
        let group = DispatchGroup()
        group.enter(); Thread.detachNewThread { outBox.data = out.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        group.enter(); Thread.detachNewThread { errBox.data = err.fileHandleForReading.readDataToEndOfFile(); group.leave() }

        // Wait for exit without polling (polling added up to 50 ms to every command).
        if exited.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            if exited.wait(timeout: .now() + 2) == .timedOut { kill(process.processIdentifier, SIGKILL) }
            throw ShellError.timedOut(executable)
        }
        group.wait()
        return ShellResult(status: process.terminationStatus,
                           output: String(decoding: outBox.data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines),
                           error: String(decoding: errBox.data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

private final class DataBox: @unchecked Sendable { var data = Data() }
