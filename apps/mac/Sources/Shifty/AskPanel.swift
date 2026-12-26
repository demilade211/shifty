import AppKit
import SwiftUI

/// The floating question box. It takes typing without making Shifty the active app.
@MainActor
final class AskPanel: NSPanel {
    static let width: CGFloat = 556
    override var canBecomeKey: Bool { true }
    private let prepare: () -> Void
    private let dismiss: () -> Void
    /// Whether the typing field shows. Speaking needs only the face and the words.
    private let mode = PanelMode()
    /// Called when the user is done, by Stop, Esc or voice.
    var onClose: () -> Void = {}
    private var hiding: Task<Void, Never>?
    private var isTyping: Bool { get { mode.isTyping } set { mode.isTyping = newValue } }

    init(session: AssistantSession, preferences: Preferences, openSettings: @escaping () -> Void) {
        prepare = { session.prepare() }
        dismiss = { session.dismiss() }
        super.init(contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 120),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false // the drawing has its own shadows, which follow the animation
        level = .floating
        hidesOnDeactivate = false
        isMovableByWindowBackground = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let host = NSHostingController(rootView: AskView(
            session: session, mode: mode, openSettings: openSettings,
            releaseKeyboard: { [weak self] in self?.releaseKeyboard() }, type: { [weak self] in self?.startTyping() }, close: { [weak self] in self?.close() }, hide: { [weak self] in self?.hide() }))
        host.sizingOptions = .preferredContentSize
        contentViewController = host
        acceptsMouseMovedEvents = true
        let follow: (NSEvent) -> Void = { [weak self] _ in MainActor.assumeIsolated { self?.followPointer() } }
        let kinds: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged]
        NSEvent.addGlobalMonitorForEvents(matching: kinds, handler: follow)
        NSEvent.addLocalMonitorForEvents(matching: kinds) { follow($0); return $0 }
    }

    private var isSteppedAside = false

    /// The window is a rectangle, but only the face and the pill are drawn. Everywhere else, clicks go
    /// to whatever is underneath, as if the panel were not there.
    private func followPointer() {
        guard isVisible, !isSteppedAside else { return }
        let pointer = NSEvent.mouseLocation
        let inside = CGPoint(x: pointer.x - frame.minX, y: frame.maxY - pointer.y)
        let isOverDrawing = mode.isShown && mode.solid.contains { $0.insetBy(dx: -3, dy: -3).contains(inside) }
        if ignoresMouseEvents == isOverDrawing { ignoresMouseEvents = !isOverDrawing }
    }

    /// Lets one click through to the app underneath, which is all the model can see.
    func stepAside(for point: CGPoint) {
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        isSteppedAside = true
        ignoresMouseEvents = isVisible && frame.contains(CGPoint(x: point.x, y: top - point.y))
    }

    func stepBack() {
        isSteppedAside = false
        ignoresMouseEvents = false
        followPointer()
    }

    /// Esc closes the panel.
    override func cancelOperation(_ sender: Any?) { close() }

    /// Closing always means stop. Work must never carry on out of sight.
    override func close() {
        dismiss()
        onClose()
        hide()
    }

    /// Animates away. The keyboard is given back at once, not when the animation ends.
    func hide() {
        releaseKeyboard()
        mode.isShown = false
        hiding?.cancel()
        hiding = Task {
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled else { return }
            isTyping = false
            orderOut(nil)
        }
    }

    private func appear() {
        hiding?.cancel()
        mode.isShown = true
    }

    private var isOpen: Bool { isVisible && mode.isShown }
    var isOpenForTyping: Bool { isOpen && isTyping }

    /// Replies make the panel taller; keep its top edge still so it grows downwards.
    override func setContentSize(_ size: NSSize) {
        let top = frame.maxY
        super.setContentSize(size)
        setFrameOrigin(NSPoint(x: frame.minX, y: top - frame.height))
    }

    /// Hands typing back to whatever was in use, while the reply stays visible. Without this, a password
    /// typed into a macOS prompt that appears during a question would land in the question box.
    func releaseKeyboard() {
        guard isKeyWindow else { return }
        orderOut(nil)
        orderFrontRegardless()
    }

    /// Shows a spoken question and its answer without taking the keyboard.
    func showReply() {
        releaseKeyboard()
        isTyping = false
        if !isVisible { moveToCursorDisplay() }
        orderFrontRegardless()
        appear()
        followPointer()
    }

    private func moveToCursorDisplay() {
        guard let area = NSScreen.underCursor?.visibleFrame else { return }
        setFrameOrigin(NSPoint(x: area.midX - Self.width / 2, y: area.maxY - frame.height - 12))
    }

    /// Takes the keyboard for typing, such as fixing what was heard, without stopping anything.
    func startTyping() {
        isTyping = true
        makeKeyAndOrderFront(nil)
        appear()
        NotificationCenter.default.post(name: .askPanelOpened, object: nil)
    }

    /// Opens the panel, returns to it for a follow-up question, or closes it when it is already in use.
    func toggle() {
        if isOpen, isKeyWindow, isTyping { close(); return }
        prepare()
        isTyping = true
        if !isVisible { moveToCursorDisplay() }
        makeKeyAndOrderFront(nil)
        appear()
        followPointer()
        NotificationCenter.default.post(name: .askPanelOpened, object: nil)
    }
}

extension Notification.Name { static let askPanelOpened = Notification.Name("ShiftyAskPanelOpened") }

@MainActor
final class PanelMode: ObservableObject {
    @Published var isTyping = false
    @Published var isShown = false
    /// Where the face and the pill sit, top-left origin, so clicks elsewhere can pass through.
    var solid: [CGRect] = [.zero, .zero, .zero, .zero, .zero]
}

private struct AskView: View {
    @ObservedObject var session: AssistantSession
    @ObservedObject var mode: PanelMode
    let openSettings: () -> Void
    let releaseKeyboard: () -> Void
    let type: () -> Void
    let close: () -> Void
    let hide: () -> Void
    @State private var question = ""
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private nonisolated static let space = "panel"

    var body: some View {
        VStack(spacing: -6) {
            // The head on top, a small pill under it for listening and the stop button, and below that
            // whatever Shifty says, written on the screen like a note.
            ShiftyFace(mood: mood, flourish: session.flourish, isStill: !mode.isShown) // no work while hidden
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { mode.solid[0] = $0 }
                .scaleEffect(mode.isShown ? 1 : 0.2).rotationEffect(.degrees(mode.isShown ? 0 : -50)).opacity(mode.isShown ? 1 : 0)
                .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.56), value: mode.isShown)
            pill
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { mode.solid[1] = $0 }
                .scaleEffect(x: mode.isShown ? 1 : 0.3, y: mode.isShown ? 1 : 0.3, anchor: .top).opacity(mode.isShown ? 1 : 0)
                .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.76).delay(mode.isShown ? 0.09 : 0), value: mode.isShown)
            if let note, mode.isShown {
                // Not part of `solid`: clicks on the note go through to whatever is underneath.
                HandNote(text: note.text, hint: note.hint, color: note.color)
                    .padding(.top, 16)
                    .id(note.text.isEmpty ? "" : String(note.text.prefix(12)))
                    .transition(.opacity.combined(with: .offset(y: -6)))
            }
            if showsMorning {
                morningList
                    .padding(.top, 14)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { mode.solid[4] = $0 }
                    .onDisappear { mode.solid[4] = .zero }
                    .transition(.opacity.combined(with: .offset(y: -4)))
            }
            if showsPhotos {
                photoRow
                    .padding(.top, 14)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { mode.solid[3] = $0 }
                    .onDisappear { mode.solid[3] = .zero }
                    .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
            }
            if showsSuggestions {
                suggestionRow
                    .padding(.top, 14)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { mode.solid[2] = $0 }
                    .onDisappear { mode.solid[2] = .zero }
                    .transition(.opacity.combined(with: .offset(y: -4)))
            }
        }
        // The side padding sets the widest the pill and note can be; with no frames of their own, they hug their words.
        .padding(.horizontal, 48).padding(.bottom, 28)
        .frame(width: AskPanel.width)
        .coordinateSpace(.named(Self.space))
        .foregroundStyle(Theme.text)
        .tint(Theme.accent)
        .environment(\.colorScheme, .dark)
        .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.82), value: note?.text)
        .onReceive(NotificationCenter.default.publisher(for: .askPanelOpened)) { _ in isFocused = true }
        .onChange(of: session.draft) { _, draft in
            guard let draft else { return }
            session.draft = nil
            question = draft
            type()
        }
        .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8), value: session.photos)
        .task(id: "\(restingText ?? "")|\(session.photos.count)") { await hideWhenRead() } // photos arrive a moment later and add time
    }

    /// Only what needs a click lives here: listening, Yes and No, the typing field, a fix for an error, and Stop.
    private var pill: some View {
        HStack(alignment: .center, spacing: 10) {
            if let label = statusLabel { status(label) }
            if mode.isTyping {
                field
                Button(action: openSettings) { Image(systemName: "gearshape") }
                    .buttonStyle(.plain).foregroundStyle(Theme.muted).help("Settings").accessibilityLabel("Settings")
            }
            choices
            Button(action: close) {
                Image(systemName: isWorking || session.isInConversation ? "stop.fill" : "xmark").font(.system(size: 11, weight: .bold))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 30, height: 30).background(isWorking || session.isInConversation ? Theme.accent : Theme.raised, in: Circle())
            }
            .buttonStyle(PressStyle())
            .help(isWorking ? "Stop and close" : session.isInConversation ? "Stop listening and close" : "Close")
            .accessibilityLabel(isWorking || session.isInConversation ? "Stop" : "Close")
        }
        .padding(.leading, isBare ? 6 : 16).padding(.trailing, 6).padding(.vertical, 6)
        .clipShape(Capsule()) // old words never spill out while it resizes
        .background {
            Capsule().fill(Theme.surface)
                .overlay(Capsule().stroke(LinearGradient(colors: [Theme.faceLight.opacity(isWorking ? 0.55 : 0.22), Theme.border], startPoint: .topLeading, endPoint: .bottomTrailing)))
                .shadow(color: .black.opacity(0.35), radius: 11, y: 6)
        }
        .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.82), value: session.phase)
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.85), value: session.aside)
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.85), value: isWaitingForNext)
        .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.8), value: mode.isTyping)
    }

    /// Just the round button, after an answer.
    private var isBare: Bool {
        guard statusLabel == nil, !mode.isTyping else { return false }
        switch session.phase {
        case .confirming: return false
        case .failed(let error): return !error.hasFix
        default: return true
        }
    }

    private var isHearing: Bool { isListening || session.aside != nil || isWaitingForNext }

    /// One word or two about what is happening. Replies are never here: they are written on the screen.
    private var statusLabel: String? {
        if isHearing { return "Listening…" }
        if mode.isTyping { return nil }
        return switch session.phase {
            case .thinking: "Thinking…"
            case .answering: "Writing…"
            case .acting: "Working…"
            default: nil
        }
    }

    /// A moving sound wave while listening, moving dots while busy.
    private func status(_ label: String) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: isHearing ? "waveform" : "ellipsis").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.accent)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.variableColor.iterative, options: .repeating, isActive: !reduceMotion)
                .frame(width: 18)
            Text(label).font(.system(size: 14)).foregroundStyle(isHearing ? Theme.text : Theme.muted)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var choices: some View {
        switch session.phase {
        case .confirming:
            Button("Yes, do it") { releaseKeyboard(); session.answerConfirmation(true) }.buttonStyle(ChoiceStyle(isMain: true))
            Button("No") { releaseKeyboard(); session.answerConfirmation(false) }.buttonStyle(ChoiceStyle(isMain: false))
        case .failed(let error):
            switch error {
            case .noKey, .badKey, .limitReached: Button("Open Settings", action: openSettings).buttonStyle(ChoiceStyle(isMain: true))
            case .accessibilityPermission: Button("Turn on Shifty", action: Hands.openPrivacySettings).buttonStyle(ChoiceStyle(isMain: true))
            case .microphonePermission: Button("Allow the microphone") { VoiceRecorder.openPrivacySettings() }.buttonStyle(ChoiceStyle(isMain: true))
            case .speechPermission: Button("Turn on Shifty") { VoiceRecorder.openPrivacySettings("Privacy_SpeechRecognition") }.buttonStyle(ChoiceStyle(isMain: true))
            case .dictationOff: Button("Open Keyboard Settings", action: LiveWords.openDictationSettings).buttonStyle(ChoiceStyle(isMain: true))
            case .screenPermission:
                Button("1. Turn on Shifty", action: ScreenCapture.openPrivacySettings).buttonStyle(ChoiceStyle(isMain: true))
                Button("2. Reopen Shifty", action: ScreenCapture.reopenApp).buttonStyle(ChoiceStyle(isMain: false))
            default: EmptyView()
            }
        default: EmptyView()
        }
    }

    /// What Shifty says, its question, the step it is on, or what went wrong.
    private var note: (text: String, hint: String?, color: Color)? {
        switch session.phase {
        case .answering(let text), .answered(let text), .notice(let text): text.isEmpty ? nil : (text, nil, Theme.text)
        case .acting(let text): (text.isEmpty ? "Working on it…" : text, "Click or press any key to take over", Theme.text)
        case .confirming(let question): (question, "Say yes or no", Theme.text)
        case .failed(let error): (error.message, nil, Theme.noteError)
        default: nil
        }
    }

    private var showsSuggestions: Bool {
        guard mode.isShown, !session.suggestions.isEmpty, !mode.isTyping else { return false }
        if case .answered = session.phase { return true }
        return false
    }

    private var showsMorning: Bool {
        guard mode.isShown, !session.morningTasks.isEmpty, !mode.isTyping else { return false }
        if case .notice = session.phase { return true }
        return false
    }

    /// This morning's ideas: do one as it is, change it first, or say no to them all.
    private var morningList: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(session.morningTasks, id: \.self) { task in
                HStack(spacing: 8) {
                    Text(task).font(.system(size: 13)).foregroundStyle(Theme.text).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                    Button("Do it") { session.ask(task) }.buttonStyle(ChoiceStyle(isMain: true))
                    Button("Adjust") { session.draft = task }.buttonStyle(ChoiceStyle(isMain: false))
                }
            }
            HStack {
                Spacer()
                Button("Nah") { session.dismissMorning(); hide() }.buttonStyle(SuggestionStyle())
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.surface)
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.border))
            .shadow(color: .black.opacity(0.35), radius: 10, y: 5))
    }

    private var showsPhotos: Bool {
        guard mode.isShown, !session.photos.isEmpty, !mode.isTyping else { return false }
        if case .answered = session.phase { return true }
        return false
    }

    /// Real photos, with the credit their licence asks for. A click opens where the photo came from.
    private var photoRow: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(session.photos) { photo in
                Button { if let page = photo.page { NSWorkspace.shared.open(page) } } label: { PhotoCardView(photo: photo, isAlone: session.photos.count == 1) }
                    .buttonStyle(PressStyle())
                    .help(photo.page == nil ? photo.caption : "Open where this photo came from")
            }
        }
    }

    /// Follow-ups, one click each. Saying one works too.
    private var suggestionRow: some View {
        HStack(spacing: 8) {
            ForEach(session.suggestions, id: \.self) { text in
                Button(text) { session.ask(text) }.buttonStyle(SuggestionStyle())
            }
        }
    }

    /// The answer once everything is finished, or nil while there is still something to wait for.
    private var restingText: String? {
        guard !mode.isTyping, mode.isShown, session.aside == nil, !session.isInConversation else { return nil }
        switch session.phase {
        case .answered(let text), .notice(let text): return text
        default: return nil
        }
    }

    /// Nobody should have to close Shifty after every answer. Drawings stay until cleared.
    private func hideWhenRead() async {
        guard let text = restingText else { return }
        // Kept as separate terms: one long sum is too slow for newer compilers to type-check.
        let reading: Double = max(6, Double(text.split(separator: " ").count) * 0.4)
        let suggestions: Double = session.suggestions.isEmpty ? 0 : 5
        let photos: Double = session.photos.isEmpty ? 0 : 8
        let morning: Double = session.morningTasks.isEmpty ? 0 : 40
        let seconds = reading + suggestions + photos + morning
        try? await Task.sleep(for: .seconds(seconds))
        if !Task.isCancelled { hide() }
    }

    private var field: some View {
        TextField("Ask me, or tell me what to do", text: $question)
            .textFieldStyle(.plain)
            .font(.system(size: 14))
            .focused($isFocused)
            .onSubmit(submit)
            .onAppear { isFocused = true }
            .padding(.horizontal, 11).padding(.vertical, 6)
            .background(Theme.raised, in: Capsule())
            .frame(width: 300)
    }

    private var isListening: Bool { session.phase == .listening }

    /// In a conversation, between tasks: nothing to do until the user says the next thing.
    private var isWaitingForNext: Bool { session.isInConversation && session.aside == nil && !isWorking && !mode.isTyping }

    private var isWorking: Bool {
        switch session.phase {
        case .listening, .thinking, .answering, .acting, .confirming: true
        default: false
        }
    }

    private var mood: ShiftyFace.Mood {
        if session.aside != nil || isWaitingForNext { return .listening }
        return switch session.phase {
            case .listening: .listening
            case .failed: .worried
            case .thinking: .thinking
            case .acting: .working
            case .answering: .speaking // the mouth moves while the words arrive
            case .confirming: .thinking
            default: .idle
        }
    }

    private func submit() {
        guard !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        releaseKeyboard()
        session.ask(question)
        question = ""
        mode.isTyping = false
    }
}

/// Shifty's words, handwritten straight onto the screen with no box. A dark glow keeps them readable
/// on light and dark windows alike.
private struct HandNote: View {
    let text: String
    let hint: String?
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Text(text)
                .font(.custom("Noteworthy-Bold", size: 20))
                .foregroundStyle(color)
                .lineSpacing(-2)
            if let hint {
                Text(hint).font(.custom("Noteworthy-Light", size: 13)).foregroundStyle(Theme.text.opacity(0.8))
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        // Two tight dark edges make an outline; the wide one lifts the words off busy backgrounds.
        .shadow(color: .black.opacity(0.95), radius: 0.8)
        .shadow(color: .black.opacity(0.8), radius: 1.6)
        .shadow(color: .black.opacity(0.45), radius: 8)
        .rotationEffect(.degrees(-1.5))
        .accessibilityElement(children: .combine)
    }
}

/// One photo on a dark card, with a handwritten caption and a small credit.
private struct PhotoCardView: View {
    let photo: PhotoCard
    let isAlone: Bool

    var body: some View {
        let width: CGFloat = isAlone ? 300 : 220
        VStack(alignment: .leading, spacing: 6) {
            Image(nsImage: photo.image)
                .resizable().aspectRatio(contentMode: .fill)
                .frame(width: width - 12, height: isAlone ? 190 : 150)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            Text(photo.caption).font(.custom("Noteworthy-Bold", size: 15)).foregroundStyle(Theme.text).lineLimit(1)
            Text(photo.credit).font(.system(size: 9)).foregroundStyle(Theme.muted).lineLimit(1)
        }
        .padding(6).padding(.bottom, 2)
        .frame(width: width, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surface)
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.border))
            .shadow(color: .black.opacity(0.35), radius: 10, y: 5))
        .rotationEffect(.degrees(isAlone ? -1 : 0))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Photo: \(photo.caption). \(photo.credit)")
    }
}

/// Yes and No. Drawn here because system buttons turn grey while another app has the keyboard.
private struct ChoiceStyle: ButtonStyle {
    let isMain: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .semibold)).padding(.horizontal, 14).padding(.vertical, 7)
            .background(isMain ? Theme.accent : Theme.raised, in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.92 : 1).animation(.spring(response: 0.22, dampingFraction: 0.5), value: configuration.isPressed)
    }
}

/// A follow-up: a small outlined capsule, quieter than Yes and No.
private struct SuggestionStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 12, weight: .medium)).lineLimit(1)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(isHovered ? Theme.raised : Theme.surface, in: Capsule())
            .overlay(Capsule().stroke(Theme.accent.opacity(0.45)))
            .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
            .onHover { isHovered = $0 }
            .scaleEffect(configuration.isPressed ? 0.92 : 1).animation(.spring(response: 0.22, dampingFraction: 0.5), value: configuration.isPressed)
    }
}

/// Buttons give a little when pressed.
private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.86 : 1).animation(.spring(response: 0.22, dampingFraction: 0.5), value: configuration.isPressed)
    }
}
