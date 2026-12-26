# Shifty

Shifty is a second assistant for your Mac. A small blue companion lives in the menu bar, sees your
screen when you ask, answers in handwriting on the screen, points at and draws over any app, and can
operate the computer for you: clicking, typing and moving between apps, while you watch and can stop
it at any moment.

It runs on **your own OpenAI API key**, so you pay only for what you use. There is no subscription
and no Shifty server.

> Early and personal. Shifty is built and tested on one Mac. There is no ready-made download yet: you
> build it on your own Mac in a few steps, described under [Install](#install).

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

## Install

Shifty is installed by building it from this code on your own Mac. It takes about 10 minutes, most of
it waiting for downloads. You type a few commands into **Terminal** (press Command+Space, type
"Terminal", press Return).

**You need:** macOS 14.2 or later (some speech features need macOS 26), about 3 GB of free space, and an
OpenAI API key from [platform.openai.com/api-keys](https://platform.openai.com/api-keys) with a little
credit on the account.

### 1. Install Apple's developer tools

```bash
xcode-select --install
```

A window asks to install the Command Line Tools. Click **Install** and wait for it to finish. If it says
they are already installed, go to the next step.

You do not need the full Xcode app to build Shifty. You need it only to run the unit tests.

### 2. Download Shifty

```bash
cd ~/Documents
git clone https://github.com/demilade211/shifty.git
cd shifty/apps/mac
```

You can also download the ZIP from the green **Code** button on GitHub, unzip it, and `cd` into its
`apps/mac` folder.

### 3. Build the app

```bash
bash scripts/build-app.sh release
```

The first build takes a few minutes. It ends with `Built …/build/Shifty.app`.

### 4. Move it to Applications and open it

```bash
cp -R build/Shifty.app /Applications/
open /Applications/Shifty.app
```

Shifty has **no Dock icon**. Look for its small face in the **menu bar** at the top right of the screen.
On a crowded menu bar it can be hidden behind the notch: quit an app or two to make room.

### 5. Add your API key

Click the face in the menu bar, choose **Settings…**, and paste your key into **OpenAI API key**. It is
saved in your Mac's Keychain, never in a file.

### 6. Allow what macOS asks for

The first time you use each feature, macOS asks for permission. Click **Open System Settings** and
switch Shifty on in **Privacy & Security**:

| Permission | Used for |
|---|---|
| Screen Recording (Screen & System Audio Recording) | seeing your screen when you ask |
| Accessibility | clicking and typing for you |
| Microphone and Speech Recognition | listening when you talk to it |

After you allow Screen Recording or Accessibility, quit Shifty from its menu and open it again.

### 7. Try it

Press **Control+Option+Space** and type a question about your screen, or choose **Show Me a Demo** from the
menu.

### Updating

```bash
cd ~/Documents/shifty && git pull
cd apps/mac && bash scripts/build-app.sh release
rm -rf /Applications/Shifty.app && cp -R build/Shifty.app /Applications/
```

If a permission stops working after an update, switch Shifty off and on again in System Settings.

## Troubleshooting

**`xcrun: error: invalid active developer path` or `unable to find utility "swift"`.** The developer
tools are missing or were removed by a macOS update. Run `xcode-select --install` and try again. If that
says they are installed but the error stays, reinstall them:

```bash
sudo rm -rf /Library/Developer/CommandLineTools
xcode-select --install
```

**`xcrun: error: missing DEVELOPER_DIR path: /Applications/Xcode.app/Contents/Developer`.** You have an
older copy of Shifty whose scripts required Xcode. Get the latest code (`git pull`, or download the ZIP
again) and build again with the steps above. You do not need to install Xcode.

**`Shifty: DEVELOPER_DIR is set to …, which does not exist`.** Run `unset DEVELOPER_DIR` and build again.

**"You have not agreed to the Xcode license".** Run `sudo xcodebuild -license accept`, or open Xcode once.

**`Shifty needs Swift 6 or later`.** Update macOS, Xcode or the Command Line Tools in **System Settings >
General > Software Update**.

**`Permission denied` when running a script.** Start it with `bash`, as in the steps above.

**Nothing appears after opening the app.** Shifty lives in the menu bar, not the Dock. If you still cannot
see it, check Activity Monitor for "Shifty".

**Shifty cannot see the screen even though it is switched on.** Remove Shifty from the Screen Recording
list with the minus button, open Shifty again and allow it once more.

### For developers

```bash
cd apps/mac
bash scripts/test.sh          # unit tests (needs the full Xcode app)
bash scripts/build-app.sh debug
open build/Shifty.app
```

The scripts find Xcode or the Command Line Tools themselves. To pick one, set `DEVELOPER_DIR`.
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
