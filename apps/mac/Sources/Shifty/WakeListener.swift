import AVFoundation
import os
import ShiftyCore
import Speech

/// Listens for "Shifty" when the user has switched listening on. The Mac itself does this.
/// The last few seconds of sound are kept in memory, and leave the computer only once the name was
/// heard and accurate dictation is on, so OpenAI can hear the question from its first word.
@MainActor
final class WakeListener: ObservableObject {
    @Published private(set) var isOn = false

    var onEvent: (WakeDetector.Event) -> Void = { _ in }
    /// Listening cannot work and has been switched off.
    var onFailure: (AssistantError) -> Void = { _ in }

    private var engine: AVAudioEngine?
    private var words: WordStream?
    /// Where accurate dictation comes from.
    var dictation: Dictation?
    /// After the name, Shifty keeps listening for the next task without it, until the user says
    /// stop or closes the panel, as in Skydive.
    var isInConversation = false {
        didSet {
            guard isInConversation != oldValue else { return }
            if isInConversation { isOtherSoundPlaying = PlayingAudio.isActive }
            followConversation()
        }
    }
    private var isOtherSoundPlaying = false
    private var checkedSoundAt = 0.0
    private var cloud: CloudWords?
    private var macWords = ""
    /// Why the question had to use the Mac's own words, for the hearing notes.
    private var cloudProblem = ""

    /// Which dictation the words came from, and what the Mac's recogniser wrote, for the hearing notes.
    var source: (name: String, macWords: String) {
        let name = isAccurate ? "OpenAI" : dictation == nil ? "Mac (accurate dictation is off)"
            : "Mac (" + (cloudProblem.isEmpty ? (cloud == nil ? "OpenAI was not connected" : "no words from OpenAI yet") : cloudProblem) + ")"
        return (name, macWords)
    }
    /// The last question's words came from OpenAI, not from this Mac.
    private(set) var isAccurate = false
    private nonisolated static let keptSeconds = 4.0
    private var timer: Timer?
    private var detector = WakeDetector()
    private var generation = 0
    private var restartedAt = 0.0
    private var hasSettled = false, hasSettledInNoise = false
    /// How long it had been silent when the last question ended. It shows the true wait.
    private(set) var silence = 0.0
    private var isPaused = false
    private var observers: [NSObjectProtocol] = []
    private let microphone = OSAllocatedUnfairLock(uncheckedState: MicrophoneState())

    private static let log = Logger(subsystem: "com.shifty.mac", category: "speed")
    private var now: Double { ProcessInfo.processInfo.systemUptime }

    // MARK: On and off

    /// Asks for both permissions if needed, then starts. Throws what the user should be told.
    func turnOn() async throws {
        guard !isOn else { return }
        #if DEBUG
        if let script = ProcessInfo.processInfo.environment["SHIFTY_TEST_WORDS"] {
            isOn = true
            try start()
            return playTestWords(script)
        }
        #endif
        guard await AVCaptureDevice.requestAccess(for: .audio) else { throw AssistantError.microphonePermission }
        let speech = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { @Sendable in continuation.resume(returning: $0) }
        }
        guard speech == .authorized else { throw AssistantError.speechPermission }
        await LiveWords.prepare()
        guard LiveWords.isAvailable else { throw AssistantError.noSpeechRecognition }
        guard !isOn else { return } // asked twice while macOS was waiting for an answer
        isOn = true
        do { try start() } catch { turnOff(); throw error }
        watchSystem()
    }

    func turnOff() {
        stop()
        isOn = false
        isPaused = false
        observers.forEach { NotificationCenter.default.removeObserver($0); DistributedNotificationCenter.default().removeObserver($0) }
        observers = []
        dictation?.keepsSpare = false
    }

    /// Push-to-talk needs the microphone and the recogniser for itself.
    func pause() {
        guard isOn, !isPaused else { return }
        isPaused = true
        stop()
    }

    func resume() {
        guard isOn, isPaused else { return }
        isPaused = false
        try? start()
    }

    private func watchSystem() {
        func on(_ center: NotificationCenter, _ name: Notification.Name, _ act: @escaping @MainActor (WakeListener) -> Void) {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if let self { act(self) } }
            })
        }
        // Never listen behind a locked screen.
        on(DistributedNotificationCenter.default(), Notification.Name("com.apple.screenIsLocked")) { $0.pause() }
        on(DistributedNotificationCenter.default(), Notification.Name("com.apple.screenIsUnlocked")) { $0.resume() }
        // The microphone changed, for example when headphones were connected.
        on(.default, .AVAudioEngineConfigurationChange) { listener in
            guard listener.isOn, !listener.isPaused, listener.engine?.isRunning == false else { return }
            listener.stop()
            try? listener.start()
        }
    }

    // MARK: Listening

    private func start() throws {
        detector = WakeDetector()
        followConversation()
        microphone.withLock { $0 = MicrophoneState(keep: Self.keptSeconds) }
        dictation?.keepsSpare = true
        try startMicrophone()
        restartRecognition()
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        timer.tolerance = 0.05
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stop() {
        generation += 1
        timer?.invalidate()
        timer = nil
        endCloud()
        words?.cancel()
        words = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        microphone.withLock { $0 = MicrophoneState() }
    }

    private func startMicrophone() throws {
        #if DEBUG
        if let path = ProcessInfo.processInfo.environment["SHIFTY_TEST_VOICE"] { return playTestVoice(path) }
        #endif
        let engine = AVAudioEngine()
        engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: engine.inputNode.outputFormat(forBus: 0),
                                    block: try MicrophoneState.tap(from: engine.inputNode.outputFormat(forBus: 0), into: microphone))
        do { try engine.start() } catch {
            engine.inputNode.removeTap(onBus: 0)
            throw AssistantError.noMicrophone
        }
        self.engine = engine
    }

    /// A fresh start keeps the transcript short. Old words are dropped, never stored.
    private func restartRecognition() {
        generation += 1
        let mine = generation
        macWords = ""
        words?.cancel()
        restartedAt = now
        #if DEBUG
        if ProcessInfo.processInfo.environment["SHIFTY_TEST_WORDS"] != nil { return }
        #endif
        words = LiveWords.start(hints: ["Hey Shifty", "Shifty"]) { [weak self] update in
            guard let self, self.generation == mine else { return }
            if update.isDictationOff {
                self.turnOff()
                return self.onFailure(.dictationOff)
            }
            if let words = update.words { self.hear(words) }
            // Wait a moment, so a recogniser that keeps failing is not restarted in a tight loop.
            if update.isOver { self.restartedAt = min(self.restartedAt, self.now - 49) }
        }
        let words = words
        microphone.withLockUnchecked { $0.words = words }
    }

    private func hear(_ words: String) {
        guard isOn, !isPaused else { return }
        macWords = words
        if let cloud, !cloud.words.isEmpty { return } // the better words are here
        if !detector.isAwake { HearingNotes.add(words, at: now) }
        let events = detector.hear(words, at: now)
        if events.contains(.woke) {
            HearingNotes.woke(at: now)
            beginCloud()
        }
        events.forEach(onEvent)
    }

    // MARK: Accurate dictation

    private func beginCloud() {
        endCloud()
        cloudProblem = ""
        guard let cloud = dictation?.begin() else { return }
        self.cloud = cloud
        isAccurate = false
        cloud.onChange = { [weak self, weak cloud] in
            guard let self, let cloud, self.cloud === cloud else { return }
            if cloud.hasFailed { return self.fallBack() }
            guard !cloud.words.isEmpty, self.detector.isAwake else { return }
            self.isAccurate = true
            self.detector.hear(cloud.words, at: self.now, isWhole: true).forEach(self.onEvent)
        }
        // In one step, so no sound is lost or sent twice between the kept part and the live part.
        microphone.withLockUnchecked {
            cloud.append($0.recording.samples)
            $0.cloud = cloud
        }
    }

    private func endCloud() {
        microphone.withLockUnchecked { $0.cloud = nil }
        cloud?.close()
        cloud = nil
    }

    /// OpenAI cannot be reached or takes too long, so the Mac's own words must do.
    private func fallBack() {
        cloudProblem = "OpenAI dictation failed"
        Self.log.info("accurate dictation failed, using the Mac's words")
        endCloud()
        isAccurate = false
        if detector.isAwake, !macWords.isEmpty { detector.hear(macWords, at: now, isWhole: true).forEach(onEvent) }
    }

    /// The question is over. What was said in it must not be heard again with the next one.
    private func forget() {
        endCloud()
        microphone.withLockUnchecked { $0.recording = Recording() }
        restartRecognition()
    }

    /// The name is needed outside a conversation, and while another app plays sound.
    private func followConversation() {
        detector.needsName = !isInConversation || isOtherSoundPlaying
    }

    private func tick() {
        if isInConversation, now - checkedSoundAt >= 2 {
            checkedSoundAt = now
            isOtherSoundPlaying = PlayingAudio.isActive
            followConversation()
        }
        let quietFor = microphone.withLock { $0.quietFor }
        if quietFor < 0.25 { hasSettled = false } else if detector.isAwake, !hasSettled {
            hasSettled = true
            words?.settle()
            cloud?.settle()
        }
        // In a room that is never silent, the words themselves tell when someone stopped.
        if let cloud, quietFor < 0.25 {
            let isStill = detector.unchangedFor(at: now) > 1
            if isStill, !hasSettledInNoise { cloud.settle() }
            hasSettledInNoise = isStill
        }
        if cloud?.isOverdue == true { fallBack() }
        let isWaiting = cloud?.isWaiting == true
        if isWaiting, cloud?.words.isEmpty == true { return }
        if let event = detector.tick(at: now, quietFor: quietFor, isWaiting: isWaiting) {
            if !detector.isAwake { forget() }
            if case .finished = event {
                silence = quietFor
                let (loudest, room) = microphone.withLock { state in
                    defer { state.loudest = 0 }
                    return (state.loudest, state.voice.background)
                }
                Self.log.notice("\(String(format: "voice: loudest speech %.0f, room %.0f, boost %.1f", loudest, room, 1500 / max(1, min(1500, loudest))), privacy: .public)")
            }
            onEvent(event)
        } else if !detector.isAwake, now - restartedAt > 50, quietFor > 0.7 || now - restartedAt > 90 {
            restartRecognition()
        }
    }

    /// Shifty asked the user something, so listen for the answer without waiting for the name.
    func expectReply() {
        guard isOn, !isPaused, !detector.isAwake else { return }
        forget()
        detector.listen(at: now)
        beginCloud()
        onEvent(.woke)
    }

    /// Forget a question in progress, because the user pressed Stop.
    func cancelQuestion() {
        guard detector.isAwake else { return }
        detector = WakeDetector()
        followConversation()
        forget()
    }

    #if DEBUG
    /// Stands in for recognition: "0.5=hey|1=hey shifty|..." with seconds after the start.
    private func playTestWords(_ script: String) {
        for part in script.split(separator: "|") {
            let pieces = part.split(separator: "=", maxSplits: 1).map(String.init)
            guard pieces.count == 2, let seconds = Double(pieces[0]) else { continue }
            Task { try? await Task.sleep(for: .seconds(seconds)); hear(pieces[1]) }
        }
    }

    private func playTestVoice(_ path: String) {
        let mine = generation
        MicrophoneState.play(path, into: microphone) { [weak self] in self.map { $0.generation >= mine && $0.isOn } ?? false }
    }
    #endif
}

/// What the audio thread and the main thread share.
struct MicrophoneState {
    var recording = Recording()
    /// Where live sound also goes, for recognition on this Mac.
    var words: WordStream?
    /// Where live sound also goes once someone is asking a question.
    var cloud: CloudWords?
    /// Seconds to keep; older sound is dropped. Nil keeps up to a minute.
    var keep: Double?
    var quietFor = 0.0
    var voice = VoiceActivity()
    /// Loudest speech and the room's level during the last question, for the log. Numbers only.
    var loudest = 0.0

    init(keep: Double? = nil, words: WordStream? = nil) {
        self.keep = keep
        self.words = words
    }

    /// Echo cancellation gives several copies of the same channel. Everything here wants one.
    private static func firstChannel(_ buffer: AVAudioPCMBuffer, as mono: AVAudioFormat) -> AVAudioPCMBuffer {
        guard buffer.format.channelCount > 1, let data = buffer.floatChannelData,
              let copy = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: buffer.frameLength), let target = copy.floatChannelData?[0] else { return buffer }
        copy.frameLength = buffer.frameLength
        for i in 0..<Int(buffer.frameLength) { target[i] = data[0][i * buffer.stride] }
        return copy
    }

    /// Turns microphone sound into samples. Runs on the audio thread, so it belongs to no actor.
    static func tap(from source: AVAudioFormat, into state: OSAllocatedUnfairLock<MicrophoneState>) throws -> AVAudioNodeTapBlock {
        guard source.sampleRate > 0, source.channelCount > 0,
              let mono = source.channelCount > 1 && source.commonFormat == .pcmFormatFloat32 ? AVAudioFormat(standardFormatWithSampleRate: source.sampleRate, channels: 1) : source,
              let target = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: Recording.sampleRate, channels: 1, interleaved: true),
              let converter = AVAudioConverter(from: mono, to: target)
        else { throw AssistantError.noMicrophone }
        return { whole, _ in
            let buffer = firstChannel(whole, as: mono)
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * target.sampleRate / buffer.format.sampleRate) + 64
            guard let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }
            nonisolated(unsafe) let input = buffer // used only during the call below
            nonisolated(unsafe) var isUsed = false
            converter.convert(to: output, error: nil) { _, status in
                status.pointee = isUsed ? .noDataNow : .haveData
                defer { isUsed = true }
                return isUsed ? nil : input
            }
            guard let channel = output.int16ChannelData?[0] else { return }
            let sound = Recording(samples: Array(UnsafeBufferPointer(start: channel, count: Int(output.frameLength))))
            let (words, boost) = state.withLockUnchecked { state in
                state.cloud?.append(sound.samples)
                let isSpeech = state.voice.hear(loudness: sound.loudness, seconds: sound.seconds)
                state.quietFor = isSpeech ? 0 : state.quietFor + sound.seconds
                if isSpeech { state.loudest = max(state.loudest, sound.loudness) }
                if let keep = state.keep {
                    state.recording.append(sound.samples)
                    state.recording.keepLast(seconds: keep)
                } else if state.recording.seconds < 60 {
                    state.recording.append(sound.samples)
                }
                return (state.words, state.voice.boost)
            }
            // The Mac's recogniser misses soft speech, so it hears a louder copy. OpenAI gets the sound as it was.
            if let words { words.append(boost > 1.05 ? louder(buffer, by: boost) : buffer) }
        }
    }

    private static func louder(_ buffer: AVAudioPCMBuffer, by gain: Double) -> AVAudioPCMBuffer {
        guard let channels = buffer.floatChannelData, let copy = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: buffer.frameLength),
              let target = copy.floatChannelData else { return buffer }
        copy.frameLength = buffer.frameLength
        let count = Int(buffer.frameLength), stride = buffer.stride, gain = Float(gain)
        for channel in 0..<(buffer.format.isInterleaved ? 1 : Int(buffer.format.channelCount)) {
            for i in 0..<(count * stride) { target[channel][i] = max(-1, min(1, channels[channel][i] * gain)) }
        }
        return copy
    }

    #if DEBUG
    /// Plays a sound file as if it came from the microphone, at the speed it was spoken, then silence.
    @MainActor
    static func play(_ path: String, into state: OSAllocatedUnfairLock<MicrophoneState>, while isWanted: @escaping @MainActor @Sendable () -> Bool) {
        guard let file = try? AVAudioFile(forReading: URL(filePath: path)), let tap = try? tap(from: file.processingFormat, into: state)
        else { return NSLog("Shifty test: no sound file") }
        nonisolated(unsafe) let source = file, send = tap
        Task.detached {
            let size = AVAudioFrameCount(source.processingFormat.sampleRate / 10)
            while await isWanted() {
                guard let buffer = AVAudioPCMBuffer(pcmFormat: source.processingFormat, frameCapacity: size) else { return }
                if source.framePosition < source.length { try? source.read(into: buffer, frameCount: size) } else { buffer.frameLength = size }
                send(buffer, AVAudioTime(hostTime: mach_absolute_time()))
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }
    #endif
}

/// For tuning the name only, while the owner tests: what the Mac heard in the 8 seconds before it
/// woke, and words that sound like "Shifty" but did not wake it, so a missed call shows what it was
/// heard as. Kept on this Mac in ~/Library/Application Support/Shifty/hearing.log, last 30 entries
/// only. Never sent anywhere. Other speech is never written down.
@MainActor
enum HearingNotes {
    private static var recent: [(at: Double, words: String)] = []
    /// Words like "shifting" or "swifty", waiting a moment to see whether Shifty wakes after all.
    private static var nearMiss: (at: Double, words: String)?
    private static var checking: Task<Void, Never>?
    private static let soundsLike = #"\b(shif\w*|swift\w*|shitty|fifty|sixty|safety|nifty|thrifty|jiffy|chef\w*|shift\W+(t|tea|tee|key))\b"#
    private static let file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Shifty/hearing.log")

    static func add(_ words: String, at now: Double) {
        guard recent.last?.words != words else { return }
        recent.append((now, words))
        recent.removeAll { now - $0.at > 8 }
        guard let found = words.range(of: soundsLike, options: [.regularExpression, .caseInsensitive]) else { return }
        let start = words.index(found.lowerBound, offsetBy: -60, limitedBy: words.startIndex) ?? words.startIndex
        nearMiss = (now, String(words[start...]).trimmingCharacters(in: .whitespaces))
        checking?.cancel()
        checking = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, let miss = nearMiss else { return }
            nearMiss = nil
            write("missed? \(Date().formatted(date: .omitted, time: .standard)), heard: \(miss.words.suffix(120))\n")
        }
    }

    /// A question that spells something: what each recogniser wrote, to see where letters go wrong.
    static func spelled(_ question: String, from source: String, macWords: String) {
        var entry = "spelled \(Date().formatted(date: .omitted, time: .standard)), used \(source)\n  used: \(question.suffix(200))\n"
        if !source.hasPrefix("Mac") { entry += "  Mac heard: \(macWords.suffix(200))\n" }
        write(entry)
    }

    static func woke(at now: Double) {
        checking?.cancel()
        nearMiss = nil
        let stamp = Date().formatted(date: .omitted, time: .standard)
        var entry = "woke \(stamp), first words \(String(format: "%.1f", now - (recent.first?.at ?? now))) s before\n"
        for item in recent { entry += String(format: "  -%.1f s  ", now - item.at) + item.words.suffix(120) + "\n" }
        recent = []
        write(entry)
    }

    /// Each entry starts on an unindented line; only the newest 30 are kept.
    private static func write(_ entry: String) {
        let old = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        var entries: [String] = []
        for line in old.split(separator: "\n", omittingEmptySubsequences: true) {
            if line.hasPrefix(" "), !entries.isEmpty { entries[entries.count - 1] += line + "\n" } else { entries.append(line + "\n") }
        }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? (entries.suffix(29).joined() + entry).write(to: file, atomically: true, encoding: .utf8)
    }
}
