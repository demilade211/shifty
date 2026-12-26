# UI Context

## Theme

Dark, compact panels that float over other apps, with one warm accent colour. The
companion carries the personality; everything else stays quiet. Drawings must be
readable over any background, so strokes have a dark outline. Keep them thin: 2 pt with a 3.5 pt outline;
borders 1 pt; the target ring 1.5 pt.

## Colors

Defined once in `apps/mac/Sources/Shifty/Theme.swift`. No colour values elsewhere.

| Role | Token | Value |
| --- | --- | --- |
| Panel background | `Theme.surface` | `#17181C` at 96% |
| Raised surface | `Theme.raised` | `#24262C` |
| Primary text | `Theme.text` | `#F5F3EF` |
| Muted text | `Theme.muted` | `#A3A6AF` |
| Accent, Shifty | `Theme.accent` | `#2F80FF` |
| Face light, deep | `Theme.faceLight`, `Theme.faceDeep` | `#7CC0FF`, `#1550D6` |
| Face lines, tongue, eye glow | `Theme.ink`, `Theme.tongue`, `Theme.iris` | `#0B1B45`, `#FF7E93`, `#2F5FC4` |
| Border | `Theme.border` | `#FFFFFF` at 12% |
| Error | `Theme.error` | `#FF6B6B` |
| Success | `Theme.success` | `#4CC38A` |

Drawing colours the model may choose: orange (default), blue, green, yellow, red.

## Typography

| Role | Font |
| --- | --- |
| UI text | System (SF Pro), 13–15 pt |
| Drawing notes | System rounded, semibold, 14 pt |
| Shifty's replies | Noteworthy Bold 20 pt; hints Noteworthy Light 13 pt |

## Border Radius

| Context | Radius |
| --- | --- |
| Notes, labels, fields | 10 |
| Pop-up | 24 |

## Component Library

SwiftUI and AppKit only. No third-party UI packages.

## Layout Patterns

- **Companion:** Shifty's blue mitten hand, pointing up and left, its fingertip just
  below and right of the cursor tip (and of the target when pointing). A ring turns
  while it is thinking.
- **App icon:** Shifty waving, on a deep blue rounded tile. Drawn by the app's own face
  code; `apps/mac/scripts/make-icon.sh` writes `Resources/AppIcon.icns`.
- **Photo cards:** up to 2 under the handwritten answer, dark rounded cards with a handwritten
  caption and a small credit; a click opens the source page.
- **3D model window:** a dark floating window on the right; the model turns slowly, the part under
  the pointer glows blue, and a line at the bottom says what a click will do.
- **Morning tasks:** a dark rounded list under "Good morning!", each row with blue "Do it" and grey
  "Adjust", and "Nah" at the bottom right.
- **Menu bar icon:** a template image of Shifty's face with the tooth gap; an ear while
  listening for the name.
- **Pointing:** flies in an arc, lands beside the target, pulses a ring on it, shows a
  1–4 word label, then returns after 6 seconds.
- **Drawings:** drawn in over about half a second; they stay until cleared or until
  the next question.
- **Shifty's face:** blue and kind, as cute as possible, with **one whole tooth missing in the
  middle** (the owner's own smile, not just a gap). Never fill it or hide the teeth, even when
  worried. Big dark shiny eyes set low and far apart, small soft brows, a round smile, no blush.
  Brows never slant down inwards and eyes never half close: that looks sly. Blinks are happy curves.
- **Hands and gestures:** small round mitten hands in the head's blue with a thin ink edge, shown
  only while a gesture plays, then gone. Asked for by voice or typing, done at once: wave, wink,
  thumbs up (with a wink), clap (sparks), heart (heart eyes, hands on cheeks, floating hearts, `Theme.heart`
  `#FF5C7A`), dance (music notes). Each lasts 1.4 to 3.2 seconds; none play with Reduce Motion.
  The model may also pick one with an answer (`gesture`): a wave when greeted, a thumbs up or clap
  when a task is done, a heart when thanked. Usually none, and never while acting.
- **Pop-up:** top centre of the display with the cursor. The head sits in the middle, and under
  it a small dark capsule that holds only what needs a click: a moving sound wave and "Listening…"
  (or dots with "Thinking…", "Writing…", "Working…"), Yes and No, the typing field, the button that
  fixes an error, and one round button on its right: Stop (blue) while anything is happening or a
  conversation is on, Close otherwise. After an answer the capsule is just the Close button.
- **Shifty's words:** replies, its questions, the step it is on and errors are handwritten straight
  onto the screen under the capsule (Noteworthy Bold 20 pt, centred, tilted 1.5°, no box), white with
  a tight dark outline and a soft dark glow so they read on light and dark windows; errors in
  `Theme.noteError` `#FF9C9C`. Clicks go through the words. The head springs in, then the capsule
  grows down out of it. After an answer it all hides in 6 seconds or more, depending on length;
  drawings stay. What was heard is not shown.
- **Moods:** idle, listening (ripples), thinking and working (orbiting dots), speaking (while the answer arrives; there is no sound),
  worried. Moods blend through springs. Reduce Motion shows still faces.
- **Menu bar icon:** a face, or an ear while listening for the name.
- **Listening switched on or off:** the pop-up says so for a few seconds, unless it is busy.
- **Finding Shifty:** on first launch, and whenever the app is opened again, the
  companion points at the menu bar icon. Full-screen apps hide the menu bar.
- **Menu bar:** ask, clear drawings, companion on/off, speech on/off, demo, spend,
  settings, quit.
- Respect Reduce Motion: jump instead of flying, and skip draw-in animation.

## Shortcuts

| Shortcut | Action |
| --- | --- |
| Control+Option+Space | Open the ask panel, return to it for a follow-up, or close it |
| Command+Up Arrow (hold) | Talk; let go to send. A quick press does nothing. Shows what was heard, without taking the keyboard |
| “Shifty…” (when listening is on) | Ask or command by voice; sends after a pause |
| Control+Option+L | Listening on or off |
| Control+Option+X | Clear all drawings |
| Esc (while typing) | Stop and close the pop-up |
| Any key or click during a task | Take over; Shifty stops |

## Voice and tone

Replies are one or two short sentences by default, plain and warm, written to be
heard as well as read. No markdown. Name the control exactly as it appears on screen.

## Icons

SF Symbols only.
