/// Model names and prices, in US dollars per million tokens. Checked 2026-12-21 at
/// developers.openai.com/api/docs/pricing. This is the only place they are defined.
public struct ModelPricing: Equatable, Sendable {
    public let model: String
    public let input: Double
    public let cachedInput: Double
    public let output: Double

    public static let terra = ModelPricing(model: "gpt-6.1-terra", input: 1, cachedInput: 0.05, output: 5)

    public static let transcriptionModel = "gpt-transcribe"
    public static func transcriptionCost(seconds: Double) -> Double { seconds / 60 * 0.0045 }

    public static let liveTranscriptionModel = "gpt-live-transcribe"
    public static func liveTranscriptionCost(seconds: Double) -> Double { seconds / 60 * 0.017 }

    /// Fast mode costs twice the standard price. OpenAI may fall back to standard, so the reply decides.
    static let fastMultiplier = 2.0

    public func cost(of usage: TokenUsage) -> Double {
        let fresh = max(0, usage.input - usage.cachedInput)
        let standard = (Double(fresh) * input + Double(usage.cachedInput) * cachedInput + Double(usage.output) * output) / 1_000_000
        return usage.isFast ? standard * Self.fastMultiplier : standard
    }
}

public struct TokenUsage: Equatable, Sendable {
    public let input: Int, cachedInput: Int, output: Int, isFast: Bool
    public init(input: Int, cachedInput: Int, output: Int, isFast: Bool = false) {
        self.input = input
        self.cachedInput = cachedInput
        self.output = output
        self.isFast = isFast
    }
}
