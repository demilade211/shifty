# Code Standards

## General

- Keep modules small and single-purpose.
- Fix root causes; do not layer workarounds.
- Anything that can be pure logic belongs in `ShiftyCore`, with a test.
- Comments explain why, not what.
- No third-party packages without recording the reason in `progress-tracker.md`.

## Swift

- Swift 6 language mode; data-race warnings are errors to fix, not silence.
- UI and window code is `@MainActor`. Use async/await, not completion handlers.
- No force unwraps on data from the network, system or user.
- Errors shown to the user say what happened and what to do next.

## SwiftUI and AppKit

- AppKit owns windows and panels; SwiftUI draws their contents.
- The overlay must stay click-through and must not take focus.
- Do no per-frame work while nothing is moving.
- Use `Theme` tokens only; no colour values in views.

## OpenAI API

- Use the Responses API with strict structured output for replies.
- Treat replies as untrusted: decode, limit counts and lengths, clamp coordinates.
- Record cost from the returned `usage`, even when the reply cannot be used.
- Model names and prices live only in `ModelPricing`.
- Test endpoints exist only in debug builds and never receive the real key.

## Data and Storage

- The API key goes in Keychain only.
- Screenshots stay in memory and are released after the request.
- Never log questions, replies, screenshots or keys.

## File Organization

- `apps/mac/Sources/ShiftyCore/` — pure logic
- `apps/mac/Sources/Shifty/` — app, one type of responsibility per file
- `apps/mac/Tests/ShiftyCoreTests/` — unit tests
- `apps/mac/Resources/` — `Info.plist`
- `apps/mac/scripts/` — build scripts
- `context/` — documentation; do not create a separate `docs` folder

## Third-party code

Behaviour may be copied, identity may not. Code or constants taken from another
project need its licence notice in `apps/mac/THIRD_PARTY_NOTICES.md`.
