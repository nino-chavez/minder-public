---
adr: 0019
status: Accepted
date: 2026-09-22
supersedes: 0017
serves: [caregiver/JOB-1, parent-planner/JOB-1]
---

# ADR-0019 — Today stays on the original system; Marquee is a harvest source

## Decision

Today keeps the system that 1.0 and 1.0.1 shipped: the light, card-based screen with Right
Now and Up Next cards. Marquee does not replace it. Marquee's functional fixes and design
improvements are ported onto that screen one at a time, each on its own merits.

Decided by Nino Chavez, the operator and product owner, on 2026-09-22: "the original today
should win over marquee in general but we need to see what functionality or design
improvements we should pick from marquee." No agent made or narrowed the choice.

This supersedes ADR-0017, which selected Marquee on 2026-09-01.

## Why

1. **The original Today is the product people have.** 1.0 went live on 2026-09-20. 1.0.1
   (39) was submitted for App Review on 2026-09-22
   (`docs/evidence/app-store-submission-1.0.1-2026-09-22.json`). Replacing Today in the next
   point release would ship a redesign under a bug-fix version.
2. **The original Today kept improving; Marquee stopped.** Since the lines split on
   2026-09-01, main took four rounds of cold review on Today (PRs #12 to #19). Marquee's
   last review, on 2026-09-04, says revise
   (`docs/evidence/screen-reviews/today-s8-marquee-conformance-sim-cold.md` on
   `s8/marquee-conformance`), and it never reached a physical-device pass.
3. **The owner read Marquee on his own phone as a regression.** On 2026-09-22 a Marquee
   build was installed on the test iPhone by mistake, labeled 1.0.1 (39). At 4:59 PM with
   the day's events over, it showed a blank top slot above an Earlier list, and times cut
   off at "10:00..." or wrapped as "11:00 A / M". His read was that the app had regressed.

## What stays open

- **Which Marquee items are ported.** The inventory and each item's disposition live in
  `docs/design/marquee-harvest.md`. Each port is its own change, with its own rendered
  acceptance under `docs/definition-of-done.md`.
- **Dark appearance.** 1.0.1 forces light (`MinderApp.swift`, `.preferredColorScheme(.light)`).
  ADR-0017's "both appearances" condition goes with it. Whether the original Today gets a
  dark rendering is a harvest question, not decided here.

## Consequences

- The S7 and S8 branches (`s8/marquee-conformance`, `s8/leave-alert-honesty`, and the
  other `s7/*` and `s8/*` branches) are not merged. They remain as the source for ports.
- Draft PR #21 (`integrate/marquee-to-main`) will not merge. It stays open as a reference
  until the harvest is done, then closes.
- `release/1.0.1` stays pinned at `744e50d3`, the commit build 39 came from.
- Redesign-plan S7 closes as "not shipped; superseded by ADR-0019." The DIRECTION ledger no
  longer fills from Marquee's rule breaks.
