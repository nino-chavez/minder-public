---
adr: 0018
status: Proposed
date: 2026-09-04
serves: [caregiver/JOB-1]
---

# ADR-0018 — Leave-alert reconciliation outside the foreground

## Decision (proposed)

Whether Minder may run a best-effort `BGAppRefreshTask` that re-runs
leave-alert reconciliation while the app is not in the foreground. If
accepted, the correctness floor from the S8 leave-alert-honesty slice stays
exactly as built: the notification's own content still carries the activity,
leave time, arrival target, and estimate age; the foreground-delivery check
and the tap route still run. Background execution would only add one more
chance to catch a source change before delivery — it would never become the
thing delivery depends on being correct, which keeps ADR-0004's consequence
intact. No content beyond what the foreground reconciliation path already
reads would be inspected in the background.

**Not yet decided. Requires Nino Chavez.**

## Why it needs a decision

ADR-0008, § Consequences (Revisit condition): "Any change that adds a
mailbox connection, server-side retention, accounts, a hosted provider,
**background processing**, push notifications, or assistant mutation
authority requires a new accepted decision first."

ADR-0004, § Consequences: "**Background work cannot be a correctness
dependency.**" That constraint is why the S8 slice could not simply schedule
a periodic background refresh and call the defect fixed — a `BGAppRefreshTask`
is never guaranteed to run, so anything the alert's correctness depended on
happening in the background would silently fail exactly when it mattered
most.

## What the S8 slice already covers, and what it cannot

The S8 leave-alert-honesty slice made three changes without touching
background execution:

1. The notification's content names the activity, the leave-by time, the
   arrival target, and when the estimate was taken, so a person can judge a
   delivered alert against what they know instead of trusting a generic
   "Time to leave."
2. If Minder happens to be in the foreground when the alert's trigger fires,
   `LeaveAlertForegroundVerifier` re-checks the receipt against the current
   Calendar source before the banner presents, and suppresses it with a
   specific message if the source moved, was canceled, or was removed.
3. Tapping a delivered alert opens the exact activity, and the ordinary
   `scenePhase == .active` reconciliation that follows composes a specific
   cancellation message instead of a generic one.

None of these can correct an alert between the moment its source changes and
the moment it delivers, if Minder is not running or not foregrounded in that
window. That is the gap this decision would need to close, and it is real:
the audited failure was exactly a caregiver whose child's practice moved at
noon, who did not open Minder before the original alert fired at 2:45.

## Options considered

1. **Best-effort background refresh (`BGAppRefreshTask`).** iOS schedules
   these at its own discretion based on usage patterns, battery, and system
   load — there is no guarantee of frequency or that one runs at all before
   a given alert's delivery. It costs a new capability review (background
   modes, App Store privacy answers) and ongoing device-battery scrutiny for
   a benefit that is real but statistically uncertain per alert.
2. **Do nothing beyond the S8 slice.** No new capability, no new review. The
   defect narrows to "stale while the app stays closed the whole time,"
   which is a smaller window than before (foreground and tap now self-heal)
   but is not zero, and iOS gives no signal to a closed app that the
   underlying event changed.
3. **Shorten the horizon an alert may be set for.** Bound how far in advance
   `LeaveAlertPlanner` will schedule an alert — for example, only within the
   next few hours — so the fixed time it commits to is never far enough from
   now for a source change to go unnoticed for long. This trades a real
   capability (setting an alert well ahead of time) for a smaller staleness
   window, with no new background mechanism at all.

**Recommendation:** option 1, gated on the open device-refresh-rate question
below, because it is the only option that can close the gap for an alert set
hours ahead without giving up the ability to set one hours ahead. Option 3 is
the fallback if that question resolves unfavorably — it needs no further
capability review and could ship immediately if this decision is declined.

## What stays open

- Physical-device proof of how often iOS actually grants a `BGAppRefreshTask`
  slot for this app in ordinary use — the option is only worth taking if that
  rate makes a meaningful difference against the audited failure window.
- App Store privacy questionnaire answers if `UIBackgroundModes` /
  `BGTaskScheduler` is added; this decision does not draft that answer.

## Selected by

Not yet decided. Requires Nino Chavez.
