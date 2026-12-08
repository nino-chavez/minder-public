# Minder v1 App Store privacy preparation

Status: build-11 local-archive inventory for the owner who completes Apple’s current privacy questionnaire. It is **not** a completed privacy nutrition label, legal advice, or a public privacy policy.

It has not been re-run against a later archive. Since build 11, source has gained a CloudKit transport for personal sync and household sharing, and a StoreKit purchase path. Neither is active in current source: the app's entitlements declare no iCloud container, and the package registry configures no StoreKit product. Re-run the inventory before a questionnaire answer depends on either.

Sources: [product privacy requirements](../product-requirements.md#privacy-starts-with-less-data), [requirements traceability](../requirements-traceability.md), source under `ios/Minder/`, and the current [build-11 local-archive receipt](../evidence/build-11-launch-gate-2026-08-29.json). Re-run the archive checks after the App Store distribution export or any source change.

## Current questionnaire recommendation

At build 11, the source and local archive supported **No, this app does not collect data** and **No tracking**. Minder had no developer server, account, analytics, advertising, purchase, push, CloudKit, or embedded third-party SDK path. Its host privacy manifest declares no tracking and no collected data types.

MapKit search and directions receive the requested origin and selected destination through Apple’s system service. Apple’s current guidance says developers are not responsible for disclosing data collected by Apple, and data processed only on-device is not collected. Recheck the exact submission build for any developer-operated server, third-party SDK, or retained response path before saving this answer.

Content Rights: **Yes.** On 2026-08-29 the owner affirmed that Signal x Studio LLC may display user-selected Calendar content, process user-selected shared content, and open selected source links in every target territory.

The public policy identifies Signal x Studio LLC, has an effective date, and documents local storage, deletion, backups, Apple system services, and support-email handling. The owner approved it on 2026-08-29.

## Source-derived inventory

| Data or capability | What the source does | Source boundary | Owner confirmation before App Store Connect answer |
| --- | --- | --- | --- |
| Calendar data | Reads events from calendars the person explicitly selects through EventKit. Event details can include schedule, title, and location data. | `CalendarService.swift` is read/refresh-only. It has no event create, update, or delete path. | Confirm Apple’s current data-type mapping, whether any data leaves the device, and whether system backup changes the answer. |
| Location | Requests when-in-use location only after the person asks for a drive-time estimate. | The project’s purpose string says it does not track or store location. | Confirm Apple’s current location categories and whether MapKit/system services change disclosure requirements. |
| Notifications | Requests alert and sound authorization only when the person sets a leave alert. | Local notification scheduling in `LeaveAlertService.swift`; no remote-notification service is identified in source. | Confirm notification disclosure and whether any push entitlement or service is added before release. |
| User-created planner content | Stores Minder-owned activities, tasks, notes, packing items, people, reminders, appearance choices, routines, reviewed destinations, and related local records. | SwiftData persistent store. | Confirm Apple’s current classification, retention, backup, deletion, and account-linking answers. |
| Shared selected content | The Share extension accepts user-selected text, one web link, one image, or one file. It creates an editable review before any save. | Plain text/URL handling is bounded; image OCR and readable-document extraction are local. The extension writes reviewed commands through the app group; it does not open the host database or write EventKit. | Confirm exactly which intake adapters ship, their retention behavior, and Apple’s data-type mapping. |
| Image and document content | Uses on-device Vision OCR for a selected image and local text extraction for a selected readable document. | Source says the original image/document bytes are used only during intake; review receives text and provenance, not a Photos-library reference or original document bytes. | Recheck this against the release archive and any third-party SDKs. Confirm how temporary files and iOS backup are handled. |
| App-group data | Shares pending intake commands and privacy-filtered widget snapshots between the app, Share extension, and widget. | Shared app group: `group.com.ninochavez.Minder`. | Confirm all app-group files, their retention, backup behavior, and whether widget snapshots ever contain a reportable data type. |
| Device settings and local preferences | Stores calendar selections, attention roles, local suggestion preferences, and setup state. | `UserDefaults` and local app storage. | Confirm whether any identifier or diagnostics field is collected outside the device. |

## Source exclusions that still need a release check

The source inspection found no direct `URLSession`, CloudKit, Firebase, analytics, advertising, StoreKit, contacts, microphone, speech-recognition, Photos-library, passive inbox, passive message, or Calendar-write implementation in `ios/Minder/`.

Build 11's local archive contains the host app, Share extension, and widget with no embedded third-party frameworks. Its only nonstandard entitlement is the shared app group. The host privacy manifest declares no tracking, no collected data types, and the UserDefaults required-reason API. The archive also declares no non-exempt encryption. Repeat these checks after App Store distribution export. Apple’s current definitions and questionnaire still control the final answers.

## Required owner confirmations

- [x] Owner approved the public privacy policy text on 2026-08-29. The HTTPS URL is live.
- [ ] Current Apple privacy questionnaire reviewed on the submission date.
- [x] Build-11 local archive inspected for embedded third-party SDKs, the host privacy manifest, and unexpected entitlements. Repeat after App Store distribution export.
- [ ] Data transmission rechecked on the exact App Store distribution build, including MapKit/system services and any future support or feedback path.
- [x] Local persistence, app-group files, temporary intake, deletion, and device-backup boundaries documented in the public policy.
- [x] Build-11 intake adapters confirmed in source: text, URL, image OCR, and readable document.
- [ ] Calendar, location, notifications, user content, and shared-content answers mapped to Apple’s current definitions.
- [x] Privacy policy and current support workflow approved by the owner on 2026-08-29. No in-app feedback or export mechanism ships in v1.
- [x] Content Rights affirmation completed for user-selected Calendar content, shared content, and source links in every target territory.

## Release rule

Do not mark a data type as “not collected,” “not linked,” “not used for tracking,” or “not shared” from this document alone. Each answer needs an owner confirmation against the exact release archive and Apple’s current questionnaire.
