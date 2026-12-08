# Shared approval contract

This is the implementation contract for future FP-10, not an implementation or approval to operate a service. It satisfies [FP-10](product-requirements.md#fp-10--review-a-proposed-change-future-decision-gate) while preserving [ADR-0002](../decisions/0002-calendar-authority-and-input-safety.md), [ADR-0008](../decisions/0008-minder-assistant-boundary.md), [ADR-0010](../decisions/0010-cloud-event-gateway-architecture.md), and [ADR-0011](../decisions/0011-separate-personal-sync-from-household-collaboration.md).

## Actors and permissions

| Actor | May do | Must not do |
| --- | --- | --- |
| Owner | Create family, invite/remove members, export/delete request, propose, approve/decline | Approve a proposal after losing membership; write Calendar |
| Editor | Read the family projection, propose, withdraw own unresolved proposal | Manage membership; approve unless explicitly granted `approval_editor` later |
| Approval editor (post-v1 only) | Editor actions plus approve/decline | Infer authority from name, device, or Calendar sharing |
| Service operator | Execute an approved time-limited incident procedure | Browse content routinely or act as a family member |

The client sends no authoritative actor, owner, or family role. The server derives actor from the session and checks active membership for the family on every operation.

## Data and authority

An `ActivityCurrentVersion` contains a stable Minder activity ID, version number, source-safe reviewed fields, creator, and timestamp. It contains no EventKit identifier, raw Calendar fields, raw shared content, account token, attachment, or private local note. Calendar is read-only and never an approval target.

`Proposal` is immutable: proposal ID, family ID, activity ID, base-version ID/digest, typed patch, proposer, membership version, creation/expiry, and state. Approval applies its stored patch only after the server confirms that the base version is current. It never regenerates model output or title-matches a target.

`AuditEvent` is append-only and non-content: event ID, actor, family, target ID, timestamp, action, result, correlation ID, and reason code. It excludes field values, source text, tokens, and access codes.

## Membership lifecycle

```text
owner creates family -> invite issued -> invitee accepts authenticated invite
  -> active member
  -> owner removes | member leaves | account deletion starts
  -> revoked/left/deletion-pending member; server rejects new reads and mutations
```

Invites are single-use, expire, and identify only the invited family and role. Acceptance records both inviter and invitee. Do not disclose a family before authenticated acceptance. A person may leave; a sole owner must transfer ownership or delete the family. Recovery never silently gives a replacement account prior membership.

## Proposal state machine

```text
draft (client-only) -> submitted -> pending
pending -> approved -> applied-current-version
pending -> declined | withdrawn | expired | invalidated
approved -> immutable decision record
```

`submitted` is server-durable only after schema and membership validation. `approved` and the replacement current version occur in one transaction. `declined`, `withdrawn`, `expired`, and `invalidated` never change current data. A decision on a non-current base returns `VERSION_CONFLICT` with current version metadata; it does not merge silently. A client creates a new proposal after review.

## Retry, idempotency, and conflicts

Every mutation requires an `Idempotency-Key` scoped to actor, route, and request digest. The service stores the first completed result and returns it for an identical retry. Reuse with another digest returns `IDEMPOTENCY_KEY_REUSED`. Concurrent approval/decline locks the proposal and current version: only one terminal result wins. Network ambiguity is resolved by retrieving the proposal or retrying the same key, never by creating a second decision.

## Export, deletion, recovery, and incident access

Export is a user-requested snapshot of data the requester may read; it labels shared records, excludes raw transient input, and does not grant access to removed content. Delete requests enter `deletion_pending`; the UI states the actual status rather than inventing a deadline. Exact retention, backup, deletion completion, legal-hold, and operational-log values belong to a separately accepted lifecycle ADR.

Account recovery proves control of the selected authentication method but does not restore revoked membership. Owner recovery is a documented, dual-confirmed process; it does not rely on support guessing a relationship. Incident access is break-glass only: named incident, approved operator, minimum target, time limit, read/write scope, and non-content audit. Routine support has no raw-content access.

## Threat and failure cases

| Case | Required result |
| --- | --- |
| Forged family/actor/role in request | Ignore client assertion; derive identity and membership server-side; return `FORBIDDEN`. |
| Cross-family object ID | Return non-enumerating `NOT_FOUND` or `FORBIDDEN`; no data leak. |
| Revoked token or removed member | Reject after session/membership validation; invalidate local cache at next reconcile. |
| Duplicate or out-of-order request | Same stored idempotent result or explicit conflict; no duplicate current version. |
| Stale approval | `VERSION_CONFLICT`; show current and proposed values again. |
| Service outage | Preserve local draft; no offline approval claim; retry with same key. |
| Exported/screenshot copy after removal | State that future service access stops but copies already made cannot be erased. |
| Calendar record enters request | Reject schema; Calendar is never a service authority. |

## Acceptance contract

An implementation is acceptable only after two separately authenticated people can invite/accept, propose an exact dated Minder-owned activity change, compare stored current/proposed values, approve once, decline once, retry without duplication, resolve a stale version, remove/leave, export, request deletion, and observe non-content audit entries. Deterministic server authorization and transaction tests, native accessibility tests, physical devices, deployment, and human acceptance are distinct receipts.
