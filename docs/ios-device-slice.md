# iOS device slice

Status, 2026-09-25: Minder is public on the App Store. 1.0.3 (41) is the current public version, and 1.0.4 (42) is uploaded; per-release state is in the [submission checklist](release/app-store-submission-checklist.md). [E-TF-40](evidence/testflight-build-40-2026-09-23.json) records 1.0.2 (40) installed on the test iPhone 16 Pro from its archive. The status, receipts, and "installed" lines below are the build-4 and build-5 state and remain historical evidence.

Status at build 5: release build 4 remains the externally approved baseline. FP-16 calendar source roles are included in the separately archived internal-only TestFlight build 5. Current product source `fe97290` postdates that archive and the FP-9, FP-13, and FP-11 slices. It extracts the pure Today presentation boundary without changing product behavior. Exact source `fe97290` passed 16 focused model tests in 20.49 seconds, 14 focused widget/UI tests in 63.31 seconds, the 207-case serial simulator suite in 1,644.40 seconds, and the unsigned simulator build in 20.36 seconds, with zero failures and zero skips. This source has not been signed, installed, launched, or behavior-tested on a phone. The installed local Debug bundle version 5 was built from repository HEAD `f06ef92` with product source `987a5c0`; its separate agent-observed physical run passed imported and Minder-owned FP-11 custom save, relaunch, canceled reset, confirmed reset, Undo, final reset, and relaunch with synthetic data. No archive, upload, TestFlight state, Beta Review state, or tester access changed during these later source slices. One installed version-5 medium widget was added, rendered, routed to a matching detail sheet, and removed; its source/distribution identity remains unverified. No real Share provider has exercised the document path. Maps/travel, notification delivery, VoiceOver, Dynamic Type, increased contrast, dictation, migration, FP-9 physical behavior, TestFlight-build-5 installation, and human acceptance remain open on a physical device.
Decision: ADR-0006
Product contract: Minder lean product requirements
Technical implementation: [Minder native technical implementation](native-technical-implementation.md)
Test strategy: [Minder native test strategy](native-test-strategy.md)

## This slice proves the everyday planner boundaries on a real iPhone

The first native build is not a port of every prototype screen. It combines personal and caregiving commitments and proves the parts the browser cannot: selected-calendar reads, exact occurrence identity, local persistence, Apple Maps travel, and a real leave notification.

```text
selected EventKit calendar
  -> read-only occurrence snapshot
  -> Today / Right Now
  -> Add to Minder
  -> Review exact text
  -> save SwiftData overlay
  -> estimate travel and open Apple Maps
  -> schedule one local leave alert
```

## Build order

Technical risk work and screen design follow one product sequence. A capability is not a milestone until it appears in the caregiver journey.

| Stage | Product outcome | Included work | Status |
|---|---|---|---|
| 1. Trust the data | Minder shows only the calendars the person selected and never edits Calendar | Signed app, permission states, occurrence identity, selected-calendar reads, unmatched-item handling | Implemented; physical selected-calendar read confirmed; full denial and recurrence set remains |
| 2. Execute one activity | A person can understand one activity, add a local detail, get directions, and set a leave alert | Add, review, save, edit, remove, Undo, MapKit estimate, Apple Maps handoff, notification | Travel and alert rules pass in the simulator; signed Debug build installed; physical Maps and alert acceptance remain |
| 3. Establish the app shell | First launch, navigation, and settings behave like a complete iOS app | Guided calendar setup, Today root, Minder Settings, permission status and recovery, privacy boundary | Done; integrated simulator suite passes |
| 4. Own the day | A person can create activities in Minder without maintaining another calendar | App-owned activity model, fast Add activity, review, edit, remove, mixed-source Today, day navigation | Current source adds Unscheduled create/discard, save/relaunch, canceled reschedule, timed next-day reschedule, prior-day absence, and valid all-day reschedule to the existing simulator mutation loop. VoiceOver and current-source device acceptance remain open. |
| 5. Run the whole day | Today matches Harper's hierarchy across personal and caregiving commitments | Quiet week strip, contextual people filters, dominant Right Now, travel-aware Up Next, compact Later list, collapsed details, persistent packing, shared activity details | Slice 1 hierarchy, Slice 2A packing, Slice 2B shared details, and FP-11 default-appearance reset are implemented locally. FP-11 save/cancel/reset/Undo/relaunch passes in simulator and in an agent-observed synthetic run on Nino's phone. VoiceOver, Dynamic Type, increased contrast, human acceptance, and broad existing-store migration remain open. |
| 6. Add from elsewhere | Useful information can enter without retyping | iOS Share extension; inline editable review; durable Review later; local text, URL, image, PDF, RTF, HTML, and plain-text-file adapters; exact-once host import | Partial in build 4: focused and full simulator flows, device signing/install, and TestFlight delivery pass; real Share-sheet/App Group/OCR/document behavior remains open |
| 7. Glance without opening Minder | Right Now or Up Next is visible from the Home Screen | WidgetKit small/medium extension, privacy-filtered snapshot, stale/empty states, exact-activity deep link | Implemented-open; build 4 remains the externally approved baseline. One unidentified installed version-5 medium widget rendered an Up Next state and opened a visually matching detail sheet; the widget was removed afterward. The newer local Debug bundle version 5 and separate TestFlight build 5 cannot be distinguished by the shared version number, so neither has build-specific Home Screen proof or acceptance. |
| 8. Reuse repeated information | Recurring preparation becomes easy to reuse | Local routines with ordered packing, an optional handoff note, exact dated-activity review, confirmation, and Undo | Implemented-open at exact source `747a84e`. Focused model and mutation workflows pass in the simulator. Real recurrence, migration, physical application, VoiceOver, device large text, and human acceptance remain open. |
| 9. Share responsibility | A parent or older child can safely participate | Accounts, sync, permissions, parent approval, permitted child input | Later; requires a shared-state decision |

The minimal native shell is built. TestFlight build 4 contains product source `2b2698b` at release commit `6b3dbf6`. It adds a small/medium widget, a privacy-filtered App Group snapshot, stale and empty states, exact activity routing, and bounded local readable-document intake.

The latest workflow repair makes Details the only edit route, keeps Duplicate and Delete under Manage, pins Review and Save within reach, and requires an explicit discard decision for unsaved edits. The focused simulator gate completed edit -> review -> save -> terminate -> relaunch -> exact saved value, then Cancel -> confirmed discard. A grouped regression also covered Manage delete/Undo, Appearance entry, the Share editor's Review/Save path, and Accessibility Extra Large reachability. The full unit suite and an unsigned simulator build passed. Exact `8f34aa8` was signed, installed, launched, and still running more than 20 minutes later on Nino's phone. This receipt proves launch stability only, not the physical workflows.

Test-only commit `ed0e5fd` adds the missing mutation workflows. Its two focused tests passed in 148 seconds, and the full serial suite passed in one 644-second invocation. Canceled create remains absent after relaunch; saved create and duplicate persist; delete cancellation and delete/Undo preserve the activity; confirmed delete stays deleted after relaunch. The installed phone binary remains production commit `8f34aa8` because `ed0e5fd` changes tests only.

## Native project shape

The committed Xcode project is ios/Minder/Minder.xcodeproj with a host-app target, the `MinderShare` extension target, the `MinderWidget` extension target, one unit-test target, and one UI-test target. Host code remains in ios/Minder/Minder. Share adapters shared by the extension and tests are in ios/Minder/MinderShared. Widget presentation code is in ios/Minder/MinderWidget, and the privacy projection contract shared by host and widget is in ios/Minder/MinderWidgetShared.

[Minder native technical implementation](native-technical-implementation.md) is the current architecture authority. It describes the implemented models, services, Today merge, source boundary, monolith risk, and next refactor seam.

## Physical-device test set

Use a controlled calendar that contains:

- one one-time event;
- one recurring event;
- one moved occurrence;
- one deleted occurrence;
- one all-day event;
- one parent-side edit;
- one exact destination and one ambiguous location.

The app reads yesterday through fourteen days ahead. It logs operation names and aggregate counts only, never event bodies, addresses, or child names.

### Connect and install

The signed iPhone build succeeds for bundle `com.ninochavez.Minder` with automatic signing on team `YOUR_TEAM_ID`. Exact `8f34aa8` was signed, built, and installed successfully on the paired test iPhone 16 Pro. The embedded Share extension is `com.ninochavez.Minder.ShareExtension`, and the registered App Group remains `group.com.ninochavez.Minder`. The first launch attempt was blocked while the phone was locked. After unlock, `devicectl` launched the app at 2026-08-22 07:43 America/Chicago, and the process remained present for more than 20 minutes. This proves current-source signing, embedding, installation, launch, and process survival only. It does not prove Share handoff, MapKit/Core Location, Apple Maps handoff, notification permission or delivery, VoiceOver, dictation, migration, or any human task.

On August 23, a read-only listing reconfirmed Minder 1.0 build 3 on the available paired phone. The agent then launched that installed TestFlight build through iPhone Mirroring and observed the Today screen. This proves build-3 installation and launch only. Nino separately reports that the unavailable-calendar recovery works on build 3; the agent did not repeat or record that workflow.

Later on August 23, Xcode registered `com.ninochavez.Minder.Widget`, assigned `group.com.ninochavez.Minder` to the host, Share, and widget App IDs, regenerated development profiles, and signed release build 4. The 24-second build installed on Nino's phone and launched to the live Today screen through iPhone Mirroring. The signed host, Share, and widget bundles all carry build 4 and the App Group entitlement. This proves provisioning, signing, installation, and launch only.

Build 5 was archived from release commit `a37f01c`, with product source `a8d04bb`, in 28 seconds. A command intended as local export reused `ExportOptions-TestFlight.plist`; its `destination = upload` setting transmitted the archive in 82 seconds without explicit upload authorization. App Store Connect reports build 5 as `VALID`, internally `IN_BETA_TESTING`, externally `READY_FOR_BETA_SUBMISSION`, and not expired. The internal all-builds group receives it automatically, and automatic notification is enabled, though receipt is unknown. No individual tester, external group, Beta Review submission, installation, launch, behavior, or acceptance is claimed. The release workflow now has separate local-only and upload-only export plists so local export fails closed instead of transmitting.

Build 4 remains the externally approved widget baseline. The separately archived TestFlight build 5 is the FP-16 internal-delivery baseline and is not claimed installed. A local Debug bundle that also carries version 5 and was built from historical commit `f06ef92` was recorded as installed on Nino's phone. On August 24, iPhone Mirroring showed an installed version-5 app with visible **My day** and **read-only** Today labels, but `devicectl` timed out and `xcdevice` listed only My Mac, so the live app could not be mechanically identified as that Debug bundle rather than TestFlight build 5. The agent added a medium widget, observed one **Up Next** render with a minimal title/time summary, confirmed that people, location, notes, access codes, and medical details were not shown, and tapped it to a matching imported Activity details sheet. The widget was removed afterward; no Calendar or Minder data changed. This proves one installed-widget render and one visible matching route only. Small size, Reference exclusion, empty/stale/refresh, locked-device redaction, cold relaunch, Dynamic Type, VoiceOver, and human acceptance remain open.

### FP-11 local Debug device receipt

On August 23, repository HEAD `f06ef92`, with product source `987a5c0`, was built for the available paired test iPhone 16 Pro. The signed-build command used a temporary DerivedData directory equivalent to:

```sh
/usr/bin/time -p q xcodebuild build -project ios/Minder/Minder.xcodeproj -scheme Minder -configuration Debug -destination 'id=<device-id>' -derivedDataPath ${TMPDIR%/}/minder-fp11-device.oE8Zpa -allowProvisioningUpdates
```

The build succeeded in 21.7 seconds. The host is `com.ninochavez.Minder`, version 1.0, bundle version 5, application identifier `YOUR_TEAM_ID.com.ninochavez.Minder`, with App Group `group.com.ninochavez.Minder` and `get-task-allow = true`. Installation succeeded in 5.24 seconds. The install command below uses the equivalent temporary path; the behavior-launch commands are unchanged:

```sh
xcrun devicectl device install app --device <device-id> ${TMPDIR%/}/minder-fp11-device.oE8Zpa/Build/Products/Debug-iphoneos/Minder.app
xcrun devicectl device process launch --terminate-existing --device <device-id> com.ninochavez.Minder -- -uiTestPilotDay -uiTestCalendarFixture no-access -uiTestImportedDetails -uiTestMixedDay
xcrun devicectl device process launch --terminate-existing --device <device-id> com.ninochavez.Minder
```

The fixture launch was repeated for terminate-and-relaunch checks. The final command returned the same local build to the ordinary Today screen without fixture arguments.

The mirrored normal-text run used only synthetic activities. For the Minder-owned **Personal focus time**, custom Berry appearance survived relaunch; **Keep custom appearance** survived another relaunch; confirmed reset changed only emoji and color to `✨ Lavender`; Undo restored the custom appearance; and the final reset survived relaunch. The visible title, schedule, location, person, notes, packing, reminder, related task, incomplete state, and selected activity stayed unchanged.

For imported **Gymnastics**, custom `🦷 Butter` appearance survived relaunch. The confirmation named the exact source identity and stated that Calendar facts, Minder details, packing, completion, and other activities stay unchanged. Cancel survived relaunch. Confirmed reset restored the source `🌸 Berry` appearance; Undo restored the custom appearance; and a final reset survived relaunch. The title, time, location, calendar, arrival instructions, people, notes, reminder, related task, three unpacked items, and incomplete state remained exact. The editor showed `#D15296` after the final reset. The workflow exposed no Calendar-edit action, and the source facts stayed unchanged.

The synthetic Minder-owned activity was deleted after the run. Synthetic imported local details were removed through their exact dated Activity details action; the product intentionally retained that fixture's packing and completion state. Minder was then relaunched without fixture arguments and displayed the normal empty Today state. VoiceOver, Dynamic Type, increased contrast, a human task, broad migration, real Calendar recurrence, and TestFlight-build-5 behavior were not exercised.

### FP-16 installed-source-role device receipt

On August 24, CoreDevice reported the installed host as Minder 1.0, bundle version 5. That identifies neither the recorded local Debug `f06ef92` / `987a5c0` build nor TestFlight build 5 `a37f01c` / `a8d04bb`, which share that version. The agent recorded eight selected calendars with the visible work source initially set to **My day**. A separate draft role change was discarded through **Done** and reopened as My day; no forced relaunch was paired with that discard. The work source was then set to **Reference** and saved using **Use selected calendars**. Today moved that source's activity into **Reference calendars** and placed a different My day activity in Right Now. The app was forced to terminate and relaunch with `--terminate-existing` in 0.4 seconds and retained that presentation. The agent restored the source to **My day**, saved it, forced another terminate-and-relaunch in 0.5 seconds, and observed the original My day presentation with no Reference section.

```sh
xcrun devicectl device info apps --device <device-id> --bundle-id com.ninochavez.Minder
xcrun devicectl device process launch --terminate-existing --device <device-id> com.ninochavez.Minder
```

The agent did not mutate EventKit, Calendar, activity, detail, packing, completion, or widget state. No test suite ran, so no failure or skip count exists. This is one installed-build physical presentation receipt only; it does not prove source identity, **Not now** discard, all calendar combinations, widget role filtering, Dynamic Type, VoiceOver, human usefulness, distribution, or acceptance.

### FP-15 installed-widget device receipt

On August 24, the physical phone was available in iPhone Mirroring. The exact installed build could not be re-identified: the following read-only command ran for 16.2 seconds and timed out waiting for CoreDeviceService, while `xcrun xcdevice list` ran for 7.1 seconds and reported only My Mac after CoreSimulator service errors:

```sh
xcrun devicectl list devices && xcrun devicectl device info apps --device 'Nino' --bundle-id com.ninochavez.Minder
xcrun xcdevice list
```

The mirrored Today screen visibly used the source-role labels **My day** and **read-only**, ruling out a build-4-only surface but not distinguishing local Debug version 5 (`f06ef92` / `987a5c0`) from TestFlight build 5 (`a37f01c` / `a8d04bb`), which share version 5 and include source roles. In under five minutes, the agent added a medium Minder widget, observed one **Up Next** state with a truncated title and start-time summary, and observed no people, location, notes, access codes, or medical details in that widget. Tapping it opened an imported Activity details sheet whose title, scheduled date/time, and Calendar read-only source matched the widget summary. The agent removed the test widget and confirmed the system's removal message stated that no apps or data would be deleted. No Calendar or Minder record was changed. This receipt does not prove the underlying URL parameter, source code identity, cold relaunch, small widget, Right Now, Reference exclusion, empty/stale/refresh, locked-device redaction, Dynamic Type, VoiceOver, or human acceptance.

With exact `8f34aa8` open, first complete the app-owned create, Details/edit, Review/Save, relaunch, Manage duplicate/delete/Undo, and Cancel/discard loop. Repeat at large text and with VoiceOver. When a later Share build is separately authorized and installed, test the real Share sheet from selected text, a link, a screenshot, the SMS appointment example, and representative PDF, RTF, HTML, and plain-text files. Verify inline **Add to Minder**, durable **Review later in Minder**, exact-once host import, queued progression, local extraction accuracy, honest document failures, exact title/date/time/location extraction, relaunch, Appearance controls, contrast, and VoiceOver. Do not claim cross-process App Group, Vision, or document-provider behavior from source, simulator, signing, or installation alone.

Earlier on August 21, 2026, a local Debug build was built, signed, installed, and launched on Harper's iPhone. That separate receipt proves local development signing, installation, and launch for that earlier build only. It does not prove the current Today Slice 1 implementation or behaviors that were not exercised.

1. Create a disposable calendar named `Minder Pilot Test` in Apple Calendar. Do not select a real family calendar for this first pass.
2. Unlock the iPhone, connect it by USB-C, choose Trust, and enter the passcode.
3. If requested, enable Developer Mode under Settings → Privacy & Security, restart, and confirm.
4. In Xcode, open `ios/Minder/Minder.xcodeproj`, select the `Minder` scheme and the connected iPhone, then Run.
5. Read Minder's explanation before requesting Calendar access. Deny once to verify the honest no-data state and Settings recovery. No sample activities should appear.
6. Grant access in Settings, return to Minder, and select only `Minder Pilot Test`.
7. Verify one-time, recurring, moved, deleted, canceled, and all-day cases. Add a local detail to only one dated recurring occurrence.
8. Confirm Calendar never changes. A missing or canceled exact occurrence must enter `Needs review`; Keep as note and Remove from Minder must remain local and reversible.

Use synthetic names and non-home locations. Do not add access codes, medical details, real child names, or real family addresses. This device run is separate from the later TestFlight upload and external Beta App Review state.

## Explicit exclusions

- source-calendar create, edit, or delete;
- accounts, family membership, backend sync, or CloudKit;
- parent approval across devices;
- hosted AI or user-supplied model keys;
- app-owned microphone or stored audio;
- continuous location or embedded navigation;
- Android, subscriptions, payroll, marketplace, or multi-family administration.

## Current machine state

Xcode 26.6 and the iOS 26.5 simulator runtime are installed. The project builds against the iPhone device SDK with an iOS 17 deployment target. The FP-15 focused gate passed in 76 seconds. The later readable-document focused gate passed 47 tests in 22 seconds, and three Share mutation UI workflows passed together in 108 seconds. The exact-source full serial suite passed in 727 seconds with 185 tests and no failures or skips. Its unsigned simulator build passed in 9 seconds and embeds `MinderShare.appex` plus `MinderWidget.appex`; the Share activation dictionary accepts one file. Build 4 separately proves widget provisioning, signed device embedding, installation, distribution export, and TestFlight availability, not Home Screen rendering.

FP-16 source `a8d04bb` adds persisted My day and Reference roles without changing the release build. Fifty-eight focused model, Today, and widget tests passed in 33 seconds. Three exact source-label, save/relaunch, cancel/relaunch, and mixed-day UI workflows passed in 63 seconds. The full serial suite passed in 776 seconds with 190 tests, zero failures, and zero skips; the unsigned simulator build passed in 16 seconds. These are source and simulator receipts only.

FP-9 source `747a84e` adds the local Routines library and explicit dated-activity application. Five initial focused serial invocations passed 9 tests with zero failures and zero skips. They cover ordered persistence, Cancel, delete/restore, exact imported occurrence and Minder UUID application, complete Undo, final relaunch persistence, unrelated-target isolation, Accessibility Extra Large reflow, and 44-point row controls. Four review-driven reruns passed another 12 test executions while confirming the final rollback-and-error paths did not regress the model or routine-library workflow. This source has not been signed, installed, launched, or behavior-tested on a phone.

The final serial suite on exact source `747a84e` passed all 206 XCTest cases in 1,634.64 seconds with zero failures and zero skips; the device summary records 209 expanded runs. The unsigned named-simulator build passed in 19.03 seconds. The preceding landscape attempt and its 18 UI failures, the portrait-reset repair, and the earlier complete green run remain recorded in the test strategy and traceability ledger. These receipts prove source, simulator workflows, and compilation only.

Current source `fe97290` then extracted TodayPresentationInput, TodayCardItem, and TodayTimeline from the root view. Sixteen model tests passed in 20.49 seconds. Nine widget tests and five mutation-bearing UI workflows passed in 63.31 seconds. The full serial suite passed all 207 logical XCTest cases, 210 expanded runs, with zero failures and zero skips in 1,644.40 seconds. The unsigned simulator build passed in 20.36 seconds and contains `MinderShare.appex` and `MinderWidget.appex`. No signed device build, install, launch, archive, upload, TestFlight change, or physical behavior follows from these receipts.

Signed Debug build 4 is installed on the paired test iPhone 16 Pro and was agent-observed launching to Today through Mirroring. The preceding build-3, `8f34aa8`, `61738ab`, `3b25aba`, and earlier Harper Debug receipts remain separate evidence.

The native project, app target, test targets, modules, directories, bundle identifiers, and SwiftData model are named `Minder`. The rename happened before the first distribution upload and intentionally started a new local app container instead of migrating the earlier simulator-only `FamilyPlan` container.

The Calendar setup sheet explains the boundary before the system prompt, requests the iOS permission required for calendar reads, requires explicit calendar selection, persists selected identifiers, and reads yesterday through fourteen days ahead. Source `972a269` makes the selection sheet transactional: **Use selected calendars** saves, while **Done** and **Not now** discard the draft. FP-16 source `a8d04bb` extends that same draft and save boundary with a My day or Reference role for each selected calendar. Existing calendars default to My day; no role is inferred from names. Reference items remain visible but do not lead Right Now, Up Next, or the widget. It also lets the person stop using identifiers that EventKit says are unavailable without removing live selections. When access or selection is absent, the installed app shows an honest setup state with no activities. Synthetic pilot content is available only through an explicit DEBUG/UI-test launch flag. Imported events use calendar identifier, EventKit calendar-item identifier, and original occurrence start. A missing exact identity is shown under `Needs review`; it is never title-matched to another event.

The fixture-backed Add to Minder flow supports normal iOS text entry, editable review, exact SwiftData persistence, return to Today, and Undo after add or edit. FP-8 removal includes a dated local-only confirmation, cancel, destructive removal, exact-text Undo, occurrence isolation, and relaunch verification.

Unmatched review is interval-aware: an overlay outside the queried calendar window is not falsely labeled missing. Missing, unavailable, and canceled exact occurrences receive reason-specific review. Keep as note moves the full local record into Saved notes. Remove and Undo preserve the complete overlay snapshot, including source context, packing state, completion, and exact text. Deterministic simulator fixtures cover Keep, Remove, Cancel, and Undo without requesting real Calendar permission.

The Slice 2B focused set and the full uncontended serial suite passed on an iPhone 17 Pro simulator on August 21, 2026. The full receipt reports 79 passed test-case nodes: MinderTests 34, ActivityAppearanceTests 8, ActivityDetailPresentationTests 4, MinderActivityTests 9, MinderSettingsViewTests 4, MinderUITests 19, and MinderUITestsLaunchTests 1. It covers shared detail authority, packed-state-preserving imported-detail Undo, exact-value review, appearance Undo and relaunch, and imported add/remove regression. An earlier concurrent-run result is invalidated by simulator-runner contention and is not product evidence. On August 23, exact `972a269` passed the stale-calendar focused gate in 56 seconds and the full serial suite in 778 seconds with 164 tests, zero failures, and zero skips.

On the physical iPhone, Apple Calendar exposes several calendar accounts; the two newly added accounts are calendar-only. No device-management profile was present or changed. Installed build 2 displayed and selected the new primary calendars, and an event from a newly added account remained visible after force-close/relaunch. Event content from the other new account was not exercised. The `972a269` recovery is included in builds 3 and 4. Nino reports that its unavailable-calendar recovery works on build 3. Build 4 was launched but did not repeat that workflow or the event-retention check. Keyboard dictation, Dynamic Type, VoiceOver, MapKit travel, leave-alert acceptance, existing-store migration, FP-15 Home Screen behavior, and every readable-document Share provider remain open.

EventKit coordinates drive an exact Apple Maps destination. Minder asks for one current location only after the person requests an estimate, stores no origin coordinate, labels stale or unavailable estimates honestly, and opens the exact destination in Apple Maps. A confirmed leave alert schedules one nonrepeating local notification with a stable occurrence-specific identifier. Recalculation replaces it; a changed, removed, or stale-confirmed source occurrence cancels or cannot schedule it. The Slice 3A code from `d6359e8` is included in exact `8f34aa8`, which is installed and launched on the physical test iPhone. Live MapKit, Apple Maps handoff, and notification-permission/delivery checks remain open.

FP-11 is implemented as a separate local activity-appearance record. **Appearance** accepts one user-selected emoji, 12 named colors, the system color picker, or validated `#RRGGBB` entry. The record uses calendar identifier plus source event identifier, so exact recurring instances share the appearance without title matching. Storage preserves the chosen color while schedule text derives a readable same-hue accent. It remains independent from dated arrival details and never calls an EventKit write API.

FP-9 routines remain local SwiftData records and never become Calendar events. Application is available only from the selected dated Activity details screen. Imported routines append only missing `localPackingItems` and one local Note under the exact occurrence key; `packedItems` stays the checked-state set. Minder-owned routines append only missing packing and notes to the exact activity UUID. Both paths preserve complete snapshots for Undo and make no EventKit call.

TestFlight build 1 was approved, installed by Harper, and produced negative acceptance feedback. Build 2 contains the `61738ab` repair source and is installed by Harper. Build 3 contains the `972a269` stale-calendar recovery source and remains available to Harper and Tester B. Build 4 contains product source `2b2698b`, including FP-15 and readable-document intake. Its 31-second archive and 28-second export succeeded; Apple accepted delivery UUID `2e134ec9-bcec-4296-ae7d-21a3e2c08bbe`; processing is `VALID`; Beta Review is `APPROVED`; and internal plus external states are `IN_BETA_TESTING`. Tester A and Harper are individually assigned. Tester A is invited, Harper's row still reports build 2 installed, and Tester B remains invited to build 3. Nino's phone has signed Debug build 4 installed and agent-observed launching. Upload, approval, availability, installation, launch, reported behavior, agent-observed behavior, and acceptance remain separate evidence states.
