---
adr: 0013
status: Accepted
date: 2026-08-29
serves: [everyday-planner/JOB-1, caregiver/JOB-1, parent-planner/JOB-1]
---

# ADR-0013 — Project a trusted day without becoming a source authority

## Recommendation

Adopt contract version 1 as the single local boundary between selected sources,
intelligence engines, Day views, and review. Minder reads configured source
scopes, retains bounded evidence, and projects an understandable day. It does
not create a canonical copied event, mutate an outside source, or turn an
unreviewed inference into a fact.

This ADR was accepted by Nino on 2026-08-29 for the local version-1 contract
foundation. The types and flags remain feature-off seams; acceptance does not
authorize a source adapter, persistence migration, UI change, entitlement,
cloud runtime, model, notification, or release. The release plan remains the
scope owner and the execution board remains the merge-order owner.

```text
configured source adapters -> SourceSnapshot -> SourceEvidence
SourceEvidence -> candidate -> reviewed relationship

DayView + snapshots + relationships
  -> TrustedProjection -> ReviewProposal -> DecisionReceipt
                                  \-> Undo or recovery receipt
```

## Decision

### Source and view meaning

- A **configured source** is one exact scope Minder may read and check. It is
  not every account, calendar, task list, or commitment in a person's life.
- A source scope keeps its opaque source identity, adapter kind, permission,
  refresh state, completeness, observation time, and source version.
- A **Day view** has one source-membership axis. `allConfigured` is the dynamic
  built-in All sources view and remains valid when no sources are configured.
  `exact([ConfiguredSourceScopeID])` is a saved Work or Family selection; it
  must be non-empty and duplicate-free. Neither form has person, category, or
  record-kind membership. Those remain temporary quick filters outside this
  contract.
- `DayViewKind.builtInAllSources` is legal only with `allConfigured`.
  `DayViewKind.saved` is legal only with a non-empty `exact` membership. The
  pair prevents a renamed custom all-sources view or a built-in fixed list from
  drifting into a different promise.

### Completeness and safety are separate facts

`viewCompleteness` answers whether included sources are current enough for the
visible day. `safetyCoverage` answers whether all configured sources are current
enough to check conflicts across that configured universe. They cannot share an
enum or a UI label.

```text
all required evidence current                     -> Sources current
included source denied, stale, failed, or removed -> Partial + Conflict check limited
excluded configured source unavailable            -> Conflict check limited
```

An affected-item count is either known or explicitly unknown. It is separate
from excluded-source count. A last-known precise number never stands in for
current evidence.

### Evidence and relationships

`SourceEvidence` preserves opaque exact source and occurrence identities,
bounded typed field values, field-level visibility, field meaning, observation
time, and source version. `SourceFieldValue` has exactly one typed payload:
text, instant, duration seconds, integer, or boolean. Flight facts stay
distinct: boarding, gate-ready, check-in deadline, bag-drop deadline,
security/check-in buffer, route duration, parking/transit buffer, personal
buffer, airport-ready, departure, and leave-by are never a generic travel blob.
It is not a copied Calendar event, task, document, provider payload, or raw
input log.

A relationship is one of `sameCommitment`, `related`, `separate`, `conflict`,
or `unresolved`. Relationship review records the exact members and evidence
signature. A changed signature invalidates the review and returns it to review;
it never rewrites or deletes source evidence. `sameCommitment` changes only
presentation after review. `related` keeps distinct rows linked. `separate`
records a deliberate non-merge. `conflict` blocks grouping. `unresolved` makes
the uncertainty visible.

### Projection, review, and recovery

`TrustedProjection` is a deterministic, privacy-filtered output for one active
Day view. It contains projected source status, exact included snapshots,
relationship references, unresolved work, separate view and safety state, and
known-or-unknown affected counts. Source status includes last successful
observation, retained-evidence policy, issue reason, and typed recovery route.
Current projected sources use the typed no-op recovery route; a conflict
disclosure uses `openExactReview`, never a source-settings route.
A cross-view disclosure is bounded to an allowed source label, allowed overlap
window, reason, freshness, and exact review route. It has no generic excluded
record payload and cannot expose a private title, person, note, location, access
code, or other field outside the active view.

`ReviewProposal` is the only contract for a prospective Minder-owned change. It
binds deterministic explanation, generation, exact targets, evidence signature,
exact visible effect, typed scope, safe choices, hard exclusions, assumptions,
uncertainty, expiry, and state. It grants no source write authority. A
`DecisionReceipt` binds the chosen outcome to that proposal ID, exact targets,
evidence signature, scope, selected exact proposal choice, result, and an Undo
or recovery route. A receipt is invalid unless its selected choice was offered
by its proposal. Source-owned Calendar, Reminders, task-provider, and Trip
evidence remains immutable through this contract.

A projection may visually consolidate records only when deterministic evidence
proves exact shared identity or a current reviewed `sameCommitment` relationship
matches the unchanged evidence signature. Every other candidate remains separate
and inspectable. Likely, ambiguous, conflicting, expired, and changed-signature
cases return to exact-target review.

Travel plans keep boarding, gate, check-in, bag-drop, airport-arrival, departure,
route, and allowance meanings separate. Every input points to source evidence or
a reviewed assumption. `leaveBy` is a Minder-owned deterministic projection; a
missing or conflicting required input produces a labeled fallback, unresolved
state, or blocked plan instead of substituting departure for airport readiness.

### Authority and feature-off behavior

The v1 contract has no Calendar, Reminder, task-provider, provider, mailbox,
network, model prompt, notification, intent, cloud, or mutation command. It has
no method that saves, completes, deletes, reschedules, sends, books, checks in,
or navigates on a person's behalf. All `TrustedDayFeatureFlags` default to
`false`; the app does not read them in this first contract slice.

The manual existing product path stays authoritative while every flag is off.
Any later source adapter must keep its own operating-system permission boundary
visible. Reminders remains separately gated because EventKit full access can
write at the operating-system boundary even when Minder's adapter is read-only.

A missing receipt is a non-passing release gate. A source inspection, test,
simulator workflow, physical workflow, participant use, distribution, and public
release remain separate evidence layers; success in one cannot prove another.

## Consequences

- Every later engine shares source, view, safety, relationship, review, and
  recovery terms instead of creating a private variant.
- Missing evidence fails closed without silently removing or inventing source
  records.
- Saved Day views can make a mixed day easier to scan while preserving an
  inspectable route to All sources and safe cross-view warnings.
- Intelligence may rank or describe bounded candidates, but deterministic code
  retains identity, policy, source authority, and final explanation.
- The future `RelationshipPolicy` is the sole relationship-routing owner. It
  must be an exhaustive pure mapping whose unsupported values fail to
  `unresolved`. Its result has no initializer outside the policy boundary;
  projection accepts only that result, and a build-time check rejects any
  second construction path.
- Contract changes require a proposed version bump, fixture that proves the
  missing case, compatibility note, and integration-owner decision before a
  dependent lane proceeds.

## Falsifiers and stops

Revisit this direction if a conventional calendar set or temporary filters solve
the real mixed-day job more clearly; if people cannot explain active scope,
partial content, and limited conflict checking; if safe matching needs broader
private access; or if source-health warnings make Today harder to understand.

Stop a lane when it requires a title match, a guessed exact target, private
cross-view disclosure, stale evidence presented as current, a source mutation
path, a model-selected Day view, or a source write to resolve a relationship.

## Related decisions and sources

- [AI-native release plan](../docs/ai-native-release-plan.md) — product scope,
  capability ownership, research, outcomes, and gates.
- [Trusted Day execution board](../docs/trusted-day-execution-board.md) — Wave
  0 ownership, frozen terms, and integration order.
- [ADR-0002](0002-calendar-authority-and-input-safety.md) — Calendar remains
  source-owned and read-only.
- [ADR-0008](0008-minder-assistant-boundary.md) — assistance stays bounded and
  review-before-save.
- [ADR-0009](0009-local-trip-and-assistance-architecture.md) — reviewed local
  Trip data and exact travel assistance boundaries.
- [ADR-0011](0011-separate-personal-sync-from-household-collaboration.md) —
  personal sync and household collaboration are separate gated programs.
- [ADR-0012](0012-authenticated-shared-approval-service.md) — any future
  shared approval stays source-safe and separately authorized.
