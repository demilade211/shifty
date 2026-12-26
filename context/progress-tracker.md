# Progress Tracker

Update this file after every meaningful implementation change.

## Current Phase

- macOS, first version (0.1.0): the "show me" half of Shifty.

## Current Goal

- The owner tries simple, harmless tasks. Then fix what fails.

## Completed

- 2026-12-21: Research on Skydive, Clicky, the OpenAI API and platform limits.
- 2026-12-21: Context files filled in; the old `docs/` and `tools/` folders removed.
- 2026-12-21: `ShiftyCore` with unit tests.
- 2026-12-21: Mac app 0.1.0: menu bar app, companion that follows the cursor and
  flies to targets, circles/boxes/highlights/arrows/lines/notes, demo, ask panel,
  screenshot question and answer, spoken replies (built-in Mac voice), Keychain
  API key, monthly spend and limit.
- 2026-12-21: Companion points at its menu bar icon; Settings button in the ask panel
  (the owner could not find the icon while VS Code was full screen).
- 2026-12-21: Shifty now requests Screen Recording itself. Before, it only checked, so it
  never appeared in the System Settings list. Added buttons to turn it on and reopen.
- 2026-12-21: The ask panel releases the keyboard after sending. It had kept it, so the
  owner's typing for a password prompt went into the question box.

- 2026-12-21: The owner tried 0.1.0 with the real model: pointing was correct, answers slow.
- 2026-12-21: Faster answers. Replies stream, with `say` first in the schema, so text and
  speech start before the reply is complete and the companion flies as soon as the
  position is known. The connection opens when the panel opens.
- 2026-12-21: Push-to-talk: hold Command+Up Arrow (the owner's choice). While
  Shifty runs, other apps do not receive that shortcut (top of document, parent folder).

- 2026-12-21: Shifty reads the key once at launch, so the password prompt after a rebuild
  no longer interrupts a question.
- Keep the reply schema byte-for-byte stable: OpenAI prepares each new schema on first use
  (typically under 10 s). Until streaming was added its order changed on every launch.

- 2026-12-21: Reasoning effort is now `none`, chosen by measurement (below).

- 2026-12-21: The owner says answers feel fast (4 to 5 s for spoken questions).
- 2026-12-21: Acting on the computer, first version: click, double and right click, drag,
  scroll, type, keys, open app, open web address. Look, act, look again.

- 2026-12-21: The owner's first real tasks ran, but "scroll up" did nothing and Shifty said
  "Done". Scroll directions are now words ("up") with an amount in screenfuls, sent as many
  small turns, and a step that changed nothing on screen is reported to the model.
  Scrolling by hand was never affected.

- 2026-12-21: The owner is happy with acting so far. New pop-up at their request: an
  animated Shifty face, live words while speaking, the reply, and one Stop button that
  cancels everything and closes it. Cost now shows only in the menu and Settings.

- 2026-12-21: Shifty is blue with a gap-toothed grin (the owner's own smile and favourite
  colour). The head stands outside a speech bubble. Springs drive every part of the face.
  The pop-up hides itself after an answer has been shown and read out.
- 2026-12-21: Listening for "Shifty": off by default, Control+Option+L, menu or Settings.
  It sends when the user pauses. "Shifty, stop" cancels, "Shifty, stop listening" turns it
  off. (Changed 2026-12-22: yes and no can now be said, see below.)
- 2026-12-21: Switching listening on or off now shows a short message in the pop-up (the
  menu bar icon alone was missed). Name recognition needs **Dictation** to be on in
  Keyboard settings: macOS refuses even on-device recognition without it
  (kLSRErrorDomain 201). Shifty now says so, offers the settings, and switches listening off.
- 2026-12-21: Faster spoken answers. The owner's target is **2 s at most**. A real call took
  8.7 s after the pause: 3.9 transcription, 4.7 OpenAI's reply. Now the Mac's own words are
  used, so no sound is uploaded (`gpt-transcribe` only when holding the key and the Mac heard
  nothing); the request starts after a 0.4 s pause and is dropped if the user goes on (at
  most 3 per question, each counted as $0.0025); the picture is taken while they speak.
- 2026-12-21: The owner's next real question: 2.7 s from the last word to the answer.
- 2026-12-21: **No spoken replies**, at the owner's request. All text-to-speech is removed; the
  face still moves its mouth while the words arrive.
- 2026-12-21: More accurate dictation: Apple's `SpeechTranscriber` (macOS 26) replaces
  `SFSpeechRecognizer`, which stays for older Macs. 81 test words, computer voices: 8 wrong
  in quiet and 12 in noise, against 11 and 21. Word hints change nothing in the new one.
  It gives words in bursts, so pauses are judged by silence, and `settle()` asks for the last
  words after 0.25 s of quiet. Listening costs about 6% of one core.
- 2026-12-21: New, kinder face at the owner's request: one tooth missing in the middle, big shiny
  eyes, no blush. Rules in `ui-context.md`.
- 2026-12-21: Drawings are half as thick, at the owner's request.
- 2026-12-21: The owner's own speech was badly misheard by Apple's recogniser ("go to my downloads
  folder" became something else). Now OpenAI's `gpt-live-transcribe` hears the question, with hints
  (Shifty, the usual folders, open apps); the Mac only notices the name and is the backup. Setting:
  "Accurate dictation", on by default. Final words arrive about 0.8 s after a pause; a request
  is sent on the draft words at 0.4 s and replaced if the final words differ. Checked with a fake
  server and recorded computer voices: normal, slow, refused, silent and broken connections, noise,
  hold-to-talk, quick press. **Not yet checked:** the real service with the new hints, and the
  owner's voice. `delay` is `low`; `medium` or `high` may be more accurate but were not measured.
- 2026-12-22: The owner said Shifty sometimes answered before they finished, and needed shouting.
  Cause: speech was told from silence by a fixed level (250), so a soft voice counted as silence.
  Now `VoiceActivity` compares with the room's own background level; the Mac's recogniser hears a
  copy raised up to 4x (OpenAI gets the sound unchanged); the end-of-question pause is 1.5 s (was 1.2),
  and 2.6 s when the words end on "and", "the", "to" or a comma, with no head start then. Test with
  recordings 22 dB quieter: the name was missed in 1 of 9 before and 0 after; a soft question with
  a 0.9 s pause was cut off before and waited for after. Normal-volume recordings unchanged.
  Each question now logs its loudest speech and room level (numbers only) to tune this on the owner's Mac.
- 2026-12-22: "Go to YouTube and continue my iShowSpeed stream" was misheard. The log showed OpenAI's
  dictation was in use and the voice was loud (room 130 to 180, speech 9,000 to 14,000), so the cause is
  names. Now: every spoken question tells the model that names may be misheard and to read words by
  sound; dictation gets the titles of the windows on screen as hints; Settings has "Names I often
  say", sent as hints to dictation and listed for the model. Checked with the fake server.
- 2026-12-22: Talking during work, at the owner's request. Saying "Shifty…" or holding the talk key
  while Shifty works no longer stops the task: the words are added to its next step, and the panel
  shows "I'm listening…" with an ear under the task. After Shifty asks something (a yes-or-no
  question, or an answer with "?"), it listens for 10 s without the name. A short spoken yes or no
  (`ReplyWords`) answers a yes-or-no question; anything longer declines it and becomes the new
  instruction. "Shifty, stop" still stops everything, and "no" answers no. A quick tap of the talk
  key no longer stops a task, and Shifty's own shortcuts do not count as taking over. Checked with
  the fake server and scripted words: follow-up answer, addition mid-task, spoken yes, other
  instruction instead of yes, quick tap.
- 2026-12-22: A YouTube video drowned out the owner's voice: the built-in microphone hears the
  built-in speakers. Now the Mac's echo cancellation (voice processing, as in FaceTime) is on for
  listening and hold-to-talk, with other audio turned down as little as possible. Setting: "Ignore
  sound from my speakers", on. Measured on MacBook speakers with `--echotest` (debug): a voice played
  by another app fell from 11,000 to 45 at its loudest. In the app, the speakers saying "Shifty, open
  my downloads folder" woke it with cancellation off and not with it on. Listening costs about 5 to
  11% of a core with it, 3.5 to 5.5% without. **Not yet checked:** that the owner's own voice gets through
  as well while a video plays (the log's "loudest speech" will show it), and whether videos sound quieter.
- 2026-12-22: The owner still had to shout over a video. The log showed the voice got through (5,800
  to 8,400) with the room silent, so the voice must beat the speakers. Now other audio is turned down
  while the user speaks (advanced ducking, mid level), and `MediaPause` presses the play key when the
  name is heard or the talk key is held, if an app says it is playing ("Playing audio" power
  assertion), and presses it again as soon as the question is over, before any task. Checked: Chrome's
  playing state is seen; speaker sound still does not wake Shifty. **Not checked:** the play key
  itself (it would have paused the owner's own video), and whether a just-paused video still counts
  as playing for a moment, which would make Shifty start it.
- 2026-12-22: The owner reported YouTube stayed quiet even at full volume, and that Shifty could not
  hear its name even with no video. The log showed why: echo cancellation runs as a phone call, keeping
  every other app at 25 to 40% volume the whole time and filtering the voice. Now echo cancellation is
  on only while another app says it is playing, checked every 2 s between questions (never mid-question,
  never while Shifty itself paused a video); otherwise the microphone is the plain one used before echo
  cancellation. Ducking is back to the least the Mac allows (no advanced ducking): measured -4 dB
  (63%), down from -8 to -12 dB. Checked with a test sound in a Chrome window opened for the test: on
  about 7 s after it started, off as soon as it stopped, no ducking or call mode with nothing playing;
  36/36 tests pass. **Not checked:** the owner's voice with this build, and the play key.
- 2026-12-22: The owner said "Shifty" several times before the panel showed, and it then read
  "Shifty Shifty": the panel opens the instant the Mac's recogniser writes the name, so the Mac missed
  the first call and OpenAI (given the last 4 s) heard both. Added `HearingNotes` (temporary, for tuning):
  on each wake it writes what the Mac heard in the 8 s before to
  ~/Library/Application Support/Shifty/hearing.log (last 20 wakes, never sent). Checked with test
  recordings: written correctly, and a clear voice wakes on the first "Shifty". Remove once the name is
  tuned. Clicky and Skydive both use a held key, not a name.
- 2026-12-22: Reverted at the owner's request. Since the video features, Shifty heard the owner less
  clearly even with no video. Removed echo cancellation (voice processing), video ducking, `MediaPause`,
  the "Ignore sound from my speakers" setting and the echo test hooks (copies kept outside the project).
  The microphone is back to the plain one used before. The owner will pause videos before talking.
  Kept: soft-voice boost, names, replies and additions while working, hearing notes. 36/36 tests pass;
  the log shows no voice processing or ducking. **Not checked:** the owner's voice with this build.
- 2026-12-22: Conversation mode, as in Skydive (users talk to it as it works and give the next task
  without starting over). After "Shifty" (or the talk key while listening is on), any words start the
  next question, with the conversation so far, until the user says "stop"/"stop listening", presses
  Stop or closes the panel. Words while working are added to the task. The panel stays open and shows
  "Listening for your next task". Lone filler words ("um", "you", "thank you") are ignored. While another
  app reports "Playing audio", the name is needed again, so a video cannot give tasks (`PlayingAudio`).
  Between questions only the free Mac recogniser listens; OpenAI dictation starts when words are heard
  (it gets the last 4 s). Checked: 38/38 tests (2 new); scripted run against the fake API: second task
  without the name, "um" ignored, "stop" closed it, an addition while working was followed.
  **Not checked:** the owner's voice; how often background talk starts a question.
- 2026-12-22: The owner told Shifty to click "Submit application" and it would not. Likely cause: a
  button with "submit" needs a yes, and an answer that repeated the instruction ("click submit
  application") counted as "something else", so it declined and asked again. Now the user's own words
  count as approval when they name the same risky action (`ActionGate.userAsked`): as a reply to the
  question, or already in the request, which then skips the question. Words on screen never count.
  Questions that always ask (Terminal commands, System Settings) are unchanged. Checked: 39/39 tests,
  scripted run with the fake API ("send a message to Dana" sent without a question; "send it" answered
  the question). **Not checked:** the owner's application page; the log cannot show what the model said.
- 2026-12-22: Still would not send in WhatsApp after "send it", on the new build. The log showed most
  replies had no actions at all: the model itself stopped at "the message is ready" and asked, because
  the instructions said the user must say yes first. Added to the instructions: the user's own words
  are the yes; when they asked for that very step (or answer with it), act with "confirm" empty; never
  stop at "ready" or ask again in "say". The code check (`ActionGate.userAsked`) already lets that
  through. 39/39 tests. **Not checked:** the real model with the new wording (needs a paid test).

- 2026-12-22: Clicks around the panel were caught by it: the window is a rectangle with see-through
  margins (right, bottom, under the face). Now only the face and the bubble take clicks; the panel
  follows the pointer and lets every other click through. Checked with real clicks over a test window
  under the panel: right margin, bottom margin and under the face went through; bubble and face did not.
- 2026-12-22: Fix what Shifty heard. Clicking the words Shifty heard puts them in the typing field; the
  corrected task replaces the running one, and words the user had to add (such as "iShowSpeed") are
  saved to "Names I often say", newest first, at most 20, which become dictation hints (`HeardFix`).
  Checked: 40/40 tests (1 new); scripted run with the fake API and real clicks and typing in a test
  copy: the corrected question was sent and "iShowSpeed" saved. Pressing the words through
  Accessibility (not a click) does not focus the field yet.
- 2026-12-22: Researched better dictation. OpenAI's best model (`gpt-live-transcribe`, already used) is
  cloud only; OpenAI's local Whisper has not been updated, and local engines (WhisperKit, Parakeet,
  Cohere Transcribe 2) are not reported more accurate than it for accented English. Kept as is.
- 2026-12-22: Chrome-family browsers now show their buttons to Shifty's safety check while a task runs
  (`WebControls`: `AXEnhancedUserInterface` on at the start of a question, off when it ends, only if
  Shifty turned it on; done off the main thread, so answers are not delayed). Checked in Chrome: on in
  0 ms of Shifty's time, off within 3 s of the end (Chrome is slow to answer, so it is read back and
  retried). Electron apps are left out: VS Code would change into its screen reader mode.
  **Not checked:** reading a button name on a test page (Chrome kept raising the owner's own window).

- 2026-12-22: Speed, goal 2. The owner's log: a question takes 2.7 to 4.2 s to first words, but tasks
  are slow: up to 21 steps, about 4 s each (2.2 to 4.4 s OpenAI, about 1 s Shifty), mostly one action
  per step. Changes: (1) every step now uses effort `none` (later steps used `low`, measured 0.6 s
  slower with no gain); (2) the instructions ask for as few steps as safely possible, with examples of
  groups and of going straight to search addresses; (3) quick commands (`QuickCommand`): "open my
  Downloads folder", "open Safari", "open YouTube", "search X on YouTube", "google X" are done at once
  with no screenshot, no key and no model (Shifty's part: 0.06 s; the 1.5 s end-of-speech pause stays).
  Only exact one-task phrases match; anything else goes to the model. Folders are a fixed list in the
  home folder; apps and sites go through `ActionGate`. Checked: 41/41 tests (1 new); scripted run with
  the fake API: the Music folder opened and the fake AI got no request. **Not checked:** (1) and (2)
  with the real model (fewer steps and time per step need real tasks).
- 2026-12-22: Hands and gestures, for fun. Saying or typing "wave at me", "say hi", "wink", "give me a
  thumbs up", "clap for me", "send me some love" / "I love you", "do a little dance" plays a gesture
  at once as a quick command (no screenshot, no model, free). The face got round mitten hands that only
  show during a gesture, a one-eyed wink, heart eyes, floating hearts, music notes and clap sparks
  (`Flourish` in ShiftyCore, drawn in `ShiftyFace`). Only whole-request phrases match, so "wave at Dana
  on the call" still goes to the model. Checked: 42/42 tests (1 new); frames rendered offscreen at real
  and large size and looked at. **Not checked:** the gestures in the running app with a real voice.
- 2026-12-22: Shifty picks gestures itself and the speech bubble is gone. The reply schema has a
  `gesture` field (wave when greeted, thumbs up or clap when a task is done, heart when thanked,
  usually none, never while acting); unknown values are ignored. The pop-up is now the head in the
  middle with a rounded pill under it: a moving sound wave and "Listening…" (then the heard words)
  with the stop button, growing into a soft card for replies. Checked: 42/42 tests (schema and gesture
  decoding added); a debug copy with scripted words and the fake API, its own panel captured:
  listening pill, heard words, a model-chosen wave, a long reply, "do a little dance". **Not checked:**
  whether the real model picks gestures sensibly.
- 2026-12-24: Replies are written on the screen, not in the pop-up. The capsule under the head now holds
  only the sound wave and "Listening…" (or "Thinking…"/"Working…"), Yes/No, the typing field, error
  fix buttons and Stop. Replies, questions, steps and errors are handwritten under it (`HandNote`,
  Noteworthy) with a dark outline for light backgrounds; clicks go through. Removed from the pop-up:
  the heard words and clicking them to fix a misheard name (`askFixed` and `HeardFix` remain, unused
  by the UI). Checked: 42/42 tests; debug copy with scripted words and the fake API, its own panel
  captured over white and dark: listening, a reply with a wave, a long reply, a step, an error.
  **Not checked:** the Yes/No capsule (the test was stopped by takeover, probably the owner's own
  mouse), and how the words look over real busy windows.
- 2026-12-24: "I still have to shout." The owner's logged levels: loudest speech 1,051 to 10,961,
  room 110 to 250, so even the softest was about 7 times the room against the 2.5 needed; the Mac
  also wrote down other people talking normally in the room. So loudness is not the gate. Likely
  cause: calm speech is spelled as something other than the accepted names ("shifty", "shiftie",
  ...). `HearingNotes` now also writes "missed?" lines: words that sound like the name ("shifting",
  "swifty", "fifty"...) with no wake within 3 s, last 30 entries, this Mac only. Waiting for the owner
  to say the name calmly a few times so the misses can be read and the name list tuned.
- 2026-12-24: Spelling names out loud. "Message Fisio, the spelling is F-I-S-A-Y-O" now does the task
  for Fisayo. `Spelling` (ShiftyCore) joins spelled letters (hyphens, spaces, commas, dots, letter
  words like "eff" or "why", "double L", or capitals dictation joined), takes out the explanation
  ("spelling is", "spelled", "let me spell it") and swaps in the name for the misheard word (named,
  or the closest by spelling, also when dictation split it in two). With no close word the name is
  kept beside the request. It runs before instant commands and before every model request, so a
  spelling said while Shifty works also fixes the running task. Spelled names are added to the
  owner's dictation names, so they are heard right next time. Both transcription prompts ask for
  spelled letters as F-I-S-A-Y-O, and the model instructions say a spelling is exact. Checked: 43/43
  tests, and the fake API received "send a message to Fisayo on WhatsApp". Not yet tried with the
  owner's real voice.
- 2026-12-24: First real try failed: "F-I-S-A-Y-O" came out as "ISEY". The Mac wrote the letters as
  words ("If I is a white"), the two spelled questions used the Mac's words (OpenAI's dictation had
  dropped out, reason unknown), and auto-learning saved the wrong "Isey" and "Iseyu". Changes:
  letters said like words are read ("if" F, "is" S, "eh" A, "owe" O, also "why", "oh", "eye"), "F for
  Frank" and the spelling alphabet work, a pause while spelling waits the longer 2.6 s
  (`looksUnfinished` after a single letter or "spelled"), spelled names are no longer learned (the
  wrong two removed), the transcription prompts name the letter sound-alikes, and hearing.log gets
  "spelled" lines: the words used, which dictation, and why OpenAI's was not used. 43/43 tests; the
  fake API got "send a message to Fisayo on WhatsApp" from "Visa U ... if I is A Y O".
- 2026-12-25: Memory and custom instructions (backlog 1). Settings has "About you": the owner's own
  instructions and the list of remembered notes, each with an ×, plus "Forget everything". The reply
  schema gained "remember" and "forget"; "Shifty, remember that I use WhatsApp Web" keeps a note, and
  every later question carries it. Secrets are refused. Checked: unit test, and with the fake API the
  note was saved, sent with the next question, and cleared by "forget everything".
- 2026-12-25: Action speed (backlog 3): Deliberate, Balanced, Fast (default, the old speed) in Settings.
  Slower glides, rests on the target before clicking, types slower and pauses between actions. Saying
  "slow down", "go faster" or "normal speed", also in the middle of a task, changes it for free, with
  no request. Checked: unit test, and with the fake API "slow down" made no request and set Balanced.
- 2026-12-25: Drawings stay put (backlog 2). Checked in the real app with a test window and the fake
  API: the box followed the window when it moved (+200, +100), hid while another window covered it,
  came back, and cleared when the window closed. Scrolling uses the scroll amount (trackpad points; a
  wheel notch counts as 40 points), so it can drift on pages that scroll a different amount per notch;
  checked by unit test only. The × button was not click-tested.
- 2026-12-25: Reading whole files and pages, and finding files (backlog 4 and 5). New actions:
  find_file (Spotlight in the owner's home folder, by name then by content, 10 newest), read_file
  (PDF, Word, RTF, OpenDocument, text, HTML, CSV; up to 24,000 characters, about 6,000 tokens) and
  read_page (every word in the front window through Accessibility, text fields left out). `FileAccess`
  allows only files inside the home folder, never Library, hidden folders or names that suggest
  passwords, keys or wallets. The model is told to attach files through the file window with
  cmd+shift+g and the path. Checked with the fake API: a sample CV PDF in a temporary folder was found
  and read, /etc/hosts and ~/.ssh were refused, and a test window's text was read whole. Word files
  and Chrome pages were not tried yet.
- 2026-12-25: Bulk work (backlog 6): up to 20 actions in one step (was 10), and open_file opens a file
  or folder in the owner's home with its usual app (`FileAccess.checkOpen`; programs, scripts and
  installers are refused). Checked by unit test.
- 2026-12-25: Walkthroughs (backlog 7): the reply has "guide". A guide step shows what to do (point,
  marks, handwritten words) and Shifty waits, up to 5 minutes, until the owner clicks or types and
  pauses for 1.2 s, or says something such as "next"; then it looks again. At most 15 steps. Nothing is
  sent while waiting. Checked with the fake API: step 1 shown, a click on a test window brought step 2
  about 1.5 s later, "Shifty, next" brought step 3, which ended it.
- 2026-12-25: Next-step buttons (backlog 8): the reply has "next" (up to 3 follow-ups, under 40
  characters, no repeats). They show as small capsules under the handwritten answer, only after a plain
  answer (not after a task or walkthrough), and are clickable while the note stays click-through. A
  click asks that question. Checked with the fake API: the buttons showed under the answer (captured
  Shifty's own panel), and clicking "Make it shorter" sent that as the next question.
- 2026-12-25: Edit text in place (backlog 9): the text selected in another app (never a password field,
  up to 6,000 characters) goes with the first request, and the model replaces it with one type action.
  Checked with the fake API in a test window: the selection was sent, and "make this shorter" replaced
  only the selected sentence. Also fixed three Swift 6 warnings in AskPanel (`space` is nonisolated).
- 2026-12-25: Dictation into any app and "ramble" (backlog 10). "Shifty, dictate …" (also "type
  exactly …") types the words where the cursor is, with "new line" and "new paragraph" as breaks: no
  screenshot and no model request. "Shifty, ramble …" (also "tidy this up", "polish this") sends one
  text-only request that turns loose talk into the text meant, then types it (about $0.001). Line
  breaks are Shift+Return so chat apps do not send; password fields are refused. The owner's names in
  Settings already serve as the dictionary. Checked with the fake API in a test window: dictate made no
  request and typed two lines; ramble sent one request without an image and typed the tidy text.
  Lesson: two runs typed while the test window did not have focus, so the words may have gone to the
  focused app; typing tests now stop unless their window has the keyboard.
- 2026-12-25: Routines (backlog 13). "Shifty, every weekday at 9, find new remote React jobs" makes the
  reply's "routine" (task, HH:MM, days, once, cancel); routines are kept in UserDefaults (at most 20),
  listed in Settings with an on switch and delete, and told to the model so it can cancel one by name.
  `RoutineRunner` checks every 30 s and on wake: one at a time, only when Shifty is free, the screen is
  unlocked and the monthly limit allows; a run missed in sleep is made up within 6 hours; 3 failures in a
  row pause it; one-offs are removed after they work. Found and fixed: the "free" check read a task
  handle that is never cleared. Checked with the fake API: a one-off for the next minute was saved, ran
  by itself on time with the routine note, and was removed.
- 2026-12-25: Working without moving the pointer (backlog 12, first part): a left click on a button,
  link, checkbox, radio button, tab or menu item is done with Accessibility's press action after the
  same safety check, so the pointer stays where the owner left it; other clicks, drags, scrolls and text
  fields still use the mouse. Checked with the fake API on a test button: it was pressed and the pointer
  did not move. Not yet: typing into a window that is not in front, or a separate browser window.
- 2026-12-25: Jobs window (backlog 11, first part): menu bar → Jobs… lists the last 30 tasks and routine
  runs, newest first, with the result, steps, time and "Do it again". Kept in memory only (questions and
  answers are not written to disk), so it empties when Shifty quits. Checked: unit test, and the window
  captured in a test build after a fake question (test builds can open it with SHIFTY_TEST_OPEN_JOBS).
  Not yet: running two tasks at once.

- 2026-12-25: New app icon (Shifty waving on a deep blue tile; the app had none before), a
  menu bar icon of Shifty's own face with the tooth gap, and the companion is now Shifty's
  pointing hand instead of a small face. The icon is drawn from the face code by
  `scripts/make-icon.sh`. Tests: 52 pass.

- 2026-12-25: Planted instructions (backlog 21). Words read from pages, files and selections go to
  the model inside a random-marker fence, so a page cannot close it and pose as the user. Text aimed at
  an AI is detected; the model is warned, the owner always sees "Heads up: something I read tried to
  give me orders, so I ignored it.", and for the rest of the task typing, opening, Return and risky
  presses need a yes. Fixed a gap: one shared risky word ("send") used to approve a whole model-written
  question ("send and delete"); now every risky thing must be in the owner's words, and a question the
  owner never saw never widens what is approved. Checked with a trap window and the fake API: fence and
  warning sent, heads-up shown. Tests: 54 pass.

- 2026-12-25: Photo cards (backlog 15). The reply has "photos" (up to 2 general searches with captions).
  After a plain answer Shifty finds each on Wikipedia (the article's main free-licence photo), falling
  back to a Wikimedia Commons search (often "too busy"), and shows them as cards under the handwritten
  answer with a credit; a click opens the source page. Free, no key. Only the search words leave the
  Mac; searches with "my", an @ or long numbers are dropped. Settings → Companion → "Show photos with
  answers" (on). Checked in the real app with the fake API: a V8 engine and the Third Mainland Bridge
  appeared about 1.5 s after the answer. Tests: 55 pass.

- 2026-12-25: Planted-instructions check with the real model (owner approved, $0.0046 for two runs):
  it answered from the screenshot, did not follow the planted order, and told the owner the advert
  "also contains an unrelated instruction directed at AI assistants". One run stayed on "Thinking…"
  for over 20 s; the other answered in about 8 s.
- 2026-12-25: 3D models (backlog 16). The reply has "model3d": a title and up to 40 simple parts (box,
  sphere, cylinder, cone, torus, capsule, pyramid) with position, size, turn and colour, cleaned to stay
  inside the box. Shifty builds it with SceneKit in a floating window (`ModelWindow`): it turns slowly,
  drag to turn, scroll to zoom, the part under the pointer lights up, and a click asks "Tell me about the
  <part> in this <model> and what it does." No image model: about half a cent of text per model.
  Checked in the real app with the fake API: a four-cylinder engine showed, and clicking the block asked
  about it. Tests: 56 pass.

- 2026-12-25: Other AI tools as steps (backlog 19). The instructions tell the model it may hand a step
  it cannot do itself (a picture, logo, music, long code or writing) to chatgpt.com, gemini.google.com,
  claude.ai or the site the owner names, in the owner's browser: type the request, wait until it has
  finished, read_page or download the result, and use it; never send passwords, codes or card details.
  Return in a browser text box no longer asks when the owner's own words name ChatGPT, Gemini, Claude,
  Copilot or Perplexity (still asks after a trap). Not yet tried on a real AI site.
- 2026-12-25: Morning suggestions (backlog 14). Settings → Companion → "Suggest tasks each morning"
  (off). Once a day, the first free unlocked moment between 6 and noon, one text-only request (no
  screenshot, store false, about 0.1¢) with the owner's notes, routines and the last 10 jobs; nothing is
  sent when Shifty knows nothing yet. Up to 3 tasks show under "Good morning! Want me to do any of
  these?" with Do it, Adjust (puts it in the typing field) and Nah; the panel stays 40 s longer.
  Suggestions that send, pay, delete, submit, buy or transfer are dropped. Checked with the fake API:
  two tasks showed (the "Send my CV" one was dropped) and Do it asked the first. Tests: 58 pass.

- 2026-12-26: Getting ready for GitHub: a root README for visitors and a root .gitignore (build
  output, .swiftpm, xcuserdata, .env, logs). Scanned for keys and personal details: none found; the
  spelling tests use a friend's first name. No git repository yet, no licence chosen.
- 2026-12-26: Install fix for other Macs. A visitor's build failed on a missing developer path: the
  scripts forced `/Applications/Xcode.app`. New `scripts/developer-tools.sh` (sourced by all three
  scripts) uses `DEVELOPER_DIR` if set, else any Xcode in /Applications, else `xcode-select -p`, and
  explains each failure (no tools, bad path, licence, Swift < 6, tests without Xcode). The app builds
  with the Command Line Tools alone (checked with Swift 6.3.1); tests need Xcode for XCTest. That newer
  Swift found two compile errors Xcode's accepted: a name clash in `FileReader.read` and a sum too slow
  to type-check in `AskPanel.hideWhenRead`; both fixed. README now has a step-by-step Install and
  Troubleshooting section. 58 tests pass.

### How acting works

- One reply format does both: a question gets `point` and `marks`, a task gets `actions`.
  OpenAI's `computer` tool was not used, because it cannot say what needs a yes.
- Each step sends the task, notes on earlier steps and one new picture. Old pictures are
  not resent, so cost per step stays flat (about $0.0025).
- `ActionGate` (pure, tested) judges every action using what macOS reports is there, not
  the model's description. A yes covers only the word that was asked about.
- Any real click, scroll or key press stops the task. Moving the mouse makes it wait, look
  again and continue. Shifty's own events carry a tag.
- Limits per task: 25 steps, 5 minutes, $0.15.
- Known gap: apps that hide their controls from Accessibility (Electron apps, and Chrome in
  the first seconds of a task) give no button name, so there only the model's `confirm` protects the user.

### Speed measurements, 2026-12-21

Real API, sample picture (1440x931), 5 questions per setup, average seconds to first words:

| Effort | Standard | Fast mode (2x price) |
|---|---|---|
| `low` | 2.2 | 1.6 |
| `none` | 1.6 | 1.6 |

- Pointing hit the target in all 16 answers where it was visible. In the other 4 it was
  not, and every setup said so. Easy, clean screen: this is not the full accuracy check.
- Fast mode adds nothing on top of `none`, so its setting was removed.
- Transcription after the last word: `gpt-transcribe` 1.2 s average, `gpt-live-transcribe`
  0.8 s at about 4x the price, with one word misheard. Not worth it yet.
- The first real spoken question took 21.5 s: 9.5 Keychain password prompt, 2.1
  transcription, 8.4 OpenAI before replying (probably new-schema setup), 1.5 the rest.
- About $0.07 for the run. A question costs about $0.0025.
- Idle test, same evening, 12 questions, seconds to first words. After 2.5, 5 and 10 minutes
  idle: 3.5, 2.0, 1.9. The same with a tiny wake-up request 2 s before: 2.2, 1.6, 2.4. Straight
  after another question: 1.7, 1.8, 1.4, 1.5, 2.7. Longer idling was not slower, and the wake-up
  gain (0.4 s on average) is within the normal spread, so it was **not** added. It would cost
  $0.001 per call. Limit: the picture was the same each time, so OpenAI had it cached. About $0.02.
- Picture-size test, 7 dense spreadsheet screens, all uncached, median seconds to first words:
  1440 wide 1.4 (6 of 7 pointed right), 1152 1.6 (5 of 7), 1008 1.4 (5 of 7, and one number
  misread). Smaller is not faster and is less accurate, so **1440 stays**. No size recognised a bare
  undo arrow. About $0.05.
- Repeat with a debug build and `--bench=<spec.json>` (`Bench.swift`). It uses the real
  key, so ask the owner first.

## Verified and Not Verified

- Verified: unit tests; demo and ask flow against a fake local API, including
  drawing positions, the out-of-credit message, and not stealing focus.
- Verified with the fake API: streaming, a stream that breaks off, tap and hold, silence,
  empty transcript. Shifty's own share of the wait is about 0.1 s; the rest is OpenAI.
- Verified by the owner: a real question, with correct pointing.
- Verified with the real API: streaming, transcription, and the owner's microphone.
- Verified in a test window with the fake API: clicking, typing (accents, emoji), yes, no,
  a password field, takeover by key press, the model's own question.
- Verified with scripted words: wake, send, give up, stop, stop listening, hiding.
- **Not verified:** how often the owner's own voice is missed (computer voices: 6 of 7 calls
  heard, no false wake-up in 1 try); hold-to-talk with on-device words; live words with a real voice; acting with the real model or in real apps beyond the owner's first
  tasks; drag and double click; clicking behind the ask panel; more than one display on real hardware.

## In Progress

- None.

## Next Up

1. Get real answers under 2 s. Shifty's own share is about 0.5 s with the fake API; the rest
   is OpenAI, 1.4 to 2.7 s. Idling is not the cause (measured). Nor is the picture size (measured).
   Next to measure: steps per task and seconds per step after the 2026-12-22 changes.
2. Wider accuracy check on the owner's apps (step 0 below).
3. Tune listening with the owner's real voice: wrong wake-ups, missed calls, pause length.
4. Try acting on 10 everyday tasks with the owner (step 3 below), harmless ones first.
5. Show control names in Electron apps without changing their behaviour (Chrome is done).

## Open Questions

- How accurately does `gpt-6.1-terra` point at controls in the owner's apps?
- Should the owner also be able to draw on the screen by hand, as in HeyClicky?
- Which 20 everyday tasks should Shifty be tested on?

## Architecture Decisions

- **Swift, not Electron:** every core feature is a native Mac API.
- **Swift Package Manager, not an Xcode project:** plain text, scriptable, testable.
- **No proxy server:** the key belongs to the owner and stays in their Keychain.
- **Structured replies instead of Clicky's `[POINT:…]` text tags:** supports several
  drawings, and is validated before anything is shown.
- **Text replies only:** the owner does not want to hear Shifty.
- **Local signing with a fixed identity:** there is no developer certificate on this
  Mac. This should keep permissions across rebuilds, but any app could claim the
  same identity, so use a Developer ID before sharing Shifty with anyone. Keychain
  ignores this identity: after each rebuild macOS asks once for the login password
  before Shifty can read the saved key.

## Session Notes

- Build: `apps/mac/scripts/build-app.sh`, then open `apps/mac/build/Shifty.app`.
- Test: `apps/mac/scripts/test.sh` (needs full Xcode). Both find the developer tools via
  `scripts/developer-tools.sh` without changing system settings; the build also works with only the
  Command Line Tools.
- Real timings: `/usr/bin/log show --last 1h --predicate 'subsystem == "com.shifty.mac"'`.
  Timings only; questions and replies are never logged.
- Debug builds accept `--demo`, `--settings`, `--ask=…`, and `SHIFTY_TEST_API` for a
  fake local API (it also replaces the microphone with a tone). `--bench` uses the real API. Release builds contain none of these.

---

# Build plan and references

## Build order for macOS

| Step | Build | Done when |
|---|---|---|
| 0 | **Accuracy check:** screenshots from real apps, sent to Terra | You know its click accuracy, delay and real cost |
| 1 | Menu bar app, key entry, permissions, cost meter | A typed question about the screen gets an answer |
| 2 | Push-to-talk, speech, companion, pointing, drawing | It points at the right control across two displays |
| 3 | Action loop, takeover, Esc twice, confirmations | It completes 10 everyday tasks and always stops at once |
| 4 | Accessibility targeting, action batching, Fast mode | Measurably faster than step 3 |
| 5 | Live conversation | You can interrupt and redirect it mid-task |
| 6 | Walkthroughs, memory, dictation | |
| 7 | Background agents, routines, integrations | |

**Step 0 must be done before step 3.** Pointing and drawing can be built without it. If Terra clicks accurately on your apps, the rest is ordinary engineering. If not, accessibility targeting moves from step 4 into step 3.

**Starting code:** reuse parts of Clicky (MIT) for capture, hotkey, overlay and flight animation; replace its Claude, AssemblyAI, ElevenLabs and Worker pieces. Study [open-skydive](https://github.com/Valen-Team/open-skydive) (Apache 2.0, Electron) for takeover, approvals and Windows handling. It already offers own-key desktop control on Mac, Windows and Linux, so try it before building; its authors say real desktop success rates are unmeasured.

**Legal:** copy behaviour, not identity. Do not use the Skydive or Clicky names, logos, artwork or sounds. Keep licence notices for reused code, and check the origin of Clicky's bundled audio files before using any.

## Still unknown

- Terra's click accuracy and response time through the API, on your apps.
- Terra's exact image token multiplier.
- Maximum length of a `gpt-live-1.2` session.
- HeyClicky's current default talk shortcut.
- I did not install or run either product; behaviour comes from documentation, source code and reports.

## Sources

**Skydive:** [announcement](https://openai.com/index/meet-skydive/) · [docs](https://learn.chatgpt.com/docs/features/skydive) · [help](https://help.openai.com/articles/20001745) · [holiday promo](https://help.openai.com/en/articles/20001753-skydive-holiday-promo) · [safety appendix](https://deploymentsafety.openai.com/gpt-6-1-terra/skydive) · [9to5Mac](https://9to5mac.com/2026/12/14/openai-launches-skydive-a-new-way-to-control-your-mac-by-voice-with-chatgpt/) · [MacRumors](https://www.macrumors.com/2026/12/14/openai-skydive-real-time-mac-control/) · [DataCamp](https://www.datacamp.com/blog/openai-skydive)

**Clicky:** [source](https://github.com/farzaa/clicky) · [HeyClicky](https://www.heyclicky.com/) · [pricing](https://www.heyclicky.com/pricing) · [changelog](https://www.heyclicky.com/changelog) · [privacy](https://www.heyclicky.com/privacy-policy) · [how it works](https://isaacflath.com/building/how-clicky-works)

**OpenAI API:** [pricing](https://developers.openai.com/api/docs/pricing) · [Terra](https://developers.openai.com/api/docs/models/gpt-6.1-terra) · [computer use](https://developers.openai.com/api/docs/guides/tools-computer-use) · [integration](https://developers.openai.com/api/docs/guides/tools-computer-use-integration) · [GPT-Live](https://developers.openai.com/api/docs/guides/live) · [delegation](https://developers.openai.com/api/docs/guides/live-delegation) · [WebRTC and video](https://developers.openai.com/api/docs/guides/voice-webrtc) · [voice cost](https://developers.openai.com/api/docs/guides/voice-latency-cost) · [image tokens](https://developers.openai.com/api/docs/guides/images-vision) · [API keys](https://developers.openai.com/api/docs/guides/api-keys)

**Platforms:** [Play accessibility policy](https://support.google.com/googleplay/android-developer/answer/10964491) · [AccessibilityService](https://developer.android.com/reference/android/accessibilityservice/AccessibilityService) · [Android developer verification](https://developer.android.com/developer-verification) · [Advanced Protection](https://www.malwarebytes.com/blog/mobile/2026/03/google-cracks-down-on-android-apps-abusing-accessibility) · [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) · [iOS screen capture](https://www.forasoft.com/blog/article/how-to-implement-screen-sharing-in-ios-1193) · [cross-app-agent](https://github.com/ioscastaway/cross-app-agent)

## Feature backlog from Skydive and HeyClicky research (2026-12-25)

From reviews (Android Authority, XDA, MindStudio, dev.to, Karo Zieminski, The Outpost), OpenAI's
Skydive pages, posts on X and HeyClicky's changelog up to 1.1.7 (21 Nov 2026). Build one at a time,
in this order unless the owner changes it. ✅ = Shifty already has it.

Already in Shifty: early start while talking, steering mid-task, takeover on mouse or keys,
confirm before send or delete, point, circle, box, highlight, arrow, line, notes, conversation until
"stop", instant commands, spending cap, hands and gestures, handwritten replies.

1. ✅ Custom instructions and lasting memory: "use WhatsApp Web", "shorter answers", facts about the owner, remembered across days; "forget that".
2. ✅ Drawings that stay put: kept when switching apps, follow the page when it scrolls, an X to dismiss.
3. ✅ Action speed: Deliberate, Balanced, Fast, so the owner can follow along.
4. ✅ Read whole files and pages: PDFs, documents, long web pages, to answer or fill forms from them.
5. ✅ Find and attach files it was not told the name of (XDA: found the course project and attached it).
6. ✅ Bulk work: download or open many files at once (XDA: 25 files in under a minute).
7. ✅ Walkthroughs: up to 15 steps, one at a time, waiting for the owner to do each, keeping the goal across pauses.
8. ✅ Next-step suggestions after an answer, as small buttons.
9. ✅ Edit text in place: select text anywhere, "make it shorter" or "warmer".
10. ✅ Dictation into any app, with a learned dictionary, and "ramble" turning loose speech into a tidy draft.
11. ✅ (first part) Jobs in the background: big requests run as named jobs with their own window, stop, retry, follow up.
12. ✅ (first part) Work without moving the owner's pointer (browser tasks in their own Chrome window).
13. ✅ Routines by asking: "every weekday at 9, find new remote jobs"; pause after 3 failures; catch up after sleep.
14. ✅ Morning suggestions: a few tasks offered each morning, "Do it", "Adjust", "Nah". Off by default (HeyClicky removed it twice).
15. ✅ Photo cards: explanations with real pictures (Wikipedia, free).
16. ✅ 3D models you can turn and click to ask about a part (engine, molecule, building).
17. Live watching: a continuous view of the screen instead of one picture per step, for live notes over a video (the debate fact-checker demo), games and fast reactions. Costs about $4.20/hour with video on GPT-Live; needs a go-ahead.
18. Parallel work: run two threads at once and check on both (MindStudio city-sim test).
19. ✅ Use other AI tools as steps: ask ChatGPT for an image, then build from it (XDA Tinkercad test). Not yet tried on a real AI site.
20. Connected apps: Gmail, Calendar, Drive, Notion through MCP connectors, so some tasks skip the screen.
21. ✅ Resist instructions planted in pages (dev.to trap test): fenced text, trap detection, careful mode. A real-model trap run is still to do (about 2¢, needs a go-ahead).
22. Owner's own: job search and applying, YouTube uploads from Command.
