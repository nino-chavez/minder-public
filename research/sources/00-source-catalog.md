# Source catalog

**Reviewed 2026-08-20.** This catalog records what each source can support. Marketing copy, prototypes, analogies, direct feedback, and platform documentation remain distinct kinds of product input.

## Ideation artifacts

| Source | What it contributes | Limit |
|---|---|---|
| [Google AI Studio concept](https://ai.studio/apps/72fbb97f-9054-4053-aacc-34fe5e66ec3b) | Broad nanny workflow and the packing-list concept that prompted a direct pilot reaction | Generated concept, not user-tested software |
| Downloaded Google AI Studio source at a local download of that prototype | Working hypotheses for Right Now, bubble timeline, checklists, CRUD, presets, glance mode, shifts, emergency data, and paste-to-schedule parsing | Code-inspected locally; not a safe implementation base and not freshly rendered from the downloaded copy |
| [Claude concept](https://claude.ai/chat/143f6ff1-dbbb-4b31-9208-ea7eb0ea6220) | Focused mobile execution view: next activity, leave-by, directions, weekly template, and one-date override | Browser artifact with local-only storage; not an implementation base |
| [ChatGPT concept](https://chatgpt.com/share/6a86aa61-ce5c-83ea-a823-d56d016e9287) | Category framing around a caregiver execution view | Shared page did not expose every message body during inspection |

## Same-problem products

| Source | Pattern to inspect | Why it is in scope |
|---|---|---|
| [Google Calendar](https://calendar.google.com/) | Calendar sharing, recurrence, event authority, and incumbent behavior | Reported source for the pilot family's schedule; provider still unconfirmed |
| [Jam Family Calendar](https://www.jamfamilycalendar.com/how-it-works) | Family roles, caregiver permissions, driver assignment, and calendar intake | Serves family scheduling and delegation |
| [Jam external calendars](https://help.jamfamilycalendar.com/article/10-external-calendars) | Read-only external sync and sync-delay tradeoffs | Directly relevant to source-calendar authority |
| [Jam caregiver permissions](https://help.jamfamilycalendar.com/article/28-how-to-use-jam-with-caregivers) | Access scoped to selected family members and lists | Directly overlaps the locked caregiver pilot |
| [Jam Family Assistant](https://help.jamfamilycalendar.com/article/42-jam-family-assistant) | Typed, voice, image, and email intake followed by review | Establishes that multimodal capture alone is not differentiation |
| [Banany](https://banany.app/) | Nanny calendar, coordination, and employment-adjacent workflow | Serves caregivers and families, though its business scope is broader than this pilot |
| [Structured calendar integration](https://help.structured.app/en/articles/329730) | Turning imported events into a day timeline while retaining source colors | Useful execution-view comparable |
| [TimeTree](https://timetreeapp.com/) | Shared-calendar collaboration conventions | A category reference, not part of the locked competitor set |

## Interaction analogies

| Source | Pattern to borrow carefully | Why it is only an analogy |
|---|---|---|
| [MyFitnessPal voice logging](https://support.myfitnesspal.com/hc/en-us/articles/30332897072269-Voice-Logging) | Natural-language capture followed by structured data | Food logging is personal and repetitive; family schedule edits affect other people |
| [MyFitnessPal saved meals](https://support.myfitnesspal.com/hc/en-us/articles/360032272432-How-do-I-create-and-log-remembered-meals) | Reusable routines | A family activity also carries time, place, permission, and recurrence |
| [MyFitnessPal quick log](https://support.myfitnesspal.com/hc/en-us/articles/360032622491-Quick-Log) | Fast entry when full detail is unnecessary | Schedule ambiguity can have a higher consequence than a partial food log |
| [Life360 Circles](https://support.life360.com/hc/en-us/articles/23053441527319-Join-a-Circle) | Explicit membership in a trusted group | The pilot is not a location network |
| [Life360 Check In](https://support.life360.com/hc/en-us/articles/23053645947031-Check-In-With-My-Circle) | Intentional status sharing | Useful without continuous tracking |
| [Life360 temporary sharing](https://support.life360.com/hc/en-us/articles/39407118334103-Temporary-Location-Sharing) | Time-limited sharing for a specific trip | Must remain optional and outside the first loop |

## Platform feasibility references

| Source | What it establishes |
|---|---|
| [Apple EventKit](https://developer.apple.com/documentation/eventkit) | Apple platforms provide permissioned access to calendar events and reminders |
| [Android Calendar Provider](https://developer.android.com/identity/providers/calendar-provider) | Android exposes calendar data through a platform content provider with permissions |
| [Android SpeechRecognizer](https://developer.android.com/reference/android/speech/SpeechRecognizer) | Android provides a native speech-recognition interface |
| [Expo Calendar](https://docs.expo.dev/versions/latest/sdk/calendar/) | A cross-platform native app can access device calendars through Expo's calendar module |
| [Expo development builds](https://docs.expo.dev/develop/development-builds/introduction/) | Custom native capabilities can be included through a development build |
| [Expo BackgroundTask](https://docs.expo.dev/versions/latest/sdk/background-task/) | Background work is deferrable and system-scheduled, so it cannot be a correctness dependency |
| [Apple Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines/) | Published platform design guidance for native interaction and accessibility |
| [OpenAI Responses API](https://developers.openai.com/api/reference/typescript/resources/beta/subresources/responses/methods/create) | A hosted model can return structured output and call application-defined functions; verified 2026-08-20 |

### Multi-device and adaptive-layout research — checked 2026-08-25

| Source | What it establishes | Limit |
| --- | --- | --- |
| [SwiftData syncing model data](https://developer.apple.com/documentation/swiftdata/syncing-model-data-across-a-persons-devices) | SwiftData automatic same-person CloudKit sync requires iCloud and remote-notification capabilities | Does not establish a household permission or conflict model |
| [Core Data + CloudKit mirroring](https://developer.apple.com/documentation/coredata/mirroring-a-core-data-store-with-cloudkit) | Local replica/offline-first direction, same-Apple-Account device scope, and CloudKit model limitations | Not proof that Minder’s current SwiftData schema is eligible |
| [Sharing Core Data objects between iCloud users](https://developer.apple.com/documentation/coredata/sharing-core-data-objects-between-icloud-users), [CloudKit shared records](https://developer.apple.com/documentation/cloudkit/shared-records), and [CKShare participant access](https://developer.apple.com/documentation/cloudkit/ckshare/participant) | Private and shared database scopes, explicit sharing, participant permission, and revocation shape; write permission can alter included records | Does not provide field-level authorization or define Minder’s consent, audit, export, or conflict UX |
| [CloudKit encryption](https://developer.apple.com/documentation/cloudkit/encrypting-user-data) | Account-based CloudKit encryption and encrypted-field/keychain recovery limits | Does not support a blanket end-to-end-encryption claim |
| [CKSyncEngine](https://developer.apple.com/documentation/cloudkit/cksyncengine-4b4w9), [state persistence](https://developer.apple.com/documentation/cloudkit/cksyncenginestateupdateevent/stateserialization), and [optimistic save policy](https://developer.apple.com/documentation/cloudkit/ckmodifyrecordsoperation/recordsavepolicy/ifserverrecordunchanged) | Explicit custom-sync option with durable local state, client-owned queues, and server-version conflict handling | Adds implementation and operations responsibility; not selected for the first personal-sync slice |
| [Sign in with Apple](https://developer.apple.com/documentation/signinwithapple/authenticating-users-with-sign-in-with-apple) and [App Groups](https://developer.apple.com/documentation/xcode/configuring-app-groups) | Sign-in identity is a future service credential; App Groups are same-team on-device extension storage | Neither identifies a household or synchronizes devices |
| [NavigationSplitView](https://developer.apple.com/documentation/swiftui/navigationsplitview), [WindowGroup](https://developer.apple.com/documentation/swiftui/windowgroup), and [background updates](https://developer.apple.com/documentation/usernotifications/pushing-background-updates-to-your-app) | Width-adaptive column collapse, optional multiple windows, and non-guaranteed background delivery | Supports layout/notification constraints, not product parity or alert reliability |
| [Apple Reminders sharing](https://support.apple.com/guide/iphone/share-and-collaborate-iph2a8f9121e/ios) | Comparable pattern: an explicit share scope and person/device notification settings | Product convention only, not an architectural dependency |

These platform references establish feasibility surfaces, not the final architecture. The calendar provider, writeback rules, offline needs, and voice-processing boundary remain open.

## Internal implementation references

| Source | Pattern to reuse | Limit |
|---|---|---|
| an internal hosted-agent reference project | Server-held provider key, short-lived tenant-bound runtime token, role-shaped tool availability, host-retained credentials, contextual runs, model routing, execution limits, and structured streaming UI | Domain-specific; prompt-level `confirmed` writes are not proof of human approval; tenant-shared state, raw audit payloads, incomplete cost controls, and split manual deployment do not transfer |
| `(a path in the author's private workspace)` | Raw-transcript fallback, no audio retention, deterministic routing before model cleanup, and explicit storage boundaries | macOS service, not a mobile calendar foundation |
