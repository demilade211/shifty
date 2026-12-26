/// Tells speech from silence by comparing the sound with the room's own background level, so a
/// soft voice is not taken for silence and a noisy room is not taken for speech.
public struct VoiceActivity: Sendable {
    /// The background level, from 0 to 32767. It falls quickly and rises slowly, so short speech barely moves it and steady noise soon becomes the background.
    public private(set) var background = 30.0
    /// How loud speech has recently been.
    public private(set) var speech = 2000.0
    public private(set) var isSpeaking = false

    public init() {}

    /// Speech must be this much louder than the room. Once talking, a little less is enough,
    /// so the quiet ends of words do not count as pauses.
    static let startRatio = 2.5, keepRatio = 1.8, softest = 40.0

    public mutating func hear(loudness: Double, seconds: Double) -> Bool {
        let threshold = max(Self.softest, background * (isSpeaking ? Self.keepRatio : Self.startRatio))
        isSpeaking = loudness > threshold
        if loudness < background {
            background += (loudness - background) * min(1, seconds / 0.3)
        } else {
            background += (loudness - background) * min(1, seconds / (isSpeaking ? 8 : 4))
        }
        background = max(5, background)
        if isSpeaking { speech += (loudness - speech) * min(1, seconds / 2) }
        return isSpeaking
    }

    /// How much to raise the sound so soft speech reaches a normal level, at most 4 times.
    public var boost: Double { min(4, max(1, 1500 / max(speech, 1))) }
}
