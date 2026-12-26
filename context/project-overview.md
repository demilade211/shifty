# Shifty

## Overview

Shifty is a second assistant for your computer. A small companion lives on your
screen, sees what you see, answers questions, and shows you things by pointing
and drawing on top of any app. It will also operate the computer for you:
clicking, typing and moving between apps. It combines what OpenAI's Skydive and
Clicky/HeyClicky do, but runs on your own API key, so you pay for what you use
instead of a subscription. OpenAI comes first; Claude may be added later.

## Goals

1. **Show me:** point at, circle, box, highlight, and write notes over any app.
2. **Do it for me:** carry out multi-step tasks across apps, with the user in control.
3. **Answer me:** discuss what is on screen, by text and by voice.
4. **Pay as you go:** use the owner's API key, show the cost, and enforce a limit.
5. **Everywhere:** macOS first, then Windows, Android (owner's phone) and iPhone.

## Core User Flow

1. Shifty starts in the menu bar; the companion follows the cursor.
2. The user presses Control+Option+Space to type, or holds Command+Up Arrow to talk, and asks a question or gives a task.
3. Shifty captures the display the cursor is on, without its own windows.
4. The model answers. The companion flies to the relevant control and draws.
5. For a task, Shifty acts step by step and asks before anything risky.
6. The user can clear drawings, redirect, take over, or stop at any moment.

## Features

The full matrix, with priorities per platform, is under "Feature priorities".

### Companion and drawing
- Follows the cursor, flies to a target, labels it, and returns
- Circles, boxes, arrows, lines, highlights and notes on any display

### Asking
- Typed or spoken (push-to-talk) questions about the current screen; live voice later
- Replies shown as text only; the owner does not want speech

### Acting
- Click, type, scroll, drag and press keys, with confirmation and instant takeover

### Cost and privacy
- API key in secure storage, running monthly cost, monthly spending limit

## Scope

### In Scope
- The four platforms above, built in that order
- P1 and P2 features in the matrix; P3 once those are reliable

### Out of Scope
- Subscriptions, user accounts and a hosted backend, while Shifty is for personal use
- Filling in passwords, verification codes or card details
- Controlling other apps on iPhone (no public API found)
- Google Play distribution (its policy prohibits this kind of app)
- Skydive or Clicky names, logos, artwork or sounds

## Success Criteria

1. The companion points at the right control on every connected display.
2. Shifty finishes about 20 of the owner's everyday tasks from start to finish.
3. Stop and takeover work immediately, every time, including mid-task.
4. Nothing is sent, bought or deleted without confirmation.
5. The cost shown matches OpenAI's own usage page closely.

---

# Product research

**Confidence marks:** unmarked = read on an official page or in source code.
**[S]** = secondary source or a summarised page. **[I]** = inference or
recommendation. **[?]** = unknown; needs a test. Researched 2026-12-21; prices,
plans and model names change often, so re-check them before relying on them.

## Key findings

- **Skydive** (OpenAI, launched 14 Dec 2026) *operates* your computer. It watches the screen live, listens, and clicks and types for you.
- **Clicky**, now **HeyClicky** (by Farza), *teaches and assists*. A companion beside your cursor sees the screen, talks, and points at things. It has since added background agents, dictation, integrations and computer control.
- **Shifty** can be one app with one engine and three levels: **Show me** (point and explain), **Do it** (operate the computer), **Hand it off** (background job).
- **There is no Skydive API**, but its building blocks are public: `gpt-6.1-terra` (the model Skydive runs on), OpenAI's `computer` tool, and `gpt-live-1.2` for full-duplex voice.
- **You cannot fully match its speed.** OpenAI rebuilt its serving stack to stream video into the model. API users of the same model work with screenshots.
- **iPhone cannot do the main feature.** I found no public iOS API to tap in, or draw over, other apps. Android can, on your own phone.
- **Clicky's original source is MIT licensed**, so its code can be reused if the licence notice is kept.

## Skydive: feature inventory

### Availability
| Item | Detail |
|---|---|
| Platforms | macOS 26+; Windows 10 build 19041+ and Windows 11 (added 18 Dec) |
| Plans | Pro (not in EEA, UK or Switzerland) and Business Premium (everywhere ChatGPT is available) |
| Temporary access | Plus (outside EEA/UK/CH) and Business Standard: 1 free hour a week until 2 Jan 2027 |
| Allowance if spent only on Skydive | Pro 100: 5 h/week. Pro 200: 10 h. Pro 500: 25 h (2.7 h at Fastest). Business Premium: 5 h |
| Credits | 50 per minute at Default speed |
| Model | `gpt-6.1-terra`, not user-selectable [S] |

### Starting and controls
| Feature | Behaviour |
|---|---|
| Entry point | Button at the bottom of the ChatGPT sidebar, beside the profile; also a Dock/taskbar icon |
| Shortcut | Mac: Control+Space. Windows: Ctrl+Shift+Space. Customisable |
| Panel | Opens at top centre; can be dragged to either top corner; X minimises it |
| Voice/typing switch | Command+D |
| Stop | Stop button, Esc twice within 1 second, or "Stop Skydive" in the sidebar |
| Resume | Return resumes a paused task |
| Mic | Optional. Can be muted; typing alone works |

### Behaviour while working
| Feature | Behaviour |
|---|---|
| Live view | Continuous feed of the desktop, including while actions run |
| Early start | Often begins step 1 while you are still speaking |
| Steering | Accepts new instructions mid-task ("keep the bar chart, but put the legend on the right") |
| Takeover | Moving the mouse or typing takes priority. It may take the pointer back once you stop |
| Show, don't do | Points, circles, draws, and writes notes on screen. Drawings can be dismissed with an X or by asking |
| Cross-app work | Moves between apps within one task |
| Confirmation | Pauses for review before actions such as sending a message or permanently deleting files |
| Safety monitor | Real-time checks can block a reply or stop an action |

### Settings
Open shortcut, custom instructions, model speed (Default/Fastest), mouse speed (Deliberate/Balanced/Fast), keep focus in Skydive, reset memory.

### Usage and privacy
- Background listening uses allowance even in silence. It pauses at 50% and asks whether to continue.
- OpenAI says it keeps no screen images, video or mic audio. If a safety check flags something, it may keep a transcript, a text summary of the screen, and an action record.

### Speed (OpenAI's own figures)
- Over 10x faster than ChatGPT's earlier computer use. Responses are 17x faster at Default and 26x at Fastest.
- On OSWorld 2.1, about 2 minutes per task versus 11 before, with "similar" accuracy.

### How it is built
- Voice goes into the model directly as audio, and screen images are streamed to it.
- Inspection by the open-skydive project found a native app that loads ScreenCaptureKit and LiveKit WebRTC, with component names `PhysicalInputMonitor`, `DesktopDrawingOverlay` and `HeldInputRelease` [S]. In other words: detect human input, draw on the desktop, release held keys on stop.

### Weak points to improve on
Tight quotas, paying for silence, no model choice, region locks, and mistakes that happen quickly [S].

## Clicky / HeyClicky: feature inventory

### 3a. Open-source original (I read the source)
macOS 14.2+, Swift, SwiftUI plus AppKit, about 7,700 lines of Swift, MIT licence.

**Pipeline:** hold Ctrl+Option → record → transcribe → screenshot every display → vision model → speak the reply → fly the cursor to the target.

| Part | How it works |
|---|---|
| Hotkey | Listen-only `CGEvent` tap, which reliably catches modifier-only shortcuts |
| Capture | ScreenCaptureKit, one JPEG per display, longest side 1280 px, quality 0.8, own windows excluded, cursor's screen first and labelled "primary focus" |
| Transcription | Swappable: AssemblyAI (default), OpenAI, Apple Speech |
| Model | Claude Sonnet 4.6 or Opus 4.6, streamed. An `OpenAIAPI.swift` client is also in the repo |
| Voice | ElevenLabs `eleven_flash_v2_5` |
| Memory | Last 10 exchanges, current session only |
| Pointing | Model ends its reply with `[POINT:x,y:label:screenN]` or `[POINT:none]`; the app strips the tag and maps pixels to the right display |
| Overlay | Transparent, click-through window per screen at screen-saver level, present on all Spaces |
| Flight | Quadratic bezier at 60 fps; duration = distance/800, clamped to 0.6–1.4 s; arc height = min(20% of distance, 80 px); rotates along its path; grows to 1.3x mid-flight |
| States | Idle, listening (waveform), processing (spinner), responding |
| Hidden mode | Companion appears for one interaction, then fades out |
| Keys | Cloudflare Worker proxy. Unnecessary for Shifty, because you supply your own key |

It cannot click or type. Personality rules in the prompt: one or two sentences, casual, written for the ear, no markdown, never "simply" or "just".

### 3b. Commercial HeyClicky
macOS 14.2+ and Windows 10/11. I found no iOS or Android version.

| Area | Features |
|---|---|
| Home | Lives in the notch (floating island on Windows); hover to peek; resizable chat window; light/dark; usage ring |
| Companion | Floating cursor (can be hidden); rings, highlights, arrows, lines, photo cards, 3D models; drawings scroll with the page |
| Voice | Hold-to-talk with custom shortcut; barge-in; Always On (headphones only); voice picker; 0.5–1.5x speed; captions; 130+ languages; stays quiet on calls |
| Teaching | Step-by-step walkthroughs; next-step suggestions after answers |
| Typing and files | Type instead of talk; drag files onto the notch |
| Dictation | Hold to dictate into any app; hands-free mode; custom dictionary; "Ramble" turns loose speech into a draft using the screen as context |
| Agents ("Clickys") | Background jobs with own name, chat, memory and files; up to 5 per request; stop, retry, follow up |
| Computer control ("drive") | Asks first, then uses mouse and keyboard; mouse movement, speech or Esc takes control back; "Not now" silences requests for 30 min |
| Browser | Extension for Chrome, Edge, Brave, Arc, Vivaldi; own tab group; will not fill passwords, codes or payment fields; upload approval |
| Routines | Scheduled jobs created by voice; pause after 3 straight failures |
| Suggestions | Morning ideas based on connected apps; can be turned off |
| Integrations | Gmail, Drive, Sheets, Calendar, Notion, Linear, Spotify and "100+", through Composio |
| Memory | Profile and short-term memory files, per-agent memory, "forget" on request |
| Onboarding | Hatching animation, questions, permissions, hands-on tutorial |

**Pricing**
| Plan | Monthly | Yearly (per month) | Notes |
|---|---|---|---|
| Free | $0 | $0 | Daily limit, 2 connected apps |
| Pro | $20 | $16 | 50x Free usage, unlimited dictation |
| Max | $100 | $80 | 250x Free usage, all-day computer control |

**Lessons from its changelog:** proactive features were added, removed twice, then brought back; activity tracking was removed; many fixes concern frozen jobs and dropped connections. Leave proactive features until last. [I]

## Feature priorities

P1 = first usable release, P2 = next, P3 = later. Priorities are my recommendation.

| Feature | From | macOS | Windows | Android | iPhone |
|---|---|---|---|---|---|
| Own API key, stored in OS secure storage | New | P1 | P1 | P1 | P1 |
| Live cost meter and spending cap | New | P1 | P1 | P1 | P1 |
| Push-to-talk and typing | Both | P1 | P1 | P1 | P1, in app |
| See the screen | Both | P1 | P1 | P1 | P2, user starts sharing |
| Spoken replies, captions | Both | P1 | P1 | P1 | P1 |
| Companion that points | Clicky | P1 | P1 | P1 | No: mark up a screenshot instead |
| Circles, arrows, notes | Both | P1 | P1 | P2 | Screenshot only |
| Click, type, scroll, drag | Both | P1 | P1 | P1 | **No** |
| Esc twice, takeover on input | Both | P1 | P1 | P1, Stop button | n/a |
| Confirm risky actions | Both | P1 | P1 | P1 | n/a |
| Model and speed choice | Skydive | P1 | P1 | P2 | P2 |
| Live conversation with barge-in | Both | P2 | P2 | P2 | P2 |
| Step-by-step walkthroughs | Clicky | P2 | P2 | P3 | Screenshot only |
| Dictation into any app | Clicky | P2 | P2 | P3 | P3, needs a keyboard extension |
| Custom instructions, memory | Both | P2 | P2 | P2 | P2 |
| Background agents, routines | Clicky | P3 | P3 | P3 | View and start remotely |
| Browser extension, integrations | Clicky | P3 | P3 | P3 | P3 |
| Phone as remote for your computer | New | P3 | P3 | P3 | P3, the best iPhone feature |

## What pay-as-you-go will cost

Estimates from list prices. Terra's image multiplier is not published; I assumed the 1.2x used by sibling models. Extra reasoning tokens would add to these.

| Use | Estimate | Basis |
|---|---|---|
| One spoken question about the screen | ~1.2¢ | 10 s audio, 1 screenshot, ~4,000 tokens in, 150 out, 400 characters spoken |
| 30 questions a day for a month | ~$10 | 900 questions |
| 20-step computer task | ~7¢ (~14¢ Fast) | New screenshot each step, history cached, 150 tokens out per step |
| Live conversation | $3.00/hour, $4.20 with video | Plus the cost of Terra's work |

**When it saves money**
- **Clicky-style use:** $20 Pro equals about 1,700 questions. Lighter use is cheaper on your own key.
- **Skydive-style use:** push-to-talk tasks are cheap, about 1,400 standard 20-step tasks for $100.
- **Not always-on Live:** 5 h/week is about $65/month in audio alone, or $91 with video. That is close to a subscription, so push-to-talk should be the default.
