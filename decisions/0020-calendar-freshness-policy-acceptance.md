---
adr: 0020
status: Accepted
date: 2026-09-24
serves: [trusted-day/production-enable]
---

# ADR-0020 — How an install accepts the Calendar freshness policy

## Decision

**Option A: accept the release policy on every install, with no control.** The
policy is the one already in the shipped code, `trusted-day.calendar-freshness.v1`
with a fifteen-minute maximum age. The trusted projection mounts whenever a
current Calendar read passes the lifecycle gate, and Sources appears under Today's
••• menu, as 1.0.2's What's New already says it does. ADR-0014 moves to Accepted
with that identity and duration.

Decided by Nino Chavez, the operator and product owner, on 2026-09-24: "go with A,
implement it." The options were put to him as written below; no agent narrowed
them.

## What the decision changed

- `TrustedDayCalendarLifecycleOwner` holds the release policy and nothing else. Its
  `accept()`, the UserDefaults key `minder.trusted-day.calendar-freshness-policy`,
  and the persistence tests are gone. No shipped build ever wrote that key, so no
  install carries one to clean up.
- The unrendered Today card `trustedCalendarStatusSetup` is deleted with its flag
  helper. It was also the only home of the offline Calendar provenance controls
  (the reviewed-account text field, confirm, and revoke), so those are deleted with
  it and `offlineAccountIdentity` goes. The offline continuity save path they fed
  was already unreachable since 2026-08-31 and stays unreachable; whether it comes
  back is a separate decision.
- The reference clock is advanced before a receipt is judged (the clock defect
  above), so the projection stays mounted between reads.
- With the projection mounting, Today has the built-in All sources Day view and
  nothing more. No production control creates a saved view (`onManageViews` is nil
  at both call sites in `ContentView.swift`), and the view picker renders only inside
  the attention surface, when a source needs attention. A selection made there is
  persisted, and that record is what the named-Day-view App Intents read.
- The fresh-install UI test passes with no expected-failure wrapper. The DEBUG
  `-uiTestAcceptCalendarFreshnessPolicy` argument and its test are removed as moot.

## What is true today

Verified on `main` at `9b2c10c` on 2026-09-24. Receipt:
[fresh-install-projection-2026-09-24.md](../docs/evidence/trusted-day/fresh-install-projection-2026-09-24.md).

- Release builds pass the `calendarTrustMount` flag set (`MinderApp.swift` line 78).
  Day views, the projection, source snapshots, source health, and system surfaces are
  on in every 1.0.x build.
- The projection composes only from a freshness authority. The authority needs an
  accepted policy. The only code that accepts one is a button inside a Today card
  that stopped rendering in `e555149` on 2026-08-31. No TestFlight or App Store build
  ever rendered that card: builds 10 and 11 predate it, and build 12 (`cdee5d5`)
  already carries its removal. Only a local Xcode install from a commit inside that
  one-day window could have accepted a policy, so Nino's phone almost certainly has
  none either.
- Therefore a 1.0.3 install with a connected calendar never mounts the projection,
  never persists a Day view, and never shows Sources under •••. The What's New line
  "If you've set up Calendar status, your calendar sources are under the ••• menu"
  describes something nobody can set up.
- A second defect sits behind the first. With a policy accepted, the projection still
  only mounts by luck of timing. A Calendar receipt carries the wall clock of its
  read. Today's reference clock advances every thirty seconds. The policy rejects a
  receipt newer than the clock as a future read, which is ADR-0014's guard against a
  device clock that moved backwards, and nothing re-judges the receipt on the next
  tick. Measured with the policy pre-accepted: the projection mounted for about 400
  milliseconds and was torn down by the next read. The fix, advancing the reference
  clock before a receipt is judged, is on this branch. It is needed under every
  option below except turning the flags off.

## Options

### A — Accept the release policy on every install, no control (recommended)

The lifecycle owner treats the release policy as accepted. `accept()`, its
UserDefaults key, and the unrendered Today card go. The card also carries the only
callers of the offline Calendar provenance controls; their removal is named at
closeout and decided on its own.

For it: the flags and the fifteen-minute policy already ship, so ADR-0014's "not
yet" has been overtaken by a release in which the feature is dead by accident rather
than off by choice. The What's New already promises Sources. `DIRECTION.md` refuses
explanatory chrome on Today in the steady state, and there is no natural home for a
control whose meaning a person cannot weigh: accepting the policy is a governance
step, not a privacy choice, because Calendar is read either way and the same receipt
already drives the legacy Today. FP-18 asks for source status to be reported, not
opted into.

Against it: fifteen minutes is not evidence-backed. ADR-0014 lists the evidence still
missing and asks for a product-owner decision naming the duration. Choosing A is that
decision.

Cost: a small code change, the fresh-install test's `XCTExpectFailure` wrapper comes
out and the test passes, and a cold screen
review of Today with the projection mounted (the ••• menu with Sources, the Sources
sheet, and the attention surface when a source is partial).

### B — Put the acknowledgement back as a control

On the Calendar setup sheet, which is the "exact configuration action" FP-18 names,
not on Today. A row such as "Show source status" that accepts the policy.

For it: keeps ADR-0014's "an owner accepts the configuration" literal, per install.

Against it: it asks a person to accept something they cannot evaluate. A fresh install
still has no Sources until they find the row. The duration is still Nino's call, so
the control does not remove the product decision, it moves the visible half onto the
user. It adds a surface that needs a content read and a cold review.

### C — Turn the trust flags off in Release until ADR-0014 is accepted on evidence

For it: matches ADR-0014's stated stance, and takes dead paths out of the shipped
binary.

Against it: it withdraws the Sources feature 1.0.2 announced, which was unreachable
anyway. Day views (FP-17) and source status (FP-18) stay unshipped with no date. The
What's New line becomes a correction to publish.

## Why A, in order

1. The deferred choice has already been made by shipping. Making it deliberate is
   more honest than leaving it accidental.
2. The acknowledgement gives the person nothing. It changes no permission, no read,
   and no write. It only unlocks a status display the product already promised.
3. Quiet Today is the direction. A control on Today contradicts it, and a control on
   the setup sheet is a step most people will never take.

## What would change this

- If Nino wants the fifteen-minute number evidence-backed before any install trusts
  it, C is right, not A.
- If a privacy read concludes the status surface needs consent, B is right.
- If physical-device runs show the lifecycle gate invalidating too often to be useful
  at fifteen minutes, the duration changes before A ships.

## What the decision still owes

- A cold screen review under `docs/evidence/screen-reviews/` of Today with the
  projection mounted, per `docs/definition-of-done.md`. Recorded alongside the
  implementation; see the receipt.
- Physical-device runs of the fifteen-minute policy under real Calendar lifecycle
  events. ADR-0014's evidence list stays open.
- The next release's What's New drops "If you've set up Calendar status": there is
  nothing to set up.
- **A conflict with FP-17, raised after the decision by Codex's review of PR #46.**
  `docs/product-requirements.md` line 360 says Today always names the active Day view
  and gives one-action access to All sources. Healthy Today names no Day view. The
  scope row that names it renders only in the attention surface, which Today has shown
  only when a source needs attention since `e555149`; #28 kept that quiet Today by
  Nino's choice on 2026-09-22. One-action access to All sources holds trivially, because
  All sources is the only view and the default. This record did not cite FP-17 when the
  options were put to Nino, so he decides whether FP-17's wording or the quiet Today
  gives way.

## Provenance

Source read this session: `MinderApp.swift`, `ContentView.swift` (mount path, More
menu, the unrendered card, reference clock), `TrustedDayCalendarLifecycleOwner.swift`,
`TrustedDayCalendarFreshnessPolicy.swift` and its tests, `TrustedDayTodayRuntime.swift`,
`TrustedTodayProjector.swift`, `TrustedDayTrustStatusPresentation.swift`,
`CalendarService.swift`, `UITestFixtures.swift`. Build history: `git merge-base` of
`e555149` against `cdee5d5` (build 12) and `release/1.0.3`. Runtime: the receipt
above. Not checked: Nino's phone, and any physical device.
