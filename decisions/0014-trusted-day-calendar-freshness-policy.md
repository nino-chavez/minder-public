---
adr: 0014
status: Accepted
date: 2026-08-30
accepted: 2026-09-24
serves: [trusted-day/production-enable]
---

# ADR-0014 — Mint Calendar freshness only from an accepted lifecycle policy

## Decision (accepted 2026-09-24)

The configuration is `trusted-day.calendar-freshness.v1` with a maximum age of
fifteen minutes, the shape recommended below. It is accepted on every install
without a control, per [ADR-0020](0020-calendar-freshness-policy-acceptance.md).
Decided by Nino Chavez, the product owner, on 2026-09-24. The evidence listed under
"Falsifiers and evidence still missing" stays open and can still change the
duration. Everything below this section is the proposal as it was written on
2026-08-30.

On 2026-09-25 a separate session that had not seen ADR-0020 put the same choice to
Nino as option B of `docs/audits/2026-09-25-trusted-projection-reachability.md`, and
he chose it again ("1. b"). Two notes from that pass:

- **Evidence.** Of the five items under "Falsifiers and evidence still missing", the
  fifth, a product-owner decision naming the duration, is this decision. The first
  four were not collected before acceptance. They are the falsifiers for fifteen
  minutes: if observed refresh cadence, suspension behavior, device transitions, or
  comprehension evidence contradict it, the decision is revisited.
- **Stale note.** The missing `EKEventStoreChanged` observer described below was
  added on 2026-09-01 (`f2d0a23`, `ce8f327`): a store change invalidates the
  receipt and schedules one coalesced refetch (`CalendarService.swift`,
  `handleStoreChange`).

## Recommendation (as proposed)

Do not enable Trusted Day in production yet. Add one injected policy seam now.
It may mint `TrustedDayTodayRuntime.FreshnessAuthority` only when an accepted,
versioned configuration and one completed `CalendarRefresh.fetchedAt` pass the
full lifecycle gate.

The recommended future shape is **lifecycle invalidation plus bounded age**.
The duration is deliberately not set here. No observed Calendar refresh cadence,
suspension behavior, or offline recovery evidence supports a number yet. Until
an owner accepts that configuration, the policy receives `nil`, mints no
authority, and production remains legacy Today with no trust surface.

## Why this seam exists

ADR-0013 allows a projection to describe current source state but does not
define how long a Calendar read remains current. `CalendarRefresh.fetchedAt`
identifies the exact completed read. It must not be replaced by a later
projection `generatedAt`. The AI-native release plan and execution board both
identify this as the production-enablement stop.

```text
CalendarRefresh.fetchedAt + accepted configuration + active lifecycle
  -> FreshnessAuthority(policyIdentity, exact fetchedAt, validUntil)
  -> TrustedDayTodayRuntime

anything missing, failed, changed, unavailable, future, or expired
  -> nil
  -> runtime clears its pair and legacy Today remains authoritative
```

## Three candidate shapes

### A — Fixed TTL only

A successful read stays current for one fixed duration.

It is simple, but a timer alone cannot react to a source selection change,
permission loss, failed refresh, or suspension. It can call obsolete scope
data current. Reject it.

### B — Active-session-only

Every read expires when the app leaves its active session.

This is safest without clock policy, but it drops useful source status during a
short interruption and makes every resume depend on a new read. It also does
not answer how long an active but offline session can trust old data. Reject it
as the sole policy.

### C — Lifecycle invalidation plus bounded age

An accepted configuration supplies a versioned identity and maximum age. The
policy binds `validUntil` to the original `CalendarRefresh.fetchedAt`. It mints
nothing unless the lifecycle is active, read access is full, the exact selected
set matches the receipt, every selected scope is available, the clock is not
before `fetchedAt`, and the bounded age has not expired.

This keeps scope and failure changes immediate while providing a clear age
limit. Recommend this shape, pending evidence for the configuration.

## Decision table

| Lifecycle fact | Fixed TTL only | Active-session-only | Recommended shape |
| --- | --- | --- | --- |
| Completed refresh | Mint until timer expires | Mint for session | Mint only with accepted config and exact `fetchedAt` binding |
| App suspension | Still current until timer | Invalidate | Invalidate until lifecycle becomes active and a valid receipt still passes |
| Permission loss | May stay current | May be missed until session handling | Invalidate immediately |
| Selection change | May present old scope | May present old scope | Invalidate; receipt selection must exactly equal current selection |
| In-flight refresh | Old timer continues | Depends on session | Mint nothing |
| Refresh failure | Old timer continues | Depends on session | Mint nothing; `CalendarSetupModel` clears `lastCalendarRefresh` |
| Offline or unavailable scope | Old timer continues | Depends on session | Mint nothing |
| Future clock / future receipt | Undefined | Undefined | Mint nothing |
| Expiry | Timer expires | Session may continue | Mint nothing at `validUntil` or later |

## Implementation contract

`TrustedDayCalendarFreshnessPolicy` is pure. Its input is the injected
configuration, lifecycle fact, `CalendarRefresh`, current selected Calendar
IDs, Calendar access state, and `now`. It has no default configuration, no
EventKit dependency, no persistence, and no source write.

The configuration must use a nonempty versioned identity such as
`trusted-day.calendar-freshness.v1`. Its duration is supplied by the accepted
owner decision, not hard-coded in the policy. Every authority carries the
exact receipt `fetchedAt`; recomposition never extends `validUntil`.

## Falsifiers and evidence still missing

Change this direction if observed use shows session-only invalidation is more
understandable and does not impose materially harmful refresh churn, or if
Calendar lifecycle callbacks cannot reliably represent suspension, permission
loss, selection change, in-flight reads, failure, and unavailable state.

Before accepting a production configuration, collect:

- observed foreground refresh cadence and duration across normal use;
- suspension/resume and device-clock behavior;
- permission loss, selection change, offline, unavailable, and failure
  transitions on physical devices;
- comprehension evidence that people understand current, partial, and expired
  source status; and
- a product owner decision naming the versioned policy identity and duration.

The Calendar reader also needs an explicit database-change invalidation input.
There is no `EKEventStoreChangedNotification` observer in the current Minder
reader or tests. The smallest later reader-owned change is to observe that
EventKit lifecycle fact, clear the current `CalendarRefresh`, and request a
refetch. This pure policy must receive the resulting lifecycle state; it must
not infer it from recomposition or the clock.

## Consequences and non-authorization (as proposed)

This ADR was Proposed until 2026-09-24. As proposed it did not authorize a
duration, configuration persistence, feature flag change, `ContentView`
integration, EventKit read, source write, install, distribution, or release.
The acceptance above authorizes the duration and the `ContentView` integration,
on every install, with nothing persisted. It does not authorize a source write,
any other Trusted Day flag, or a release; each release is its own decision.
ADR-0013 remains the source
authority contract. The [AI-native release plan](../docs/ai-native-release-plan.md)
and [Trusted Day execution board](../docs/trusted-day-execution-board.md) remain
the release and integration owners.
