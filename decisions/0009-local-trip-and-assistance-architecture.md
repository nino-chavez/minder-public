---
adr: 0009
status: Proposed
date: 2026-08-24
serves: [caregiver/JOB-1, caregiver/JOB-2, parent-planner/JOB-1]
---

# ADR-0009 — Persist local Trips and keep assistance inside exact review

## Recommendation

If this ADR is accepted, persist one local `Trip` aggregate with exact `Segment` children. Project segments into Today. Do not embed itinerary state inside ordinary activities, and do not infer Trip membership on every read.

This ADR remains **Proposed**. It is design-only and grants no implementation authority. The accepted boundaries in [ADR-0002](0002-calendar-authority-and-input-safety.md) and [ADR-0008](0008-minder-assistant-boundary.md) govern. The required interaction and data contract is [Minder assistant design](../docs/minder-assistant-design.md).

The original proposed sequence put physical manual-paste acceptance before Trip persistence. Later separate implementation authorization started local source work before that device receipt. Physical manual-paste acceptance remains required to call the loop accepted; it is not evidence supplied by source work.

## Implementation note — August 25, 2026

Separate implementation authorization produced a local subset through `6c61bfd`: reviewed `Trip` and `TripSegment` persistence, exact update decisions and source references, departure/arrival Today projections, confirmed Directions and Call handoffs, exact-target proposal entry, and opt-in local suggestions. That source is **implemented-open**, not acceptance evidence. At `5ce6cbf`, a suggestion/projection initializer mismatch stopped a focused test build before tests ran; integration repair `6315364` restored compilation. Later repairs produced a final 283/283 deterministic `MinderTests` pass, an unsigned simulator build, and a 5/5 combined UI gate, including the exact-target return path 1/1. `6c61bfd` also proves automatic additive migration from a synthetic same-store fixture matching the `ac6e748` schema shape and fail-closed handling of corrupt store bytes.

This note does not change this ADR's **Proposed** status or grant new authority. A physical installed-store migration, valid Trip create/select/append UI proof, physical installation, accessibility, usefulness, provider action, cloud, hosted AI, OAuth, and notification behavior remain open or unimplemented. ADR-0002 and ADR-0008 still govern Calendar read-only and review-before-save behavior.

## The three structures genuinely compete

### A — Embed travel fields in `MinderActivity`

Each flight and stay is an ordinary activity with optional carrier, confirmation, airport, hotel, timezone, and source fields.

This reuses the existing editor, persistence, Today merge, and attention controls. It is the smallest first diff. It also makes one itinerary a loose set of activities. An outbound flight, hotel, and return flight have no durable owner for ordering or update review. A re-shared confirmation can match the wrong duplicate or force cross-activity scans. Deleting one activity can erase the only provenance for a Trip-level change.

This structure fits one isolated booking. It fails when Nino re-shares a changed outbound flight and expects the hotel and return to remain one inspectable trip.

### B — Persist `Trip` with exact `Segment` records

One `Trip` owns stable segment IDs and Trip-level review. Each segment carries its own schedule, timezone, provenance, source action, and attention identity. Today receives a derived projection.

This costs a SwiftData migration, a review surface, and a new presentation-union case. In return, updates compare against one exact segment. Ordering is deterministic. A hotel correction cannot overwrite a flight. The Trip survives when the phone timezone changes.

This structure handles the real cases: outbound and return flights across timezones, a hotel between them, a repeated confirmation with a new departure time, and a lodging address corrected by hand.

### C — Derive Trip groups from independent records

Keep ordinary activities independent. At read time, group records whose provider, normalized confirmation, airport pair, and date window look related.

This avoids a new aggregate and can regroup after corrected data. It also makes membership unstable. Two reservations under one confirmation may merge when they should not. A phone timezone change can move the grouping window. Manual and imported activities can split or merge without an explicit user decision. Provenance describes records, not why the current group exists.

This structure is useful as a suggestion: “These may belong to one Trip.” It is not safe as persistence or authority.

## Proposed decision

This proposal chooses B. It allows C only to propose a group for review. It does not permit A as a transitional schema; its migration cost would be paid twice.

```text
reviewed input
  -> deterministic candidate segment
  -> exact Trip match or explicit new Trip
  -> editable comparison
  -> explicit save
  -> persisted Trip + Segment
  -> derived Today projection
```

## Exact local contracts

The names below are design contracts. Swift spelling may change only if the same invariants remain explicit.

```text
Trip {
  id: UUID
  title: String
  segmentIDs: [UUID]                 // ordered projection, not identity
  createdAt: Date
  updatedAt: Date
  version: Int
}

TripSegment {
  id: UUID
  tripID: UUID
  kind: flight | lodging
  schedule: SegmentSchedule
  flight: FlightFacts?
  lodging: LodgingFacts?
  provenanceIDs: [UUID]
  sourceAction: TravelSourceAction
  attention: ActivityAttention
  createdAt: Date
  updatedAt: Date
  version: Int
}

SegmentSchedule {
  startInstant: Date
  endInstant: Date
  startTimeZoneID: String             // IANA identifier
  endTimeZoneID: String
  reviewedStartWallTime: String
  reviewedEndWallTime: String
  resolution: reviewed | unresolved
}
```

`FlightFacts` requires reviewed carrier, flight number, origin, and destination. Confirmation is optional display data and must be masked where the surface does not need the full value. `LodgingFacts` requires reviewed property name and stay dates. Address and phone are optional until the person resolves them.

An unresolved timezone cannot produce a persisted scheduled segment. The review may remain pending. An instant never derives from the phone's current timezone after review. Ordering uses `startInstant`, then `endInstant`, then segment UUID.

```text
TravelSourceReference {
  id: UUID
  providerLabel: String?
  inputKind: manualPaste | shareText | sharedHTTPSURL | image | document
  inputFingerprint: SHA256
  receivedAt: Date
  reviewedAt: Date?
  extractorVersion: String
  retainedEvidence: [FieldEvidence]
  exactSharedHTTPSURL: URL?
}

FieldEvidence {
  field: String
  sourceKind: selectedRange | reviewedManualValue | localExtraction
  boundedReference: String
}
```

No contract retains raw mail, selected confirmation text, attachment bytes, provider tokens, traveler identity, or URL-derived reservation data. `boundedReference` identifies a range or reviewed field. It is not the original content.

## Dedupe and update proposals

Dedupe proposes identity. It never mutates.

```text
DedupeKey {
  kind
  providerLabel
  normalizedPrimaryIdentifier         // flight number or confirmation when present
  reviewedStartWindow
  routeOrPropertyFingerprint
}

TravelUpdateProposal {
  id: UUID
  targetTripID: UUID
  targetSegmentID: UUID?
  sourceReferenceID: UUID
  dedupeKey: DedupeKey
  changes: [FieldChange]
  conflicts: [String]
  state: needsReview | accepted | rejected | superseded
  createdAt: Date
  decidedAt: Date?
}

FieldChange { field, previousValue, proposedValue, evidence, uncertainty }
```

An exact fingerprint replay with no changed reviewed fields is a duplicate and produces no second segment. A matching dedupe key with changed fields produces `needsReview`. Two plausible targets produce a conflict and no save. Accept applies the displayed values once and increments versions. Reject preserves the Trip. A changed input creates a new proposal; it does not rewrite the earlier receipt.

## Source actions fail closed

```text
TravelSourceAction =
  exactSharedURL(URL)
  | validatedGenericEntry(provider, URL, evidenceVersion, reviewDueAt)
  | copyProviderAndConfirmation
  | none
```

An exact URL must arrive in the selected payload and pass HTTPS validation. A generic entry must come from the version-controlled catalog with current physical evidence. Confirmation, flight number, email address, and provider label never construct a URL or app scheme.

Directions and Call are separate reviewed handoffs. They use the exact lodging address or phone shown immediately before handoff. They are not provider capabilities and do not report success after leaving Minder.

## Attention applies to exact segment identity

Trip membership does not imply priority. Each segment participates in the accepted `ActivityAttention` choices under its UUID.

```text
TripSegment UUID
  -> Priority       -> eligible for ordinary Today, widget, and accepted local cues
  -> Informational  -> visible in Informational; never leads a cue
  -> Hidden today   -> visible in reversible Hidden today; never leads a cue
```

The implementation must reuse one presentation rule across imported occurrences, Minder activities, and Trip segments. A Trip-wide toggle is out of scope. Restoring or undoing one segment cannot change another segment, its Trip, Calendar, or provider data.

## Deterministic and model boundaries

Deterministic code owns identity, timezone resolution, ordering, dedupe, comparison, validation, authority, attention, expiry, migration, and source actions. These rules must pass without a model.

An on-device model may organize bounded text for one exact target after explicit preflight. Its output is a typed proposal with evidence and uncertainty. It cannot select a Trip, resolve a timezone, declare a duplicate, choose attention, save, call, navigate, notify, or change Calendar. The unavailable state is supported.

Hosted AI and the cloud event gateway remain outside this proposal. The proposed cloud boundary is defined in [ADR-0010](0010-cloud-event-gateway-architecture.md). The link resolves, but ADR-0010 is not accepted authority. No local contract depends on it.

## Migration and failure behavior

The first migration is additive. Existing `MinderActivity`, imported overlays, attention, widget snapshots, and Share commands remain readable. The migration creates empty Trip tables; it does not convert existing activities automatically.

A person may later choose **Add to Trip** for an existing reviewed activity. That is a visible copy proposal. It does not delete or relabel the activity.

Persistence uses one transaction for Trip, segments, provenance, and an accepted update. On failure, the earlier snapshot remains. A failed or interrupted save must not leave an ordered ID without its segment or a segment without its Trip.

## Consequences and stop conditions

This adds domain types and a Today case, but keeps authority visible. It also creates more migration and accessibility work than embedded fields.

Stop implementation when any of these is true:

- manual paste lacks physical acceptance on the exact current build when calling the Travel Week loop accepted;
- an input needs a guessed timezone or target;
- an update can overwrite without an explicit comparison;
- Today or attention requires title matching;
- a migration can destroy an existing activity or overlay;
- a source action requires a derived reservation link;
- Ask Minder needs network, broad search, background work, or mutation authority;
- a suggestion can appear before opt-in or reappear with unchanged evidence.

## Non-authorization

Status **Proposed** means this ADR authorizes no Swift changes, provider connection, install, signing, archive, upload, Calendar write, hosted model, cloud service, notification, or release work. It also does not authorize the proposed `Trip`, `TripSegment`, or migration contracts as code.

Separate implementation authorization may create local source seams, but no Travel Week slice is accepted until the physical manual-paste receipt exists. This ADR does not grant that authorization.
