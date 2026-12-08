---
adr: 0011
status: Proposed
date: 2026-08-25
serves: [everyday-planner/JOB-1, caregiver/JOB-1, parent-planner/JOB-1]
---

# ADR-0011 — Separate personal sync from household collaboration

## Recommendation

When Minder has earned cross-device work through its mixed-day phone evidence, add a new Apple-managed **personal sync** store for one person’s own devices. Do not enable CloudKit blindly on the existing local store. Do not ship household collaboration in that same slice.

Household collaboration remains a separate, opt-in shared space. It requires explicit CloudKit invitation and acceptance, per-person view/edit share permission, visibility into shared changes, revocation, export/deletion behavior, conflict handling, and a non-content audit trail. Differently protected data requires separate projections or remains private.

Do not add a Minder account or service now. Reconsider the hybrid service only if an accepted later need cannot meet this Apple-first contract.

## Why

Nino’s two MacBooks, iPhone, and iPad make same-person continuity a credible future job. Harper has her own device set, so the same rationale applies independently to her. Their separate Apple Accounts, privacy, ownership, consent, and conflict needs make a “single household sync” shortcut unsafe.

The current application is local SwiftData with iOS App Group handoff. It does not yet have the schema, identity, shared-state, migration, recovery, or physical two-device proof required for a sync launch. [The detailed decision handoff](../docs/multi-device-sync-and-adaptive-layout.md) records the alternatives, data matrix, layout direction, phased evidence, sources, and falsifiers.

## Decision boundaries

```text
personal SwiftData/Core Data + CloudKit private database
  -> that person’s Apple Account devices only

explicit CloudKit shared space
  -> separately invited household participants only

App Group / local notification / credentials / raw sources
  -> one device only
```

This ADR accepts no implementation, CloudKit container, entitlement, account, service, provider, notification, Calendar, or distribution action. It makes the architecture direction explicit so those later changes must meet the documented evidence gates.

## Consequences

- The first sync implementation is smaller and does not force a second automation account.
- Household features take longer because they require a real consent and recovery surface, not a shared flag.
- A future service can be judged against a clear Apple-first baseline instead of being assumed necessary.
- iPad receives a job-led adaptive layout study; a Mac app remains a falsifiable decision, not an assumption.

## Falsifiers and stops

Reject or revisit this ADR if iCloud is unacceptable for the pilot, a compatibility spike cannot preserve source authority and migration safety, the mixed-day pilot does not establish the cross-device job, or household needs exceed the Apple shared-space contract.

Calendar stays read-only. There are no silent shared mutations, no blanket end-to-end-encryption claim, no sync launch without recovery/export/deletion testing, and no household sharing without per-person consent and revocation proof.
