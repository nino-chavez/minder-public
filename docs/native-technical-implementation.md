# Minder native technical implementation

Status: Current implementation reference
Target: Minder
Bundle identifier: com.ninochavez.Minder
Minimum platform: iOS 17

This document describes the code that exists under ios/Minder. It does not present the earlier aspirational folder tree as implemented architecture.

## The current app is a local SwiftUI host plus Share and widget extensions

Minder is a native SwiftUI app with SwiftData persistence and direct Apple-framework adapters.

    MinderApp
      -> production SwiftData ModelContainer
      -> CalendarSetupModel
      -> ContentView
           -> TodayPresentationInput
                -> merge EventKit ActivityOccurrence + SwiftData MinderActivity
                -> selected day + selected person + reference time
                -> TodayCardItem + TodayTimeline presentation
           -> AddToMinderFlow / MinderActivityEditor
                -> ManualTravelIntakeFlow
                -> ManualTravelIntakeReview
                -> ordinary editable activity review and explicit save
           -> RoutineLibraryView / RoutineApplyReviewView
           -> TravelGuidanceView
                -> Core Location one-shot request
                -> MapKit ETA and Apple Maps handoff
                -> local notification + LeaveAlertReceipt
           -> privacy-filtered widget snapshot
                -> App Group JSON file
                -> MinderWidget small or medium timeline
                -> exact `minder://activity` route back to ContentView

There is no backend, account system, configured cloud sync, hosted AI path, or source-calendar write path. Personal sync and household sharing have CloudKit code in source, but the app declares no iCloud container, so both read as not configured. The native project has a host app, the `MinderShare` extension, and the `MinderWidget` extension. The registered App Group `group.com.ninochavez.Minder` is assigned to the host, Share, and widget App IDs. Xcode registered `com.ninochavez.Minder.Widget`, regenerated development profiles, and signed all three build-4 bundles with the shared entitlement. This proves provisioning and signing, not widget rendering or cross-process behavior.

## Implemented types and authority

| Type | Ownership | Identity | Persistence | Current job |
|---|---|---|---|---|
| ActivityOccurrence | Imported source snapshot | Calendar identifier + EventKit calendar item identifier + original occurrence start | Not persisted as a source record | Read-only occurrence shown in Today |
| MinderActivity | Minder-owned | UUID | SwiftData | Create, review, edit, schedule, complete, duplicate, remove, restore, and show an app-owned activity |
| MinderOverlay | Minder-owned local detail attached to imported data | Exact ActivityIdentity occurrence key | SwiftData | Store reviewed detail text, packing/completion fields, source snapshot, and unmatched-review state |
| ActivityAppearance | Minder-owned presentation detail | Calendar identifier + source event identifier, without occurrence date | SwiftData | Apply one emoji and color to every exact source-series identity |
| PreparationRoutine | Minder-owned reusable preparation | UUID | SwiftData | Store a named ordered packing list, optional activity kind, and optional handoff note for explicit application |
| Minder noticed preferences | Minder-owned local control | Notice kind, plus exact target and evidence digest for a hidden notice | UserDefaults (`minder.local-suggestion-preferences.v1`) | Record which notice kinds are enabled and keep a hidden notice hidden until its evidence changes |
| Activity attention | Minder-owned local control | Imported: exact dated `ActivityIdentity` occurrence key. App-owned: MinderActivity UUID | SwiftData | Persist an explicit `priority`, `informational`, or `hiddenToday` choice and support reversal without changing Calendar |
| Activity context | Minder-owned local metadata | Imported: exact dated `ActivityIdentity` occurrence key. App-owned: MinderActivity UUID. Trip: reviewed `TripSegment` UUID | SwiftData | Persist one or more person-approved Work, Travel, Family, or Personal contexts without changing source facts or attention |
| TravelEstimate | Derived device receipt | Occurrence key + destination fingerprint | In memory only | Carry MapKit ETA, departure/arrival time, distance, and calculated-at time |
| LeaveAlertReceipt | Minder-owned delivery receipt | Exact occurrence key and stable notification identifier | SwiftData | Reconcile, replace, and cancel the correct local leave alert |
| MinderWidgetSnapshot | Privacy-filtered host projection | Snapshot creation date plus exact activity source identity | Atomic JSON in the App Group | Supply one current or next activity to WidgetKit without opening SwiftData or EventKit in the extension |

The PRD uses “local overlay” as the product architecture term. The current Swift type is MinderOverlay. There is no LocalOverlay symbol. Renaming the type would add migration and project churn without changing the boundary, so this baseline documents the existing name.

## Source authority

| Field or action | Authority | Allowed behavior |
|---|---|---|
| Imported title, start, end, all-day state, source status, calendar, and EventKit location | Source calendar | Read and refresh through CalendarReading |
| Source event create, update, delete, move, or series edit | Source calendar | No app API exists |
| Reviewed arrival detail, packing/completion state, unmatched disposition | Minder | Store against one exact dated occurrence. The completion field stays stored but is never surfaced for an imported event (ADR-0016). |
| Emoji and color for an imported activity | Minder | Store against the exact calendar and source event identity; never title-match |
| MinderActivity title, time, completion, people, notes, packing, reminders, tasks, emoji, and color | Minder | Create and edit locally |
| Preparation routine and its application | Minder | Create, edit, reorder, delete/restore, and explicitly apply only to the activity opened in Details |
| Per-activity attention | Minder | Store only the explicit state for one exact imported occurrence or one Minder-owned UUID; partition Today into priority, Informational, and Hidden today lists; restore and Undo locally |
| Travel estimate | MapKit-derived, time-limited | Show source and freshness; never invent a live value |
| Leave notification | User-authorized local notification | Schedule one nonrepeating occurrence-specific request and keep a local receipt |
| Widget activity title, timing, emoji, and source identity | Privacy-filtered host projection | Publish only the minimum display and exact-routing fields; never include people, notes, packing, reminders, tasks, addresses, access codes, or medical details |

[ADR-0002](../decisions/0002-calendar-authority-and-input-safety.md) owns the source-calendar boundary. [ADR-0006](../decisions/0006-use-swiftui-for-ios-first-pilot.md) owns the native framework and device-service choices.

### Attention-state presentation

`CalendarAttentionRole` remains the default for a whole source calendar. `MinderOverlay.attentionOverride` stores an optional local state for one imported occurrence; no value preserves the current source-role default. `MinderActivity.attention` stores the corresponding state for an app-owned activity. `ContentView` resolves that state before it produces priority cards, preparation cues, or widget candidates:

```text
Calendar or Minder activity
  -> exact identity
  -> optional local attention override
  -> Priority timeline | Informational list | Hidden today list
  -> explicit Undo or restore
```

An imported My day occurrence defaults to `priority`; an imported Reference occurrence defaults to `informational`; app-owned activities default to `priority`. `informational` removes an activity from priority surfaces and local cues but keeps it in a separate list. `hiddenToday` removes it from the ordinary timeline but keeps it in a separate, reversible list. The lookup uses either the dated imported occurrence key or MinderActivity UUID, never a title, provider, calendar-wide role, or recurring-series identity. Every write returns the prior local state so Undo can restore it. The control changes neither EventKit nor the imported snapshot. Device accessibility and physical acceptance remain open.

At repair commit `e364618`, focused deterministic attention tests passed and the four exact release UI flows passed 4/4 on the iPhone 17 Pro iOS 26.5 simulator. The default-priority flow also passed the Activity Details attention-control assertion. The repaired files match the integrated `fa0e3ef` versions, but the repair receipt remains a separate branch and simulator evidence only. Final integrated evidence adds a 283/283 deterministic `MinderTests` pass, an unsigned simulator build, and a 5/5 combined attention and exact-target UI gate. Physical recurrence, accessibility, and human acceptance remain open.

### Reviewed activity contexts

`ActivityContextMetadata` is a separate local SwiftData record. Its exact stable key names the calendar occurrence, Minder activity, or reviewed Trip segment it describes. The record stores only an approved set of `work`, `travel`, `family`, and `personal` values. It does not store a source, a Calendar role, an attention state, raw source text, or a provider credential.

Today exposes an ad hoc **Review categories** sweep. It lists current activities that have no saved context, plus items with a deterministic Travel suggestion. A reviewed Trip segment explains that it is already a local Trip; a calendar or Minder activity explains that Minder recognized a flight number. Work, Family, and Personal have no inference path. Suggestions are draft-only: nothing persists until the person selects contexts, previews the exact batch, and applies it. Skip makes no write. Batch Undo restores the prior local records or removes records first created by the batch.

```text
Calendar / Minder / reviewed Trip item
  -> exact local context key
  -> optional approved contexts (many allowed)
  -> context filter chips only when matching current activities exist

source filter + context filter
  -> independent predicates on the same Today membership
```

This metadata never writes EventKit. The existing combined-source travel presentation still coalesces only the Today card; each source member retains its own source label and local context key. The new SwiftData model is additive. One compact Filters menu presents independent source and context submenus, active-filter labels, and Clear all rather than two persistent chip rails. Physical Dynamic Type, VoiceOver, 44-point target, create/edit/save/relaunch behavior, and human acceptance evidence remain open.

## Calendar read boundary

CalendarReading exposes four operations:

- inspect access state;
- request the iOS event permission required for reads;
- list available calendars;
- refresh occurrences for explicitly selected calendar identifiers and a bounded interval.

EventKitCalendarReader is the only production adapter. It contains no save, remove, commit, create, update, or delete method. CalendarSetupModel persists the small selected-identifier set plus an independent `myDay` or `reference` presentation role per calendar in UserDefaults, then reads from yesterday through fourteen days ahead. Missing or legacy roles default to `myDay`; no account name, calendar title, or event content is classified automatically.

CalendarOccurrenceMapper converts an EventKit-facing CalendarEventSnapshot into ActivityOccurrence. It uses the original occurrence date when EventKit supplies one. A moved recurring occurrence therefore keeps the same occurrence identity while displaying its current start and end. A typed location without coordinates does not become an ExactDestination.

Unavailable calendars and missing or canceled exact occurrences feed OverlayReviewClassifier. It only calls an occurrence missing when the saved occurrence date falls inside the last queried interval. It never reattaches by title.

## App-owned activities

MinderActivity is a SwiftData model with an app-owned UUID. It supports:

- timed, all-day, and unscheduled scheduling;
- title, location string, people, notes, packing, reminders, tasks, emoji, and color;
- validation before persistence;
- edit in place;
- duplicate with a new UUID;
- persisted completion with a reversible Today action;
- remove and restore from a complete snapshot.

MinderActivityEditor uses one draft for typed, pasted, or iOS-keyboard-dictated text. The user reviews before save. The review identifies the activity, shows its exact timed, all-day, or unscheduled schedule, and shows the exact proposed people, notes, packing, reminders, tasks, location, emoji, and color values. It blocks unresolved required values and provides Back to edit. Current simulator evidence advances FP-7 to implemented-open; dictation, accessibility focus, device, and human comprehension evidence remain open.

## Local overlays and appearance

MinderOverlay stores a reviewed local detail for one imported occurrence. Its unique occurrence key includes the calendar identifier, source event identifier, and exact occurrence start. Save, edit, remove, Keep as note, and full-snapshot restore all use that key.

MinderOverlay stores separate arrival instructions, people, notes, reminders, related tasks, routine-added packing items, packed-state flags, completion, and review state. `MinderOverlayStore` persists imported packing and local detail against the exact `occurrenceKey`, never against a title or source-series name. Each packing or detail mutation returns the complete preceding overlay snapshot. Detail removal clears only the selected local field and preserves packing, completion, review state, and source identity; Undo restores the snapshot, or removes only the newly-created overlay on a first save. The imported source event remains unchanged.

MinderActivity stores `packedItemNames` alongside its app-owned UUID. Its packing toggle persists through `MinderActivityStore` and Undo restores the preceding names. The Today UI prunes edited-row state when a packing item disappears, so a stale local selection cannot attach to a replacement row. Both source types render a full-width semantic toggle with an accessibility value and selected trait while the detail disclosure remains collapsed until opened.

`PreparationCue` is a pure local projection of remaining packing for one future timed item. Since `2299c28` and `daad571` (2026-08-26) it does not render on its own: it feeds the departure-packing notice on the **Minder noticed** shelf (`MinderNoticeViews.swift`), which Settings controls as **Packing notices for departures**, shown as Enabled or Muted. It excludes items that cannot lead Today, inactive, all-day, completed, unscheduled, and already-started items. For imports it reads only that exact `MinderOverlay`'s `localPackingItems` and `packedItems`; it never reads or changes Calendar packing fields. For Minder-owned activities it reads the exact UUID-backed packing fields. The notice names the remaining count and opens the existing exact Activity details route. Hiding it stores the notice kind, exact target, and an evidence digest in `LocalSuggestionPreferenceStore`; a changed packing state produces a new digest and may produce a new notice. It neither applies a routine nor writes SwiftData, EventKit, a notification receipt, an App Group file, or a provider request.

ActivityAppearance intentionally uses a different identity. Its stable key omits the occurrence date so the selected emoji and color follow every occurrence with the same calendar and source event identity. **Use Minder defaults** removes only that exact calendar-plus-source appearance record. The imported occurrence, Calendar facts, dated overlay, packing, completion, and unrelated appearance records remain unchanged. Save, reset, and Undo use complete series-scoped snapshots. The record stays separate from source facts and dated overlays.

Minder-owned activities keep appearance on the activity UUID. **Use Minder defaults** changes only emoji and color through `MinderActivityStore`; title, schedule, location, people, notes, packing, reminders, tasks, completion, and identity stay unchanged. The returned narrow appearance snapshot powers Undo and rejects restoration to a different activity UUID.

[ADR-0007](../decisions/0007-use-minder-as-working-product-language.md) owns the current product and action language. Public-name clearance remains separate from the on-device target and bundle identifier.

## Reusable preparation routines

PreparationRoutine is a local SwiftData model with a stable UUID, title, optional activity kind, ordered packing items, optional handoff note, and timestamps. The activity kind is descriptive metadata only; it never selects or title-matches an activity. The Routines library supports explicit create, edit, Move up, Move down, remove-item, delete, and delete Undo. Cancel leaves the persisted routine unchanged. Create, edit, delete, and restore wrap persistence in rollback-on-failure handling; the UI distinguishes validation failures from save failures and offers an explicit retry when delete Undo cannot be restored.

Routine application begins only from a dated Activity details screen. The review names the exact activity and date, lists only additions, and explains that Calendar stays unchanged. Apply routine is decisive from that review; it does not repeat a confirmation or show a blocking success receipt. For an imported occurrence, RoutineApplicationStore appends missing routine items to `MinderOverlay.localPackingItems` and the handoff note to local Notes under the exact occurrence key. It does not reinterpret `packedItems`, which remains the set of checked-state flags. For a Minder-owned activity, it appends missing items and the note to the exact UUID-backed model. Both operations return complete target-specific snapshots for the shared non-blocking Undo presentation. Cancel performs no mutation, and no path calls EventKit.

Routine row controls use visible outcome labels, VoiceOver labels that include the item, 44-point minimum frames, and horizontal-to-vertical reflow through ViewThatFits for large text.

## SwiftData schema

MinderApp creates one production ModelContainer containing:

- MinderOverlay;
- LeaveAlertReceipt;
- ActivityAppearance;
- MinderActivity;
- AssistantReviewedCommandApplication;
- AssistantReviewAuditRecord;
- PreparationRoutine;
- Trip;
- TripSegment;
- TravelItineraryPersistenceRecord;
- TripTravelSourceReference;
- TravelUpdateDecisionRecord;
- ActivityContextMetadata;
- ReviewedCalendarDestination;
- ReviewedCalendarOrigin.

The list is `MinderPersistentSchema.models` in `MinderSchema.swift`: 15 models since `172990b`. It is the one owner of the persisted model types; `MinderPersistentSchema.current` builds the `Schema` from it, and Reset Minder data erases every type in it.

The current schema is local to one app sandbox. No CloudKit configuration, account boundary, or shared persistence exists. `6c61bfd` centralized the then-current 11-model schema in a throwing container factory and adds a same-store fixture from the `ac6e748` schema shape; `3cb10c0`, `301a223`, `a4bff93`, and `172990b` added the four models since. SwiftData performs this additive migration automatically; Minder does not define a `SchemaMigrationPlan`. Store-open failures propagate and never trigger delete-and-recreate recovery.

Reset Minder data cancels recorded alerts, removes every row of every model type in `MinderPersistentSchema.models`, and resets the local notice preferences, business-operations state, and duplicate preferences. It does not change Calendar. `MinderDataResetStore` iterates the schema's own list rather than a copy, and reads every type's rows before deleting any, so a fetch failure cannot leave a partial reset. From `a4bff93` (2026-08-30) until `b375022` the reset kept a hand-written copy of the list and skipped `TravelItineraryPersistenceRecord` and `ReviewedCalendarOrigin`; the 1.0.3 status pass recorded that gap at `9b2c10c` as 13 of 15. Neither omission was a decision: the two commits that added those models touched the schema and their own tests but not the reset, while the two model-adding commits before them had updated both. `ReviewedCalendarOrigin` rows are person-selected route origins that the Settings copy promised to remove; `TravelItineraryPersistenceRecord` has no production writer yet. `MinderDataResetTests` seeds one saved row of every model in the list and proves none survives, so a model added to the schema without a fixture fails that test. No model is excluded from the reset today; a model that must survive one needs a documented exclusion in the reset store.

MinderActivity.isComplete and `packedItemNames` are additive fields with empty or false defaults. MinderOverlay adds separate routine-local packing storage. The assistant, Trip, itinerary, context, and reviewed-place records are additive model types. The same-store fixture (`MinderSchemaMigrationTests`, four tests at `9b2c10c`) preserves legacy values, accepts the current schema, and fails closed without replacing corrupt bytes. Automatic migration of an existing physical-device store across these schema additions has not been exercised and remains part of device acceptance.

Tests use smaller in-memory schemas for focused model coverage; the reset suite uses the production schema through the production factory. The production-schema migration smoke test is now present; a physical installed-store check is still required before installing this schema change over an existing device store.

## Today presentation merge

ContentView reads imported occurrences from CalendarSetupModel and app-owned activities through SwiftData queries. It passes those values, the selected day, the selected person, and the reference time into TodayPresentationInput. Production uses the input's default current calendar; deterministic tests can inject another calendar. The input filters both sources before constructing TodayTimeline.

TodayCardItem is the presentation union:

- calendar(ActivityOccurrence);
- minder(MinderActivity);
- trip(TripTodaySegment);
- importedTask(TrustedTaskTodayCard).

TodayTimeline filters inactive imported items, orders both sources by start, separates all-day items, and partitions timed items by attention role. Minder-owned and imported `myDay` items can derive:

- one current item;
- concurrently active items;
- one Up Next item;
- Earlier;
- Later.

Imported `reference` items remain chronological in a separate Today section but cannot become current, concurrent, Up Next, Earlier, or Later. All-day items remain visible and do not lead the timed hierarchy.

The selected person filter uses imported childName values and MinderActivity people values. Since #35 (`4689281`, 2026-09-23) Today cards no longer carry the source and authority line; Activity details shows the exact Calendar source or Minder and the read-only or editable authority.

Right Now and Up Next remain the primary time hierarchy. The legacy `DayAheadBrief` **Looking ahead** card is gone; `2299c28` replaced it with the **Minder noticed** shelf (`MinderNoticeShelf`). The accepted [Day Ahead redesign](day-ahead-local-slice.md) defines that shelf's typed, exact-target **Minder noticed** insights: Slice 1 is only the enabled, local-packing `departurePacking` route. Text-location review, source conflict, schedule conflict, and leave-time notices remain deferred until each has an explicit, proven review/detail route. It adds no notification, network request, Calendar write, source mutation, background location use, or automatic action.

`LocalUndoQueue` owns one visible local reversal at a time. Each entry captures its exact pre-change snapshot and target description; later entries wait visibly rather than replacing an available reversal. Undo and Keep advance only that queue. It is a short presentation queue, not a global undo history. Local completion, packing, appearance, attention, context, routine application, and Review Sweep save use this mechanism. Destructive, broad, imported-detail, dirty-draft, external, permission, notification, and Calendar-adjacent actions retain their own confirmation or review boundary.

Travel guidance attaches when Up Next is an imported ActivityOccurrence with an exact EventKit destination or a location that contains a recognized street address (`hasRoutablePlace` in `ContentView.swift`). A MinderActivity keeps only a location string, so it cannot yet request a safe MapKit route.

## Home Screen widget seam

FP-15 is implemented locally as a static WidgetKit extension. `ContentView` publishes a whole-day projection after Calendar preparation, foreground refresh, and relevant activity-state changes. The projection removes canceled, inactive, completed, and `reference` calendar items before writing one atomic JSON snapshot to the existing App Group. A role change participates in the snapshot state key, so saving it republishes the widget projection.

The extension never opens EventKit or SwiftData. Its snapshot contains only activity ID, source, title, emoji, start, end, and all-day state. It intentionally excludes people, locations, notes, packing, reminders, tasks, access codes, and medical details.

`MinderWidgetSnapshotPolicy` chooses a timed activity in this order:

1. an active activity for **Right Now**;
2. otherwise the first future activity for **Up Next**.

All-day items do not displace a timed current or next action. Completed and canceled items do not appear. Empty, stale, and unavailable states remain distinct. A snapshot becomes stale after 30 minutes unless an earlier activity start or end creates a timeline boundary.

Activity taps use `minder://activity?source=calendar|minder&id=...`. Calendar IDs are exact occurrence keys; Minder IDs are UUIDs. The host refreshes before resolving an imported activity and shows an honest unavailable message if that exact identity no longer exists. Non-activity states route to `minder://today`.

The widget supports small and medium families. Dynamic Type fonts, explicit status words, relative update text, and an accessibility summary avoid color-only or unlabeled meaning. Activity content is marked privacy-sensitive for locked-device redaction. Source and simulator tests, device provisioning/signing/install, distribution export, Beta Review, and tester availability exist. Home Screen rendering, refresh, redaction, deep-link, Dynamic Type, VoiceOver, external build-4 installation, and acceptance remain open.

## Travel and notification receipts

ActivityTravelModel coordinates a one-shot Core Location request and AppleMapKitDriveTimeCalculator. It stores no origin coordinate. It accepts only an exact EventKit destination, distinguishes unavailable permission/service/accuracy/location/route states, and uses an activity/destination fingerprint so an older or mismatched result cannot replace the current state.

TravelEstimate carries:

- exact occurrence key;
- destination fingerprint;
- expected travel seconds and distance;
- departure and arrival dates;
- calculation time.

The view treats an estimate as stale after ten minutes. Open Maps uses the same exact destination.

LeaveAlertPlanner requires an active, timed activity, an exact destination, a matching fresh estimate, and a future delivery time. It derives a stable notification identifier from the exact occurrence key.

LeaveAlertReceipt persists the source start, destination fingerprint, calendar identifier, activity title, arrival target, estimate time, and delivery details. On refresh or app activation, ContentView cancels a receipt when the exact source occurrence is gone, canceled, moved to a different start, or has a different destination; an occurrence outside the refresh interval remains unknown rather than falsely removed. Recalculation replaces the same local notification. Before a confirmed alert is scheduled, the planner revalidates the current occurrence and matching destination/fresh estimate, preventing a stale or moved confirmation from creating an alert.

The notification's own content carries what a person can judge against reality instead of a generic "Time to leave": `LeaveAlertContent.make(plan:)` composes the activity title, the leave-by clock time, the arrival target the leave time works backward from, and the clock time the estimate behind it was taken — `UserNotificationLeaveAlertScheduler.replace(with:)` uses this for the scheduled request's title and body, and stamps the request's `userInfo` with the plan's occurrence key so a tap can resolve the activity without a live receipt query. This closes the highest-harm finding of the 2026-09-03 product audit: a stale alert firing hours after its source calendar event moved, with no way for the reader to tell.

Because a `BGTaskScheduler`/background-refresh mechanism remains out of scope (ADR-0004's "background work cannot be a correctness dependency," reaffirmed by ADR-0008 line 47; a background refresh option is drafted, not accepted, in [ADR-0018](../decisions/0018-leave-alert-reconciliation-outside-the-foreground.md)), reconciliation only runs at launch, on `scenePhase == .active`, and now at two more points that need no background execution:

- **Foreground delivery.** `LeaveAlertForegroundVerifier` is a `PersonalSyncPushRouter`-shaped callback bridge: ContentView registers a handler once at launch, and `MinderNotificationDelegate.userNotificationCenter(_:willPresent:)` asks it whether a firing leave-alert identifier should still present. The handler runs `LeaveAlertForegroundPresentation.decide`, a pure wrapper around `LeaveAlertReconciler.decision` evaluated one second before the receipt's own delivery time — the real current time would trip the reconciler's own expiry guard against every alert that is legitimately firing right now, since a notification's delivery time is never in the future at the moment it presents. On suppress, ContentView cancels the receipt the same way the periodic sweep does and shows the specific cancellation message instead of the banner. This only covers the case where Minder is already foregrounded when the trigger fires; it cannot correct an alert while the app is closed, which is exactly the gap ADR-0018 evaluates.
- **Tap routing and specific cancellation copy.** `MinderNotificationDelegate.userNotificationCenter(_:didReceive:)` reads the occurrence key back out of the notification's `userInfo` and opens it through the same `MinderWidgetDeepLink` scheme a Home Screen widget tap uses, so the tap lands on the exact activity rather than just foregrounding Today. Foregrounding triggers the existing `scenePhase == .active` reconciliation, which now composes a specific message per canceled activity — `LeaveAlertReconciliationCopy.message(for:activityTitle:previousStart:currentStart:leaveBy:)` — instead of one generic sentence for every reason; a moved source names both the old and new time, a canceled or removed source names the activity, and an expired receipt stays silent, matching DIRECTION.md's anti-goal against explanatory chrome. Multiple cancellations in one pass join as one message, one activity per line.

At `d6359e8`, 8 deterministic travel tests, 9 deterministic leave-alert tests, and the mixed-day no-invented-travel UI regression passed serially in 44 seconds; an unsigned simulator build passed in 14 seconds. The travel code is included in exact `8f34aa8`, which was signed, installed, and launched on the test iPhone 16 Pro on 2026-08-22. The process remained present for more than 20 minutes. This proves launch stability only. Physical permission, live MapKit/Core Location, Maps handoff, delivery, replacement, and cancellation acceptance remain open. The S8 leave-alert-honesty slice adds 6 further deterministic tests (15 total in `LeaveAlertServiceTests`) covering content composition, foreground present/suppress decisions, and cancellation-message composition; a full serial run and simulator/physical delivery of the new content, foreground suppression, and tap route remain open. See [Native test strategy](native-test-strategy.md).

## Setup and settings

MinderWelcomeView explains that Calendar is optional and source events stay unchanged. Continue immediately requests Calendar access; the person can refuse on the system prompt. There is no skip that delays that request. Location and notification prompts are deferred until the user requests travel or an alert.

CalendarSetupView handles explanation, selection, unavailable calendars, denial, and Settings recovery. MinderSettingsView reports Calendar selection, notification state, location state, the read-only boundary, local data reset, and the **Minder noticed** section. Its **Packing notices for departures** row shows Enabled or Muted and carries a matching VoiceOver value. It authorizes no notification and no Calendar change.

Today is the root. **Routines** is in Today's **•••** menu and opens the local routine library. There are no placeholder tabs for accounts, contacts, or parent review.

## Share extension seam

FP-14 is partially implemented. The `8f34aa8` foundation accepts selected plain text, one web URL, or one image. Build 4 also accepts one PDF, RTF, HTML, or plain-text file. Text and links use deterministic parsing. Appointment-message parsing prefers the appointment block over unrelated SMS headers and keeps the nearby title, date/time, and named place for editable review. Images use bounded, on-device Vision recognition and retain extracted text, provenance, privacy copy, and uncertainty for review; the source image is not retained.

### Travel provider-action capability seam

`MinderShared/TravelIntakeFoundation.swift` resolves provider actions through the fail-closed `TravelProviderCapabilityCatalog.production` in `MinderShared/TravelProviderCapabilityCatalog.swift`. Gmail and Navan are `exactSharedURLOnly` with `observed` evidence, United and American are `implementedOnly`, and Marriott and Hilton are `unsupported`. The small hard-coded `ProviderCapability` lookup described next is the earlier state. `TravelIntakePresentation` preserves an exact shared HTTPS URL before considering that lookup. The deterministic tests prove this implementation behavior. They do not prove that either generic entry opens from a real app or browser, and the Travel Week phone run found no safe Share action in Gmail, Navan, or United for Nino's live confirmation.

Slice 0 replaced that lookup with the version-controlled fail-closed catalog defined in [Minder assistant design](minder-assistant-design.md#travel-provider-capability-catalog--required-slice-0-repair). The American and United entries stay implemented-only until current physical evidence permits them. The catalog is deliberately data-shaped so a reviewer can inspect a provider action without reading parsing code:

```text
TravelProviderCapability {
  provider
  supportedInputs: [share | manualPaste | sharedHTTPSURL]
  action: exactSharedURLOnly | fixedGenericEntry(HTTPS URL) | none
  fallback: copyProviderAndConfirmation | noExternalAction
  owner
  evidenceState: observed | implementedOnly | validated | expired | unsupported
  lastValidatedAt
  reviewDueAt
}
```

The runtime rule is fail closed. An exact HTTP(S) URL from the selected Share envelope remains usable as that exact source. Otherwise the registry can emit a generic entry only when its evidence state is `validated`, its owner and both dates exist, and its review date is current. Missing, expired, unsupported, or failed entries return their fallback. The registry never constructs a provider URL, custom scheme, or universal link from confirmation, flight, hotel, account, or traveler data.

Catalog maintenance is an acceptance task, not a string edit. The owner must physically recheck both the fixed action and fallback on a named iPhone before adding or renewing an actionable entry. A failed recheck removes the action and leaves the copy/no-action fallback; it does not trigger a guessed replacement. This applies with special force to Gmail, Navan, Marriott, and Hilton, for which Minder must never generate a reservation link. The registry is integrated. Its American and United entries remain implemented-only until physical receipts exist.

Readable-document intake uses the provider's temporary file representation. It reads at most 10,000,001 bytes so a file over the 10,000,000-byte limit fails before extraction. PDFs must be unencrypted, permit copying, and contain no more than 100 pages. Their text is read page by page and stops when the 64,000-byte proposal limit is crossed. RTF uses the attributed-string importer. HTML uses a local bounded tag and entity parser that removes scripts and styles without a web view, base URL, linked-resource load, or network request. Plain-text files use UTF-8 or UTF-16 decoding. The result keeps extracted text, declared type, on-device provenance, and formatting or PDF-order uncertainty. It does not keep the provider URL or original document bytes.

Optional per-item consented AI interpretation remains unimplemented. No content is disclosed to a hosted service, and a document can never create an activity without the same editable Share-sheet review.

`AssistantProposal.swift` is a local fixture-only foundation for a later consent and review flow. It represents one exact intake envelope, uncommitted draft, imported occurrence, or Minder activity without title matching. The preflight holds only field names, an opaque fingerprint, and a non-content input-length bound. A consented receipt retains the exact boundary; declined and cancelled receipts retain only target, decision, and decision time. A fixture proposal must match that boundary and uses typed values plus bounded local evidence. Validation rejects an undisclosed field, mismatched fingerprint or target, unsupported/failed state, type mismatch, and out-of-range evidence before any future review surface can see it. The file imports only Foundation and does not persist anything, create a network request, receive email, inspect Calendar, or mutate Minder data.

`AssistantProposalReviewFixture`, `AssistantProposalReviewPresentation`, and `AssistantProposalReviewFlow` exercise that boundary under the synthetic pilot-day launch, and the same flow is reached from the exact-target host (`OnDeviceAssistantSelectedItemReviewHost`). The preflight shows the exact opaque target, task, local field names, and clear no-send/no-save/Calendar-unchanged copy. A person may remove a field before Continue. The flow creates its local preview and consented receipt only at Continue; a changed field set mints a new request identity, so the original fixture response becomes unavailable and cannot expose editable fields. An unchanged valid fixture can show editable local strings with evidence summaries. **Save to Minder** creates a Minder-only draft and records an `AssistantReviewAuditRecord`; it appears only while `saveIsAvailable` holds, which since #29 requires every field to be resolved. Calendar does not change: #37 proves Save from an imported event leaves the event unchanged. The review has no Review later, Share command, EventKit, email, or provider action.

`AssistantFixtureProposedField` now carries a required nonempty local reason. `AssistantProposalReviewPresentation` preserves ambiguous and missing fields as unresolved presentation items rather than omitting them. `AssistantProposalUnresolvedFieldView` names **Needs your choice** or **Not found**, includes the reason and evidence state, and deliberately exposes no candidate value. The synthetic unresolved fixture contains both unresolved states beside validated known values. Overall unsupported and failed proposals still use the unavailable presentation. Manual field text is local review state until **Save to Minder**; no code uses it for Calendar, Share, email, network, or provider work.

`OnDeviceAssistantProposalGenerating` is an isolated local-only extension point. On iOS 26, `SystemOnDeviceAssistantProposalGenerator` creates a fresh `LanguageModelSession` only after the person explicitly chooses the synthetic-pilot action. Its `@Generable` transport output contains only optional title, optional location, and note strings; `OnDeviceAssistantProposalMapper` then normalizes those values, assigns the existing selected-text evidence bound, marks on-device provenance, and invokes the normal fixture-proposal validator. On iOS 17–25, or when the system model is unavailable, the factory returns an in-memory unavailable generator with local explanation. No Foundation Models object, selected text, prompt, transcript, output, or receipt is persisted. The adapter has no tool calling, provider, cloud, email, analytics, EventKit, Calendar query, SwiftData, Share queue, or Save/mutation capability. The synthetic screen has only explicit analysis, cancellation, and Close; it does not retry automatically or run on appearance or relaunch. Simulator fallback checks do not establish real Apple Intelligence availability or inference.

`OnDeviceAssistantUITestGenerator` exists only inside `#if DEBUG`. Factory launch arguments select deterministic available or deferred responses for UI tests; production selection still reaches only the system adapter or local unavailable fallback. The deferred fake supplies a ten-second cancellation window, allowing the UI receipt to observe Progress then Close without producing a draft. It has no Foundation Models, network, storage, Calendar, Share, or Save capability.

The focused simulator workflow closes during that cancellation window, reopens the sheet, and finds available Start with neither progress nor draft. It proves only the test seam and presentation reset; it does not request the system model or establish physical model behavior.

The implemented seam is:

    user-selected text, URL, image, or readable file in iOS Share sheet
      -> type-specific local adapter
      -> editable review inside the Share sheet
      -> Add to Minder: durable finalized command
      -> host exact-once import by command UUID

    secondary path
      -> Review later in Minder: durable pending draft
      -> one stable host review sheet
      -> save, keep, or discard
      -> next eligible queued draft

The extension stores a finalized command before calling `completeRequest`. The host uses the command UUID as the activity import identity, so an interruption after save but before acknowledgment does not duplicate the activity. Explicit Review later items do not expire before review. Save, keep, and discard replace the current shared route inside one stable sheet, avoiding SwiftUI dismissal races between queued items.

The extension handles only user-selected content. It does not passively inspect Messages or an inbox, fetch URLs, use cloud OCR or hosted AI, programmatically launch the host app, or mutate Calendar. The App Group and host, Share, and widget App IDs are provisioned. Build 4, including the readable-document adapter, is installed and launched on Nino's phone and available through TestFlight. Real provider activation, App Group handoff, Vision or document accuracy, SMS extraction, and process relaunch remain unproven.

## Current Travel Week local intake and reviewed Trip contract

This is a local extension of the Share seam. [TravelIntakeFoundation.swift](../ios/Minder/MinderShared/TravelIntakeFoundation.swift) owns the deterministic flight and lodging proposal parser. [ManualTravelIntakeFlow.swift](../ios/Minder/Minder/ManualTravelIntakeFlow.swift) and [ManualTravelIntakeReview.swift](../ios/Minder/Minder/ManualTravelIntakeReview.swift) provide an explicit paste path when a source app offers no useful Share action. `MinderActivityEditor.swift` exposes **Paste a travel confirmation**, and `ContentView.swift` routes the reviewed draft into ordinary editable review before explicit save. `Trip`, `TripSegment`, `TravelSourceReference`, `TravelUpdateProposal`, `TripReviewFlow`, and `TripTodayProjection` now persist and project reviewed local travel. The local path uses no account, provider connection, mailbox access, URL fetch, Calendar write, or live provider state.

At exact feature commit `194fd11`, three focused manual-review tests and one simulator UI review/save flow passed. That flow did not terminate or relaunch. No physical build containing the manual-paste slice has been installed or accepted.

| Shape | Purpose and required conceptual fields |
| --- | --- |
| `Trip` | One reviewed local itinerary: stable `id`, title, ordered segment IDs, local creation/update timestamps, and a reviewable source fingerprint. |
| `FlightSegment` | One scheduled flight: carrier, flight number, confirmation display value, origin/destination airport codes, scheduled departure/arrival instants with original timezone identifiers, duration when supplied, and optional reviewed seat/terminal/gate/baggage text. |
| `LodgingSegment` | One stay: provider/property name, confirmation display value, check-in/out instants with timezone identifier, address, phone, and optional safe directions/call metadata. |
| `TravelSourceReference` | Provenance for one selected item: provider label, received-at time, bounded selection fingerprint, exact shared URL only when present, and retained-field/source-span summary; no raw mail body or attachment bytes. |
| `TravelProviderCapabilityCatalog` | Typed versioned catalog. Production American and United entries are `implementedOnly` and therefore non-actionable; an exact supplied HTTPS source URL remains available. |
| Validated capability entry | Future state only: provider label, capability kind, validated provider-entry URL if any, fallback, evidence version/date, and expiry/review date. |
| `TravelUpdateProposal` | An unresolved re-share comparison: proposed Trip fields, source reference, dedupe key, changed fields, conflict reason, and requires-review state. |

The current parser accepts only bounded Share content and uses deterministic travel identifiers, labeled fields, and airport codes. Missing or ambiguous schedule facts stay visibly unresolved and the activity remains editable. `ReviewedWallTimeResolver`, `TravelUpdateProposal`, and `TripTodayProjection` now resolve reviewed local wall times, preserve original timezone identifiers, order segments, and compare re-shares without title matching. They fail closed for ambiguous or nonexistent wall times.

The Trip implementation creates no segment when source timezone, segment order, or date association is ambiguous. It preserves an absolute instant plus source timezone; display and Today cues use that source timezone, never the phone's current zone. `Trip` ordering uses reviewed departure/check-in time, then stable segment ID. A duplicate has the same provider label, normalized confirmation or flight identifier, and scheduled time window; it opens the existing Trip for review instead of saving another copy.

```text
selected Share content
  -> deterministic local travel proposal
  -> editable review and uncertainty resolution
  -> explicit save to local SwiftData
  -> Today items with a safe action

later re-share
  -> dedupe / field comparison
  -> TravelUpdateProposal
  -> explicit review before replacing local fields
```

Current action resolution is ordered: an exact HTTPS URL supplied by the Share or manual-paste input opens as **Open source**; otherwise a catalog entry must be current and `validated`; otherwise no provider action appears. Production American and United entries are intentionally non-actionable. Trip details add reviewed **Directions** and **Call** handoffs, each with an explicit confirmation surface that displays the exact reviewed address or number before leaving Minder. Confirmation codes never construct URLs. Check-in, change, cancellation, digital key, payment, and flight status are never invoked by Minder.

For recognized travel input, store normalized reviewed fields and minimum source provenance; neither the finalized cross-process command nor the saved activity retains selected confirmation text, an attachment, credentials, or a provider token. The pending draft exists only until review is finalized or discarded. The existing generic Share flow may retain its bounded raw selection and has its own retention contract. Model or AI parsing is disabled by default and not a dependency. Reject or hold for review: unsupported link; confirmation without a durable link; ambiguous timezone or segment; stale, duplicate, or conflicting re-share; and any source action outside the safe list.

| Source-action state | Stored value | Review and Today behavior |
| --- | --- | --- |
| Generic entity detection | Recognized flight number only | Current: no action. Future: may show a status suggestion without claiming an exact booking or provider-app handoff. |
| Exact source URL | URL supplied by the selected Share payload | Show **Open source** after scheme and safety validation. |
| Implemented-only provider-entry URL | Typed catalog entry lacking current physical validation | Suppress the action. Do not treat it as supported or use it to close a gate. |
| None | Provider label and reviewed display identifiers only | Show information and Copy confirmation; offer no deep link. |

The typed catalog includes owner, evidence state, device-test date, review date, and fallback fields. Production entries deliberately lack current validation, so they fail closed. Before either generic action is available, a named owner must record current device evidence, validation and review dates, and fallback. Removing an expired or failed capability removes the action; it must not substitute a guessed URL.

### Travel Week test and evidence matrix

| Behavior | Source or unit evidence | Simulator evidence | Physical iPhone acceptance gate |
| --- | --- | --- | --- |
| Flight and lodging extraction | Current focused fixtures cover deterministic recognized flight/lodging fields and no-model parsing; an importer test saves reviewed facts without the selected confirmation text. Timezone association remains a Trip increment. | At `194fd11`, three `ManualTravelIntakeReviewTests` and one UI flow passed. The UI flow pastes a recognized flight, reviews it, enters ordinary activity review, and saves. It does not relaunch. | Use a supported real Share or explicit manual paste, correct the reviewed fields, save, force-close, relaunch, and verify. No exact source link is required when the input supplied none. |
| Ordering and duplicate/update rules | `TripPersistenceTests`, `ReviewedWallTimeResolverTests`, and `TripReviewCompletionCoordinatorTests` cover create, update, reject, accept, stale/ambiguous paths, source-ordering, rollback, and `96e6338` saved-once completion. `LocalSuggestionTests` covers the field-scoped evidence digest. | No valid Trip create/select/append UI receipt yet. | Save one Trip, terminate/relaunch, then re-share an update without duplicate creation. |
| Safe actions | `TravelIntakeFoundationTests` cover exact HTTPS precedence and non-actionable production catalog entries. `TripSafeActionReviewFlowTests` cover confirm/cancel, expiry, malformed values, and exact address/phone formatting. | No device handoff receipt. | Open an exact URL only when the Share or manual-paste input supplied it. Confirm Directions and Call from reviewed lodging values. An absent safe action is acceptable. Any inferred action or implementation-only generic action is a stop. |
| Privacy and authority | Tests assert pending selection cleanup and no Calendar/provider mutation | No unsupported action appears after review | Inspect the completed path; no prompt for a provider account, mailbox, Calendar write, or consequential action. |

Implementation order is intentional:

1. Define the shared travel proposal and pure deterministic parser. **Implemented in the foundation and displayed in Share, manual-paste, and host review.**
2. Persist reviewed Trips and update proposals with stable IDs, review decisions, and source references. **Implemented in source. `6c61bfd` proves migration from a same-store `ac6e748`-shape fixture and corrupt-store fail-closed behavior; physical installed-store migration and valid Trip UI proof remain open.**
3. Project saved segments into Today without changing the Calendar merge authority. **Implemented in source; device timezone/accessibility proof remains open.**
4. Replace the hard-coded provider lookup with the fail-closed capability registry. **Implemented in source; generic entries remain suppressed until physical validation.**
5. Add reviewed Directions and Call. **Implemented in source; device handoff acceptance remains open.**

Do not add provider-specific scraping, private URL schemes, or a background refresh to make a fixture pass. An input that cannot satisfy this contract remains a normal Share draft or is rejected with its reason.

## Appearance color contract

`ActivityColor` preserves the four legacy raw values and accepts normalized custom `#RRGGBB` values. Imported series and Minder-owned activities use the same 12 presets, system color picker, accessible hex field, and Minder defaults of `✨` plus Lavender. Storage and swatches preserve the selected color. Timing text derives a same-hue contrast-safe accent for the actual light or dark card surface, so a valid pale color such as white cannot erase schedule text.

## Current coupling risks

ContentView.swift is 5,876 lines at `9b2c10c`. It was 2,938 lines after the Today presentation extraction at `fe97290`, down from 3,200 lines immediately before that change. It still owns:

- SwiftData queries;
- Today queries, rendering, navigation, and action routing;
- setup and settings routing;
- local overlay mutations and Undo;
- unmatched-detail handling;
- activity mutations;
- travel and alert reconciliation;
- UI-test seeding;
- most visual sections.

The pure day/person filtering, mixed-source union, and timeline grouping no longer live at the bottom of the root view. ContentView still combines routing, persistence mutations, device services, and most visual sections, so unrelated changes can still converge on the same file.

One adjacent risk remains: TravelGuidanceView constructs the concrete notification scheduler, which limits deterministic service and UI testing.

## The Today presentation boundary is extracted

Source `fe97290` completes the bounded refactor identified by the prior architecture review:

1. TodayCardItem and TodayTimeline each live in a dedicated pure Swift file;
2. TodayPresentationInput receives imported occurrences, Minder activities, selected day, selected person, reference time, and an injectable Calendar that defaults to the current calendar;
3. ContentView remains responsible for navigation, rendering, SwiftData mutations, and device services;
4. the pure input returns current, concurrent, Up Next, all-day, Earlier, Later, and Reference groups without opening SwiftData or a device service.

The extraction preserves exact imported occurrence keys and Minder UUIDs. A deterministic unit test proves filtering by exact selected day and selected person before grouping. Focused model, widget, and mutation-bearing UI workflows, the full serial suite, and an unsigned simulator build pass on this source.

No broader architecture rewrite is authorized by this change. The next product capability is not dependency-ready in source: FP-10 still needs an identity, shared-persistence, and approval-authority implementation decision. [ADR-0011](../decisions/0011-separate-personal-sync-from-household-collaboration.md) now separates a proposed Apple-managed personal-sync path from later household collaboration; it grants no CloudKit/container/account implementation authority and preserves physical validation as a separate open gate. The [AI consent and proposal contract](minder-ai-consent-proposal-contract.md) and [email-forwarding contract](minder-email-forwarding-contract.md) define prerequisites only; each still needs an ADR that selects provider, backend, identity, retention, and abuse terms before implementation.

## Governing decisions

- [ADR-0001](../decisions/0001-pilot-and-product-boundary.md) — caregiver workflow is an entry point, not the product boundary
- [ADR-0002](../decisions/0002-calendar-authority-and-input-safety.md) — source-calendar authority and review-before-save
- [ADR-0003](../decisions/0003-use-blueprint-lean.md) — Blueprint owns evidence and decision continuity
- [ADR-0005](../decisions/0005-commit-to-build-and-use-feedback-for-direction.md) — feedback shapes priority rather than deciding whether to build
- [ADR-0006](../decisions/0006-use-swiftui-for-ios-first-pilot.md) — SwiftUI, iOS 17, EventKit, SwiftData, MapKit, and local notifications
- [ADR-0007](../decisions/0007-use-minder-as-working-product-language.md) — Minder product language and native rename
