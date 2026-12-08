---
adr: 0012
status: Proposed
date: 2026-08-28
serves: [parent-planner/JOB-1, caregiver/JOB-1]
---

# ADR-0012 — Authenticated shared approval service

## Recommendation

Do not build FP-10 in local Minder v1. When evidence establishes that a parent must approve another person's proposed change across separate accounts, use a small authenticated service with server-enforced membership and an immutable proposal ledger. Supabase Auth, Postgres, and row-level security (RLS) are the recommended implementation candidate, subject to the authorizations in the [implementation plan](../docs/shared-approval-implementation-plan.md).

The service is for proposals and approvals only. It does not become the family calendar, a mailbox, an AI gateway, or a general sync service. [ADR-0002](0002-calendar-authority-and-input-safety.md) remains in force: no Calendar write.

## Candidates considered

| Candidate | Developed shape | Verdict |
| --- | --- | --- |
| Apple CloudKit shared space | A source-safe shared projection with an Apple Account invitation, participant view/edit permission, and optimistic record saves. It is the right Apple-first baseline for later household sharing. | Reject for FP-10 when a server must authenticate a human role, enforce an approval transition, provide incident access, or support non-Apple participants. It remains the preferred personal-sync and simple household-sharing path in [ADR-0011](0011-separate-personal-sync-from-household-collaboration.md). |
| Supabase Auth + Postgres + RLS | Authenticated users; family and membership rows; a transaction or narrowly granted RPC locks the current version and appends an approval decision. RLS protects rows reached through the generated API. | Choose conditionally. It fits the required server-authorized transition without operating a custom identity/database stack. It must use per-operation grants and RLS, server-only privileged credentials, and database tests. |
| Custom identity and approval service | A bespoke API, identity store, membership engine, database, audit, deletion/export worker, and operations path. | Reject. It duplicates mature authentication and database authorization work without a demonstrated requirement that Supabase cannot meet. |

### Why not CloudKit

CloudKit is canonical for Apple-managed personal sync and explicit iCloud sharing, not a replacement for an authenticated service. It cannot by itself establish a product-owned parent role, incident-access process, or server-side approval decision for a person who is not defined by an Apple Account share. Choosing the service does not weaken the requirement to share only a minimal projection.

### Why not a custom service

A custom service would require Minder to own authentication, password/passkey recovery, authorization, database operations, audit access, abuse controls, and incident response. No FP-10 requirement needs that extra surface. Use it only if a recorded constraint rules out the selected hosted foundation.

## Authority model

```text
caregiver (authenticated member)
  -> creates immutable proposal against exact shared activity version
parent planner (authenticated owner or editor with approval authority)
  -> sees stored current/proposed values
  -> approves or declines exactly that proposal once
server transaction + membership check
  -> appends decision and, on approval, creates new current version
  -> never writes Calendar
```

The server derives the actor from the verified session, not a client-supplied user ID. A family owner manages membership. An editor may propose. An approval-capable editor is an explicit future role, not an inferred relationship. Membership at proposal and decision time is recorded. A removed member cannot read or act after revocation; revocation cannot retract exported, copied, or previously synced data.

## Scope

**First shared-approval release:** invited adult members; one family; source-safe Minder-owned activity projection; owner and editor roles; proposal, approve, decline, current-version conflict, retry-safe request keys, export/deletion requests, non-content audit, and a narrow break-glass process.

**Not in this release:** children as accounts, field-level permissions, Calendar write, raw Calendar payloads, raw Share input, mailbox access, provider OAuth, AI processing, push delivery guarantees, automatic approval, cross-family moves, delegated legal guardianship, billing, or retention-period promises.

## Falsifiers and stop conditions

Reconsider this decision if CloudKit's explicit shared projection meets the real approval job without a service; if a pilot does not show a recurring two-person approval need; if current provider terms cannot support the required identity, deletion, export, or incident contract; or if an implementation cannot deny every cross-family and revoked-member path in deterministic tests.

No implementation begins until Nino accepts this ADR, the lifecycle/incident decision, a provider project, and the security/deployment plan. A successful login or a passing migration is not user acceptance.

## Sources checked 2026-08-28

- [Apple: sharing CloudKit data with other iCloud users](https://developer.apple.com/documentation/cloudkit/sharing-cloudkit-data-with-other-icloud-users) and [shared records](https://developer.apple.com/documentation/cloudkit/shared-records) — Apple account–based sharing baseline.
- [Supabase Auth](https://supabase.com/docs/guides/auth) — authentication is distinct from authorization; Auth integrates with Postgres and RLS.
- [Supabase RLS](https://supabase.com/docs/guides/database/postgres/row-level-security) — grants and policies are separate controls; exposed tables need both and allow/deny tests.
- Internal reference: `(a path in the author's private workspace)` uses a publishable client with RLS; `(a path in the author's private workspace)` demonstrates a locked, actor-rederived approval transition; `(a path in the author's private workspace)` shows server-session handling.
