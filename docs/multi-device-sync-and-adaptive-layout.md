# Minder multi-device sync and adaptive layout

Status, 2026-09-25: the state-driven adaptive layout is on `main` and ships in the universal App Store app (iPhone and iPad). E-DEVICE-25 records build 8 installed and launched on the test iPad; physical iPad workflow acceptance remains open. Personal sync and household collaboration have local owners in source but are not configured: the app declares no iCloud container.
Status at 2026-08-26: state-driven adaptive layout implemented and simulator-proven on `codex/minder-ipad-adaptive`; exact-build physical installation passed while launch and physical acceptance remain open
Decision owner: [ADR-0011](../decisions/0011-separate-personal-sync-from-household-collaboration.md)  
Date: 2026-08-26

## Recommendation

Add **personal Apple-device sync** only after the mixed-day phone loop has been accepted. It makes one concrete job better: Nino can add or correct a Minder-owned item on one of his devices and continue the same day on another. Harper gets the same benefit for her own devices.

Do not turn on CloudKit for the current store as a shortcut. The store contains device-only state and models that need a CloudKit-compatibility review. Create a deliberately small, CloudKit-compatible personal store instead. It syncs only the records that belong to one person. Its first migration is an explicit, reviewed copy of eligible records, not a silent conversion of the current store.

Do not ship household collaboration with personal sync. Household collaboration is a later, separately consented shared space. It requires an explicit iCloud share invite, separate Apple Accounts, share permissions or separate projections where access differs, conflict handling, revocation, export, deletion, and a visible audit trail. It must never mean “Nino’s private store is now Harper’s.”

Do not add a Minder account or cloud service for this first sync version. A future service remains a possible answer for provider ingress or cross-platform collaboration, but current evidence does not show that it has earned its identity, retention, operations, and support cost.

### What is known, and what is not

| Evidence class | What it says |
| --- | --- |
| Reported | Harper values the visual day, packing, directions, leave warnings, collapsed detail, filters, shortcuts, and an optional privacy-conscious widget. The family reportedly offered calendar access and uses a household calendar display. That is not a report that they need shared Minder editing. |
| Inferred product direction | Minder is one person’s mixed-day planner. “One shared day” is an intended experience, not an existing permission model or a reason to copy private records between people. |
| Exists in source | The app is iOS 17 SwiftUI + local SwiftData, EventKit read/refresh, a Share extension, a widget, an App Group, local notification receipts, review-before-save, and privacy-minimized local audits. It has no CloudKit container, account, shared persistence, server, push sync, or Mac target. |
| Simulator-proven | Local activity, attention, Trip, review, migration-fixture, and UI flows have automated/simulator evidence. This does not prove CloudKit, household sharing, a two-device flow, a physical migration, notification delivery, or accessibility on iPad/Mac. |
| Installed/device-proven | Historical iPhone install and some workflow evidence exists. Current device, Share, notification, MapKit, VoiceOver, Dynamic Type, and human-use gaps remain open. |
| Proposed here | Personal CloudKit sync, a later household shared space, notification ownership, adaptive iPad review, and any desktop experiment. |

## The two boundaries

```text
Nino’s Apple Account                         Harper’s Apple Account
private Minder records                       private Minder records
        │                                            │
        └── same-person sync across own devices ────┘
                    (not visible to the other person)

explicit shared-space invitation + acceptance
        └──────── Household records only ──────────┘
          (visible/editable by granted permission)

each physical device
        └── local-only secrets, caches, alert delivery, raw sources
```

An Apple Account answers “which devices are this person’s sync set?” It does not answer “is this Nino or Harper?”, “may they join a household?”, or “may they edit this item?” A CloudKit share answers participation in one shared scope, not consent for all present or future data. Sign in with Apple is not needed for the first Apple-only version; if a Minder service later needs an account, it creates a Minder principal but still does not prove household membership or consent.

## Three competing structures

| Question | A. Apple-local-first | B. Minder-owned account and event service | C. Hybrid Apple personal sync + narrow Minder service |
| --- | --- | --- | --- |
| Shape | CloudKit private data for each person; explicit CloudKit sharing for a household. | A Minder account, server database, device clients, shared household membership, sync/event API. | Apple-managed personal records; a Minder service only for shared/proactive functions that cannot meet the Apple boundary. |
| Build / buy / partner | Build compatible local models and sharing UX. Use Apple CloudKit. No partner. | Build identity, sync API, authorization, operations, support, export/deletion. Buy hosting, queues, push, secrets, telemetry. | Build Apple personal sync now; buy service primitives only after a named service job is proven. |
| Account requirement | iCloud required for sync. No new Minder account in v1. | Minder account required; Apple sign-in can be one credential. | iCloud for personal sync; a Minder account only for accepted service features. |
| Household model | Owner deliberately creates a shared root/zone and invites the other Apple Account. | Server-owned household membership and roles. | Shared CloudKit if it satisfies the contract; service-owned household only when the later decision rejects it. |
| Offline behavior | Local replica remains usable. CloudKit catches up when possible; push is only a wake-up hint. | Must build local outbox, replica, retry, and server reconciliation. | Apple path remains local-first; service features have their own queued/offline state. |
| Conflict and recovery | Use immutable operation records, stable IDs, local projection, tombstones, and visible semantic conflicts. Account/keychain/zone failures need a recovery screen. | Full control, but Minder must implement every conflict, migration, backup, restore, incident, and support path. | Two contracts and reconciliation boundaries; highest design complexity. |
| Privacy and portability | Apple Account-controlled private/shared databases. Export must include Minder’s local and shared records. Do not claim blanket E2EE. | Minder becomes a processor and security operator for core day data. It must offer clear export, deletion, retention, incident access, and subprocessor terms. | Personal data has less Minder exposure; service data has explicit consent and retention. Boundary mistakes are the main risk. |
| Cost and operations | Apple developer/cloud quotas and support for iCloud/account recovery. Lowest operational cost. | Ongoing hosting, abuse/security, observability, on-call, privacy operations, and support. | Lowest initial cost; later dual-system operations when a service earns its role. |
| When iCloud is unavailable | Keep local changes and show “Sync paused.” Never silently associate those changes with a new account. Export/retry/recovery remain available. | Core app behavior depends on Minder service availability unless a full offline replica is built. | Personal use continues; only named service features show unavailable/deferred state. |
| Canonical pattern verdict | **Recommended, staged.** Apple’s private database is the canonical personal-sync pattern; Core Data + CloudKit sharing is Apple’s documented collaboration pattern. | **Rejected now.** It solves future needs at the cost of building an account/data-service business before evidence shows it is needed. | **Deferred.** It becomes the candidate only if an accepted service feature cannot meet the Apple-first contract. |

### Why not simply enable automatic SwiftData sync?

SwiftData’s automatic path is useful for one Apple Account, but it is not proof that the current schema is eligible or that it can carry Minder’s household rules. CloudKit-compatible schemas cannot rely on Core Data unique constraints, required relationships, or destructive production-schema changes. The current models use unique IDs and lack ownership, scope, revision, tombstone, and consent fields.

### Why the first personal-sync transport retains bounded CloudKit operations

`CKSyncEngine` is the Apple scheduler for a record-backed local store. Minder does not use it in this first transport because the durable queue already makes the safety decisions that must be observable before a record is sent: operation-id deduplication, causal field reconciliation, tombstone handling, account binding, a sealed change token, and an append-only device-admission ledger. Replacing that queue with `CKSyncEngine` would still require Minder to materialize those same decisions into the engine’s state, send batches, process retry-after signals, and prove that a push wakes exactly one idempotent reconciliation run.

The retained boundary is therefore deliberately small: one private custom zone, one subscription, deterministic record names, persisted zone-token completion, explicit retry-after mapping, push-as-wake-up only, and idempotent envelope sends. It is not a claim that custom operations are generally better than `CKSyncEngine`. The equivalence gate is concrete: deterministic tests must cover zone/subscription creation, token persistence and expiry full-refetch, retry-after, idempotent resend, push scheduling, partial failure, deletion, and concurrent ledger append before a live container is enabled. If those tests or the production pilot show the boundary cannot retain receipts without duplicating engine responsibilities, migrate this adapter to `CKSyncEngine` rather than expanding it.

The personal-sync MVP is deliberately narrower than a custom sync engine: it mirrors immutable `PersonalChange` records and derives a local projection. Each change has a generated operation ID, logical-record ID, base revision, field set, actor-device label, and timestamp. The projection deduplicates operation IDs in application logic because CloudKit-compatible models cannot depend on a unique constraint. Concurrent changes to different fields can merge; competing values for the same field become a visible personal conflict rather than an automatic overwrite. Automatic mirroring remains responsible for transport; Minder does **not** claim a custom outbox, server-version inspection, delivery receipt, or exactly-once transport. The first technical spike must prove this schema, projection, conflict presentation, and migration/export path without mutating the live local store as an experiment.

For the later shared space, use a standalone source-safe projection in a Core Data + CloudKit private/shared-store pattern or explicit CloudKit records. A CloudKit participant permission is share-level read-only or read-write; it cannot securely enforce `allowedEditors`, field roles, or a `membershipVersion` stored in a record. Therefore the first household pilot supports only two security-enforced roles per share: **view** or **edit**. Do not put differently protected fields in one share. Fine-grained roles, field authorization, or server-enforced membership rechecks require a Minder service and remain deferred. Choose explicit `CKSyncEngine` only if the spike shows that automatic mirroring cannot provide the required shared audit, semantic conflict, notification-lease, recovery, and observability controls. `CKSyncEngine` is not a free sync layer: it makes Minder responsible for durable engine state, local changes, batches, retries, and record materialization.

## Record, ownership, and retention matrix

“Shared” below always means deliberately promoted to a named household space after both participants have accepted it. A household-related item is not shared by implication.

| Record / data | Default owner and scope | What synchronizes | What stays local | Household access | Retention / deletion rule |
| --- | --- | --- | --- | --- | --- |
| Minder-owned activity | Creator, personal | Reviewed fields, stable UUID, source kind, version, timestamps, completion and personal attention if personal. | Drafts, local UI state, device alert receipts. | Nothing until the creator uses **Share with household**. | Personal deletion uses a soft tombstone for a defined future age/version policy; export first. |
| Shared activity summary | Household space, with creator and each editor attributed | Standalone title/time/source-safe location/assigned person/category and shared revision. | Private notes, private tags, local hides, raw source. | The share grants either view or edit to its whole projection. UI “field roles” are not security and are not part of the first pilot. | Revocation stops future CloudKit access, not copies already synced/exported. Deletion is a visible shared event and is retained only for a defined age/version policy. |
| Imported Calendar occurrence / overlay | Person who selected that calendar | Never sync EventKit source data as a shared truth. A person may create a reviewed, minimal Minder-owned shared summary. | Calendar identifiers, raw event fields, account metadata, local overlay and calendar role by default. | No automatic access. | Calendar removal/revocation removes the local source; any earlier promoted summary becomes visibly detached, not silently refreshed. |
| Trip and segment | Creator, personal | Reviewed Trip/segment facts and source timezone may sync privately. | Raw confirmation, attachment, provider credentials, exact private source payload. | Explicitly share a selected itinerary summary; recipient chooses whether to save it to their personal view. | Delete with reviewed tombstone; raw travel input follows existing short local retention. |
| Attention decision / context tag | Person, personal | Personal priority/informational/hidden state and non-sensitive tags across own devices. | Device display/filter state. | A shared category or assignment is a separate record; “hide for me” never hides it for the other person. | Delete/restore is personal unless it is a shared decision event. |
| Proposal and review state | Proposal creator; scope is personal or shared at creation | Exact reviewed fields, uncertainty, source-safe reference, expiry, reviewer, decision, and version. | Prompt/raw input/model artifact/provider token. | Only invited reviewers with consent see a shared proposal; an unconsented participant sees no content. | Expire or delete after review policy; retain a minimized decision receipt. |
| Undo batch | Actor | Private undo history only on their devices. | OS undo manager and unfinished UI state. | A shared undo is a new attributable reversal proposal/event, never erasure of another person’s work. | Keep only within an accepted recovery/retention window; export events before purge. |
| Audit history | Actor plus scope | Non-content event: actor, scope, record IDs, action, outcome, versions, time, consent/revocation state. | Raw values, mail, prompts, credentials, full notification payload. | Shared-space participants see only the household-relevant audit trail. | Exact age/version periods and backup/deletion rules require the future lifecycle ADR; do not promise a duration now. |
| Preferences | Person | Personal workflow preferences that are safe across own devices. | Accessibility settings controlled by OS, window layout, caches, local device selection. | Never shared by default. | Delete with personal data/export. |
| Source reference | Person | Provider label, bounded fingerprint, and exact user-provided HTTPS URL when permitted. | Raw email/calendar body, attachment, cookie, token, inferred deep link. | Share only an explicit safe reference and only with a visible purpose. | Existing source-retention rule remains; never convert a link into a fetched payload. |
| Notification intent | Person, one selected physical device | Intent identity, owner person, expiration, and device lease state. | OS scheduling identifier, displayed/opened state, local notification content, permission state. | A shared task may assign a person; it never schedules alerts for the other person by default. | Expire/cancel when target, consent, source, or lease changes. |
| Credentials, raw source data, local model artifacts, caches | Device / person | Nothing. | All of it. | Never. | Clear locally by the existing source-specific policy; export excludes secrets and raw transient content by default. |

## Identity, consent, sharing, and audit architecture

```text
personal record
  { local syncDomainID, scope: personal, stableID, revision }
       │ explicit “Share with household” + data preview
       ▼
shared projection
  { sharedSpaceID, creator, sharePermission: view | edit,
    purpose, consentReceiptID, revision, tombstone? }
       │ CloudKit invite ──> recipient accepts in their Apple Account
       ▼
participant can see only this shared space, not either private store
```

1. Nino or Harper sees a plain-language preview and explicitly confirms the exact source-safe projection before Minder creates a content-bearing CloudKit share. This is the sender’s product consent.
2. The invitee receives the CloudKit invite. **CloudKit acceptance is the access-consent boundary**: accepting it gives access to that shared projection. Minder presents the purpose and the view/edit permission before the acceptance action; it cannot promise an additional in-app gate after acceptance will prevent access.
3. The first household pilot uses only the share’s security-enforced view or edit permission. It does not claim field-level authorization. Any data requiring different permissions lives in a separate projection/share or remains private.
4. An owner can remove a participant; a participant can leave. Both stop future CloudKit access, request local shared-cache cleanup where the app can do so, cancel that participant’s active notification leases, preserve independent personal data, and create a non-content audit event.
5. Revocation cannot erase a former participant’s records already synced, screenshotted, or exported. The revocation screen says this plainly, explains the best-effort local cleanup, and identifies what becomes inaccessible going forward.
6. An iCloud account is a sync boundary, not a human identity. On an account change, Minder locks the prior personal sync domain from ordinary display, pauses sync, and offers explicit recovery/export/discard choices. It never shows the prior domain to the newly signed-in account by default.
7. Export is available before account deletion, household leave, and recovery reset. It distinguishes personal records, shared records the person may export, excluded raw transient data, and records that require a household owner’s deletion action.

No silent shared mutation is permitted. A user can create a personal draft, submit a shared proposal, save a granted shared edit, hide a shared item only for themselves, or create a reversible shared reversal. They cannot silently recategorize, delete, or undo another person’s contribution.

### Conflict, duplicate, deletion, and recovery rules

| Situation | Required behavior |
| --- | --- |
| Same logical activity arrives twice | Stable client UUID plus a scoped idempotency key prevents duplicate creation. Calendar identity and a title are never global dedupe keys. |
| Independent fields change offline | Merge only disjoint, safe fields. Record both actor/version entries in the audit trail. |
| Same shared field changes differently | In an explicit-record/`CKSyncEngine` implementation, stop at `needsResolution`; show both values, actors, timestamps, source versions, and a review action. Do not silently last-write-wins. The automatic-mirroring household spike must prove an equivalent mechanism or is rejected. |
| Delete races with edit | Tombstone wins for visibility. Preserve the attempted edit in a recoverable conflict draft until the actor chooses restore-as-new, discard, or asks the owner to restore. Retain it under the lifecycle ADR’s age/version policy, not until an unknowable set of devices has acknowledged it. |
| Stale/reinstalled device | On next sync, automatic mirroring rehydrates through its local store; an explicit `CKSyncEngine` resumes from persisted state/cursor. Apply tombstones, show conflicts, and never replay old local data as a new household edit without current access to the share. |
| Offline personal change | Save an idempotent `PersonalChange` locally. The UI may say “changes may be waiting for iCloud,” but it never claims transport/delivery completion. |
| iCloud account changes, logout, keychain reset, or missing zone | Pause cloud operations and lock the prior sync domain from normal presentation while retaining recoverable local bytes. Show the affected account state and explicit retry/export/discard choices. Never bind or reveal prior local records to the next account automatically. |
| Quota / schema / migration failure | Keep outgoing local changes, show a specific recoverable error, capture non-content telemetry, and do not delete/recreate a store as a generic repair. Production schema changes require a migration and rollback/export rehearsal. |
| Time zones | Store an absolute instant plus the reviewed/source timezone where it matters. Display in the selected job context; changing a device timezone must not change the saved instant or reorder a Trip incorrectly. |

## Proactive notification ownership

Notifications are device-local OS delivery, not household state. A synced `NotificationIntent` names exactly one person and exactly one device lease. The selected “alert device” is explicit per person and defaults to **no device selected** until the person chooses; the product must not guess from last activity or rely on push timing.

```text
shared or personal item
  -> eligible, reviewed notification intent
  -> Nino OR Harper (assigned person)
  -> one selected active-device lease
  -> that device schedules a local notification

other devices: show in-app state only; do not schedule the same alert
```

The owner can transfer or turn off the lease from Settings. A transfer writes one new scheduling intent and sends a cancellation request to the old device; local notification schedulers cannot acknowledge that cancellation atomically across devices. Minder must wait for an old-device acknowledgement or a documented grace/expiry rule before scheduling on the new device, show the transfer as pending, and provide recovery for a missed or duplicate alert. This is at-most-one **current intent**, not exactly-once OS delivery. Push and background tasks may wake an app to reconcile, but never prove delivery or authorize a fallback alert. Shared tasks can assign a person; they cannot alert both household members without two separate, explicit opt-ins.

## Device jobs and adaptive layout

The app currently declares iPhone and iPad support, but only the iPhone-first job has meaningful product evidence. Treat the following as a testable design, not parity work. Choose layout from available width, height, scene/window state, and input capabilities; never from a device-name check.

| Job | Best initial surface | What earns it | What it must not become |
| --- | --- | --- | --- |
| Immediate Today scan, one proposal, quick action, travel change, alert follow-up | iPhone, compact layout | Existing Today and Share/review direction. | A dense planning board or a duplicate household inbox. |
| Planning/review, activity-to-detail comparison, batch Review Sweep, shared-day context | iPad, adaptive two columns when space permits | Test whether the review sweep reduces correction time or errors for Nino/Harper. | Forced three-column chrome in Split View or Slide Over. |
| Deep source/provenance inspection, bulk organization, keyboard navigation, settings, audit review | Mac, only after a usability study shows recurring work that iPad cannot handle well | A measured need for bulk/provenance/audit work, not screen size alone. | An iPhone view stretched across a desktop, or a required separate information architecture. |

### Wireframes

```text
iPhone / compact
┌ Today ──────────────── + ┐
│ Right now / Up next       │
│ [Activity]  [quick action]│
│ Shared day context        │
│ ── proposals (2) ───────  │
│ [review one proposal]     │
└───────────────────────────┘
tap -> NavigationStack detail/review; no persistent secondary pane

iPad / adequate width, nothing selected
┌ Today & filters — full planning canvas ─────────┐
│ Right now / Up next / Later / review entry      │
└─────────────────────────────────────────────────┘

iPad / adequate width, active detail or review
┌ Today & filters — primary ┬ active work, capped ┐
│ day remains visible       │ detail or review    │
└───────────────────────────┴─────────────────────┘
narrow Split View / Stage Manager -> same stack as iPhone

Mac / only if study earns it
┌ navigation ┬ list / review queue ┬ detail & provenance ┐
│ Today      │ items, filters       │ record / history     │
│ Household  │ multi-select actions │ conflict resolution  │
│ Settings   │ keyboard commands    │ export / audit       │
└────────────┴─────────────────────┴──────────────────────┘
```

Use the existing `NavigationStack` for compact space. At regular widths, keep Today full width until a person selects detail or starts Review categories; then place that active work in a capped trailing surface while Today remains primary. Resolve from available scene width and Dynamic Type, not a device name. Keep destructive/share/review actions reachable without hover, swipe, drag, or long press.

### Phase-5 layout decision — revised after physical use, 2026-08-26

The implementation compared two viable structures against the real Today, Activity details, and Review categories jobs:

| Structure | Result against the jobs |
| --- | --- |
| A. Width-gated, always-present `NavigationSplitView`: Today remains a collection column and a detail column stays reserved even before selection. | Rejected after physical use. The empty pane wasted the space used most often, visually demoted the day, and made ordinary detail look more important than planning. Its older simulator receipts remain historical evidence only. |
| **B. Today owns the regular-width canvas at rest; a selected activity or Review categories opens a capped trailing work surface.** | **Selected.** It gives the day the common-case space, keeps Today visible during comparison/review, makes selection explicit, and reuses the existing compact stack when width or accessibility text requires collapse. |

The chosen branch resolves from the scene's available width (800 points or more) and Dynamic Type state, not the device name. That preserves the regular 11-inch iPad portrait job while narrow Split View remains compact. Accessibility text collapses before two surfaces would constrain controls. With no selection there is no empty pane. When work is active, its width is capped from 340 to 440 points so the day remains larger. A visible Close or Cancel returns to the full day; compact space retains the existing back path.

The primary Today surface now has one visible **Filters** control. Person choices such as Harper live inside it alongside source and category instead of becoming permanent chips. Category review is choose -> one Apply -> optional Undo; it no longer adds Skip, a per-choice checkmark confirmation, a preview sheet, a second Save, and a Keep decision. Dirty Cancel still confirms discard. `Command-N`, `Command-F`, and `Command-Shift-R` accelerate the visible Add activity, Filters, and Review categories controls. (`Command-Shift-R` was removed on 2026-08-27 in `54ec339`; `Command-N` and `Command-F` remain.) Review Apply and Cancel have Command-S and Escape equivalents. There is no next/previous-review shortcut because this batch screen has no visible matching next/previous controls.

At exact source `71d501d`, the full deterministic target passes 301/301. Seven compact iPhone planning/review regressions pass. The 11-inch regular activity and Review categories paths pass 2/2; the 13-inch landscape day-primary path passes 1/1. An 11-inch simulator at Accessibility Extra Large collapses to the compact detail/back path and passes 1/1. Retained portrait and landscape screenshots show the full day at rest and the capped selected work surface. Unsigned iPhone and iPad builds pass. E-DEVICE-25 separately records TestFlight Minder 1.0 (8) installed and launched on the test iPhone and iPad; the iPad launch passed after unlock. That supersedes the old development-build launch blocker for install and launch only. Real Calendar display, portrait/landscape and narrow-window behavior, create/edit/save/relaunch, physical Accessibility Extra Large, human VoiceOver order, external keyboard, pointer, and physical usefulness remain open.

| Requirement | Rule |
| --- | --- |
| Dynamic Type | Reflow before truncating. At accessibility sizes, cards become one column, controls wrap with their labels, and the primary review decision stays visible. |
| VoiceOver | Announce scope (personal/shared), owner/assignment, pending-sync/conflict state, and the consequence of share/delete/revoke. Keep a stable, logical reading and focus order after save or conflict resolution. |
| Keyboard | iPad/Mac offer visible equivalents and shortcuts for new item, search, next/previous review, save, cancel, and focus movement. Never make a shortcut the only route. |
| Pointer | Hover may reveal secondary context; every revealed action has a persistent label/control. Respect normal focus rings and target sizes. |
| Multitasking / Stage Manager | Test half-width Split View, Slide Over, portrait, landscape, resizable Stage Manager windows, and external keyboard. Columns collapse by available width. |
| Multiple windows | Defer deliberate multiwindow design until the iPad/Mac study. If enabled, each scene keeps its own navigation selection while sync/conflicts remain model-level, not view-state-level. |
| Mac choice | Do not promise a Mac app now. An iPad app on Apple-silicon Mac is distribution, not validated desktop UX. Compare a native macOS SwiftUI target and Mac Catalyst only after the evidence gate; both add signing, accessibility, support, and App Store review surface. |

## Phased roadmap and acceptance evidence

| Phase | Scope and dependency | Required acceptance evidence | Stop / decision gate |
| --- | --- | --- | --- |
| 0. Preserve the local pilot | Complete the mixed-day phone and Travel Week acceptance already planned. No sync work. | Named physical-iPhone review/save/relaunch evidence, not just simulator/build status. | If Share/manual entry solves the real cross-device job poorly, record why before adding cloud scope. |
| 1. Design and compatibility spike | Inventory every record; define personal/shared/device-local schemas, immutable personal changes/projection, migration/export/recovery fixtures, ownership and version metadata, and explicit alert lease model. No production container or account creation. | Simulator-only deterministic tests for IDs, idempotency, personal same-field conflict, tombstones, timezone, account-change lock, reviewed migration preview, source-safe exclusions, exports, deletion previews, and compact/regular layout states. | Stop if a CloudKit-compatible personal schema cannot preserve current source authority or safe migration. |
| 2. Personal sync pilot | One owner’s two physical devices on the same Apple Account. New CloudKit capability/container work only after a separately approved implementation task. | Explicit eligible-record migration: preview, export, immutable source mapping, idempotent import, no raw-source copy, post-import comparison, legacy-store fallback, and recovery rehearsal. Then create/edit/delete/undo on device A; offline change; reconnect; two-way update; duplicate suppression; account logout/change; quota/error copy; export/deletion rehearsal. Verify development and production schema separately: additive/immutable schema review, production promotion, TestFlight production-container sync, and migration rehearsal on two named devices/one Apple Account. | No household invite, no new Minder account, no service, no proactive remote notification. |
| 3. Household collaboration pilot | One Nino device and one Harper device using separate Apple Accounts. Explicit invite/acceptance and a narrow standalone source-safe shared projection, with no relationship traversal to a private parent, raw source, or local audit payload. | Sender preview/consent before content share; invite/accept as access consent; security-enforced view/edit permission; hide-for-me; conflict handling; offline merge; delete/edit race; leave; revoke with prior-copy limitation; export/deletion explanation; and visible non-content audit. Verify on two named people and separate Apple Accounts. | Stop if a share cannot be scoped/revoked without exposing private data or silently discarding an edit. Defer field roles and server-enforced membership to a service. |
| 4. Notification ownership pilot | Only after personal/shared state is trustworthy. | One intent, one selected alert device, transfer/cancel, offline old device, expiry, quiet hours, lock-screen privacy, source/proposal cancellation, and device receipt distinction. | No “reliable background sync” or exactly-once notification claim. |
| 5. Adaptive iPad study | Run review/planning sessions on each real iPad at narrow and regular widths. | Completion time/error comparison for review sweep, split view, Dynamic Type, VoiceOver, keyboard, pointer, portrait/landscape, Split View, Stage Manager. | Keep iPad compact-first if two columns do not improve the job. |
| 6. Mac decision | Observe recurring provenance/bulk/audit work after iPad study. | A stated job, representative task, accessibility/keyboard review, distribution choice, and support/test plan. | No Mac target merely because two MacBooks exist. |
| 7. Service reconsideration | Only if a proven shared/proactive job exceeds Apple-first boundaries. | Accepted lifecycle/identity/provider/incident-access ADRs, cost model, service outage/deletion/export tests, and human consent evidence. | A service cannot be introduced just to make a diagram more complete. |

## Falsifiers

This recommendation changes if any of these becomes true:

- Nino or Harper does not use the same Apple Account across their own devices, or iCloud is not an acceptable dependency for personal sync.
- A CloudKit-compatible prototype cannot preserve Minder’s source authority, migration safety, explicit revocation, audit, or conflict contract.
- The mixed-day pilot shows that local phone use has not yet established a cross-device continuation job worth the added failure modes.
- Household use needs non-Apple participants, cross-platform access, service-side coordination, or provider ingress that CloudKit cannot safely support.
- An iPad comparison shows no measurable planning/review advantage, or a Mac study finds no recurring desktop-specific job.

## Non-negotiable stop conditions

- Calendar remains read-only. No sync path gives Minder a Calendar mutation authority.
- No silent shared mutation, including an automatic shared-category change, delete, undo, or proposal save.
- No claim that Minder is end-to-end encrypted. Say only what Apple’s current CloudKit documentation supports.
- No sync launch without tested recovery, export, deletion, account-change, conflict, and migration paths.
- No household sharing without separate-person invite, consent, permission, leave, and revocation evidence.
- No background-delivery promise. A push or background task is a reconcile hint, not proof that data or an alert arrived.

## Sources consulted

Primary Apple sources were checked 2026-08-25. They establish platform behavior, not a product promise or current Minder implementation.

- [SwiftData — syncing model data across a person’s devices](https://developer.apple.com/documentation/swiftdata/syncing-model-data-across-a-persons-devices)
- [Core Data — mirroring a store with CloudKit](https://developer.apple.com/documentation/coredata/mirroring-a-core-data-store-with-cloudkit)
- [Core Data — sharing objects between iCloud users](https://developer.apple.com/documentation/coredata/sharing-core-data-objects-between-icloud-users)
- [CloudKit — shared records](https://developer.apple.com/documentation/cloudkit/shared-records)
- [CloudKit — sharing data with other iCloud users](https://developer.apple.com/documentation/cloudkit/sharing-cloudkit-data-with-other-icloud-users)
- [CloudKit — CKShare participant access](https://developer.apple.com/documentation/cloudkit/ckshare/participant)
- [CloudKit — optimistic save policy](https://developer.apple.com/documentation/cloudkit/ckmodifyrecordsoperation/recordsavepolicy/ifserverrecordunchanged)
- [CloudKit — encrypting user data](https://developer.apple.com/documentation/cloudkit/encrypting-user-data)
- [CloudKit — CKSyncEngine](https://developer.apple.com/documentation/cloudkit/cksyncengine-4b4w9)
- [CloudKit — CKSyncEngine state persistence](https://developer.apple.com/documentation/cloudkit/cksyncenginestateupdateevent/stateserialization)
- [CloudKit — account-change notification](https://developer.apple.com/documentation/cloudkit/ckaccountchangednotification)
- [Sign in with Apple — authenticating users](https://developer.apple.com/documentation/signinwithapple/authenticating-users-with-sign-in-with-apple)
- [App Groups](https://developer.apple.com/documentation/xcode/configuring-app-groups)
- [SwiftUI — NavigationSplitView](https://developer.apple.com/documentation/swiftui/navigationsplitview)
- [SwiftUI — WindowGroup](https://developer.apple.com/documentation/swiftui/windowgroup)
- [User Notifications — background updates](https://developer.apple.com/documentation/usernotifications/pushing-background-updates-to-your-app)
- [Apple Reminders — share and collaborate](https://support.apple.com/guide/iphone/share-and-collaborate-iph2a8f9121e/ios) (comparison pattern only: explicit invite, scope, and notification settings)
