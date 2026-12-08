# Minder native test strategy

Status: Active baseline

**Current gate, 2026-09-25.** The release gate for 1.0.4 (42) is `MinderTests`, `MinderUITests/CalendarHandoffUITests`, and 17 trusted-day and Today UI tests: 1,360 passed, 0 failed, 0 skipped, on an iPhone 17 Pro Max iOS 26.5 simulator, at release commit `b9ea50c0` ([E-TF-42-GATE](evidence/xcresult/e-tf-42-gate.json)). The release gate for 1.0.2 (40) and 1.0.3 (41) was `MinderTests`: 1,331 passed, 0 failed, 0 skipped, on iOS 26.5 simulators. The 1.0.2 gate also ran `MinderUITests/CalendarHandoffUITests` ([E-TF-40](evidence/testflight-build-40-2026-09-23.json), [E-TF-41](evidence/testflight-build-41-2026-09-24.json)). On a fresh simulator that pair failed in order until `eaf4140` (2026-09-25): Calendar's first-run permission prompts from the first test covered Minder in the second ([receipt](evidence/trusted-day/debug-default-trust-mount-2026-09-25.md)). The 2026-09-23 UI baseline triage updated 31 failing UI tests to the current contract ([ui-test-baseline-2026-09-23.md](evidence/ui-test-baseline-2026-09-23.md)). Pass counts and build numbers further down are the receipts of their own dates.

**Trusted Day flags in DEBUG, 2026-09-25.** A DEBUG launch with no scenario seed and no pilot day takes `TrustedDayFeatureFlags.calendarTrustMount`, the flag set Release ships (`MinderApp.swift`). A UI test whose Calendar fixture completes a current read (`connected-event`, `connected-empty`, `stale-detail-review`, `missing-occurrence`) therefore renders Today through the trusted projection, as production does since ADR-0020. `unavailable-calendar`, `no-access`, and `denied-access` render the original Today in DEBUG and Release alike, because the freshness policy mints nothing for them. A scenario seed brings its own flags. Pilot and App Store days stay flags-off, because they pin the reference clock. The full `MinderUITests` target on a fresh iOS 26.5 simulator at `eaf4140`: 138 test cases, 133 passed, 4 skipped, and 1 failed, an Ask Minder test on a pilot day that then passed three isolated re-runs. `MinderTests` passed 1,329 of 1,329. After merging #50 and #47, the merged head `29e9757` passed a focused 45-test set and 1,336 of 1,336 `MinderTests` ([receipt](evidence/trusted-day/debug-default-trust-mount-2026-09-25.md)).
Platform: SwiftUI, iPhone-first, iOS 17 minimum
Requirements map: [Minder requirements traceability](requirements-traceability.md)

## The strategy proves one claim at a time

Minder has several evidence layers. They are not interchangeable.

| Evidence layer | What it can prove | What it cannot prove |
|---|---|---|
| Source inspection | A boundary or implementation exists | That it compiles, behaves correctly, or is usable |
| Unit test | Pure rules, identity, validation, persistence, and state transitions | SwiftUI rendering, system prompts, device services, or human comprehension |
| Service or integration test | An app boundary coordinates its collaborators with deterministic fakes | Live EventKit, MapKit, Notification Center, or OS behavior |
| SwiftUI or UI test on simulator | Visible hierarchy, navigation, labels, focus hooks, and local persistence in a controlled process | Physical permission prompts, live route quality, notification delivery, or tester access |
| Simulator build | The app target compiles and links for a simulator | Test behavior, signing, install, or device APIs |
| Physical install | Signing, installation, and installed-app listing on one device | Launch, migration, or any app behavior |
| Physical launch | The installed app starts on the named device and OS | Any feature not exercised after launch |
| Physical behavior test | The named behavior worked on the named device and OS | TestFlight processing, another tester, or broader compatibility |
| Archive and upload | A distribution artifact validated and reached App Store Connect | Beta App Review approval or tester availability |
| External Beta App Review | Apple approved that build for the configured external group | That a tester received, installed, or accepted it |
| Tester delivery | The build was available to and installed by the named tester | That the tested slice met its user outcome |
| Tester acceptance | The named person completed the named task against the named build | General product success beyond that task and build |

Release build 4 carries product source `2b2698b` at repository `main` commit `6b3dbf6`. Eight widget contract tests plus one exact deep-link UI workflow passed in 76 seconds. The later readable-document gate passed 47 Share, image, document, and handoff tests in 22 seconds, and three save, keep, and discard Share UI workflows passed together in 108 seconds. The exact-source full serial suite passed in 727 seconds with 185 tests, zero failures, and zero skips; its unsigned simulator build passed in 9 seconds.

FP-16 source `a8d04bb` postdates build 4. Its focused source-role gate passed 58 model, Today, and widget tests in 33 seconds, followed by three save/cancel/relaunch and mixed-day UI workflows in 63 seconds. The full serial integration suite passed in 776 seconds with 190 tests, zero failures, and zero skips. The unsigned simulator build passed in 16 seconds. Build 5 contains this source and is valid for the existing internal all-builds group. These receipts do not prove physical role assignment, widget rendering, external TestFlight delivery, accessibility, or human usefulness.

FP-13 Unscheduled source `2896381` postdates build 5. Fourteen model tests plus two UI workflows passed together in 157 seconds. They prove create discard and relaunch absence, visible Unscheduled placement, save and relaunch persistence, canceled reschedule and relaunch preservation, timed next-day reschedule with prior-day absence, valid all-day reschedule, and identity through snapshot, duplicate, remove, and restore. The full serial integration suite passed in 904 seconds with 193 tests, zero failures, and zero skips. The unsigned simulator build passed in 14 seconds. These receipts do not prove physical Unscheduled behavior, large text, VoiceOver, dictation, installation, distribution, or acceptance.

FP-11 default-appearance source `987a5c0` postdates build 5 and FP-13. Its final focused gate passed 36 tests in 184 seconds with zero failures and zero skips. The two UI workflows perform custom save, terminate, relaunch, canceled reset, another relaunch, confirmed reset, and a final relaunch for imported and Minder-owned activities. The exact-source model tests prove narrow mutation and Undo. The final full serial integration suite passed in 1,057 seconds with 197 XCTest cases, 200 recorded test runs, zero failures, and zero skips. The unsigned simulator build passed in 16 seconds. These receipts do not prove physical behavior, existing-store migration, VoiceOver, Dynamic Type, increased contrast, signing, installation, distribution, or acceptance.

Today presentation-boundary source `fe97290` postdates FP-9. Sixteen model tests passed in 20.49 seconds; nine widget tests plus five mutation-bearing UI workflows passed in 63.31 seconds. The full serial integration suite passed in 1,644.40 seconds with 207 logical XCTest cases, 210 expanded runs, zero failures, and zero skips. The unsigned simulator build passed in 20.36 seconds with the Share and widget extensions embedded. These receipts prove behavior preservation in source and simulator only. They do not prove signing, phone installation, launch, physical behavior, accessibility, TestFlight delivery, or acceptance.

Build 4 separately proves distribution and device layers. Xcode registered and provisioned the widget App ID plus shared App Group; the signed Debug build completed in 24 seconds, installed on the paired test iPhone 16 Pro, and launched to Today through iPhone Mirroring. The 31-second archive and 28-second App Store export succeeded. App Store Connect reports processing `VALID`, Beta Review `APPROVED`, and internal plus external states `IN_BETA_TESTING`. Tester A and Harper are individually assigned. Tester A is invited; Harper's row still reports build 2 installed. Tester B remains invited to build 3. No widget Home Screen rendering, real Share provider, external build-4 installation, or acceptance is proven.

Build 5 separately proves archive, upload, processing, and automatic internal-group availability only. The 28-second archive used release commit `a37f01c` with product source `a8d04bb`. A local-export attempt reused the upload-only plist and unintentionally transmitted the build in 82 seconds. App Store Connect reports `VALID`, internal `IN_BETA_TESTING`, external `READY_FOR_BETA_SUBMISSION`, and not expired. No individual tester is associated with it. Automatic internal notification is enabled, but receipt is unknown. No external submission, installation, launch, behavior, or acceptance is proven. The release workflow now separates local-only and upload-only plists.

Build 3 remains the source of Nino's operator-reported unavailable-calendar recovery result. That is not an agent-observed recovery run. Real Share providers, MapKit/Core Location, Apple Maps handoff, notification delivery, VoiceOver, large text, dictation, existing-store migration, widget rendering, external build-4 installation, and acceptance remain open by Nino's direction without blocking roadmap implementation.

Assistant-proposal source `b729c2c` adds a pure local, fixture-only contract behind the future consent/review flow. Its nine focused model tests passed in 12.5 seconds. The full serial `MinderTests` layer passed 178 tests in 29.031 seconds with zero failures and zero skips. The unsigned iPhone 17 Pro simulator build passed in 19.8 seconds. These receipts prove only deterministic model validation and compilation: no preflight UI, receipt persistence, provider request, direct-email intake, Calendar access, activity mutation, physical-device behavior, accessibility, or delivery state exists.

Local review source `91566f6` adds a synthetic-pilot-only screen above that model. Six focused presentation tests passed with zero failures and zero skips. One focused iPhone 17 Pro iOS 26.5 simulator UI test passed with zero failures and zero skips in 38.374 seconds: it opens the synthetic example, requires preflight before review, exposes no Save route, then cancels. The serial `MinderTests` layer passed 184 tests in 16.844 seconds with zero failures and zero skips, and the unsigned simulator build passed in 21.53 seconds. These receipts prove the fixture UI and compilation only; they do not prove a physical device, VoiceOver, Dynamic Type, durable receipts, review later, provider/email behavior, Calendar access, or a mutation path.

Uncertainty-review source `8c3fc1a` adds contract-required reasons and displays ambiguous or missing fields instead of dropping them. The [focused model receipt](evidence/xcresult/e-focused-23-model.json) passed 17 tests with zero failures and zero skips in 26.657 seconds. The [known/stale review UI receipt](evidence/xcresult/e-focused-23-known-ui.json) passed 1 test in 33.969 seconds. The [explicit unresolved review UI receipt](evidence/xcresult/e-focused-23-unresolved-ui.json) passed 1 test in 25.842 seconds. The serial `MinderTests` layer passed 186 tests in 13.845 seconds with zero failures and zero skips; the unsigned simulator build passed in 20.06 seconds. This remains fixture UI evidence only, not a device, accessibility, persistence, provider/email, Calendar, or mutation receipt.

On-device assistant spike source `ea7cef3` adds a conditionally compiled Foundation Models adapter for iOS 26 while the project deployment target remains iOS 17. The focused [on-device assistant receipt](evidence/xcresult/e-focused-24.json) passed 5 `OnDeviceAssistantProposalTests` in 14.074 seconds: typed-output mapping and normal validation, empty-output rejection, explicit-only generation, local unavailable state, and cancellation. The forced-unavailable UI command passed in 26 seconds; it opens the synthetic-pilot sheet, verifies no auto-run, no start control, no progress state, and no Save route. The full serial 191-test `MinderTests` target passed in 21 seconds, and an unsigned iPhone 17 Pro iOS 26.5 simulator build passed in 2 seconds. These are source and fallback receipts only: the test deliberately does not request Apple Intelligence, so neither real model availability nor actual on-device inference is proven. No provider/network, persistence, Calendar/EventKit, mutation, phone install, accessibility, or delivery state is covered.

Sources `c86728b` and `9da2710` add deterministic DEBUG-only UI fakes. The final integrated [UI receipt](evidence/xcresult/e-focused-25.json) passed three selected iPhone 17 Pro iOS 26.5 simulator UI tests in 64.547 seconds with zero failures and skips. It covers unavailable fallback, explicit available Start to a validated local no-Save draft, and deferred Progress followed by Close plus a clean available reopen. The final integration branch passed the full 191-test `MinderTests` target in 21 seconds and an unsigned simulator build in 2 seconds. It does not request Apple Intelligence or prove model behavior, physical behavior, accessibility, signing, installation, or distribution.

Command examples below write only to `$TMPDIR`. Those paths are scratch, not evidence references. Capture an accepted result with `tools/capture-xcresult-receipt.sh`, verify the receipt, and commit it before deleting the bundle and DerivedData. See [Evidence retention](evidence-retention.md).

## Test layers

### Unit tests

Keep pure rules fast and deterministic:

- EventKit snapshot to ActivityOccurrence mapping
- exact occurrence identity for one-time, recurring, moved, canceled, deleted, and all-day cases
- MinderOverlay detail and packing save, edit, field-scoped remove, full-snapshot Undo, exact-occurrence isolation, and unmatched classification
- PreparationCue exact local-packing count for the next actionable My day item, source-role/all-day/canceled/completed/time expiry exclusion, singular/plural copy, and changed-packing signature; since the cue feeds the **Minder noticed** shelf, hide persistence is covered by the local-suggestion tests
- local Undo queue ordering, exact-target reversal, explicit Keep behavior, 30-second non-VoiceOver dismissal, VoiceOver retention until Dismiss or Undo, and no relaunch persistence
- Day Ahead Slice 1: exact Calendar-occurrence local-overlay and Minder-owned `departurePacking` eligibility; exclusion of imported Calendar items without local overlay ownership, Calendar-provided/Trip/suggested packing; explicit per-kind opt-in; legacy ON/OFF no-consent migration; exact hide/mute/restore and in-memory Undo transitions; one-instance-across-Today; no-brief state; source/provenance; and atomic `Looking ahead` retirement. Later blocker/conflict/ready kinds each require their own exact review route and eligibility suite before enablement.
- ActivityAppearance validation and series-scoped identity
- MinderActivity validation, persistence, duplication, removal, restore, and Unscheduled behavior
- TodayPresentationInput exact selected-day and selected-person filtering before TodayCardItem merge and TodayTimeline grouping for current, concurrent, Up Next, Later, Earlier, all-day, and visible non-leading reference items
- MapKit-independent travel freshness and destination fingerprint rules
- leave-alert planning, stable identifiers, replacement, cancellation inputs, and receipts
- setup and settings status derivation
- privacy-filtered widget projection, Right Now/Up Next selection, completion/cancellation/reference omission, stale/empty/unavailable states, refresh boundaries, supported sizes, and exact deep-link identity
- readable-document type routing, local extraction, input and output bounds, protected or unreadable failures, uncertainty metadata, and durable Review later persistence
- local assistant-preview identity, minimal non-consent receipts, consent-bound fixture provenance, typed fields, bounded evidence, and rejection of any non-reviewable proposal
- synthetic assistant preflight field removal, Continue-only receipt creation, stale-proposal rejection, no-save local review, and unavailable-state presentation
- uncertainty reason validation plus visible ambiguous/missing field rows with no candidate value, no Save route, and no target mutation
- iOS-26-gated on-device assistant transport mapping, local unavailable fallback, explicit-only action, cancellation, no-save UI, and iOS-17-target compilation

Unit tests use Swift Testing unless an XCTest-only API is required.

### Service and integration tests

Use deterministic protocol fakes around system frameworks:

- CalendarReading: access states, calendar grouping, explicit selection, bounded refresh, unavailable calendars
- OneShotLocationProviding and DriveTimeCalculating: permission, stale request, cancellation, route unavailable, exact destination
- LeaveAlertScheduling: authorization, replace, cancel, and local-receipt rollback when persistence fails
- SwiftData: one in-memory ModelContainer with the production schema for schema interaction and migration smoke coverage

The production EventKit adapter remains structurally read/refresh-only. Tests must fail if a source-event save, remove, or commit seam is added without a new authority decision.

### SwiftUI and UI tests

Simulator UI tests cover visible contracts with deterministic launch fixtures:

- first launch and Calendar explanation before the permission action
- Today as the root after setup
- Settings navigation and honest permission summaries
- selected-calendar, no-access, connected-empty, connected-event, unavailable, and unmatched states
- mixed personal and caregiving Today with one Right Now, one Up Next, and compact Later rows
- compact independent source/category Filters, visible attention menu plus swipe/VoiceOver shortcut agreement, and an Undo banner that does not block scrolling
- a fast vertical flick that starts on the Up Next card scrolls the day at the default size and at Accessibility XXXL, so the sideways attention swipe never holds a scroll (`testVerticalFlickThatStartsOnUpNextScrollsTheDayAtDefaultTextSize`, `testVerticalFlickThatStartsOnUpNextScrollsTheDay`)
- optional top-of-day Minder noticed shelf only when an enabled exact-target insight adds a derived blocker, conflict, or ready action; no duplicate timeline events or competing cue; Slice-1 exact packing route, Hide/Mute/Undo/Settings restore/relaunch, source labels, overflow list, unique VoiceOver action labels, 800–1,119 inline versus 1,120-point rail layouts, and `xxLarge` stacked actions
- Add to Minder empty input, review, exact save, edit, remove, Undo, and relaunch
- Minder-owned activity create, edit, duplicate, remove, Undo, Unscheduled, and day navigation
- shared Activity details for imported and Minder-owned items, with source facts visibly read-only
- exact-value activity review, Back to edit, and typed app-owned Add/Edit routing
- emoji and color save, removal, persistence, visible label, series-scoped Undo, and source-calendar boundary
- packing and notes collapsed until requested
- imported and Minder-owned packing toggles persist across relaunch, use exact identity, provide immediate feedback and Undo, and expose the selected state semantically
- the **Minder noticed** packing notice is exact and reversible, persists across relaunch, and never changes Calendar (`testMinderNoticedPackingIsExactReversibleAndPersistsAcrossRelaunch`); a hidden notice persists and can be restored from Settings (`testMinderNoticeHidePersistsAndCanBeRestoredFromSettings`)
- routine create, reorder, save, edit Cancel, delete, delete Undo, and relaunch
- routine review, apply Cancel, apply, Undo, final apply, and relaunch for one exact imported occurrence and one exact Minder UUID while every unrelated field remains exact
- Review Sweep review-before-save, outcome labels, batch-level non-blocking Undo, and retained Calendar/source/attention boundaries
- no invented travel value when no current estimate exists
- exact widget activity URL routing to the matching imported or Minder-owned Activity details
- Share save, keep, and discard workflows after document text enters the same editable proposal and queue boundary

UI tests may use synthetic data only. Normal launches never substitute fixtures for denied or absent Calendar data.

An element-existence check is setup evidence, not workflow acceptance. Every tested mutation must perform the action, confirm the saved or canceled state, terminate and relaunch when persistence is claimed, and assert the exact changed or unchanged value. Save, Cancel/discard, duplicate, delete/Undo, and retry paths receive separate assertions when the feature exposes them.

The imported detail set covers People, Notes, Reminders, and Related tasks as separate reviewed fields. `detailText` remains arrival instructions and does not stand in for imported local Notes. Routine-added imported packing items use `localPackingItems`; `packedItems` remains only the checked-state set. Every field and routine application retains the exact dated occurrence identity and a local-only Undo boundary.

### Accessibility tests

Automated accessibility checks are a first filter:

- identifiers and labels for primary controls
- 44-point minimum operating targets
- linked validation errors and accessibility focus
- color-independent state labels
- semantic toggle state for packing rows
- named Enabled/Muted state for the **Packing notices for departures** setting, plus 44-point targets for its row and for the notice's actions
- Undo-banner focus announcement, named Undo/Keep actions, and enough persistent time for a VoiceOver user to act
- heading and focus order through Today, review, and Settings
- widget role, timing, update-state, privacy, and tap-action summaries without color-only meaning

Simulator and device acceptance must also cover:

- Dynamic Type at the largest accessibility sizes without clipped controls or hidden actions
- VoiceOver reading order and action names
- VoiceOver announcements for save, remove, Undo, packing, and alert state
- increased contrast and Reduce Motion
- keyboard focus where a hardware keyboard is available

Source labels and accessibility identifiers do not count as a VoiceOver pass.

### Deterministic fixtures

PilotFixtures supplies the dated synthetic day used for stable visual and UI tests. UITestFixtures supplies permission and EventKit boundary states. A fixture must:

- use no real names, addresses, calendar tokens, medical details, or access codes
- pin every date or derive it from an injected reference date
- state whether a travel value is absent, deterministic, or synthetic
- represent both Minder-owned and imported activities when testing Today
- never appear during a normal launch
- be reset explicitly so test order cannot leak SwiftData state

Live framework behavior belongs in the physical-device set, not in a fixture disguised as live evidence.

### Physical-device acceptance

Use a disposable calendar and synthetic locations. Record device model, OS, build source, date, exact steps, and result.

Required device cases:

1. **Selected calendars.** Deny Calendar once, recover in Settings, select one disposable calendar, and confirm no unselected event appears.
2. **Occurrence identity.** Exercise one-time, recurring, moved, deleted, canceled, all-day, and parent-edited events. Confirm local details never title-match.
3. **Live MapKit travel.** Use an exact EventKit coordinate. Confirm one-shot location explanation, route source, calculated time, freshness, stale state, offline or unavailable state, and Open Maps destination.
4. **Notifications.** Confirm the delivery time before permission, deny and recover, schedule one alert, relaunch, recalculate and replace, change or remove the source event, cancel, and observe one real delivery.
5. **Manual activities.** Create, review, edit, reschedule, duplicate, remove, Undo, and retain an Unscheduled item without connecting Calendar.
6. **Mixed-day Today.** Combine personal and caregiving items from both sources. Identify Right Now and Up Next within five seconds. Confirm Later stays compact and no travel is invented.
7. **Input.** Type, paste, and use iOS keyboard dictation in the same field. Confirm only reviewed text persists and no microphone or speech-recognition permission is requested.
8. **Accessibility.** Complete the core loop at large Dynamic Type and with VoiceOver.
9. **Home Screen widget.** Add and remove both supported sizes. Verify Right Now, Up Next, empty, stale, privacy redaction, refresh transitions, exact activity deep links, large Dynamic Type, and VoiceOver.
10. **Share providers.** Share selected text, one URL, one screenshot, the SMS appointment example, and representative PDF, RTF, HTML, and plain-text files. Confirm the displayed proposal, explicit save or Review later result, exact-once host import, relaunch behavior, failure copy, and accessibility without treating source or simulator checks as provider proof.
11. **Reusable preparation.** Create, edit, reorder, cancel, delete, restore, and relaunch one routine. Apply it to one real imported occurrence and one Minder-owned activity. Confirm exact target/date copy, Cancel, Undo, final persistence, unchanged Calendar facts and non-routine fields, recurrence isolation, large text, and VoiceOver.
12. **Preparation cue.** Turn the local setting on and off. For the next real My day activity with incomplete Minder-owned packing, confirm the remaining count, exact details route, Dismiss and relaunch absence for the unchanged state, reappearance only after a changed packing state, no notification, no Calendar change, large text, and VoiceOver.

An unrun device case remains open even when its simulator test passes.

### Regression set

Every native slice runs:

1. focused tests for the changed model or feature;
2. the full MinderTests unit and service suite;
3. the relevant MinderUITests simulator suite;
4. an unsigned simulator build;
5. a physical-device regression when the slice changes EventKit, MapKit, notifications, dictation, persistence, accessibility, signing, or device-only UI;
6. the web typecheck and production build when shared product copy, prototype behavior, or traceability links changed.

Use the iPhone 17 Pro simulator on the installed iOS 26.5 runtime for the current machine baseline. A newer simulator can be added, but it does not silently replace the named baseline.

For Slice 2A and Slice 2B receipts, run the suite with Xcode parallel testing disabled. Default parallel mode can produce a host-only launch failure in its secondary cloned runner; serial runs are clean. An earlier concurrent Slice 2B run is invalidated by that host runner contention. This is runner behavior, not a product-test failure.

## Feature acceptance matrix

| Case | Automated target | Simulator target | Physical or delivery target | Current state |
|---|---|---|---|---|
| Selected calendars | CalendarSetupModel and EventKit mapping tests | no-access, connected, unavailable save/cancel/relaunch UI fixtures | deny, recover, select disposable calendar, verify bounded read | Several account sources and one live event are physical. Build 3 is installed; Nino reports its unavailable-calendar recovery passes, while denial recovery remains open. |
| Calendar source roles | Default migration, persistence, occurrence mapping, Today partition, and widget exclusion tests | exact source labels plus role save/cancel/relaunch workflows | assign real personal, work, spouse, or family calendars; inspect Today and widget; check VoiceOver and large text | Implemented-open. In one installed version-5 physical run, a selected work calendar changed from My day to Reference through **Use selected calendars**, stayed visible under **Reference calendars** without leading Right Now after a forced relaunch, then restored to My day after another forced relaunch. A separate draft discarded through **Done** reopened as My day. CoreDevice reports only 1.0 (5), so source/distribution remains unverified. **Not now**, other mixes, widget filtering, accessibility, external delivery, and human usefulness remain open. |
| Mixed-day Today | TodayTimeline mixed-source tests | mixed synthetic UI day | five-second task with Harper | Slice 1 implementation complete / implemented-open; focused and full serial simulator proof pass; five-second task, Dynamic Type/VoiceOver, existing-store migration, and current-code physical-device acceptance open |
| Packing and local-detail correction | Exact imported-overlay and MinderActivity persistence, field-scoped remove, Undo, row-pruning, and local preparation-cue eligibility/count/expiry/dismissal-signature tests | Imported and Minder-owned packing toggle UI tests; shared-detail regression; opt-in cue route, dismissal, and relaunch workflow | Toggle, Undo, relaunch, recurrence isolation, cue copy, dismissal, and route on the current iPhone build | Slice 2B implemented-open. `f7a458a` adds a local, opt-in cue dismissal for only the exact next My day item with Minder-owned packing remaining; unchanged dismissal survives relaunch, and changed packing has a new local signature. Its focused model/settings/UI simulator gate passes. Existing-store migration, Dynamic Type, VoiceOver, human task, and current-code device acceptance are open. |
| Minder-owned activities | Store validation, persistence, duplicate, restore, exact review | full create/edit/remove/day-nav/shared-detail UI loop plus Unscheduled create/discard/reschedule/relaunch | full loop on iPhone | The normal-size scheduled loop is physically proven on `8f34aa8`; exact `61738ab` additionally proves Details completion and relaunch persistence. Current source adds focused and full-suite simulator proof for the Unscheduled lifecycle and valid timed/all-day rescheduling. Physical Unscheduled behavior, accessibility, current-source installation, and acceptance remain open. |
| Live MapKit travel | 10 TravelService tests: freshness, exact destination, no-guess, request cancellation, stale-result suppression | mixed-day no-invented-travel regression | real route, freshness, Open Maps, offline and ambiguous cases | Simulator rules pass at `d6359e8`; the code is installed and launches in exact `8f34aa8`, but the physical service run remains open. |
| Leave notifications | 15 LeaveAlertService tests: plan, stable ID, receipt replacement, reconciliation, stale/moved confirmation revalidation | permission and confirmation copy | permission, replace, cancel, relaunch, real delivery | Simulator rules pass at `d6359e8`; the code is installed and launches in exact `8f34aa8`, but the physical service run remains open. |
| Dynamic Type | layout assertions where stable | largest sizes with screenshots and hittable controls | core loop at accessibility sizes | Review and Save are simulator-proven at Accessibility Extra Large in `8f34aa8`; FP-9 row controls additionally reflow and retain 44-point controls at Accessibility Extra Large in `c95fe28`. The complete core loop and device pass remain open. |
| VoiceOver | labels, traits, focus hooks | Accessibility Inspector or UI audit | core loop and announcements on iPhone | Not run |
| Share extension | Focused Share foundation, appointment-message parsing, exact-once host handoff, bounded local image-recognition, and readable-document tests; queue-presentation tests | Focused inline-review and queued save/keep/discard UI flows; unsigned host build embeds `com.ninochavez.Minder.ShareExtension` with text, URL, one-image, and one-file activation | Real Share sheet from selected text, a link, a screenshot, SMS appointment, PDF, RTF, HTML, and plain-text file examples; App Group handoff, live extraction, process relaunch, accessibility, exact review, and import | Partial in build 4: local PDF/RTF/HTML/plain-text extraction joins inline completion, durable Review later, exact-once import, image recognition, and appointment parsing. The final serial suite, signed device build/install, distribution export, Beta Review, and tester availability pass, but no real document, image, text, or link provider behavior is proven. |
| Travel Week local loop | `ManualTravelIntakeReviewTests`, `TravelIntakeFoundationTests`, `TripPersistenceTests`, `ReviewedWallTimeResolverTests`, `TripReviewCompletionCoordinatorTests`, `TripTodayProjectionTests`, `TripSafeActionReviewFlowTests`, and `MinderSchemaMigrationTests` cover explicit intake, fail-closed source actions, reviewed Trip create/update/reject/accept, saved-once completion, source ordering, wall-time ambiguity, departure/arrival projections, confirmed Directions/Call formatting, and synthetic same-store migration | Earlier manual-paste review/save UI flow passes. The later Trip create/select/append Save attempt did not finish or surface an error within five seconds and was removed. | Exact-current build: paste real Nino-owned confirmation, correct, save, force-close, relaunch; create/update one Trip; inspect departure/arrival; confirm Maps and call handoffs without completing a call; check installed-store migration, VoiceOver, and Dynamic Type | Implemented-open. Production catalog entries are non-actionable until current device evidence exists. `6c61bfd` proves only a synthetic same-store migration; provider action, Maps/call behavior, raw-input cleanup after relaunch, usefulness, and physical migration remain open. |
| Reviewed assistant and exact-target entry | `AssistantReviewedCommandTests`, `AssistantExactTargetAdapterTests`, `AssistantExactTargetEntryPresentationTests`, `AssistantExactTargetReviewOrchestratorTests`, and `MinderDataResetTests` cover review-before-save, exact target/version binding, proposal-only imported/Trip behavior, idempotency, rollback, minimal audit, and reset | The final combined gate includes exact-target return 1/1; reset UI result bundles remain invalid. | On the exact-current build, review/correct/save one uncommitted draft, relaunch, then inspect the no-save behavior for one imported occurrence and Trip segment; VoiceOver, Dynamic Type, focus return | Implemented-open. No hosted model, provider, network request, broad Calendar query, or Calendar mutation is in scope. |
| Opt-in local suggestions | `LocalSuggestionTests` and `LocalSuggestionTodayPresentationTests` cover default-off, exact Priority reviewed facts, expiry, opaque dismissal, restore history, field-scoped changed-evidence reappearance, opt-out, and reset | Final deterministic target passed 283/283 at the time; the 1.0.3 gate passes 1,331/1,331 ([E-TF-41](evidence/testflight-build-41-2026-09-24.json)). A current suggestion UI acceptance receipt is not yet available | Enable, inspect, dismiss, relaunch, restore, change evidence, expire, opt out; prove no notification and check VoiceOver/Dynamic Type | Implemented-open. Suggestions remain local/in-app only and cannot create, save, notify, or change Calendar. |
| Home Screen widget | Nine snapshot/deep-link contract tests cover privacy filtering, selection, states, refresh boundaries, exact identity, supported sizes, accessibility summary, and App Group round-trip | Exact imported-activity URL resolves to Activity details; the full suite and unsigned host build pass, and the host embeds `com.ninochavez.Minder.Widget` | Add/remove, render small/medium, verify privacy, refresh, deep links, Dynamic Type, and VoiceOver on device | Implemented-open. On August 24, an agent used iPhone Mirroring to add one medium widget from the installed version-5 app, observed an Up Next summary without visible people, location, notes, access codes, or medical details, and tapped it to a matching imported Activity details sheet; the widget was removed afterward. CoreDevice inspection failed, so this is not source/distribution identification. Small size, locked-device redaction, refresh/stale/empty states, Reference exclusion, cold relaunch, Dynamic Type, VoiceOver, external build-4 installation, and human acceptance remain open. |
| Appearance | Legacy color decoding, 12 presets, custom hex normalization, persistence/Undo/duplicate, exact imported-series reset, UUID-backed Minder-owned reset, identity-mismatch rejection, non-appearance preservation, and light/dark contrast tests | Mutation-bearing imported and Minder-owned save/cancel/reset/Undo/relaunch flows; 44-point reset controls | Color picker and hex entry, reset/Cancel/Undo/relaunch, VoiceOver, Dynamic Type, increased contrast, and color-independent meaning on device | Implemented-open at `987a5c0`. The 36-test focused gate, 197-case full serial suite, and unsigned build pass. Physical behavior, accessibility, existing-store migration, signing, installation, and human acceptance remain open. |
| Reusable preparation | Routine validation, ordered persistence, delete/restore, exact occurrence and UUID application, additive merge, complete snapshot Undo, save-failure rollback, and unrelated-target isolation | Mutation-bearing library and imported/Minder-owned apply/cancel/Undo/save/relaunch workflows; Accessibility Extra Large reflow and 44-point controls | Real imported recurrence and Minder-owned application, cancel, Undo, relaunch, large text, VoiceOver, and human comprehension | Implemented-open at exact source `747a84e`. Focused model and mutation workflows plus the large-text control workflow pass. The final serial-suite and unsigned-build receipts are recorded below. No FP-9 phone installation or behavior is claimed. |
| Future shared approval | exact proposal state machine and authorization rules | two-role deterministic flow | two real accounts/devices after an ADR | Not implemented; identity and shared state unresolved |
| TestFlight | build-number and archive checks | Not applicable | upload, processing, Beta Review, tester availability, install, acceptance | 2026-09-25: 1.0.3 (41) is public, and 1.0.4 (42) is uploaded; per-release state is in the [submission checklist](release/app-store-submission-checklist.md). What follows is the build-4 and build-5 state. Build 4 remains externally approved and individually assigned to Tester A and Harper. Build 5 archived from `a37f01c` with product source `a8d04bb`, then was unintentionally transmitted by the upload-only export plist. It is `VALID`, internal `IN_BETA_TESTING`, external `READY_FOR_BETA_SUBMISSION`, automatically visible to the internal all-builds group, and associated with no individual tester. No build-5 external submission, installation, launch, behavior, or acceptance is proven. |

## Commands for the current baseline

Local export and TestFlight upload are deliberately separate. `ios/Minder/ExportOptions-AppStoreLocal.plist` has `destination = export`; use it only for a local artifact and expect it to fail closed when distribution credentials are unavailable. `ios/Minder/ExportOptions-TestFlight.plist` has `destination = upload`; running it transmits to App Store Connect and therefore requires Nino's explicit authorization.

Focused FP-16 source-role tests:

    q xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -only-testing:MinderTests/MinderTests \
      -only-testing:MinderTests/MinderActivityTests \
      -only-testing:MinderTests/MinderWidgetSnapshotTests

    q xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -only-testing:MinderUITests/MinderUITests/testReferenceCalendarRoleSavesAndSurvivesRelaunch \
      -only-testing:MinderUITests/MinderUITests/testReferenceCalendarRoleCanBeCanceledWithoutChangingToday \
      -only-testing:MinderUITests/MinderUITests/testTodayShowsOneMixedTimelineWithoutInventedTravel

Focused FP-15 widget contract and exact deep-link tests:

    q xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -only-testing:MinderTests/MinderWidgetSnapshotTests \
      -only-testing:MinderUITests/MinderUITests/testWidgetDeepLinkOpensTheExactActivityDetails

Focused readable-document and Share boundary tests:

    q xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -only-testing:MinderTests/ReadableDocumentIntakeAdapterTests \
      -only-testing:MinderTests/ShareIntakeFoundationTests \
      -only-testing:MinderTests/ImageTextIntakeAdapterTests \
      -only-testing:MinderTests/SharedActivityHandoffTests

Focused FP-11 default-appearance gate:

    q xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -resultBundlePath ${TMPDIR%/}/minder-fp11-focused-final-20260823.xcresult \
      -only-testing:MinderTests/ActivityAppearanceTests \
      -only-testing:MinderTests/MinderActivityTests \
      -only-testing:MinderTests/ActivityDetailPresentationTests \
      -only-testing:MinderUITests/MinderUITests/testImportedAppearanceResetCancelAndConfirmedResetPersistAcrossRelaunch \
      -only-testing:MinderUITests/MinderUITests/testMinderOwnedAppearanceResetCancelAndConfirmedResetPersistAcrossRelaunch

This command passed 36 tests in 184 seconds with zero failures and zero skips. The first sandboxed attempt ended after 62 seconds with `xcodebuild` exit 70 before running tests because CoreSimulator and DerivedData access were unavailable. The same test selection passed after running with host simulator access; the setup failure is not counted as a product-test failure.

The two preparation-cue gates below are dated receipts. `daad571` (2026-08-26) removed `testPreparationCuePersistsAndOpensExactActivity` and `testPreparationCuePersistsOpensExactActivityAndDismissesUnchangedCue` when the cue moved into the **Minder noticed** shelf; run `testMinderNoticedPackingIsExactReversibleAndPersistsAcrossRelaunch` and `testMinderNoticeHidePersistsAndCanBeRestoredFromSettings` instead.

Focused local preparation-cue gate:

    xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -derivedDataPath ${TMPDIR%/}/minder-preparation-cue-suite-review-20260824 \
      -resultBundlePath ${TMPDIR%/}/minder-preparation-cue-suite-review-20260824.xcresult \
      -only-testing:MinderTests/PreparationCueTests \
      -only-testing:MinderTests/MinderSettingsViewTests \
      -only-testing:MinderUITests/MinderUITests/testPreparationCuePersistsAndOpensExactActivity

The final review-repaired invocation passed in 75.292 seconds at implementation source `aad821e` and lazy-stack test repair `5afc246`. It ran five cue-model tests, four Settings-status tests, and one mutation-free UI workflow with zero failures and zero skips. The UI flow opts in, relaunches, finds one exact imported-details route, opts out, relaunches, and scans the lazy Today stack to prove the cue is absent. This is simulator evidence only. No phone install, EventKit mutation, notification, provider call, Dynamic Type, VoiceOver, or human-acceptance check occurred.

Focused preparation-cue dismissal gate:

    xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -derivedDataPath ${TMPDIR%/}/minder-preparation-dismissal-settings-final-20260824 \
      -resultBundlePath ${TMPDIR%/}/minder-preparation-dismissal-settings-final-20260824.xcresult \
      -only-testing:MinderTests/PreparationCueTests \
      -only-testing:MinderTests/MinderSettingsViewTests \
      -only-testing:MinderUITests/MinderUITests/testPreparationCuePersistsOpensExactActivityAndDismissesUnchangedCue

At `f7a458a` plus reset correction `00c4ebb` and Settings test repair `a4d470e`, this final command passed 13 selected executions in 158.383 seconds with zero failures and zero skips: seven cue-model tests, four Settings-status tests, and two UI workflows. The first UI workflow covers opt-in/relaunch/open-exact-details/dismiss/relaunch-absence/reset/reenable. The second scrolls to Reset Minder data in the lazy Settings list. An earlier one-test development invocation failed in 60.016 seconds because the Dismiss element exposed a 20.33-point target; the control's actual label frame was expanded to 44 points before the final command. Two reset-workflow development invocations then failed in 107.492 and 114.172 seconds because the test had not scrolled to Reset Minder data and did not account for its completion alert. A 1,757.864-second full serial run recorded 214 logical passes, 217 device-expanded runs, and one failure of that same Settings test; the final exact rerun repairs its lazy-list assertion. This is composite simulator evidence, not a single clean full-suite invocation. No phone install, EventKit mutation, notification, provider call, Dynamic Type, VoiceOver, or human-acceptance check occurred.

Unsigned simulator build:

    xcodebuild build -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -derivedDataPath ${TMPDIR%/}/minder-preparation-dismissal-build-final-20260824 \
      CODE_SIGNING_ALLOWED=NO

At `a4d470e`, the host plus embedded Share and widget extensions built successfully in 22.8 seconds. This is an unsigned simulator compilation receipt only.

Focused FP-9 reusable-preparation gates:

    /usr/bin/time -p q xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -only-testing:MinderTests/PreparationRoutineTests \
      -resultBundlePath ${TMPDIR%/}/minder-fp9-model-final-20260824-0020.xcresult

    /usr/bin/time -p q xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -only-testing:MinderUITests/MinderUITests/testImportedRoutineApplyCancelUndoAndRelaunch \
      -resultBundlePath ${TMPDIR%/}/minder-fp9-ui-imported-20260824-0029.xcresult

    /usr/bin/time -p q xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -only-testing:MinderUITests/MinderUITests/testMinderOwnedRoutineApplyCancelUndoAndRelaunch \
      -resultBundlePath ${TMPDIR%/}/minder-fp9-ui-owned-20260824-0031.xcresult

    /usr/bin/time -p q xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -only-testing:MinderUITests/MinderUITests/testRoutineCreateReorderCancelDeleteUndoAndRelaunch \
      -resultBundlePath ${TMPDIR%/}/minder-fp9-ui-library-dynamic-type-20260824-0034.xcresult

    /usr/bin/time -p q xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -only-testing:MinderUITests/MinderUITests/testRoutineRowControlsStayReachableAtAccessibilityTextSize \
      -resultBundlePath ${TMPDIR%/}/minder-fp9-ui-large-text-20260824-0038.xcresult

The five focused invocations passed 9 tests with zero failures and zero skips in 16.08, 277.75, 283.20, 67.64, and 21.88 seconds respectively. The model gate and both apply workflows ran at `3ce318f`; the routine lifecycle ran after the adaptive control fix at `81fd39d`; and the Accessibility Extra Large workflow ran at focused test source `c95fe28`. Two earlier large-text authoring attempts failed after 39.72 and 37.17 seconds because the new test searched for a control above its one-way scroll position. Result bundles `0036` and `0037` record those test-navigation failures. The final test scopes all three controls to one visible routine row and passes; no product mutation failed.

Independent review then found persistence errors that could be swallowed during delete/restore and create/edit. The fixes roll back the shared ModelContext before reporting the failure, preserve the prior saved state, and distinguish validation from persistence errors. The affected gates were rerun after each repair:

    /usr/bin/time -p q xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -only-testing:MinderTests/PreparationRoutineTests \
      -resultBundlePath ${TMPDIR%/}/minder-fp9-model-persistence-20260824-0043.xcresult

    /usr/bin/time -p q xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -only-testing:MinderUITests/MinderUITests/testRoutineCreateReorderCancelDeleteUndoAndRelaunch \
      -resultBundlePath ${TMPDIR%/}/minder-fp9-ui-library-persistence-20260824-0044.xcresult

    /usr/bin/time -p q xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -only-testing:MinderTests/PreparationRoutineTests \
      -resultBundlePath ${TMPDIR%/}/minder-fp9-model-save-failure-20260824-0046.xcresult

    /usr/bin/time -p q xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -only-testing:MinderUITests/MinderUITests/testRoutineCreateReorderCancelDeleteUndoAndRelaunch \
      -resultBundlePath ${TMPDIR%/}/minder-fp9-ui-library-save-failure-20260824-0047.xcresult

The four review-driven invocations passed 12 test executions with zero failures and zero skips in 14.30, 62.46, 6.49, and 62.74 seconds respectively. The first pair covers source `96e9c0b`; the second pair covers final source `747a84e`. The UI path now reports delete, restore, and save failures explicitly; these runs prove the successful mutation path remains intact, while the rollback itself is verified by source review rather than an injected SwiftData failure.

The first post-review full-suite attempt wrote a temporary result bundle and failed after 1,557.35 seconds: 206 total tests, 188 passed, 18 failed, and zero skipped. Failure hierarchies showed the iPhone 17 Pro simulator at `874×402` landscape; the failures were missing or unhittable controls across unrelated first-launch, Settings, Share, Calendar-role, activity, appearance, unmatched-detail, and Unscheduled workflows. Test source `94154a4` now resets `XCUIDevice.shared.orientation` to portrait before every UI workflow. From the same landscape starting state, first launch, Settings, and canceled calendar-role workflows then passed together in 46.71 seconds, and a simulator screenshot measured `1206×2622` portrait. The failed full run remains runner-state evidence, not a product pass.

Full native suite:

    /usr/bin/time -p q xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -resultBundlePath ${TMPDIR%/}/minder-fp9-full-final-20260824-0048.xcresult

Exact FP-9 source `747a84e` passed this command in 1,634.64 seconds. The result bundle reports 206 XCTest cases and result `Passed`; the device summary reports 209 passed test runs because dynamic-parameter runs expand there. Both report zero failures and zero skips. Earlier source `94154a4` also passed a complete portrait-reset run in 1,644.33 seconds before the final persistence hardening; only the `747a84e` receipt governs integration.

Unsigned simulator build:

    /usr/bin/time -p q xcodebuild build -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -configuration Debug \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -derivedDataPath ${TMPDIR%/}/minder-fp9-build-final-20260824-0049 \
      CODE_SIGNING_ALLOWED=NO

Exact source `747a84e` passed this command in 19.03 seconds after the serial suite. The built app contains `MinderShare.appex` and `MinderWidget.appex`. It proves an unsigned simulator build only; no signing, phone installation, launch, archive, upload, TestFlight, or physical behavior follows.

Today presentation-boundary focused model gate:

    /usr/bin/time -p q xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -only-testing:MinderTests/MinderActivityTests \
      -resultBundlePath ${TMPDIR%/}/minder-today-boundary-unit-20260824-0001.xcresult

Exact source `fe97290` passed 16 tests with zero failures and zero skips in 20.49 seconds. The added case proves exact selected-day and selected-person filtering before mixed-source grouping.

Today presentation-boundary focused widget and UI gate:

    /usr/bin/time -p q xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -only-testing:MinderTests/MinderWidgetSnapshotTests \
      -only-testing:MinderUITests/MinderUITests/testTodayShowsOneMixedTimelineWithoutInventedTravel \
      -only-testing:MinderUITests/MinderUITests/testAnotherDaySelectionAndDayControlsChangeTheVisibleDate \
      -only-testing:MinderUITests/MinderUITests/testReferenceCalendarRoleSavesAndSurvivesRelaunch \
      -only-testing:MinderUITests/MinderUITests/testReferenceCalendarRoleCanBeCanceledWithoutChangingToday \
      -only-testing:MinderUITests/MinderUITests/testWidgetDeepLinkOpensTheExactActivityDetails \
      -resultBundlePath ${TMPDIR%/}/minder-today-boundary-ui-20260824-0002.xcresult

Exact source `fe97290` passed 14 tests with zero failures and zero skips in 63.31 seconds: nine widget contract tests and five mutation-bearing UI workflows.

Today presentation-boundary full native suite:

    /usr/bin/time -p q xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -resultBundlePath ${TMPDIR%/}/minder-today-boundary-full-20260824-0003.xcresult

Exact source `fe97290` passed in 1,644.40 seconds. The result bundle reports 207 logical XCTest cases, zero failures, zero skips, and result `Passed`. The device-expanded summary reports 210 passed runs because one dynamic test expands to four runs.

Today presentation-boundary unsigned simulator build:

    /usr/bin/time -p q xcodebuild build -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -configuration Debug \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -derivedDataPath ${TMPDIR%/}/minder-today-boundary-build-20260824-0004 \
      CODE_SIGNING_ALLOWED=NO

Exact source `fe97290` passed in 20.36 seconds. The built app contains `MinderShare.appex` and `MinderWidget.appex`. It proves unsigned simulator compilation only; no signing, phone installation, launch, archive, upload, TestFlight state, or physical behavior follows.

Web checks:

    q npm run typecheck
    q npm run build

### Reviewed activity-context sweep

Run `ActivityContextTests` before the broader suite. The focused model gate must prove all of the following:

- a source filter and a context filter remain independent;
- an exact activity can retain Work and Travel together;
- a recognized flight produces a visible Travel reason but no record exists before a reviewed Apply;
- batch persistence survives a fresh SwiftData context and batch Undo restores the prior local state.

Run `MinderUITests.testReviewSweepAppliesOncePersistsAndCanUndoLocalCategories` on the iPhone 17 Pro simulator. It must reach **Review categories** in Today's **•••** menu, select a context, Apply the batch once, relaunch and find the resulting chip, then Apply another reviewed batch and Undo it. The UI test is not a Calendar mutation test; source and attention regressions remain covered by their existing suites.

Before physical acceptance, verify the same sweep at Accessibility Extra Large and with VoiceOver: the reason, selected/not-selected state, Apply, and Undo must all be clear without color (Skip and Preview were removed with the one-Apply sweep, `71d501d`); controls must retain 44-point targets; and the no-suggestions state must explain that no local write is pending. The sweep has no physical-device receipt yet.

Record command results in the evidence ledger in requirements-traceability.md. Never change a requirement to **verified** from an unrecorded or unrun case.

### Local-assistance deterministic gate (2026-08)

The current release gate is at the top of this file.

At `5ce6cbf`, the command below found a compile error before any test ran: `LocalSuggestionTodayPresentation` used an obsolete `TripTodaySegment` initializer. Integration repair `6315364` restores the build. `96e6338` adds exact-once Trip completion and field-scoped suggestion-digest coverage. `248270e` removes a fixture alert from the four attention flows. `6c61bfd` adds a three-test same-store migration suite against the `ac6e748` schema shape: legacy-schema fidelity, migration with retained values plus new models, and corrupt-store fail-closed behavior. Final integrated receipts: `MinderTests` 283/283, unsigned simulator build pass, and combined UI 5/5 (attention 4/4 plus exact-target return 1/1) on iPhone 17 Pro iOS 26.5. These do not make the invalid reset bundles valid or replace a physical receipt.

    q xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -only-testing:MinderTests

Follow with a valid Trip create/select/append UI path and a physical installed-store migration check. Do not reuse the removed Trip Save attempt or invalid reset bundles as passing evidence. The historical 0/1 exact-target return result is superseded by the final 1/1 receipt.

### Reset covers the whole persistent schema

At `b375022`, `MinderDataResetStore` erases every type in `MinderPersistentSchema.models` instead of a hand-written copy of that list. The copy had skipped `TravelItineraryPersistenceRecord` (added `a4bff93`, 2026-08-30) and `ReviewedCalendarOrigin` (added `172990b`, 2026-08-31); the two model-adding commits before those had updated the reset in the same change, so the gap was an omission, not a decision. `MinderDataResetTests` now opens the production schema through `MinderModelContainer.makePersistent`, seeds one saved row of all fifteen model types, and fails if any type has no fixture or any row survives the reset. The rollback test asserts the seeded counts are unchanged after an injected save failure and zero after the retry. Adding a model to the schema therefore fails this suite until the model has a fixture, and the reset covers it without a second edit.

    q xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
      -parallel-testing-enabled NO \
      -only-testing:MinderTests/MinderDataResetTests \
      -only-testing:MinderTests/MinderSchemaMigrationTests \
      -only-testing:MinderTests/TravelItineraryPersistenceTests \
      -only-testing:MinderTests/ReviewedCalendarOriginTests \
      -only-testing:MinderTests/ReviewedCalendarDestinationTests

This command passed 16 tests in 5 suites with zero failures and zero skips on iPhone 17 Pro iOS 26.5 (E-FOCUSED-52). It passed 16/16 again at the merge head `87f7986` after main (`188783be`) was merged into the branch (E-FOCUSED-53). It is simulator evidence for the SwiftData layer only. Reset Minder data on an installed device, including notification cancellation and the preparation-cue preference, has no new receipt from this change.
