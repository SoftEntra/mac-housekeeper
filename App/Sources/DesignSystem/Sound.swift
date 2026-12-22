import AVFoundation
import Foundation

/// Short, quiet interface sounds. They are synthesised on first use, so the app ships no audio files and
/// every sound is original.
///
/// `play(_:)` respects both the app's "Play sound effects" setting and "Play user interface sound effects"
/// in System Settings › Sound.
@MainActor
final class SoundPlayer {
    enum Cue: String, CaseIterable, Identifiable {
        case scanStarted, scanFinished, cleanupFinished, error

        var id: String { rawValue }

        var title: String {
            switch self {
            case .scanStarted: "Scan started"
            case .scanFinished: "Scan finished"
            case .cleanupFinished: "Cleanup finished"
            case .error: "Error"
            }
        }
    }

    static let shared = SoundPlayer()
    private var players: [Cue: AVAudioPlayer] = [:]

    private init() {}

    /// Plays a cue if sounds are on in the app and in System Settings.
    func play(_ cue: Cue) {
        guard AppState.shared.settings.playSounds, Self.systemAllowsInterfaceSounds else { return }
        preview(cue)
    }

    /// Plays a cue whatever the settings say, for previews in Settings and the Design Gallery.
    func preview(_ cue: Cue) {
        guard let player = players[cue] ?? makePlayer(for: cue) else { return }
        players[cue] = player
        player.currentTime = 0
        player.play()
    }

    /// "Play user interface sound effects" in System Settings › Sound. The key is absent until the user changes it.
    static var systemAllowsInterfaceSounds: Bool {
        (UserDefaults.standard.object(forKey: "com.apple.sound.uiaudio.enabled") as? NSNumber)?.boolValue ?? true
    }

    private func makePlayer(for cue: Cue) -> AVAudioPlayer? {
        let player = try? AVAudioPlayer(data: SoundSynth.wav(for: cue), fileTypeHint: AVFileType.wav.rawValue)
        player?.volume = 0.7
        player?.prepareToPlay()
        return player
    }
}

/// Builds each cue from a few soft bell-like notes (and a breath of filtered noise for cleanups).
enum SoundSynth {
    private static let sampleRate = 44_100.0

    private struct Note {
        let frequency: Double
        let start: Double
        /// Time for the note to fade to about a third, in seconds.
        let decay: Double
        let gain: Double
    }

    private struct Recipe {
        var notes: [Note]
        var whoosh: (start: Double, length: Double, gain: Double)?
        let length: Double
    }

    private static func recipe(for cue: SoundPlayer.Cue) -> Recipe {
        switch cue {
        case .scanStarted:
            Recipe(notes: [Note(frequency: 659.26, start: 0, decay: 0.12, gain: 0.16),
                           Note(frequency: 987.77, start: 0.075, decay: 0.16, gain: 0.14)], length: 0.6)
        case .scanFinished:
            Recipe(notes: [Note(frequency: 1046.5, start: 0, decay: 0.18, gain: 0.12),
                           Note(frequency: 1318.51, start: 0.085, decay: 0.2, gain: 0.11),
                           Note(frequency: 1567.98, start: 0.17, decay: 0.32, gain: 0.11)], length: 1.2)
        case .cleanupFinished:
            Recipe(notes: [Note(frequency: 783.99, start: 0.2, decay: 0.22, gain: 0.13),
                           Note(frequency: 1174.66, start: 0.28, decay: 0.34, gain: 0.12)],
                   whoosh: (start: 0, length: 0.34, gain: 0.07), length: 1.3)
        case .error:
            Recipe(notes: [Note(frequency: 440, start: 0, decay: 0.14, gain: 0.17),
                           Note(frequency: 349.23, start: 0.13, decay: 0.22, gain: 0.17)], length: 0.8)
        }
    }

    /// The cue as a 16-bit mono WAV file in memory.
    static func wav(for cue: SoundPlayer.Cue) -> Data {
        let recipe = recipe(for: cue)
        var samples = [Double](repeating: 0, count: Int(recipe.length * sampleRate))
        for note in recipe.notes { add(note, to: &samples) }
        if let whoosh = recipe.whoosh { addWhoosh(start: whoosh.start, length: whoosh.length, gain: whoosh.gain, to: &samples) }
        // Fade the last 20 ms so the sound never ends on a click.
        let fade = Int(0.02 * sampleRate)
        for offset in 0..<min(fade, samples.count) {
            samples[samples.count - 1 - offset] *= Double(offset) / Double(fade)
        }
        return encode(samples)
    }

    private static func add(_ note: Note, to samples: inout [Double]) {
        let first = Int(note.start * sampleRate)
        let count = min(Int(note.decay * 9 * sampleRate), samples.count - first)
        guard count > 0 else { return }
        for index in 0..<count {
            let time = Double(index) / sampleRate
            let envelope = min(1, time / 0.006) * exp(-time / note.decay)
            let phase = 2 * Double.pi * note.frequency * time
            // A slightly inharmonic upper partial gives the glassy, bell-like colour; it fades faster than the fundamental.
            let tone = sin(phase) + 0.28 * sin(2 * phase) * exp(-time / (note.decay * 0.6)) + 0.1 * sin(2.76 * phase) * exp(-time / (note.decay * 0.35))
            samples[first + index] += note.gain * envelope * tone
        }
    }

    /// Low-passed noise whose cutoff rises and falls, like a quick breath of air.
    private static func addWhoosh(start: Double, length: Double, gain: Double, to samples: inout [Double]) {
        let first = Int(start * sampleRate)
        let count = min(Int(length * sampleRate), samples.count - first)
        guard count > 0 else { return }
        var seed: UInt64 = 0x2545_F491_4F6C_DD1D
        var filtered = 0.0
        for index in 0..<count {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let noise = Double(seed >> 11) / Double(1 << 53) * 2 - 1
            let position = Double(index) / Double(count)
            let shape = sin(Double.pi * position)
            let cutoff = 500 + 2_600 * shape
            let coefficient = 1 - exp(-2 * Double.pi * cutoff / sampleRate)
            filtered += coefficient * (noise - filtered)
            samples[first + index] += gain * shape * shape * filtered
        }
    }

    private static func encode(_ samples: [Double]) -> Data {
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        let bytes = UInt32(samples.count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36) + bytes)
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8)); append(UInt32(16))
        append(UInt16(1)); append(UInt16(1))                  // PCM, mono
        append(UInt32(sampleRate)); append(UInt32(sampleRate * 2))
        append(UInt16(2)); append(UInt16(16))                 // block align, bits per sample
        data.append(contentsOf: Array("data".utf8)); append(bytes)
        for sample in samples {
            append(Int16((min(max(sample, -1), 1) * Double(Int16.max)).rounded()))
        }
        return data
    }
}
