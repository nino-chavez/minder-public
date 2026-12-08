---
adr: 0010
status: Proposed
date: 2026-08-24
serves: [caregiver/JOB-1, caregiver/JOB-2, parent-planner/JOB-1]
---

# ADR-0010 — Gate a hybrid cloud event gateway behind direct-intake evidence

## Recommendation

Keep Minder local by default. Do not add a backend, account, provider connection, forwarding address, hosted model, or external action now.

This ADR remains **Proposed**. It describes a candidate boundary only. It grants no implementation, provider, credential, deployment, notification, external-action, or Calendar authority.

If field evidence later proves that people repeatedly miss time-sensitive information because Share intake is insufficient, build one Minder-owned ingress behind a small cloud event gateway. Add user-owned Shortcuts, Zapier, or n8n only as optional adapters to that same gateway. They must never become the normal setup path or a second mutation authority.

The destination is a hybrid gateway, not a generic automation platform:

```text
approved external signal
  -> authenticated receipt
  -> normalized inbound event
  -> dedupe + safety + consent checks
  -> proposal for one exact target, or unresolved review item
  -> review in Minder
  -> explicit save of Minder-owned data

never: inbound event -> Calendar write or silent external action
```

The accepted local boundary in [ADR-0008](0008-minder-assistant-boundary.md) still governs. The proposed local travel architecture is defined in [ADR-0009](0009-local-trip-and-assistance-architecture.md). Both links resolve. Neither Proposed ADR is accepted authority. Both must conform to the required [Minder assistant design](../docs/minder-assistant-design.md) contract.

## Proposed decision and evidence gate

The default decision at the gateway gate is **remain local**. Architecture completeness is not evidence that a service is needed.

Gateway work may begin only after the field study in the [proactive assistant roadmap](../docs/proactive-assistant-roadmap.md) demonstrates all of these conditions:

1. One repeated external signal materially changes what a person must do that day.
2. The existing Share and manual-entry paths do not solve the delay well enough.
3. A participant prefers a direct path after seeing its identity, consent, retention, deletion, and revocation boundary.
4. One forwarding or first-party provider route can meet the boundary below without broad mailbox access or silent mutation.
5. Nino accepts this ADR and a separate provider-specific ADR based on current primary-source verification.

If any condition fails, Minder stays local. The study records outcomes and source categories, not raw messages or a connector wish list. This design lets Nino decide whether Minder has earned a cloud boundary and lets future engineers implement only an accepted slice.

## Three systems remain viable until the field gate

| System | User experience | Minder must build or own | Buy, build, or partner | Main failure | Gate verdict |
| --- | --- | --- | --- | --- | --- |
| **A. First-party connector** | Connect one source in Minder. | Identity, consent, token vault, cursor/renewal, normalization, review, audit, deletion, revocation, operations. | Build the trust boundary; buy primitives; build or partner for one connector. | Continuing access arrives before value is proven. | Candidate when one provider dominates. |
| **B. Forwarding-first receiver** | Forward one message, then review in Minder. | Recipient/sender identity, mail safety, dedupe, extraction, acknowledgement, retention, abuse, review. | Buy transport/scanning; build receipt, proposal, review, and deletion policy. | A narrow feature becomes a mail-security service. | Candidate when deliberate forwarding solves the gap. |
| **C. Hybrid event gateway** | One ordinary ingress plus optional Shortcut, Zapier, or n8n adapters. | Selected ingress plus a versioned event contract, scoped credentials, replay protection, and support policy. | Build the boundary; partner for a catalog only after demand; support but do not operate user workflows. | Scope becomes a workflow platform. | Recommended destination after A or B earns a slice. |

No option wins today. A and B are competing first ingress packages. C is the shared shape after one of them is accepted, not a reason to build both.

### What Minder may buy, build, partner for, or support

| Responsibility | Direction | Reason |
| --- | --- | --- |
| Identity, review, provenance, consent, and save | **Build** | Minder's trust boundary. |
| Transport, secret storage, scanning, queueing, delivery | **Buy** after verification | Managed primitives do not own policy. |
| One provider connector | **Build or partner** after its ADR | Decide from current rules, demand, and support cost. |
| Broad connector catalog | **Partner** only after demand | Do not inherit a catalog business early. |
| User-owned automation | **Support** as optional ingress | The user owns triggers and credentials; Minder owns ingress. |

## App and cloud responsibilities

The phone remains the only approval surface. The cloud may receive, normalize, propose, and notify. It may not approve or apply.

| Concern | Minder app owns | Proposed cloud owns | Forbidden shortcut |
| --- | --- | --- | --- |
| Identity | Sign-in, device session, recovery, sign-out | User principal, session validation, credential revocation | Equate provider/email/device identity with a Minder user. |
| Family membership | Show family/role; re-review changed membership | Versioned membership; authorize every family operation | Trust client family ID or stale role. |
| Consent | Show purpose, source, exact data, duration, revoke | Store and enforce scoped receipt | Infer consent from sign-in, delivery, or an earlier item. |
| Tokens and receipts | Device session and useful references only | Encrypt tokens/receipts; rotate and revoke | Put tokens or raw mail in sync, logs, analytics, or alerts. |
| Normalized event | Show source, freshness, unresolved state | Validate, version, dedupe, minimize | Treat provider payload as proposal or command. |
| Proposal | Show evidence, uncertainty, target, provenance | Prepare for new draft or exact selected target | Title-match or mark model output as fact. |
| Review and save | Correct, defer, discard, explicitly save | Persist proposal state and review receipt | Turn delivery, model completion, or tap into save. |
| Audit | Show relevant consent and outcome history | Append non-content security/lifecycle events | Log bodies, prompts, tokens, or proposed fields. |
| Notification | Opt-in, quiet hours, preview, deep link | Check current evidence; request delivery | Alert from stale, unresolved, or unreviewed data. |
| Retention/deletion | Request and show honest state | Enforce expiry, deletion, accepted holds, completion proof | Equate local disappearance with remote deletion. |
| Incident access | Explain incident and recovery | Break-glass role, reason, approval, time limit, audit | Routine raw-content support access. |
| Revocation | Disconnect and clear local state | Stop ingest/renewal/retry; revoke token; delete as accepted | Leave subscriptions or queued work active. |

## Shared event, proposal, and audit contracts

Provider-neutral logical contracts; they become code only after acceptance and threat-model review.

```text
NormalizedInboundEvent {
  eventID, contractVersion, ownerUserID, familyID?, membershipVersion?,
  sourceKind, connectionID, sourceEventID, sourceVersion?,
  occurredAt, receivedAt, freshnessState,
  idempotencyKey, payloadDigest, allowedDataClass,
  normalizedFields, sourceReference?, consentReceiptID,
  state: received | duplicate | rejected | ready | unresolved | expired
}

Proposal {
  proposalID, eventID, contractVersion,
  target: newDraft | exactTargetIdentity,
  fields: [{ name, typedValue?, evidenceReference[], uncertainty, reason }],
  provenance, createdAt, expiresAt,
  state: readyForReview | unresolved | unsupported | expired | failed
}

ReviewReceipt {
  reviewID, proposalID, reviewerUserID, membershipVersion?,
  decision: saved | deferred | discarded,
  reviewedFieldDigest, reviewedAt, mutationReceiptID?
}
```

`normalizedFields` is an allow-list, not provider payload. `sourceReference` is opaque or an exact user-supplied HTTPS link, never a synthesized URL. Raw content is absent by default.

Audit events such as `consent.granted`, `proposal.reviewed`, `source.revoked`, and `deletion.completed` contain actor, target, time, version, outcome, and non-content reason. They exclude messages, prompts, fields, access codes, tokens, and attachments.

### Retention classes need accepted values, not promises

| Class | Proposed direction | Required deletion triggers |
| --- | --- | --- |
| Provider credential | Active connection and required recovery only. | Disconnect, scope change, deletion, compromise, rejection. |
| Raw body/attachment | Transient only when accepted ingress requires it. | Completion, rejection, timeout, deletion, hold expiry. |
| Receipt/dedupe key | Accepted replay/support window. | Window, account, or connection deletion. |
| Event/proposal | Through review/recovery, then minimize. | Completion window, expiry, revoke, deletion. |
| Audit event | Non-content explanation window. | Audit expiry or deletion, subject to accepted hold. |
| Operational log | Short-lived, non-content, restricted. | Log expiry and applicable deletion. |

The future **Minder cloud data lifecycle and incident access ADR** is the one global owner for exact retention periods, deletion service-level commitments, backup behavior, export behavior, deletion failure copy, and incident-access controls. Every route-specific provider ADR specializes that decision for its transport or subprocessor and may not weaken it. Until the global ADR is Accepted, UI promises no period or remote result and no cloud implementation package may begin.

## Provider connection models require fresh primary-source verification

No provider behavior below is accepted as remembered fact. The provider-specific ADR must open and cite current primary documentation, record its check date and applicable account tier, and test the chosen path against a real non-production account.

### Gmail candidate model

```text
explicit connection + accepted scope
  -> establish provider notification/watch state
  -> receive a minimal change signal
  -> authenticate delivery
  -> fetch changes from the stored provider cursor
  -> advance cursor only after durable normalization
  -> renew before provider expiry
  -> reconcile gap, reset, duplicate, and out-of-order cases
```

The accepting ADR must verify the current authorization scopes, restricted-data obligations, notification transport, watch expiry and renewal, history/cursor semantics, backfill limits, push authentication, retry behavior, rate limits, token refresh/revocation, deletion expectations, and test-account rules. A notification alone is never the complete event.

### Outlook candidate model

```text
explicit connection + accepted scope
  -> create a bounded subscription
  -> validate notification authenticity and client binding
  -> retrieve the changed resource through the accepted cursor/delta path
  -> renew before expiry
  -> reconcile missed, duplicate, lifecycle, and out-of-order signals
```

The accepting ADR must verify current Microsoft Graph scopes, subscription resource support, maximum lifetime and renewal behavior, notification validation, client-state or equivalent binding, lifecycle notifications, delta/cursor rules, rich-notification data handling, retry policy, rate limits, token refresh/revocation, deletion expectations, and tenant restrictions. A subscription callback alone is never the complete event.

### Forwarding candidate model

```text
provider delivery
  -> recipient + sender authorization
  -> durable non-content receipt
  -> dedupe(provider receipt, RFC Message-ID, bounded payload digest)
  -> size/type/malware policy
  -> transient bounded extraction
  -> normalized event or generic failure
  -> generic acknowledgement
```

The [email forwarding contract](../docs/minder-email-forwarding-contract.md) owns this route. Its provider ADR must verify the current inbound authenticity mechanism, retry contract, receipt identifiers, maximum sizes, attachment handling, bounce/acknowledgement support, regional routing, abuse controls, deletion, logs, and provider incident path.

## Hosted generative AI remains a per-item subprocessor gate

A provider or model is not selected. Hosted analysis requires local/on-device insufficiency and an explicit choice for that item. Every request passes two gates:

1. **Deployment gate:** an accepted hosted-AI ADR names provider, model, contracting party, processing region, cross-region path, retention, deletion, logging, human review, training use, allowed/prohibited data classes, authentication, entitlement, cost limit, and outage behavior.
2. **Per-item preflight:** the app shows the exact target, task, included excerpts or fields, excluded classes that matter, provider and region as accepted, retention/training statement, cost or allowance effect, and the editable-proposal outcome. Changing target, task, or content requires a new consent.

Before sending, the cloud verifies entitlement and matching consent. It validates response structure, evidence, target, size, and safety. The model receives no tools.

The [hosted AI consent and proposal contract](../docs/minder-ai-consent-proposal-contract.md) owns the preflight and response boundary.

## Optional user-owned automation ingress

Minder requires no automation account. A local App Intent or Shortcut uses local review and no cloud ingress.

A cloud automation adapter may submit only a proposal event:

```text
POST /v1/ingress/proposals
Headers: contract version, connection ID, idempotency key,
         sent-at, nonce, body digest, request signature
Body: {
  sourceLabel, occurredAt, eventType,
  targetToken?: opaque token minted by Minder after explicit user selection,
  fields: bounded allow-listed values,
  sourceReference?: exact user-supplied HTTPS URL
}
```

An external workflow cannot assert a raw Minder activity, occurrence, draft, Trip, or family identifier. It either omits `targetToken`, which creates an unresolved proposal and requires target selection in Minder, or sends a scoped opaque token that Minder minted after the person selected the target in the app.

The token binds the selected target to the connection, owner, family and membership version when applicable, allowed event and field scope, issue time, expiry, and revocation state. The gateway validates every binding before proposal creation and again before save. A missing target stays unresolved until the person selects one. An invalid, expired, revoked, out-of-scope, wrong-connection, or unverifiable token degrades to unresolved. It cannot select a target or save.

Each connection has an owner, allowed events/fields, rate and size limits, expiry, and revoke control. The ingress-security decision chooses and tests signing; the proposed baseline is per-connection HMAC over method, path, version, timestamp, nonce, idempotency key, and body digest. Reject unknown versions, bad signatures, expired timestamps, used nonces, replays, changed-body collisions, unsupported/oversize input, and revoked connections before proposal creation.

Unsigned Shortcuts use the local App Intent path. Zapier and n8n remain user-operated; Minder supplies schemas and reason codes, not workflow debugging, credential storage, delivery guarantees, or execution.

## Notifications and bounded external actions

An assistant notification delivers an already permitted suggestion. Its accepted ADR requires:

- per-type opt-in, quiet hours, preview privacy, delivery fallback, and revoke control;
- exact proposal or activity identity and a deep link to review;
- current evidence, defined expiry, and suppression after dismissal or unchanged evidence;
- generic copy when a locked-screen preview could expose sensitive data;
- cancellation when the source is revoked, target disappears, proposal expires, or evidence changes; and
- separate receipts for requested, accepted by delivery service, displayed when observable, opened, expired, and canceled.

A provider success is not display or usefulness evidence. A tap cannot save.

An external action needs its own ADR. Confirmation names account, target, effect, sent data, irreversibility, authorization freshness, expiry, and fallback. It creates a one-use idempotent intent and result receipt; ambiguous provider responses stay ambiguous. Early actions may prepare a draft or open an exact handoff. Sending, changing, canceling, paying, checking in, unlocking, and Calendar writes remain outside this design.

## Implementation packages remain blocked by named decisions

The **Minder cloud data lifecycle and incident access ADR** is Package 0 and a prerequisite for every later cloud package. It owns the global periods, service levels, backups, exports, deletion states, and incident access. Forwarding, mailbox, automation, hosted-AI, notification, and external-action ADRs only specialize it.

| Package | Scope after acceptance | Required accepted decisions and field evidence | Exit evidence |
| --- | --- | --- | --- |
| **Local baseline — not a cloud package** | Share, manual paste, local proposals, local Trip/assistance, and explicit review. | ADR-0008; proposed ADR-0009 must first be Accepted for Trip work; Travel Week phone evidence. | Named build/device behavior and participant usefulness. No cloud asset. |
| **0. Global lifecycle authority** | One accepted owner for retention, deletion, backups, export, failure states, and incident access. No network or credentials. | ADR-0010 accepted; field gate satisfied; **Minder cloud data lifecycle and incident access ADR** accepted. | Exact values, precedence rules, deletion-state fixtures, backup/export behavior, and incident-access controls. |
| **1. Contract fixtures** | Provider-neutral event, proposal, consent, audit, target-token, and deletion fixtures only. No network or credentials. | Package 0 complete. | Schema validation, duplicate/out-of-order fixtures, token scope/expiry/revoke, unresolved target, review, and deletion-state tests. |
| **2A. Forwarding ingress** | One transport, authorized recipient/sender, bounded receipt and safety path. | Package 0 plus accepted **Forwarding provider ADR** based on current primary sources. | Non-production authorized/unauthorized, duplicate, malware/limit, outage, deletion, revoke, and phone review evidence. |
| **2B. First-party connection** | One Gmail or Outlook connection, minimal approved resource, cursor, renewal, and revocation. | Package 0 plus accepted **Mailbox provider and scope ADR** based on current primary sources. | Real non-production connect, change, gap, duplicate, expiry/renewal, revoke, deletion, outage, and phone review evidence. |
| **3. Automation ingress** | Versioned signed endpoint for user-owned workflows. | Package 0, one accepted ingress foundation, and accepted **Automation ingress security and support ADR**. | Signature, expiry, nonce, replay, collision, rate-limit, revoke, opaque target-token scope/expiry/revoke, unresolved fallback, reason-code, and review evidence. |
| **4. Hosted AI** | One consented structured proposal task. | Package 0 plus accepted **Hosted AI provider and data handling ADR** and [AI contract](../docs/minder-ai-consent-proposal-contract.md). | Network absence before consent; current provider terms; payload match; invalid-output handling; remote deletion inspection; phone review. |
| **5. Notifications** | One opt-in proposal-review alert. | Package 0 plus accepted **Assistant notification delivery ADR** and useful in-app suggestion evidence. | Quiet hours, privacy, stale cancellation, delivery-state separation, deep link, dismissal, revoke, accessibility, and phone evidence. |
| **6. External action** | One narrow, reversible or explicitly irreversible confirmed action. | Package 0 plus accepted **External action authority ADR**. Calendar writes remain prohibited by ADR-0002 unless a separate later Accepted ADR reverses that boundary. | Effect preview, fresh authorization, one-use confirmation, idempotency, ambiguous result, recovery, audit, and physical acceptance. |

Packages 2A and 2B compete; neither is automatically next. Package 3 does not precede a working identity, consent, audit, and deletion foundation.

## Stop conditions

Until the named gates are accepted:

- no mailbox access, OAuth grant, provider connection, forwarding receiver, address, or retained mail;
- no backend, cloud database, account system, shared server state, SDK, provider account, credential, secret, token, or subscription;
- no hosted-model call, prompt archive, remote training claim, or AI entitlement;
- no generic webhook, unsigned automation endpoint, workflow runtime, Zapier/n8n account requirement, or Shortcut downgrade of ingress security;
- no raw internal target accepted from an external workflow, and no save from an absent, invalid, expired, revoked, out-of-scope, or unverifiable target token;
- no assistant-triggered push notification or background correctness dependency;
- no archive, upload, install, TestFlight, or cloud deployment action;
- no third-party send, change, cancellation, payment, check-in, unlock, or other external mutation;
- no Calendar write, title matching, or assistant mutation tool;
- no proposal save without exact target, visible provenance and uncertainty, editable review, and explicit confirmation; and
- no privacy promise that outruns inspected retention, deletion, access, incident, and provider evidence.

Failure to verify a current provider obligation, implement revocation, inspect deletion, or preserve the review boundary stops that package. It does not authorize a broader provider or custom workaround.

## Non-authorization

Status **Proposed** means this ADR authorizes no backend, account, provider, credential, secret, schema, endpoint, workflow, hosted model, notification, external action, Calendar write, deployment, install, signing, archive, upload, TestFlight action, or release work. Acceptance of this ADR later would approve the boundary only. Each package still requires its named decisions, field gate, and separate implementation authorization.

## Revisit condition

Accept, revise, or reject this ADR only after the named direct-intake field gate. Revisit any accepted cloud path when Share solves the need, support cost exceeds the observed benefit, provider obligations materially change, deletion cannot be demonstrated, or a participant no longer prefers continuing access.
