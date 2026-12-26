# AI Workflow Rules

## Approach

Build Shifty in small units, following the build order in `progress-tracker.md`.
The context files define what to build, how, and the current state. Implement
against them; do not invent behaviour.

## Scoping Rules

- Work on one feature unit at a time
- Prefer small, verifiable increments over large speculative changes
- Do not combine unrelated system boundaries in a single implementation step

## When to Split Work

Split an implementation step if it combines:

- Seeing or drawing on the screen with controlling the computer
- Two platforms
- Behaviour not clearly defined in the context files

If a change cannot be verified end to end quickly, the scope is too broad — split it.

## Handling Missing Requirements

- Do not invent product behaviour not defined in the context files
- If a requirement is ambiguous, resolve it in the relevant context file first
- If a requirement is missing, add it as an open question in `progress-tracker.md`

## Safety While Developing

- Never upload the owner's screen, or spend on their API key, without their go-ahead
- Test against a fake API with sample images first
- Never print, log or ask for the API key; the owner enters it in Settings
- When capturing the screen for checks, capture only Shifty's own windows
- Test clicking and typing only in apps opened for that purpose

## Protected Files

Do not modify the following unless explicitly instructed:

- `apps/mac/.build/` and `apps/mac/build/` — generated
- Licence text in `apps/mac/THIRD_PARTY_NOTICES.md`

## Keeping Docs in Sync

Update the relevant context file whenever implementation changes:

- System architecture or boundaries
- Storage model decisions
- Code conventions or standards
- Feature scope

## Before Moving to the Next Unit

1. The current unit works end to end within its defined scope
2. No invariant defined in `architecture.md` was violated
3. `progress-tracker.md` reflects the completed work
4. `apps/mac/scripts/test.sh` and `apps/mac/scripts/build-app.sh` pass
