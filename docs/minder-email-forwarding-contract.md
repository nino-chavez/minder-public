# Minder direct email forwarding contract

Status: Proposed design prerequisite. It does not authorize implementation.

This contract specializes the proposed [cloud event gateway ADR](../decisions/0010-cloud-event-gateway-architecture.md) for one user-directed forwarding route. The accepted local boundary remains [ADR-0008](../decisions/0008-minder-assistant-boundary.md). The proposed local Travel Week design is [ADR-0009](../decisions/0009-local-trip-and-assistance-architecture.md). Both links resolve; both ADR-0009 and ADR-0010 remain Proposed and grant no implementation authority.

## Recommendation

Keep iOS Share and manual entry now. Evaluate forwarding only if evidence shows a repeated, time-sensitive email gap and participants prefer the direct route after seeing its identity and retention boundary. It competes with one first-party connector; if the gate fails, remain local.

No forwarding address, receiver, provider, backend, account, credential, raw-mail store, or acknowledgement sender may be created from this contract.

## User job and authority

The person forwards one useful message, receives a content-free status, corrects the proposal, and decides whether to save.

```text
deliberate forward
  -> authorized non-content receipt
  -> safe bounded extraction
  -> proposal or generic failure
  -> review in Minder
  -> explicit save of Minder-owned values

never: forward -> activity, Calendar change, or provider action
```

Calendar remains read-only. Receipt, processing, proposal, phone delivery, and save are separate states. A message cannot title-match; review selects a new draft or exact identity.

## Forwarding and mailbox connection are different grants

| Route | User grant | Service obligation | Current verdict |
| --- | --- | --- | --- |
| Mail Share | One selected bounded item on the phone | Local extraction and in-sheet review | Current default |
| Forwarding receiver | One message intentionally sent to a Minder recipient | Recipient/sender identity, mail safety, receipt, retention, abuse, review, and deletion | Proposed candidate after field evidence |
| Mailbox connection | Continuing approved access to a provider resource | OAuth scope, tokens, change notifications, cursor/backfill, renewal, revocation, deletion, and provider operations | Separate competing candidate; not authorized here |

A forwarding pilot does not authorize later inbox access. A mailbox connection does not reuse forwarding consent.

## Enrollment, identity, and revocation

The global **Minder cloud data lifecycle and incident access ADR** owns retention periods, deletion service levels, backups, export, failure states, and incident access. A route-specific **Forwarding provider ADR** chooses transport, account, membership, and forwarding-specific rules. It may specialize but not weaken the global decision. Enrollment binds one recipient to one user and optional versioned family membership. The app shows permitted senders, status, purpose, retention, and revoke.

Authorize sender before processing. A display name, `From` header, recipient, or matching email string is insufficient alone. Define authentication evidence, aliases/forwarding, membership changes, recovery, recipient rotation, disablement, and abuse.

Revocation stops processing, disables/rotates the recipient, invalidates queued work, cancels retries/alerts, and starts deletion. Revocation and deletion remain separate states.

## Inbound envelope

The receiver creates a durable non-content receipt before extraction. These are logical contract fields, not an approved database schema:

```text
ForwardingEnvelope {
  receiptID, contractVersion, ownerUserID, familyID?, membershipVersion?,
  recipientID, senderAuthorizationState,
  providerReceiptID, rfcMessageID?, boundedPayloadDigest,
  receivedAt, attachmentManifest,
  state: received | duplicate | unauthorized | rejected | ready | failed | expired
}

AttachmentManifestItem {
  declaredName?, declaredMediaType?, byteCount, disposition,
  safetyState: pending | accepted | rejected | unsupported
}
```

Subject, body, extracted values, attachment names, addresses, and codes stay out of logs and acknowledgements. Create `NormalizedInboundEvent` only after authorization and safety.

## Dedupe, retry, and ordering

Providers may redeliver; people may forward twice. Verify current receipt and retry semantics from primary documentation.

Proposed precedence is:

1. stable provider receipt ID for transport redelivery;
2. normalized RFC `Message-ID` when present;
3. bounded payload digest within an accepted dedupe window; and
4. an explicit collision state when the same key arrives with a different digest.

Duplicates return the same generic outcome and create no event, proposal, acknowledgement, or alert. Record missing identifiers; never invent them. Out-of-order updates stay separate proposals.

Retries stop at an accepted time. Indeterminate receipts show failed/unresolved with Share/manual recovery; no hidden indefinite queue.

## Content safety and extraction

The provider ADR sets message, attachment, and extracted-text limits; allowed types; archive/encryption behavior; malware/quarantine and link-fetch policy; and deletion timing.

Processing order is fixed:

```text
recipient + sender authorization
  -> size and count limits
  -> declared and detected type checks
  -> malware/dangerous-content check
  -> transient bounded extraction
  -> normalized event with uncertainty
```

Unsafe, unreadable, encrypted, over-limit, ambiguous, or unsupported material fails generically. Do not partly save, fetch, or upload it. Mail receipt is not AI consent.

## Retention, deletion, access, and incidents

Raw body, headers, attachments, extracted text, envelope, event, proposal, audit, quarantine, and logs are separate classes. The ADR sets retention, deletion trigger, backup, failure, and incident hold for each.

Process raw content transiently; retain none after event or terminal failure. Receipts last through replay; proposals through review/recovery; logs are short-lived and non-content.

Support sees status and non-content reasons. Any accepted raw-content access needs break-glass role, reason, approval, time limit, audit, and review. Claim deletion only after server and backup completion.

## Acknowledgements reveal no content or account state

Acknowledgements may say only that the item was received, duplicated, rejected, or temporarily unavailable and point to the app or Share/manual entry. They must not repeat subject, body, attachment name, extracted value, proposal target, account membership, or whether an activity exists.

A sender-authorization or abuse failure may suppress acknowledgement when a reply would disclose a valid recipient or amplify abuse. That behavior belongs in the provider ADR.

## Provider obligations remain unverified decisions

The accepting ADR must use current primary provider documentation and a non-production account to verify:

- inbound authenticity and delivery-signature validation;
- stable receipt identity, retry timing, ordering, and terminal delivery behavior;
- message and attachment limits, MIME handling, scanning integration, and quarantine support;
- regional receipt, processing, logging, backup, and deletion behavior;
- bounce and acknowledgement mechanisms and abuse controls;
- rate limits, outage reporting, recovery, and operator incident access; and
- account tier, contractual data use, subprocessors, and support obligations.

These are questions to answer, not remembered provider facts. Failure to verify any load-bearing obligation stops the implementation slice.

## Acceptance package after the ADRs

Implementation requires accepted ADR-0010, the accepted **Minder cloud data lifecycle and incident access ADR**, an accepted **Forwarding provider ADR**, and the field gate. Start with one non-production route, not a public address or broad parser.

Evidence covers authorization, revoke/rotate, duplicate/missing/collision IDs, unsafe/unsupported/over-limit input, outage/terminal retry, deletion, and incident access. The exact phone build covers forward, review, correction, discard/defer/save, relaunch, and unchanged Calendar.

Provider delivery, server tests, simulator tests, phone installation, phone behavior, and participant acceptance remain separate receipts.

## Stop conditions

Stop before any implementation if the field study does not prove a direct-email gap, the participant does not prefer forwarding, sender identity is ambiguous, raw-content deletion cannot be inspected, abuse handling is undefined, or current provider obligations cannot be verified.

Until the required ADRs are accepted: no address, domain, provider account, credential, receiver, transport, mailbox, OAuth, raw email, attachment retention, backend, database, acknowledgement sender, cloud parser, or phone notification. No path may create or change Minder data without editable review and explicit save, and no path may write Calendar.
