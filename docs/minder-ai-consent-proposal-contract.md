# Minder optional hosted AI consent and proposal contract

Status: Proposed contract. It does not authorize implementation.

This contract specializes the proposed [cloud event gateway ADR](../decisions/0010-cloud-event-gateway-architecture.md) for one hosted analysis request. The accepted local assistant boundary remains [ADR-0008](../decisions/0008-minder-assistant-boundary.md). The proposed local Travel Week design is [ADR-0009](../decisions/0009-local-trip-and-assistance-architecture.md). Both links resolve; both ADR-0009 and ADR-0010 remain Proposed and grant no implementation authority.

## Recommendation

Keep deterministic local and eligible on-device processing first. Do not select a hosted model. If one bounded item remains insufficient, Minder may offer one explicit analysis after deployment and per-item gates. Its untrusted structured result returns to editable review and cannot mutate anything.

Hosted AI is an optional subprocessor, not a prerequisite for any ingress, notification, automation, or Trip.

## User job and authority

The person chooses what leaves the device for one selected item or exact opened target, corrects the proposal, and decides whether to save.

```text
exact visible target + bounded task
  -> local extraction first
  -> deployment gate
  -> per-item preflight and explicit consent
  -> entitlement check
  -> minimum hosted request
  -> validated structured proposal
  -> editable review
  -> explicit save of reviewed Minder-owned values

never: model response -> save, notification, Calendar, mail, or external action
```

The model receives no tools: no search, fetch, retrieval, target selection, message, alert, or provider action.

## Three processing choices

| Choice | Boundary | Current verdict |
| --- | --- | --- |
| Local deterministic | Bounded parsing, extraction, validation, and review on device | Default and accepted baseline |
| Eligible on-device model | Explicit local request with the same exact-target, validation, and review rules | Local candidate; physical availability and inference remain separate evidence |
| Consented hosted proposal | Minimum disclosed fields for one target and one task, behind provider and per-item gates | Proposed only after local insufficiency is observed |

Broad chat, background analysis, mailbox/calendar search, prompt archives, and cross-activity memory are excluded.

## Two gates must pass for every hosted request

### Deployment gate

The global **Minder cloud data lifecycle and incident access ADR** first owns retention periods, deletion service levels, backups, export, failure states, and incident access. The route-specific **Hosted AI provider and data handling ADR** specializes that decision and verifies from current primary sources:

- provider/model and canonical structured request/response;
- authentication, backend need, regions, and cross-region transfer;
- retention, deletion, logs, human/abuse review, backups, training/product-improvement use, and opt-out;
- subprocessors and allowed/prohibited data, including minors, access codes, and health details;
- user/family authorization, rate/cost limits, entitlement, and limit behavior; and
- outage, retirement, refusal, remote deletion, and incidents.

Record verification date, account tier, region, and test account. Marketing, a response, contract prose, or memory is insufficient. If a setting cannot be inspected or enforced, stay off.

### Per-item preflight

Preflight appears immediately before the request. View, navigation, retry, relaunch, refresh, or alert tap never sends.

It shows:

- action, exact target/source/date, and one bounded task;
- each included excerpt/field with remove control;
- material exclusions and any removal that prevents analysis;
- accepted provider/model, region, retention, training, and entitlement/limit effect; and
- editable-suggestion and unsaved status.

Consent names the send outcome. Cancel, Back, decline, or missing required input stays local. Target, task, content, provider, region, or policy change requires new consent.

## Request and consent receipt

Build the request locally from visible data. Exclude unrelated activities, calendars, tokens, device/location metadata, original files, raw attachments/email, and undisclosed context. Never fetch a selected link automatically.

```text
HostedAnalysisConsentReceipt {
  receiptID, contractVersion, requestID, ownerUserID,
  target: ExactTargetIdentity, task,
  includedFieldNames, excludedFieldNames,
  includedContentFingerprint,
  providerPolicyVersion, region, entitlementDecision,
  decision: consented | declined | cancelled,
  consentedAt?, requestState: notSent | sent | responseReceived | failed
}
```

The fingerprint binds consent/retry; it is not content. Decline/cancel retains only minimum explanatory local state and no sendable payload.

Before sending, verify session, membership, provider policy, data class, consent fingerprint, entitlement, size, and target. Failure returns to local review.

## Structured proposal and exact target

Validate against ADR-0010 `Proposal`. Free text is display-only. Every value needs bounded request evidence or is `unsupported`; ambiguity, missing, refusal, and failure are valid.

The target is immutable after request creation:

```text
ExactTargetIdentity {
  kind: intakeEnvelope | importedOccurrence | minderActivity | uncommittedDraft,
  intakeEnvelopeID?, calendarIdentifier?, sourceEventIdentifier?,
  originalOccurrenceStart?, minderActivityID?, draftID?
}
```

Imported occurrences require calendar ID, source event ID, and original start; Minder activities require UUID. Verify before review/save. Missing/moved targets stay unavailable; never title-match or regenerate on save.

## Review, save, and retry

Use the existing review surface. Show target, provenance, sent-data boundary, evidence, uncertainty, and unchanged Calendar authority.

**Save** applies reviewed values to the exact target. **Review later** stores pending local identity/provenance without altering an activity. Discard deletes uncommitted state.

Retry reuses an ID only when target, task, policy, region, fingerprint, and entitlement are unchanged. Otherwise re-consent. No background/relaunch retry. Block and expire stale-target responses.

Provider acceptance, generation, valid JSON, review, and save are separate states.

## Retention, deletion, and incident access

The provider ADR sets retention/deletion for payload, provider logs, response, receipt, proposal, operations, backups, and audit. Direction: no prompt archive/training, minimum provider retention, short-lived response, proposal through review/recovery.

Local deletion cannot claim provider deletion. Remote state is `requested`, `complete`, `failed`, or `not supported under accepted terms`.

Support sees IDs/reasons only. Content access requires accepted break-glass actor, reason, approval, time limit, audit, and review.

## Acceptance package after the ADRs

Implementation requires accepted ADR-0010, the accepted **Minder cloud data lifecycle and incident access ADR**, the accepted **Hosted AI provider and data handling ADR**, evidence of local insufficiency, and one named task/data class.

Evidence covers no pre-consent network, payload/preflight equality, removal/decline, provider policy copy, entitlement, invalid/oversize/ambiguous/refused/stale/offline/timeout/duplicate/late responses, retry, deletion, and no background resend. The exact phone build covers consent, correction, defer/discard/save, relaunch, result, and unchanged Calendar/unrelated data.

Source tests, provider test-account behavior, simulator build, phone installation, phone behavior, delivery state, and participant acceptance remain separate receipts.

## Stop conditions

Until the required ADRs are accepted: no provider or model selection, account, credential, SDK, backend endpoint, network request, prompt archive, remote log, entitlement purchase, background task, or shared server state.

Stop if current primary-source terms cannot be verified, region cannot be enforced, training use cannot meet the accepted policy, deletion cannot be represented honestly, the preflight differs from the payload, entitlement is stale, response evidence is missing, or the exact target changed.

No hosted path may notify, save, send, call a tool, change another record, or write Calendar. Local manual review remains available when hosted analysis is unavailable or rejected.
