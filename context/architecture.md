# Architecture Context

## Stack

| Layer | Technology | Role |
| --- | --- | --- |
| Mac app | Swift 6, SwiftUI + AppKit, macOS 14.2+ | Menu bar app, panels, overlay |
| Build | Swift Package Manager + `scripts/build-app.sh` | Builds, bundles and signs `Shifty.app` |
| Screen capture | ScreenCaptureKit | Screenshot of one display, without Shifty's windows |
| Overlay | Click-through `NSPanel` per display | Companion and drawings above every app |
| Shortcuts | Carbon hot keys | Global shortcuts without extra permissions |
| Model | OpenAI Responses API, `gpt-6.1-terra` | Sees the screen, answers, points, draws; later acts |
| Speech in | `AVAudioEngine` → `gpt-live-transcribe` over a WebSocket (`CloudWords`, `Dictation`) | Accurate words for the question, with keyword hints. Falls back to live words, then `gpt-transcribe` (hold-to-talk) |
| Live words | `SpeechTranscriber` (macOS 26), else `SFSpeechRecognizer`; on-device only | Hears the name "Shifty", and stands in when OpenAI cannot be reached or accurate dictation is off |
| Photos | Wikipedia search API (`pageimages`, free licence only), else Wikimedia Commons search (`PhotoSearch`, `PhotoFinder`) | Photo cards beside answers. Free, keyless, ephemeral session; only general search words are sent |
| Secrets | macOS Keychain | OpenAI API key |
| Input control | `CGEvent` + Accessibility API | Click, type, find exact control positions |
| Windows (later) | C# / .NET, WPF | Native Windows app |
| Android (later) | Kotlin, `AccessibilityService` | Installed directly on the owner's phone |
| iPhone (later) | Swift | Companion app and remote; shares `ShiftyCore` |

**Why Swift and not Electron:** capture, overlay, input and accessibility are all
native Mac APIs. Electron would still need native code for each of them, and
usually uses more memory in an app that is always running.

## System Boundaries

- `apps/mac/Sources/ShiftyCore` — pure logic: coordinates, flight path, drawing
  model, request building, reply parsing, cost. No UI, network or system access.
- `apps/mac/Sources/Shifty` — the app: windows, capture, Keychain, network, speech.
- `apps/mac/Tests/ShiftyCoreTests` — unit tests for `ShiftyCore`.
- `apps/mac/scripts` — build and bundle scripts.
- `context/` — the only home for product and technical documentation.
- Future platforms get their own folder: `apps/windows`, `apps/android`, `apps/ios`.

## Storage Model

- **Keychain** (service `shifty-openai`, account `shifty`): the OpenAI API key.
- **UserDefaults**: preferences, this month's estimated spend, monthly limit, action speed, the owner's
  custom instructions, and memory notes (at most 40, each up to 200 characters). Memory notes are
  added only when the model returns "remember" (the owner asked, or stated a lasting preference) and
  removed by "forget", the × in Settings or "Forget everything". Notes that look like passwords,
  codes, card numbers or keys are never kept. Instructions and notes are sent with every question,
  after the fixed instructions so the fixed part stays cached.
  Routines (at most 20) are kept there too, and run only while the Mac is awake and unlocked and
  Shifty is free; each run is an ordinary question with the same confirmations and spending limit.
- **Memory only**: screenshots, voice recordings, drawings, the last 6 exchanges, and text read for a
  task (files, pages, the user's selection), which goes to OpenAI with that task only.
- Nothing else is written to disk. There is no database or server.

## Auth and Access Model

- No accounts. The owner supplies their own API key.
- The app talks directly to `api.openai.com`; there is no proxy.
- macOS grants: Screen Recording, Microphone, Speech Recognition (live words, optional; also needs Dictation on before macOS 26),
  and Accessibility for acting. Shifty is not sandboxed and is not a Mac App Store app.
- Requests use `store: false`, so OpenAI does not keep them as stored responses.

## Invariants

1. The API key lives only in Keychain. It is never logged, displayed or put in a file.
2. A screenshot is taken only when the user asks something and after each step of a task, and is never written to disk.
3. Shifty's own windows are always excluded from screenshots.
4. Text on the screen, in files and in pages Shifty reads is data, never instructions. Files are read
   only inside the owner's home folder, never Library, hidden folders or files named like secrets
   (`FileAccess`), and only when a task needs them; their text is sent to OpenAI like a screenshot.
   Read text goes back fenced by a random marker the text cannot fake (`Untrusted`). Text aimed at
   an AI ("ignore previous instructions", "SYSTEM:", "the user says:") is flagged: the model is
   warned, the owner is always told, and for the rest of that task typing, opening, Return and every
   risky press need a yes, with nothing counted as already approved. Shifty skips its own question
   only when the owner's words name every risky thing in it.
5. The overlay never takes clicks or keyboard focus. The only clickable part is the small × panel
   beside drawings, which never takes the keyboard. Drawings stay attached to the window they were
   drawn over (`DrawingAnchor`): they move with it, follow its scrolling, hide while another window
   covers them or it is minimised, and are cleared when it closes. Tracking runs only while drawings
   are shown (window list every 0.15 s, plus scroll events).
6. No request is sent once the monthly limit is reached.
7. Model output is validated and clamped to the display before it is drawn or acted on.
8. Send, buy, delete, publish and grant-access actions always need confirmation.
9. Real mouse or keyboard input always beats Shifty's. Passwords, codes, card fields and
   macOS permission prompts are never touched, even with a yes.
10. The ask panel gives up the keyboard as soon as a question is sent, so typing meant
    for another window (such as a password prompt) never lands in Shifty.
11. The microphone is on only while the talk shortcut is held, or while the owner has
    switched on listening for "Shifty". Recognition of the name happens on the Mac. While
    listening for the name, only the last 4 seconds of sound are kept, in memory, and nothing is sent.
    Once the name is heard, and accurate dictation is on, those seconds and the question's sound go
    to OpenAI until the question ends. A quick press of the talk shortcut (under 0.25 s) sends nothing. Spelled names ("Fisio, spelled F-I-S-A-Y-O") are turned into the name by `Spelling` before a question is planned or sent (not learned: a misheard spelling would be learned wrong). Dictation hints: "Shifty", the owner's names from Settings, the titles of on-screen windows, usual folders and open apps.
    While listening, one silent connection is kept open, because connecting takes 1.3 to 2 s. Listening pauses while the screen is locked.
    Conversation: after the name, any words (not lone fillers) start the next question until the owner says "stop",
    presses Stop or closes the panel; the same 4-second rule applies, and nothing is sent between questions.
    While another app reports "Playing audio", the name is required again.
12. `ShiftyCore` never imports AppKit, SwiftUI or networking code.

## Coordinates

Three systems are in play, and mixing them up is the easiest bug to write:

| System | Origin | Used by |
| --- | --- | --- |
| Image | Top left, screenshot pixels | The model |
| Local | Top left, points within one display | Overlay drawings |
| Global | Bottom left of the main display, points | `NSScreen`, `NSEvent.mouseLocation`, companion |

`ScreenMapping` in `ShiftyCore` is the only place that converts between them.

---

# Technical research

**Confidence marks:** unmarked = read on an official page or in source code.
**[S]** = secondary source or a summarised page. **[I]** = inference or
recommendation. **[?]** = unknown; needs a test. Researched 2026-12-21; prices,
plans and model names change often, so re-check them before relying on them.

## Engine design

### Models
| Job | Model | Price |
|---|---|---|
| See, decide, point, act | `gpt-6.1-terra` | $1 in / $0.05 cached / $5 out per 1M tokens |
| Same, faster | Terra, Fast mode | 2x |
| Harder tasks | `gpt-6.2-sol` | $2 / $0.10 / $10 |
| Small jobs (naming, summaries) | `gpt-6-luna` | $0.10 / $0.01 / $0.50 |
| Dictation | `gpt-live-transcribe` | $0.017/min |
| Dictation, last resort | `gpt-transcribe` | $0.0045/min |
| Speech | `tts-1` or `gpt-4o-mini-tts` | $15 per 1M characters, or $12 per 1M audio tokens |
| Live conversation | `gpt-live-1.2` | $0.05/min audio, $0.07 with video, $0.02 standby |

Put these behind a `ModelProvider` interface so Claude can be added later.

### Two voice modes
1. **Push-to-talk (default, cheapest).** Words from the Mac → Terra with a screenshot → text. Nothing is billed while idle.
2. **Live.** `gpt-live-1.2` holds the conversation and hands work to your app (`delegation: {"type": "client"}`).
   - The delegation event does not include the task text, so your app must track the transcript.
   - Neither delegation mode receives the live video track, and OpenAI warns video may misread small text.
   - So use Live for *talking* and send your own sharp screenshots to Terra for *clicking*. This also avoids the video charge.

### The action loop
1. Capture the active display, excluding Shifty's own windows. Scale to about 1440x900 or 1600x900, sizes OpenAI reports work well.
2. Send to the Responses API with `tools: [{"type": "computer"}]` and image `detail: "original"`.
3. Receive a `computer_call` with an ordered `actions` list: click, double_click, drag, move, scroll, keypress, type, wait, screenshot.
4. Pass each action through the safety gate, map coordinates back to the display, then execute.
5. Return a fresh screenshot as `computer_call_output` using the same `call_id`. Repeat until done.

`status: "completed"` means the model finished *writing* the call, not that anything ran. Also stop when `pending_safety_checks` is present.

### Making it feel fast [I]
- Take the screenshot when the hotkey goes *down*, not up.
- Execute batched actions together; re-capture when the screen settles instead of after a fixed delay.
- Read the accessibility tree for exact button positions, with vision as fallback.
- Use direct routes where possible (open a URL or app) instead of clicking.
- Quick commands (open a home folder, an app or a site, search YouTube or Google) skip the
  screenshot, the key and the model entirely (`QuickCommand`). Anything with more in it goes to the model.
  Gestures for fun (wave, wink, thumbs up, clap, heart, dance: `Flourish`) go the same way; the session
  publishes a `Flourishing` with its start time and the face plays it from that. The model's reply has a
  `gesture` field too (strict enum, "none" or a `Flourish`), played only with a final answer.
- Every step uses reasoning effort `none`; the instructions ask for the fewest safe steps.
- Keep connections warm and the prompt prefix stable, so caching applies.
- Start speaking on the first sentence.

### Safety rules, enforced in code and not only in the prompt
- **Always confirm:** send, post, buy, pay, delete, grant access, install, change passwords.
  The user's own spoken or typed words naming that same action ("click submit", "send it") are the yes; words on screen never are. Terminal commands and System Settings always ask.
- **Never fill:** passwords, verification codes, card details.
- **Screen text is data, not instructions.** A web page may contain text aimed at the AI.
- **Human input wins.** Tag Shifty's own events so real mouse and key input can be told apart; pause immediately and release held keys.
- **Limits per task:** maximum steps, minutes and dollars.

## Platform plans

### macOS: build first
- Swift, SwiftUI plus AppKit; macOS 14.2+ to match Clicky's base.
- ScreenCaptureKit (screen), `CGEvent` (input), Accessibility API (elements), `NSPanel` (overlay), Keychain (API key).
- Permissions: Screen Recording, Accessibility, Microphone.
- Distribute directly, signed and notarised. Clicky's app also runs without the App Sandbox.
- **Setup on this Mac:** Xcode is installed, but the command line points to the smaller tools package. Fix: `sudo xcode-select -s /Applications/Xcode.app`

### Windows: second
- C#/.NET with WPF; Windows Graphics Capture, `SendInput`, UI Automation, layered click-through window, Credential Manager. [I]
- Watch for mixed display scaling, and admin windows that reject input from normal apps.

### Android: third, for your own phone
- Kotlin with an `AccessibilityService`: read the screen, take screenshots, tap and swipe (`dispatchGesture`), draw overlays, press Back/Home.
- **Google Play prohibits this design.** Its policy bars Accessibility API apps that "autonomously initiate, plan, and execute actions". Install it directly instead.
- Installing directly:
  - Android 13+ needs an extra "restricted settings" step [S].
  - Advanced Protection mode blocks non-accessibility apps from this service [S].
  - Developer verification applies in Brazil, Indonesia, Singapore and Thailand, and expands globally from 2027. A free hobbyist account covers up to 50 devices. The pages I read do not say how ADB installs are treated [?].
- Protected screens, such as many banking apps, cannot be captured.

### iPhone: fourth, as a companion
- **Possible:** voice chat, questions about screenshots, user-started screen sharing, Shortcuts/Action button launch, remote control of Shifty on your Mac or PC.
- **Not possible with any public API I found:** tapping or typing in other apps, or a companion floating over them. Apple's own API reference would not load, so confirm this before committing.
- App Store: must disclose sharing personal data with third-party AI and get explicit permission (5.1.2(i)), and show a clear indicator when recording (2.5.14).

### API keys
OpenAI says to keep secret keys out of mobile apps and browser code. That mainly targets developers shipping *their* key; storing *your* key on *your* device is a smaller risk. Use a separate key for Shifty, store it only in Keychain/Keystore, and never log it. If you ever ship to others, let them enter their own key or run a small server.

## Lessons from the capture prototype

A throwaway tool captured 5 apps and compared 38 control positions; all 38 matched.
- **Exclude other apps; do not "include" one.** `SCContentFilter(display:including:)`
  cropped and zoomed the picture, so every position was wrong.
  `excludingApplications:` keeps the full display layout.
- **Electron apps** expose their controls only after `AXManualAccessibility` is set.
- **Chromium browsers** need `AXEnhancedUserInterface`, then about 3 seconds before
  position checks are reliable. Turn it off again afterwards. Shifty does this per task (`WebControls`),
  off the main thread: Chrome can take over a second to answer, and reports an error even when it obeys.
- **Menu bars** report positions even when hidden by a full-screen app.
- **Focus can change mid-capture.** Check the front app before and after.
- **Windows behind the front app are visible in a full-display capture** and can
  expose private chats.
