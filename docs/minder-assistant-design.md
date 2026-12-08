# Minder assistant design

The [Trusted Day intelligence release plan](ai-native-release-plan.md) applies this accepted review boundary to the next major release. It owns the trusted source projection, Day views, source status, commitment relationships, everyday planning, travel readiness, on-device understanding, system surfaces, parallel development, and market-validation program. This document remains the interaction and data-authority contract.

Status: The local assistant boundary is accepted. Manual travel paste and per-activity attention are implemented-open. American and United generic actions are implementation-only. No provider validation or release claim is implied.

## Goal

Define a safe path from an explicit share to an editable Minder proposal, then to narrowly scoped help inside an activity. The assistant reduces retyping; it is not the authority for a family’s schedule, details, or decisions.

The [proactive assistant roadmap](proactive-assistant-roadmap.md) stages the local path. Proposed [ADR-0009](../decisions/0009-local-trip-and-assistance-architecture.md) defines local Trip architecture. Proposed [ADR-0010](../decisions/0010-cloud-event-gateway-architecture.md) defines a separately gated cloud boundary. Both proposals must conform to this contract and grant no implementation authority.

This design extends the read-only Calendar and review-before-save boundary in [ADR-0002](../decisions/0002-calendar-authority-and-input-safety.md). The accepted assistant boundary and any changes to it belong in [ADR-0008](../decisions/0008-minder-assistant-boundary.md).

## Non-goals

- No silent activity or detail creation.
- No Calendar create, update, delete, move, series edit, or writeback.
- No passive access to Mail, Messages, files, or another app’s data.
- No provider, region, retention, training, family-authority, or pricing decision.
- No claim that Mail Share, hosted AI, or proactive suggestions have been physically validated.

## Staged design

### Stage 1 — Explicit Mail Share and optional per-item AI proposal

The first entry point remains the iOS Share sheet. A person selects content in Mail or another supported app and chooses **Add to Minder**. The extension accepts only content it can identify and bound: initially text, a link, one image or screenshot, or a supported readable document. It uses local, deterministic extraction first. It never fetches a shared URL merely because it was shared.

The review lives in the Share sheet. It shows the source type, extracted fields, and unknowns; the person can correct or remove each value. **Add to Minder** saves reviewed values only. **Review later in Minder** stores a durable draft command. Retry after interruption must import that exact command at most once.

When local extraction cannot make a useful proposal, the person may choose an optional AI analysis. Before any network request, Minder shows the minimum content proposed for sending, the requested output fields, and that the result is a suggestion. Consent is per item, not a general switch. Declining keeps the item local and leaves manual review available.

### Travel Week local slice — reviewed travel intake on this iPhone

**User job:** turn one selected travel confirmation into an editable Minder activity without retyping its key facts or granting Minder account access.

This is an immediate local slice within Stage 1. A person shares selected text, a link, a screenshot, or a readable confirmation from Gmail, Navan, United, American, Marriott, Hilton, or another app that exposes a supported Share representation. The current foundation extracts one flight or lodging segment into the existing editable Share and Review Later flow. It pre-fills one ordinary Minder activity; it does not yet group multiple shares into a Trip or place a travel-specific projection in Today.

The observed confirmation shape is the initial contract: flight route, local departure and arrival time, duration, carrier, flight number, confirmation, and booking action; hotel property, stay dates, check-in/out, address, phone, confirmation, directions, and call. Navan's ordered, timezone-correct itinerary is a supported presentation target, not an authorization to read Navan or keep a trip synchronized.

**Current safe scope:** deterministic extraction of one flight or lodging segment; editable Share, manual-paste, and host review; explicit one-activity save; and an exact shared HTTPS link only when the selected input supplied it. The code currently contains hard-coded generic American and United entry points. That is implemented behavior, not provider validation. The Travel Week phone run did not physically prove either action. Slice 0 stops until the fail-closed registry below is integrated and each generic action has current device evidence. Registry work in another branch is in flight, not part of this baseline. No generic link is generated for Gmail, Navan, Marriott, or Hilton.

**Next local increment:** one locally stored Trip; ordered flight and lodging segments; explicit re-share as an update proposal; local Today cues derived from reviewed times; directions and call from reviewed lodging data.

**Not in scope:** mailbox access, OAuth, account creation, provider connection, polling, live flight or stay status, Calendar writes, background updates, or any check-in, change, cancellation, digital-key, or payment action. Model or hosted AI interpretation is off by default and is not needed to use this slice.

**Source-action policy:** preserve an exact source URL only when the selected Share or explicit manual-paste input supplied it. A separately validated provider-entry URL may open a provider's general trip surface; it must never be synthesized from a confirmation code. When neither exists, show the provider and confirmation as information with a copy action, not a false return link. An unsafe or unsupported action is absent rather than disabled-looking.

When a source app offers no useful Share representation, the person may explicitly paste selected confirmation text into Minder. Manual paste follows the same local extraction, editable review, and explicit save boundary. It does not need a source URL. If the input supplied no exact source link, no exact-link action is expected. An absent action is acceptable; an inferred action is a stop.

### Travel-provider capability catalog — required Slice-0 repair

The provider catalog is a small, version-controlled registry, not a directory of guessed app schemes or reservation-link recipes. It gives code one answer to a narrow question: after reviewed travel facts are saved, may Minder offer an honest external action for this provider and this input representation? This contract exists, but the registry implementation is not integrated into the current baseline.

Each entry carries these required fields:

| Field | Meaning |
|---|---|
| `provider` | Stable provider/app name, such as `united` or `hilton` |
| `supportedInputs` | The observed representations the entry covers: `share`, `manualPaste`, and/or `sharedHTTPSURL` |
| `action` | Exactly one of `exactSharedURLOnly`, `fixedGenericEntry`, or `none` |
| `entryURL` | Required only for `fixedGenericEntry`; a fixed HTTPS URL, never a reservation-derived URL or app scheme |
| `fallback` | The honest non-link outcome: show provider and confirmation with Copy, or no external action |
| `owner` | The person/team accountable for rechecking the entry |
| `evidenceState` | `observed`, `implementedOnly`, `validated`, `expired`, or `unsupported` |
| `lastValidatedAt` and `reviewDueAt` | Dates used to prevent a stale action from continuing to ship |

`fixedGenericEntry` is allowed only after a person physically rechecks the fixed link and its stated fallback on a named iPhone. The check is about the action that actually opens, not merely a web page returning 200. A recheck failure, a missing owner, a missing date, or a passed `reviewDueAt` makes the entry non-actionable. Code then uses its fallback; it never guesses a replacement link.

#### Current catalog seed — evidence, not a claim of support

| Provider/app | Observed input representations | Candidate action | Evidence state now | Required fallback |
|---|---|---|---|---|
| Gmail | No safe Share action observed for Nino's live confirmation | `exactSharedURLOnly` | `observed` — no source action; never generate a reservation link | Show reviewed provider/confirmation with Copy; no return link |
| Navan | No safe Share action observed for Nino's live confirmation | `exactSharedURLOnly` | `observed` — no source action; never generate a reservation link | Show reviewed provider/confirmation with Copy; no return link |
| United | No safe Share action observed for Nino's live confirmation | Current code candidate: fixed general trip entry | `implementedOnly` — source tests cover the candidate, not a physical action | Exact shared HTTPS URL when present; otherwise Copy, until physically rechecked |
| American | No physical provider action captured in Travel Week | Current code candidate: fixed general trip entry | `implementedOnly` — source tests cover the candidate, not a physical action | Exact shared HTTPS URL when present; otherwise Copy, until physically rechecked |
| Marriott | No physical provider action captured in Travel Week | `none` | `unsupported` — never generate a reservation link | Show reviewed provider/confirmation with Copy; no return link |
| Hilton | No physical provider action captured in Travel Week | `none` | `unsupported` — never generate a reservation link | Show reviewed provider/confirmation with Copy; no return link |

The observed Travel Week result is narrower than provider support: Gmail, Navan, and United exposed no safe Share action for Nino's live confirmation, and Minder used no inferred link. American and United generic entries exist in deterministic local tests; those tests establish only current code behavior. They do not establish that a real app, browser, or reservation flow opens safely on a phone.

#### Future registry consumption

```text
reviewed travel input
  -> exact shared HTTPS URL present? -> preserve and label "Open source"
  -> otherwise look up provider + input representation in catalog
       -> entry validated and review date current? -> offer its fixed generic entry
       -> missing, expired, unsupported, or failed check? -> use the recorded fallback
```

The registry may only select a fixed, version-controlled URL. It must not derive a URL, deep link, or app scheme from a confirmation number, flight number, traveler, email, or other reviewed fact. Adding or renewing an actionable entry requires a device receipt that records provider, input representation, action, fallback, owner, and next review date. Removing an action is the recovery path when validation fails; an absent action is safer than a plausible but wrong handoff.

```text
selected confirmation
  -> local travel extraction and uncertainty checks
  -> editable Share or Review Later activity review
  -> explicit one-activity save + safe source action

next: several reviewed segments
  -> editable Trip review
  -> explicit Trip save
  -> travel-specific Today items and safe directions or call
```

### Stage 2 — Activity-scoped Ask Minder

Ask Minder appears only from a specific activity or uncommitted draft. Before sending, it shows the exact identity, included fields, and task. The answer returns to the same editable review surface as typed or pasted input.

The assistant cannot search the full calendar, infer a different target by title, select a calendar, or act on another activity. Imported source facts remain read-only. A proposal for a Minder-owned activity still requires the owner’s explicit save; a future shared proposal remains pending until family authority is designed and checked server-side.

### Future shared approval — decision gate for FP-10

FP-10 asks a parent planner to approve or decline a caregiver's proposed change. That is a two-person, shared-state interaction. Minder's current local SwiftData store has no authenticated person, family membership, shared persistence, or server-side authorization, so a local screen could only pretend that a second person reviewed something. It must not be built as a local prototype, demo queue, or role toggle.

| Structure | What it would provide | Why it does not clear FP-10 |
| --- | --- | --- |
| A. Local `Parent` mode with a proposal queue | A single phone could show a review-like screen and change local values. | It cannot identify a proposer, prove that the reviewer is a parent planner, or make one person's approval visible to another. It would misleadingly label one local user action as shared approval. |
| B. Device-to-device sharing without an account model | Two devices could exchange proposal records. | It still cannot define family membership, revoke access, resolve offline conflicts, or enforce approval authority. Transport does not establish who may approve. |
| C. Authenticated family workspace with server-enforced proposals | An immutable proposal can name its proposer, target an exact dated activity and current version, and be approved once by an authorized family member. | This is the first structure that can meet FP-10, but it requires a separately accepted identity, membership, retention, incident-access, and authorization decision. |

**Decision:** do not add an FP-10 user interface, local persistence model, or simulated parent identity now. Structure C is the only viable implementation direction. A later Accepted ADR must define: the stable actor and family identifiers; membership invitation, removal, and recovery; server-side proposer and approver authorization; immutable proposal identity, exact target identity, and current-value version checks; approval, decline, conflict, retry, and audit behavior; data retention/deletion/export; and physical two-person acceptance. Calendar remains read-only under ADR-0002.

```text
caregiver submits an exact immutable proposal
  -> authorized parent planner sees current value + proposed value
  -> parent approves or declines once
  -> server checks actor, family membership, target version, and authority
  -> only an approved proposal applies the exact stored local-detail value
```

Until that ADR is Accepted and its backend is implemented, Minder may continue its existing single-person review-and-save flows only. They are not shared approval.

### Stage 3 — Opt-in in-app proactive suggestions

Only after the explicit flows are understood may Minder offer in-app suggestions. They are opt-in, activity-scoped, and time-bounded. Each names the activity, its evidence, and the proposed action. The initial local preparation cue is a narrow instance: it names the next exact activity and incomplete local packing, can open that activity's details, expires when it is no longer Up Next, and can be dismissed until that packing state changes.

Suggestions do not run from notification content, Mail content, a background inbox scan, or a broad calendar crawl. They create no data and schedule no notification. The person can accept into review, dismiss, or turn suggestions off. A dismissed or expired suggestion must not reappear unchanged.

### Future, separately gated — forwarding address

A forwarding address is not part of Stage 1. It needs its own decision because receipt of mail is materially different from a person using the Share sheet. The minimum boundary is sender authorization before processing; a provider receipt ID and RFC Message-ID dedupe key; attachment type, malware, and size limits; defined retention and deletion; and generic acknowledgements that disclose neither extracted content nor whether a related activity exists.

Forwarding must not imply provider OAuth, mailbox access, or passive syncing. The forwarding-versus-OAuth decision remains open.

## Data and authority

| Input | Allowed data | Output | Forbidden action |
|---|---|---|---|
| Explicit Share from Mail or another app | The selected bounded item, declared type, local extraction provenance | Editable draft or durable review-later command | Silent upload, URL fetch, activity mutation, Calendar change |
| Explicit Share of a travel confirmation | Reviewed segment fields and only the source reference actually present in the selection | Current: one local activity plus a safe source action. Next: local Trip and Today items. | Mailbox access, polling, inferred reservation URL, provider or Calendar mutation |
| Per-item AI consent | Only the disclosed minimum text or fields for the requested proposal | Structured proposal with evidence and uncertainty | Network use before consent; mutation; hidden reuse for another task |
| Ask Minder on one activity | The named activity/draft and fields the person includes | Editable proposal for that same identity | Broad calendar search; title matching; source-event change |
| Opt-in proactive check | Approved local Minder data for the named activity | Dismissible, expiring in-app suggestion | Background inbox scan, notification, automatic save |
| Future forwarding address | Authorized message envelope and bounded content after its gate | Receipt and reviewable proposal | OAuth assumption, content-bearing acknowledgement, direct mutation |

## Critical flows

### Intake

```text
Mail: select message or text → Share → Add to Minder
  → local bounded extraction → editable review
       ├─ clear enough → Add to Minder → durable command → host imports once → reviewed save
       └─ uncertain → show uncertainty → optional AI consent
                         ├─ decline → local review or cancel
                         └─ approve → structured proposal → editable review → explicit save
```

### Suggestions

```text
Activity details → person enables suggestions
  → narrow activity check → in-app suggestion with evidence and expiry
       ├─ accept → editable review → explicit save
       ├─ dismiss → record dismissal; do not repeat unchanged
       └─ expire / turn off → remove suggestion; no mutation
```

## Consent and user controls

The control that begins a flow names its outcome. Consent happens immediately before a hosted request and states what leaves the device. Cancel and Back do not mutate Minder or Calendar. Users can delete an uncommitted draft, remove local details through the existing confirmation and Undo pattern, disable suggestions, and inspect suggestion evidence. Shared changes require identity, membership, and server-side authorization.

## Local attention control

Calendar roles remain a source-level default. They do not answer whether one exact occurrence deserves attention today. Minder now adds a separate, per-activity attention choice.

| Choice | What the person sees | What Minder may do | What it must not do |
|---|---|---|---|
| **Priority** | The ordinary Today priority surfaces: Right Now, Up Next, and Later as time permits | Consider the exact activity for the widget and an already-authorized local cue | Change the Calendar event, create a notification, or elevate another occurrence by title or series |
| **Informational** | A distinct **Informational** list in Today | Keep the activity available for awareness and open its details | Put it in Right Now, Up Next, the widget, or a cue |
| **Hidden today** | A distinct **Hidden today** list with a restore action | Suppress that exact activity from the ordinary Today timeline for the selected day | Delete it, hide another occurrence, alter Calendar, or make the hiding permanent without an explicit later choice |

Each choice is local and immediately reversible. Every change shows **Undo**, and both non-priority lists expose the affected activities so the person can restore them later. Imported Calendar items use the exact dated `ActivityIdentity` occurrence key. Minder-owned activities use their stored UUID. A recurring Calendar event is therefore handled one occurrence at a time; an app-owned activity is handled by its own identity. No title matching, source-wide rule, or inferred priority is allowed.

At repair commit `e364618`, the four exact release UI flows passed 4/4 on the iPhone 17 Pro iOS 26.5 simulator. Focused deterministic attention tests and the Activity Details attention-control assertion also passed. This is simulator evidence only; physical recurrence, accessibility, and human acceptance remain open.

The saved local attention state must survive relaunch. Refreshing Calendar can change the imported facts, but it cannot overwrite this local choice unless the exact occurrence is no longer present; that missing-state handling remains the existing overlay review path. Changing this control never writes to Calendar.

## Day Ahead local notices

The legacy timeline-derived **Looking ahead** card is not a proactive-assistant
contract: it repeats scheduled activity rows and adds no new decision. The
accepted [Day Ahead redesign](day-ahead-local-slice.md) makes **Minder noticed**
a bounded top-of-day exception shelf. It may show only an enabled,
deterministic, activity-scoped blocker, conflict, or ready action with an exact
target and a visible reason. It is absent when nothing qualifies; it is not a
second event list.

Its primary action opens exact local detail or explicit review. Hide and Mute
are reversible local preference actions. It cannot mark an item complete, rank
the calendar, send a notification, request background location, invoke a model,
or change Calendar. This is the Day Ahead application of ADR-0008's opt-in,
in-app suggestion boundary; it remains accepted design until its implementation
and evidence gates are complete.

## Assistant output contract

Every assistant response is structured, never free-form text treated as a command:

```text
Proposal {
  target: exact activity identity or new-draft marker
  fields: title, start/end or all-day state, location, people, notes, packing, reminders, tasks
  evidence: source spans or local-field references per field
  uncertainty: known / ambiguous / missing, with reason
  provenance: local parser or consented assistant, input fingerprint, contract version
  safety: unsupported, too-large, unreadable, consent-denied, network-failed, or retryable state
}
```

Unknown is valid. Ambiguous dates, locations, times, and unsupported files stay unresolved. Failures are visible, preserve the draft where safe, and offer a bounded retry. Retry reuses the command or idempotency key. The model has no mutation tool; the app applies only an exact user-reviewed proposal.

## Acceptance and design-validation matrix

| Area | Required evidence before calling the stage complete | Explicit non-claim |
|---|---|---|
| Mail Share intake | Physical Mail Share: selected content, review, correction, save, relaunch | Mail Share is not yet physically validated by this design |
| Travel Week local slice | Unit extraction and dedupe tests; simulator review/save/action tests; then either a real supported Share or an explicit manual paste on a named iPhone, followed by correction, save, relaunch, and verification | A source link is opened only when that exact input supplied one. Share absence and an absent safe action are acceptable; an inferred action is a stop. Source and simulator evidence do not prove provider delivery. |
| Provider source action, when added or renewed | Named-iPhone recheck of the exact link/action and fallback; owner, `lastValidatedAt`, and `reviewDueAt` recorded in the catalog | A source test, a URL string, or a browser response does not prove a provider action; failed or expired validation removes the action |
| AI consent | Test and inspect that no network request occurs before per-item consent; decline remains local | Hosted AI is not validated or selected |
| Exact-once handoff | Interrupt, retry, relaunch, and verify one durable command yields one result | A queue test alone is not physical provider behavior |
| Correction and failure | Correct every proposed field; test parse, network, validation, and save failure with retry | An assistant proposal is not trustworthy without review |
| Accessibility | Dynamic Type, VoiceOver, focus order, clear labels, and 44-point controls in Share and app review | Simulator evidence does not prove device accessibility |
| Proactive suggestions | Opt in, inspect evidence, dismiss, wait for expiry, disable, relaunch | Suggestions do not send notifications or act automatically |
| Per-activity attention | Set Priority, Informational, and Hidden today for both an imported recurring occurrence and a Minder-owned activity; save, relaunch, verify each list, restore from each list, and Undo every change | Calendar roles are not changed; Calendar is never mutated; a hidden occurrence is not silently made permanent |
| Source authority | Confirm all acceptance flows leave Calendar unchanged, including recurrence | No Calendar writeback or source-event edit is designed |

## Decisions still needed

- The global **Minder cloud data lifecycle and incident access ADR**, which owns retention periods, deletion service levels, backups, export, deletion failures, and incident access for every future cloud route.
- AI provider, processing region, retention/deletion, and whether any input is used for training.
- Data classes that must never leave the device or be shown in suggestions.
- Cost entitlement, allowance, and any bring-your-own-key policy.
- Forwarding address versus provider OAuth, including the reason for any non-canonical choice.
- Backend, identity, family membership, and approval authority before shared changes exist.

Until those decisions and the relevant device evidence exist, this is a planning boundary, not release-ready functionality.
