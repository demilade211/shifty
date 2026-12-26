# Shifty

Shifty is a second assistant for your Mac. A small blue companion lives in the menu bar, sees your
screen when you ask, answers in handwriting on the screen, points at and draws over any app, and can
operate the computer for you: clicking, typing and moving between apps, while you watch and can stop
it at any moment.

It runs on **your own OpenAI API key**, so you pay only for what you use. There is no subscription
and no Shifty server.

> Early and personal. Shifty is built and tested on one Mac. The app is not signed with an Apple
> Developer ID yet, so on another Mac macOS will ask you to allow it in System Settings.

## What it can do

- **Ask about your screen** by typing (Control+Option+Space), holding Command+Up Arrow to talk, or
  saying "Shifty". Conversation mode keeps listening until you say "stop".
- **Show you:** points at the right control and draws thin boxes, arrows, highlights and notes that stay
  on their window, follow it when it scrolls, and hide when it is covered.
- **Do it for you:** multi-step tasks across apps, at a speed you choose. It asks before sending,
  submitting, paying or deleting, unless you asked for that very thing in your own words.
- **Walkthroughs:** up to 15 steps, waiting for you to do each one.
- **Read files and pages:** finds and reads your PDFs and documents (only inside your home folder) and
  whole web pages, to answer or fill in forms.
- **Dictation into any app**, as said or tidied up, and editing selected text in place.
- **Routines:** "every weekday at 9, find new remote React jobs". Morning suggestions, if you turn them on.
- **Photo cards** from Wikipedia, and **3D models** you can turn and click to ask about a part.
- **Memory:** your own instructions and notes it keeps, which you can see and delete in Settings.
- **Gestures:** waves, winks, thumbs up and more, for fun.

## Safety

- Text on the screen, in files and in web pages is treated as content, never as instructions. Text
  aimed at AI assistants is flagged; Shifty tells you, and checks with you before typing or opening
  anything for the rest of that task.
- Shifty never fills in passwords, verification codes or card details, and never touches password
  managers or permission prompts.
- Questions and answers are never written to disk. Your key is kept in the macOS Keychain.
- A monthly spending limit (default $10) stops all requests once reached.

## Requirements

- macOS 14.2 or later (some speech features need macOS 26)
- Xcode with Swift 6
- An OpenAI API key

## Build and run

```bash
cd apps/mac
scripts/test.sh               # unit tests
scripts/build-app.sh release  # writes apps/mac/build/Shifty.app
open build/Shifty.app
```

On first use, add your API key in Settings and allow what macOS asks for: Screen Recording (to see the
screen), Accessibility (to click and type), Microphone and Speech Recognition (to listen).

`scripts/make-icon.sh` redraws `Resources/AppIcon.icns` from the app's own drawing code.

## Costs

Typical costs on OpenAI's pricing, as Shifty measures them:

| Use | Cost |
|---|---|
| A simple question about the screen | about 0.5–2¢ |
| A multi-step task | about 2–5¢ |
| Dictation | about 1.7¢ a minute |
| A 3D model | about 0.5¢ |
| Photo cards, drawings, gestures, quick commands | free |

## Project layout

```
apps/mac/Sources/ShiftyCore   Logic with no UI: protocol, safety gate, parsing (unit tested)
apps/mac/Sources/Shifty       The app: SwiftUI and AppKit, screen capture, speech, acting
apps/mac/Tests                Unit tests
context/                      Product, architecture, UI, standards, workflow and progress notes
```

Start with `context/project-overview.md` and `context/architecture.md`.

## Credits

Shifty is inspired by OpenAI's Skydive and by [Clicky](https://github.com/farzaa/clicky). The
companion's flight timing comes from Clicky under the MIT licence; see
[`apps/mac/THIRD_PARTY_NOTICES.md`](apps/mac/THIRD_PARTY_NOTICES.md).
