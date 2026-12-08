---
adr: 0015
status: Proposed
date: 2026-08-30
serves: [trusted-day-takeover-preservation]
---

# ADR-0015 — Preserve local Calendar presentation without claiming Trip authority

## Recommendation

Accept an exact caller-resolved Calendar presentation seam. Keep reviewed Trip
rows on typed legacy fallback until a configured Trip adapter supplies the same
source, Day-view, evidence, projection-identity, and person-filter facts as
Calendar.

The seam does not remap Calendar rows from `CalendarRefresh.occurrences`. It
starts with `CalendarRefresh.rawEventSnapshots`, reconstructs the raw
occurrence, then accepts a caller result only when it is exactly that occurrence
plus an app-owned appearance and/or reviewed exact destination.

```text
Before
raw Calendar refresh -> trusted default occurrence
legacy Today         -> appearance + reviewed destination

After
raw Calendar refresh + exact resolved local presentation
  -> source facts match exactly
  -> allowed overlays: appearance, reviewed destination
  -> trusted occurrence, or legacy Today
```

## Options compared

### 1. Raw Calendar remapping

Map `rawEventSnapshots` directly and rely on the takeover selector to reject a
later mismatch. This is small, but it cannot preserve a valid local appearance
or reviewed destination. It also makes the trusted row and legacy row diverge
before the selector can explain why. Reject.

### 2. Exact caller-resolved Calendar occurrence seam

The caller passes one resolved occurrence per raw selected-day occurrence,
including optional `ActivityAppearanceSnapshot` and a persisted
`ReviewedCalendarDestinationBinding`. The destination binding carries the
exact occurrence key, fingerprint of its source location, destination, and
the mapper rechecks the first two facts against the raw
occurrence before it may apply the destination.
The mapper rejects missing, extra, duplicate, source-changed, or unexplained
values. Calendar source facts remain bound to `CalendarRefresh` and its
evidence. Accept.

### 3. Reconstruct local overlays inside the Calendar mapper

The mapper would read SwiftData appearance and destination records itself. That
mixes Calendar read authority with app-persistence ownership and gives the
runtime a second way to assemble Today. It also cannot prove it observed the
same local state as legacy Today. Reject.

## Trip decision

Three shapes were considered.

1. **Always-visible owned record.** This would bypass configured source and
   Day-view membership. It would make Trip look like a Minder task. Reject.
2. **Exact configured Trip adapter.** This can be safe only when it binds each
   reviewed `TripTodaySegment` to a configured scope, immutable evidence,
   projection identity, and explicit person semantics. The frozen v1 contract
   does not provide those facts. Defer.
3. **Typed legacy fallback.** When legacy Today has a reviewed Trip that the
   trusted projection does not bind, selector authority remains legacy with
   `reviewedTripNotBound`. Accept now.

The smallest next contract change is a versioned Trip adapter input with a
configured scope, exact segment/projection evidence identity, selected-person
rule, and one immutable snapshot that both legacy and trusted Today consume.

## Falsifiers

Reject this seam if an occurrence requires another local overlay, if a reviewed
destination must survive without a stable source location, or if the caller
cannot supply the same resolved values used by legacy Today. Revisit Trip only
when the next contract input proves all five deferred facts above.

## Evidence boundary

This decision changes no Calendar read, permission, source record, source
writeback, feature default, UI, persistence schema, or release state. A
passing selector proves only an exact local presentation replacement for its
held input; it does not prove current production freshness, physical use, or
public availability.

## References

- [ADR-0013](0013-trusted-day-projection-contract.md)
- [Trusted Day execution board](../docs/trusted-day-execution-board.md)
- `CalendarRefresh.rawEventSnapshots`
- `CalendarTrustedDayRecordMapper`
- `TrustedTodayPresentationSelector`
- `TripTodayProjector`
