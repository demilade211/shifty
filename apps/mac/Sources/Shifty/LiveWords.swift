import AppKit
import Speech

/// Turns live sound into words on this Mac. Nothing is sent to Apple or anyone else.
protocol WordStream: Sendable {
    /// Called on the audio thread.
    func append(_ buffer: AVAudioPCMBuffer)
    /// It has gone quiet: give the words so far at once, without waiting for more sound.
    func settle()
    /// No more sound is coming, so settle on the final words.
    func endAudio()
    func cancel()
}

@MainActor
enum LiveWords {
    struct Update: Sendable { var words: String?, isOver = false, isDictationOff = false }
    typealias Handler = @MainActor @Sendable (Update) -> Void

    /// The language of Apple's newer recogniser, when this Mac has it. Measured 2026-12-21 on 81 words:
    /// 8 wrong in quiet and 12 in noise, against 11 and 21 for the older one.
    private static var newLocale: Locale?

    /// The older recogniser: the user's language when the Mac can recognise it offline, or else English.
    private static let olderRecognizer: SFSpeechRecognizer? = [Locale.current, Locale(identifier: "en-GB"), Locale(identifier: "en-US")].lazy
        .compactMap { SFSpeechRecognizer(locale: $0) }.first { $0.supportsOnDeviceRecognition }

    static var isAvailable: Bool { newLocale != nil || olderRecognizer != nil }

    /// Finds the best recogniser. Call once before the first use.
    static func prepare() async {
        guard #available(macOS 26, *), newLocale == nil, SpeechTranscriber.isAvailable else { return }
        #if DEBUG
        if ProcessInfo.processInfo.environment["SHIFTY_TEST_OLD_WORDS"] != nil { return }
        #endif
        let installed = await SpeechTranscriber.installedLocales
        for wanted in [Locale.current, Locale(identifier: "en-GB"), Locale(identifier: "en-US")] {
            guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: wanted),
                  installed.contains(where: { $0.identifier(.bcp47) == locale.identifier(.bcp47) }) else { continue }
            newLocale = locale
            return
        }
    }

    static func start(hints: [String] = [], _ handler: @escaping Handler) -> WordStream? {
        if #available(macOS 26, *), let newLocale { return NewWordStream(locale: newLocale, handler) }
        return olderRecognizer.map { OlderWordStream($0, hints: hints, handler) }
    }

    static func openDictationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") { NSWorkspace.shared.open(url) }
    }
}

/// Apple's recogniser from macOS 26. It has no use for hints: measured, they change nothing.
@available(macOS 26, *)
private final class NewWordStream: WordStream {
    /// A piece of sound, or nil to settle. Handed over, and never touched again by the sender.
    private struct Sound: @unchecked Sendable { let buffer: AVAudioPCMBuffer? }
    private let sound: AsyncStream<Sound>.Continuation
    private let work: Task<Void, Never>

    init(locale: Locale, _ handler: @escaping LiveWords.Handler) {
        let (sounds, sound) = AsyncStream<Sound>.makeStream()
        self.sound = sound
        work = Task.detached {
            try? await Self.recognise(sounds, locale: locale, handler)
            if !Task.isCancelled { await handler(.init(isOver: true)) }
        }
    }

    func append(_ buffer: AVAudioPCMBuffer) { sound.yield(Sound(buffer: buffer)) }
    func settle() { sound.yield(Sound(buffer: nil)) }
    func endAudio() { sound.finish() }
    func cancel() {
        sound.finish()
        work.cancel()
    }

    private static func recognise(_ sounds: AsyncStream<Sound>, locale: Locale, _ handler: @escaping LiveWords.Handler) async throws {
        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
        // Keeping the model loaded makes the frequent fresh starts instant.
        let analyzer = SpeechAnalyzer(modules: [transcriber], options: .init(priority: .userInitiated, modelRetention: .processLifetime))
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else { return }
        let results = Task {
            var settled = ""
            for try await result in transcriber.results {
                let text = String(result.text.characters)
                if result.isFinal { settled += text }
                await handler(.init(words: result.isFinal ? settled : settled + text))
            }
        }
        let (inputs, input) = AsyncStream<AnalyzerInput>.makeStream()
        try await analyzer.start(inputSequence: inputs)
        var converter: AVAudioConverter?
        for await sound in sounds {
            guard let buffer = sound.buffer else {
                try await analyzer.finalize(through: nil)
                continue
            }
            if converter?.inputFormat != buffer.format { converter = AVAudioConverter(from: buffer.format, to: format) }
            if let converted = converter.flatMap({ convert(buffer, with: $0) }) { input.yield(AnalyzerInput(buffer: converted)) }
        }
        input.finish()
        if Task.isCancelled {
            results.cancel()
            await analyzer.cancelAndFinishNow()
        } else {
            try await analyzer.finalizeAndFinishThroughEndOfInput()
            try await results.value
        }
    }

    private static func convert(_ buffer: AVAudioPCMBuffer, with converter: AVAudioConverter) -> AVAudioPCMBuffer? {
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * converter.outputFormat.sampleRate / buffer.format.sampleRate) + 64
        guard buffer.frameLength > 0, let output = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: capacity) else { return nil }
        nonisolated(unsafe) let input = buffer // used only during the call below
        nonisolated(unsafe) var isUsed = false
        converter.convert(to: output, error: nil) { _, status in
            status.pointee = isUsed ? .noDataNow : .haveData
            defer { isUsed = true }
            return isUsed ? nil : input
        }
        return output.frameLength > 0 ? output : nil
    }
}

/// The recogniser from before macOS 26. It works only while Dictation is on in Keyboard settings.
private final class OlderWordStream: WordStream, @unchecked Sendable { // both parts may be used from any thread
    private let request = SFSpeechAudioBufferRecognitionRequest()
    private let task: SFSpeechRecognitionTask

    init(_ recognizer: SFSpeechRecognizer, hints: [String], _ handler: @escaping LiveWords.Handler) {
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.contextualStrings = hints
        task = recognizer.recognitionTask(with: request) { @Sendable result, error in
            let update = LiveWords.Update(words: result?.bestTranscription.formattedString, isOver: error != nil || result?.isFinal == true,
                                          isDictationOff: (error as NSError?).map { $0.domain == "kLSRErrorDomain" && $0.code == 201 } ?? false)
            Task { @MainActor in handler(update) }
        }
    }

    func append(_ buffer: AVAudioPCMBuffer) { request.append(buffer) }
    func settle() {} // it gives its words quickly by itself
    func endAudio() { request.endAudio() }
    func cancel() { task.cancel() }
}
