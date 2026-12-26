import Foundation

/// A spoken question: 24 kHz mono samples, kept in memory only.
public struct Recording: Equatable, Sendable {
    public static let sampleRate = 24_000.0 // what OpenAI's live transcription takes
    public private(set) var samples: [Int16] = []

    public init(samples: [Int16] = []) { self.samples = samples }

    public mutating func append(_ more: [Int16]) { samples += more }

    /// Drops the oldest sound.
    public mutating func keepLast(seconds: Double) {
        let extra = samples.count - Int(seconds * Self.sampleRate)
        if extra > 0 { samples.removeFirst(extra) }
    }

    /// Average strength, from 0 to 32767.
    public var loudness: Double {
        samples.isEmpty ? 0 : (samples.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(samples.count)).squareRoot()
    }

    public var seconds: Double { Double(samples.count) / Self.sampleRate }

    /// False for a slip of the finger or a silent microphone, so neither is sent or paid for.
    public var hasSpeech: Bool {
        guard seconds >= 0.3 else { return false }
        // The loudest tenth of a second. One click or pop is too short to raise it much.
        let window = Int(Self.sampleRate / 10)
        let loudest = stride(from: 0, to: samples.count, by: window).map { start -> Double in
            let part = samples[start..<min(start + window, samples.count)]
            return (part.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(window)).squareRoot()
        }.max() ?? 0
        return loudest > 100 // about -50 dB
    }

    /// The recording as a WAV file.
    public var wav: Data {
        var data = Data()
        func add(_ text: String) { data.append(Data(text.utf8)) }
        func add<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let byteCount = UInt32(samples.count * 2), rate = UInt32(Self.sampleRate)
        add("RIFF"); add(36 + byteCount); add("WAVEfmt "); add(UInt32(16))
        add(UInt16(1)); add(UInt16(1)); add(rate); add(rate * 2); add(UInt16(2)); add(UInt16(16))
        add("data"); add(byteCount)
        samples.withUnsafeBytes { data.append(contentsOf: $0) } // every supported Mac is little-endian
        return data
    }
}
