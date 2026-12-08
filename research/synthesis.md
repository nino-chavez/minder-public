# Stage 1 synthesis

## Recommendation

Build a **caregiver-ready run sheet from an existing family calendar**. Do not claim a new family-logistics category or add source-calendar writeback. Choose the native framework from the pilot user's actual phone and calendar-provider facts.

The research question is concrete: how should the family's existing calendar become a reliable caregiver day without duplicate entry or repeated parent texts?

## What changed after research

The original umbrella remains useful, but direct inspection of Jam changed the differentiation claim. Jam already markets family logistics and documents calendar connections, caregiver permissions, drivers, packing, multimodal intake, and review before save. Packing, voice, and calendar integration are category features.

The focused product proposition is narrower: imported events receive a safe operational overlay, and caregivers get a faster way to find and correct missing execution details.

## What the downloaded Google prototype adds

Direct code inspection of a local download of that prototype adds several strong product concepts: a Right Now anchor, chronological bubble timeline, checkable packing, full activity add/edit/duplicate/remove, reusable schedules, glance mode, and paste-to-schedule review.

Those concepts enter the build backlog. Its current implementation does not. The downloaded source fuses imported facts and local details, guesses missing times and places, replaces the selected day during import, sends raw parent text and child names to Gemini when configured, and stores a broad sensitive family record in browser local storage. The detailed assessment is `research/current-state/google-ai-studio-prototype-review.md`.

## What the first feedback week informs

It can establish whether the calendar is the real starting point, what imported events omit, where same-day changes arrive, whether those gaps repeat, whether a chronological run sheet helps, and whether typing or dictation is faster and trusted.

It is not a market-validation gate. It will not determine whether the product is built. It will determine which workflow problems receive the next product slice.

## Product direction

- Today is the caregiver home, not a month grid.
- Imported schedule facts and app-added execution details remain separate.
- Keyboard and operating-system dictation feed one deterministic parser and one review draft.
- Packing, handoffs, leave-by time, directions, and one-day instructions are overlays.
- Jam remains a pattern and usability reference while this product is built.
- Intentional check-ins may be tested later. Continuous location does not enter the pilot.

## Architecture direction

Use the responsive prototype to collect design feedback. After phone and provider facts are known, run a bounded physical-device calendar spike. If the first phone is iPhone, SwiftUI leads the device spike. Expo leads when Android is a real near-term participant or shared TypeScript has immediate value.

The device slice starts local and read-only: selected calendar, bounded occurrence snapshots, local overlays, operating-system dictation, deterministic parsing, local notifications, and Maps handoff. Parent collaboration or desktop editing would require a separate sync decision.

When hosted assistance enters, use an app-funded model account behind the app API. The model receives a role-scoped read tool set and can produce a stored proposal, but it cannot approve or apply its own change. The user approves a proposal ID; the server rechecks membership, role, expiry, and source version before applying the exact stored arguments.

the internal hosted-agent reference project provides the internal implementation reference for server-held credentials, short-lived runtime tokens, contextual tools, read/write separation, model routing, and structured streaming. It also supplies the counterexample: a model-supplied `confirmed` flag is not human authorization. The detailed transfer is recorded in `research/current-state/mobile-architecture-options.md`.

## Build sequence after this analysis

1. Replace fixture array positions with an activity-occurrence identity and separate overlays for packing, completion, handoff, and caregiver details.
2. Extend Today with the downloaded prototype's Right Now anchor, chronological full-day timeline, full-row checkable packing, completion, and Undo.
3. Complete local activity add, edit, duplicate, remove, and reusable routines while preserving the source-versus-overlay boundary.
4. Fix the 400% reflow failure, keep Today single-column below 960px, and shorten the visible Maps action without weakening its accessible name.
5. Build the SwiftUI read-only calendar and recurrence spike on the physical iPhone under ADR-0006; record how the family's provider appears through EventKit.
6. Prove local overlay persistence, Apple Maps handoff, and one replaceable local leave alert.
7. Add typed, operating-system-dictated, and pasted input through one candidate-review flow. Missing facts remain unresolved; imports merge explicitly and never replace a day silently.
8. Add hosted AI behind an authenticated app API only when ambiguous extraction or multi-source preparation exceeds deterministic parsing. Persist proposed changes for explicit approval; do not give the model a direct mutation path.
9. Feed pilot-family observations into keep, refine, add, and later priorities for each iteration.

## Sibling-project scan

The primitive is device-calendar intake plus mobile dictation and local execution overlays. No shipped internal reference implements it. `(a path in the author's private workspace)` provides useful privacy and fallback principles but is a macOS transcription service, not reusable mobile code. The architecture options are documented in `research/current-state/mobile-architecture-options.md`.

For the later hosted-assistance primitive, an internal hosted-agent reference project is the internal reference. Its portable boundary is host-owned identity, credentials, tools, and UI protocol. Its prompt-level write confirmation, tenant-shared state, broad audit payloads, incomplete cost controls, and split manual deployment are not adopted.

## Research trace

- Pilot evidence: `research/current-state/2026-08-20-steering-notes.md`
- Downloaded Google prototype review: `research/current-state/google-ai-studio-prototype-review.md`
- Competitive patterns and reference grades: `research/competitive/pattern-synthesis.md`
- Personas: `research/personas/`
- Feedback loop and priority rules: `research/funnel/pilot-week.md`
- Planned surfaces: `research/planned-surface-map.md`
- Mobile options and sibling scan: `research/current-state/mobile-architecture-options.md`

## Product-change signals

If changes come mainly from messages, prioritize message intake. If shifts, pay, logs, or multiple families dominate, add nanny-operations capabilities deliberately. If a feature adds maintenance, simplify or remove that feature. Continue the product build. Reject any implementation that silently mutates the source calendar, mishandles recurrence, or weakens privacy.
