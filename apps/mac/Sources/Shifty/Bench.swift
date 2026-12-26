#if DEBUG
import Foundation
import ShiftyCore

/// Debug only: times real OpenAI requests made with sample pictures and sample speech, never the
/// screen or microphone. Run with `--bench=<spec.json>`; results go to `<spec.json>.out`.
/// Stops when this month's recorded spend passes the spec's `stopAt`.
@MainActor
struct Bench {
    struct Spec: Decodable { let stopAt: Double, steps: [Step] }
    struct Step: Decodable {
        let kind: String, file: String
        var question: String?, effort: String?, fast: Bool?, delay: String?
        /// Seconds to stay idle first. `wake` sends a tiny request 2 seconds before the question, as if the name was just heard.
        var idle: Double?, wake: Bool?
        /// Picture size in pixels.
        var width: Double?, height: Double?
    }

    let preferences: Preferences

    func run(_ path: String) async {
        let output = URL(filePath: path + ".out")
        var lines: [String] = []
        func write(_ line: String) {
            lines.append(line)
            try? lines.joined(separator: "\n").write(to: output, atomically: true, encoding: .utf8)
        }
        guard let spec = try? JSONDecoder().decode(Spec.self, from: Data(contentsOf: URL(filePath: path))) else { return write("bad spec") }
        guard let key = await Task.detached(operation: { KeychainStore.load() }).value else { return write("no key") }
        for (index, step) in spec.steps.enumerated() {
            guard preferences.spentThisMonth < spec.stopAt, preferences.canSpend else { return write("stopped at the spending limit") }
            if let idle = step.idle { try? await Task.sleep(for: .seconds(idle - 2)) }
            do {
                let data = try Data(contentsOf: URL(filePath: step.file))
                let result = switch step.kind {
                case "ask" where step.idle != nil: try await afterIdle(step, jpeg: data, key: key)
                case "ask": try await ask(step, jpeg: data, key: key)
                case "file": try await file(data, key: key)
                default: try await live(step, pcm: data.dropFirst(44), key: key)
                }
                write("\(index) \(step.kind) \(step.effort ?? "")\(step.delay ?? "") idle=\(Int(step.idle ?? 0)) wake=\(step.wake ?? false) | \(result)")
            } catch { write("\(index) \(step.kind) error \(error)") }
        }
        write("finished, spent \(preferences.spentThisMonth)")
    }

    private func seconds(_ start: ContinuousClock.Instant) -> String { String(format: "%.2f", (ContinuousClock.now - start) / .seconds(1)) }

    private func ask(_ step: Step, jpeg: Data, key: String) async throws -> String {
        let body = try AskProtocol.requestBody(question: step.question ?? "", jpeg: jpeg, imageSize: CGSize(width: step.width ?? 1440, height: step.height ?? 931),
                                               history: [], effort: step.effort ?? "none", isFast: step.fast ?? false)
        let start = ContinuousClock.now
        var stream = ReplyStream(), first = "-", pointed = "-", summary = "no reply"
        try await OpenAIClient().stream(body, key: key) { event in
            switch event {
            case .text(let delta):
                stream.append(delta)
                if first == "-", !stream.say.isEmpty { first = seconds(start) }
                if pointed == "-", stream.point != nil { pointed = seconds(start) }
            case .finished(let usage, let reply):
                if let usage { preferences.recordSpend(ModelPricing.terra.cost(of: usage)) }
                let point = (try? reply.get())?.point
                summary = "in \(usage?.input ?? 0) cached \(usage?.cachedInput ?? 0) out \(usage?.output ?? 0) tierFast \(usage?.isFast ?? false) point \(point.map { "\(Int($0.x)),\(Int($0.y))" } ?? "none") | \(step.question ?? "") | \((try? reply.get())?.say ?? "unusable")"
            }
        }
        return "first \(first) point \(pointed) done \(seconds(start)) \(summary)"
    }

    private func afterIdle(_ step: Step, jpeg: Data, key: String) async throws -> String {
        OpenAIClient().warmUp() // the app also does this when it hears its name
        async let woken = step.wake == true ? wake(key: key) : ""
        try await Task.sleep(for: .seconds(2))
        let result = try await ask(step, jpeg: jpeg, key: key)
        return try await result + " \(woken)"
    }

    /// The usual instructions and reply format, but no picture and almost no answer.
    private func wake(key: String) async throws -> String {
        let full = try AskProtocol.requestBody(question: "Hi", jpeg: Data(), imageSize: .zero, history: [])
        guard var body = try JSONSerialization.jsonObject(with: full) as? [String: Any] else { return "" }
        body["input"] = "Hi"
        body["max_output_tokens"] = 16
        let start = ContinuousClock.now
        var cost = 0.0
        try await OpenAIClient().stream(JSONSerialization.data(withJSONObject: body), key: key) { event in
            if case .finished(let usage?, _) = event { cost = ModelPricing.terra.cost(of: usage) }
        }
        preferences.recordSpend(max(cost, 0.002))
        return "| wake done \(seconds(start)) cost \(cost)"
    }

    private func file(_ wav: Data, key: String) async throws -> String {
        let start = ContinuousClock.now
        let text = try await OpenAIClient().transcribe(wav, key: key)
        preferences.recordSpend(ModelPricing.transcriptionCost(seconds: Double(wav.count - 44) / 32_000))
        return "done \(seconds(start)) | \(text)"
    }

    /// Plays the sample at speaking speed, then measures how long the final text takes after the last word.
    private func live(_ step: Step, pcm: Data, key: String) async throws -> String {
        var request = URLRequest(url: URL(string: "wss://api.openai.com/v1/realtime?intent=transcription")!)
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let opened = ContinuousClock.now
        let socket = URLSession.shared.webSocketTask(with: request)
        socket.resume()
        defer { socket.cancel(with: .normalClosure, reason: nil) }
        try await socket.send(.string(#"{"type":"session.update","session":{"type":"transcription","audio":{"input":{"format":{"type":"audio/pcm","rate":24000},"transcription":{"model":"gpt-live-transcribe","delay":"\#(step.delay ?? "low")"},"turn_detection":null}}}}"#))
        var ready = "-", types: [String] = [], partial = ""
        func next() async throws -> [String: Any] {
            guard case .string(let text) = try await socket.receive(),
                  let event = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else { return [:] }
            let type = event["type"] as? String ?? "?"
            if types.last != type { types.append(type) }
            if type == "error" { throw NSError(domain: "live: \(event["error"] ?? "")", code: 1) }
            return event
        }
        while ready == "-" { if try await next()["type"] as? String == "session.updated" { ready = seconds(opened) } }
        for start in stride(from: pcm.startIndex, to: pcm.endIndex, by: 4800) {
            let chunk = pcm[start..<min(start + 4800, pcm.endIndex)]
            try await socket.send(.string(#"{"type":"input_audio_buffer.append","audio":"\#(chunk.base64EncodedString())"}"#))
            try await Task.sleep(for: .milliseconds(100))
        }
        let committed = ContinuousClock.now
        try await socket.send(.string(#"{"type":"input_audio_buffer.commit"}"#))
        preferences.recordSpend(Double(pcm.count) / 48_000 / 60 * 0.017)
        while true {
            let event = try await next()
            if (event["type"] as? String)?.hasSuffix("transcription.delta") == true { partial += event["delta"] as? String ?? "" }
            if (event["type"] as? String)?.hasSuffix("transcription.completed") == true {
                return "ready \(ready) after last word \(seconds(committed)) | \(event["transcript"] ?? "") | \(types.joined(separator: ","))"
            }
        }
    }
}
#endif
