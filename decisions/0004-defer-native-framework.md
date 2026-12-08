---
adr: 0004
status: Superseded
date: 2026-08-20
superseded_by: 0006
serves: [caregiver/JOB-1, caregiver/JOB-2]
---

# ADR-0004 — Defer the native framework until device facts are known

Superseded by ADR-0006 after the caregiver's iPhone-first platform and the owner's active paid Apple Developer Program membership were confirmed.

## Context

Native calendar, notifications, maps, and speech APIs matter to the product. the pilot user's phone platform and calendar provider are still unknown. The responsive prototype can refine the information shape and correction loop while those integration facts are collected.

## Decision

Use the responsive prototype for research, analysis, and design feedback. Preserve SwiftUI and Expo as candidates until the phone and provider are known, then run a physical-device calendar and recurrence spike.

The first device architecture is local and read-only. It uses operating-system dictation, deterministic parsing, an explicit review draft, local overlays, notifications, and a Maps handoff. It has no backend, source-calendar write, embedded map, continuous location, or language model in the critical path.

## Why

Choosing SwiftUI now would assume an iPhone. Choosing Expo now would pay cross-platform and native-edge costs before Android is known to matter. The framework decision should follow actual device and provider facts, not a market-validation gate.

## Consequences

- An iPhone-first build makes SwiftUI the leading candidate for the device spike.
- Android in the first usable cohort makes Expo the leading candidate.
- Keyboard dictation is tested before an app-owned microphone flow.
- Background work cannot be a correctness dependency.
- Cross-device parent collaboration requires a later sync and identity decision.
- Source-calendar writeback remains prohibited until a separate ADR changes it.
