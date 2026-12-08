# Minder product and business requirements

Status: Accepted product baseline; expanded for the Trusted Day next-release program
Primary product partner: Harper
Pilot platform: iPhone-first
Distribution: public App Store since 2026-09-20, with TestFlight for pre-release builds, through an active paid Apple Developer Program membership
Last updated: 2026-09-25 (distribution line only; requirements unchanged since 2026-08-30)

## Minder organizes the whole day, not one role

Minder is an everyday planner that connects a person's schedule to the details needed to carry it out. Opening Today should answer what is happening, where to go, when to leave, what to bring, who is involved, and what must be remembered.

Caregiving is one demanding example, not the product category. The same day may contain classes, appointments, errands, workouts, work, plans with friends, personal tasks, pickups, and children's activities.

Minder owns activities created in Minder. It can also import activities from calendars the user chooses. Imported source facts remain read-only by default. One exact source operation may become available only through its own authority, review, result, and recovery contract. Minder-owned activities and details are editable in Minder.

## Scope is inclusion by default

The next major release is not a small duplicate-detector or flight helper. It is the product program required to make a day assembled from calendars, tasks, messages, travel plans, shared responsibilities, and Minder-owned records easy, understandable, and trustworthy.

A capability stays in scope unless both of these are true:

1. current market evidence shows that the capability is neither a baseline expectation in the relevant category nor part of Minder's proposed advantage; and
2. a product decision explains why the user job falls outside Minder's everyday-planner intent or names the safer Minder behavior that fully serves it.

The absence of a provider, credential, permission, backend, or accepted safety contract can block activation. It cannot turn a required capability into “later.” Research, contracts, fixtures, user experience, provider selection, implementation, and evidence work begin in parallel at the earliest safe layer.

| Scope state | Meaning |
|---|---|
| **Required — active** | The product outcome belongs in the next-release program and its implementation can proceed now. |
| **Required — dependency-gated** | The product outcome belongs in the program. Contract, fixtures, interaction, and local seams proceed now. Runtime activation waits only for named authority, privacy, provider, or safety evidence. |
| **Rejected implementation mode** | A particular mechanism conflicts with Minder's trust promise. The user job remains required through a named safer path. |
| **Removed with proof** | The capability leaves the program only through a dated decision that cites current market evidence, product evidence, the affected user job, and the replacement or reason no replacement is needed. |

“Deferred,” “later,” and “optional” are not product-scope states. They may describe a person's choice in the interface or an evidence sequence, never an unowned backlog. The [market baseline](evidence/research/trusted-day-market-baseline-2026-08-29.md), [comparable source matrix](evidence/research/comparable-source-matrix.md), and [Trusted Day release plan](ai-native-release-plan.md) own the current proof.

## The business goal is an assistant-like planner people can trust daily

The first business goal remains regular use by Harper, not a nanny marketplace or an unbounded launch. The next-release business goal is broader: prove that people who coordinate at least two source types will repeatedly trust Minder as the fastest place to understand, prepare, and act on the whole day.

| Business requirement | Next-release outcome |
|---|---|
| Target customer | A person who must keep work, personal, family, school, task, and travel systems but needs one operating view. |
| Activation | The person connects or creates at least two source types, understands **All sources**, and completes one reviewed action without changing an outside source unexpectedly. |
| Repeated value | Minder reduces source switching or prevents a missed conflict, preparation item, arrival milestone, or handoff across ordinary and travel days. |
| Trust | The person can identify source scope, freshness, uncertainty, exact effect, and recovery. False grouping, silent exclusion, or unsafe timing is a stop condition. |
| Monetization | The program must test a paid package and entitlement path. Core safety, manual recovery, and source explanation cannot depend on a paid model. Variable-cost hosted AI or live-data services require a visible allowance and cost cap. |
| Cost | Measure cost per accepted useful result and per retained subscriber, not model calls or generated suggestions alone. |
| Support | A person can inspect, export, reset, and selectively share a content-free diagnostic receipt. Remote incident access requires separate consent and lifecycle authority. |

Paid packaging, hosted AI allowance, bring-your-own-key policy, direct inbox intake, live-data partnerships, same-person sync, and household collaboration are required decisions and implementation paths in this program. Their final provider, price, and activation may depend on evidence. They are not work that begins only after the local loop is finished.

## The pilot starts with one person; shared participation is user-controlled

**Everyday planner.** Runs a mixed personal day, creates activities, adds details, checks preparation items, opens directions, and sets reminders.

**Caregiver.** Uses the same planner for shared family responsibilities, including children, pickups, parent notes, preparation, and handoffs.

**Parent planner.** Shares the calendar, reviews proposed details when required, maintains reusable routines, and controls family access.

**Household participant.** A child, partner, caregiver, or other invited person who may see an explicitly shared day and update permitted preparation items. The first single-person test does not prove this role, but the role is required in the identity, permission, revocation, and acceptance design.

The product uses one shared day. Roles change what a person can see and do in Minder. They do not create separate copies of an activity.

## Evidence and hypotheses stay separate

Observed or directly reported:

- Harper values packing lists, the visual day timeline, directions, relative countdowns, leave reminders, child filters, and collapsed notes.
- The family reportedly offered calendar access and uses a household calendar display.
- “Capture” did not communicate what the control would do. The family-facing action is now **Add to Minder**, followed by a specific heading such as **Add arrival details**.
- Harper wants Minder to replace the work of maintaining a separate calendar, not merely decorate an existing one.
- She wants personal and nanny commitments in one Today view without mentally switching modes.
- She wants manual entry, a user-controlled email intake path, and an **Add to Minder** action from selected text or messages. FP-26 remains a required program outcome; the person chooses whether to use it.
- She does not currently enter her day in Google Calendar and does not see social-app integration as useful.
- Nino reports duplicate-looking Monday entries where flight and hotel plans overlap with shared calendars.
- Nino reports a leave recommendation anchored to flight departure instead of boarding, airport-arrival, security, and check-in needs.
- Those reports show that provider-specific flight matching and flight-only travel semantics are too narrow. Lodging and the rest of an itinerary must remain separate, related, source-visible records.

Still a hypothesis requiring research or a bounded spike:

- Imported events regularly omit execution details.
- Typing, pasting, and device dictation will be faster than returning to a text thread.
- A parent will want to review some caregiver-added details.
- Reusable routines will save more work than they create.
- Email intake can extract enough useful appointment information without creating privacy or correction problems.
- A Share extension is a clearer and more feasible SMS path than passive message access.
- Source-aware relationship review will reduce duplicate-looking clutter without hiding real commitments.
- People will use named source views when the active scope and any safety limit remain obvious.
- Direct email intake, same-person sync, household coordination, and broader task/travel sources will create enough repeated value to justify their operating cost.

These hypotheses determine design, provider choice, and acceptance. They do not remove a capability from the program. Removal requires the proof standard above.

## The first usable loop starts inside Minder

```text
configured calendars, tasks, travel, selected intake, and Minder records
      ↓ source snapshot, provenance, freshness, and authority
relationship review keeps same, related, conflicting, and separate distinct
      ↓
Today shows one trusted Day view
      ↓ type, paste, share, forward, dictate, ask, or open an exact suggestion
Review shows the evidence, uncertainty, target, effect, and recovery
      ↓ explicit save, handoff, or exact authorized source action
Minder records a bounded receipt
      ↓
Today and permitted system surfaces show the updated day
```

When a shared permission requires another person's approval, saving creates an authenticated proposal instead of applying the detail. FP-10 is required and dependency-gated: its contract exists, but the shared service and two-person workflow do not. AI may prepare a proposal; it may not approve or apply its own change.

## The baseline and next release use one coherent set of screens

| Screen | User job | Pilot status |
|---|---|---|
| Today | Run the current day | Active prototype |
| Activity detail | Inspect and change one occurrence | Active prototype |
| Add to Minder | Type, paste, or dictate missing information | Active prototype |
| Review change | Confirm the exact detail before saving | Active prototype |
| Routines | Reuse packing and handoff details | Early prototype |
| Plan | Browse dates and manage Minder-owned activities | Required native screen |
| Pilot summary | Turn direct feedback into priorities | Active research surface |
| Day views and Sources | Choose exact sources; see freshness, completeness, authority, and recovery | Required — active |
| Relationship review | Compare duplicate-looking, related, conflicting, or separate records without losing a source | Required — active |
| Trip | Inspect flights, lodging, rail, rentals, ground transport, reservations, and readiness as one ordered itinerary | Required — active |
| Ask Minder | Ask about one exact activity, task, segment, or visible day and review a typed proposal | Required — active |
| Review inbox | Find pending intake, suggestions, relationship choices, and shared proposals | Required — active |
| Sync and sharing | Manage same-person devices, shared scopes, people, permissions, and revocation | Required — dependency-gated |
| Data and support | Inspect receipts, export or reset Minder-owned intelligence, and recover from provider failures | Required — active locally; dependency-gated remotely |

Internal routes may retain `/capture` and `/capture-review`. No family-facing label uses “Capture” or “Family Plan.”

## The pilot must support these stories

### FP-0 — Set up and navigate Minder

As a person organizing my day, I can start using Minder with or without connecting another calendar and manage integrations without hunting through activity cards.

Acceptance:

- First launch explains that Minder can create its own activities and can optionally read selected calendars.
- Today is the root destination after setup and on later launches.
- A familiar Settings control opens a dedicated Minder Settings screen.
- Settings shows Calendar connection and selection, notification status, location status, the read-only Calendar boundary, and app-owned data controls.
- Calendar permission is requested during setup. Location and notification permission are requested only when the caregiver uses the related feature.
- Every denied permission has a clear recovery path to iOS Settings.
- The shell does not expose empty tabs for routines, contacts, accounts, or parent review before those destinations work.
- Navigation, setup, and settings support Dynamic Type, VoiceOver, keyboard focus, and 44-point operating targets.

### FP-1 — See what matters now

As a person running my day, I can identify the current activity and the next required action without checking another app.

Acceptance:

- Right Now is the strongest element on Today.
- The next activity shows its start time and a relative countdown.
- Missing information and its repair action appear together.
- Harper can identify the next required action within five seconds during a task-based test.
- Today keeps **Right Now** and **Up Next** ahead of chronological noise. **Minder noticed** is a user-enabled, top-of-day exception shelf, not a later-event list: it appears only for one or two enabled, deterministic, exact-target blockers, conflicts, or ready actions that add information not otherwise rendered. With no qualifying insight, it is absent. **Later** is the sole future-event list.
- Simple, reversible Minder-only changes complete immediately and offer one non-blocking, accessible Undo. Delete, reset, imported-detail removal, imported appearance reset, drafts, shared or Trip saves, permissions, notifications, external actions, and Calendar-adjacent changes retain their explicit review or confirmation boundary.
- Source and category filters are independent in one compact **Filters** control. Priority, Informational, and Hidden today stay available from a visible control as well as swipe and VoiceOver actions.

### FP-2 — Know when to leave for the right milestone

As a person moving through my day, I can see when to leave for the milestone that actually determines whether I am on time.

Acceptance:

- An ordinary appointment works backward from its reviewed arrival target, not blindly from its displayed start time.
- A flight works backward from the earliest required reviewed milestone, such as bag drop, check-in, airport arrival, security, gate readiness, or boarding. Departure is not a substitute.
- Lodging preserves check-in opening, check-in deadline when supplied, stay, check-out, property address, and reservation facts separately. A route to the hotel does not treat the stay's first calendar block as the universal arrival deadline.
- Rail, rental-car, ground-transfer, parking, cruise, activity, and restaurant segments retain their own departure, pickup, arrival, opening, closing, reservation, and connection meanings.
- The first upcoming activity shows the leave time as both a clock time and a relative countdown and names the target milestone.
- Travel estimates identify their source and freshness once real map data exists.
- The prototype labels invented travel values as synthetic.
- An unavailable estimate never presents an invented time as live data.
- A live provider or specialist handoff may supply volatile status. A language model never invents a gate, delay, cancellation, check-in rule, property policy, or operating deadline.

### FP-3 — Open the destination

As a caregiver, I can open the exact activity destination in the installed map service.

Acceptance:

- The visible action says **Open Maps**.
- Its accessible name includes the destination and map service.
- The action is disabled or absent when the destination is not exact enough to navigate safely.

### FP-4 — Set a leave reminder

As a caregiver, I can request a notification before the calculated departure time.

Acceptance:

- Set alert explains when the notification will occur before requesting permission.
- Denied notification permission leaves a clear recovery path.
- A changed or removed source event cancels the previous alert and tells the user to recalculate before setting a replacement.
- The web prototype simulates this behavior. The iOS implementation schedules one real, replaceable local notification; delivery still requires physical-device acceptance.

### FP-5 — Prepare without clutter

As a person carrying out an activity, I can open preparation details when I need them and keep the day compact when I do not.

Acceptance:

- Things to bring and Notes & reminders are separate collapsed disclosures.
- Packing rows are full-width semantic toggles.
- Every change receives immediate feedback and Undo.
- Later activities render as compact chronological rows.

### FP-6 — Add a missing detail

As a person organizing an activity, I can type, paste, or dictate useful information without learning a product term.

Acceptance:

- Navigation says **Add to Minder**. The page heading names the specific information being added.
- All three input methods enter the same editable field.
- The app stores reviewed text, not audio.
- Empty input produces a linked error and moves focus to it.

### FP-7 — Review before saving

As a caregiver, I can see and correct the exact value that will be saved.

Acceptance:

- The review identifies the dated activity and proposed field.
- Unresolved information prevents saving and identifies what is missing.
- The saved value exactly matches the approved value.
- The interface says that the family calendar remains unchanged.

### FP-8 — Correct a local detail safely

As a caregiver, I can edit or remove a Minder detail without changing the source event.

Acceptance:

- Source calendar facts and Minder details are separate visual sections and data types.
- Remove requires a clear local-only confirmation.
- Add, edit, remove, completion, and packing changes provide Undo.
- Repeating events bind local details to an exact dated occurrence.

### FP-9 — Reuse preparation

As a caregiver or parent planner, I can apply a reusable packing or handoff routine to one dated activity.

Acceptance:

- Applying a routine is explicit and reversible.
- A routine never appears as a source calendar event.
- An ambiguous match requires the user to choose the target occurrence.
- Reordering has visible controls even if drag is later added as an accelerator.

### FP-10 — Review a proposed shared change

Status: **required — dependency-gated.** The contract and implementation plan exist. Minder still has no working authenticated service or two-person acceptance receipt. A simulated local queue would misrepresent that state.

As a parent planner, I can approve or decline a caregiver proposal with enough context to understand its effect.

Acceptance:

- Review shows the current and proposed values together.
- It identifies who proposed the change and which dated activity it affects.
- Approval applies the exact stored proposal, not regenerated model output.
- Decline leaves the family calendar and current Minder value unchanged.
- Identity, household membership, permission, expiry, revocation, retention, and audit are enforced outside the client.
- A person can leave the shared scope without exposing or deleting another person's private Minder state.

### FP-11 — Choose an activity identity

As a family member, I can assign an emoji and color to an activity for faster recognition.

Acceptance:

- Emoji and color are user-selected Minder details.
- The choice applies to every occurrence with the same exact calendar source activity ID; it never title-matches another event.
- The activity editor calls this section **Appearance** and offers named presets, the system color picker, and validated `#RRGGBB` entry.
- Removing the custom appearance restores Minder defaults without removing the activity or changing Calendar.
- A visible name always accompanies them.
- Color never carries status or permission meaning by itself, and foreground text remains readable when a light custom color is selected.

### FP-12 — Give product feedback

As a pilot reviewer, I can comment on the whole page or one section and send the note with its screenshot.

Acceptance:

- Page-level feedback does not require selecting a section.
- Section feedback displays a numbered marker.
- The reviewer can preview what will be shared.
- Notes and screenshots remain on the device until the reviewer shares or downloads them.

### FP-13 — Create and edit an activity in Minder

As a person who does not maintain another calendar, I can create an activity directly in Minder and make it part of my day.

Acceptance:

- Add activity asks for a title and supports optional date, time, location, people, notes, things to bring, reminders, and related tasks.
- The first save requires only the minimum information needed to place or retain the activity; details can be added later.
- Minder-owned activities can be edited, rescheduled, duplicated, or removed with confirmation and Undo where practical.
- A Minder-owned activity is visibly distinguished from a read-only imported activity without dominating Today.
- Manual entry, paste, and device dictation converge on the same reviewable activity draft.

### FP-14 — Add information from another app

As a person receiving a useful date, place, or instruction elsewhere, I can send it to Minder without retyping it.

Acceptance:

- The iOS Share sheet exposes **Add to Minder** for user-selected content. The implemented adapter set supports plain text, one web link, and one image or screenshot; readable documents follow as a separate adapter.
- Every shared item enters one bounded intake envelope that retains its declared type, original user-selected content or a safe local reference, source context, and extraction provenance.
- Minder routes known types through a suitable local adapter first: text parsing for text, URL validation for links, Vision text recognition for images, and local text extraction for readable documents.
- When deterministic extraction cannot resolve meaning, a user-consented AI adapter may propose structured fields only after the person approves sending the minimum necessary content. The proposal identifies inferred values and uncertainty.
- Supported shared content opens an editable review inside the Share sheet. **Add to Minder** finalizes the reviewed values there; **Review later in Minder** is a durable secondary path. Neither path silently creates or changes an activity before explicit confirmation.
- Minder shows the extracted time, location, people, notes, and uncertainties before save.
- The extension stores a durable command before reporting completion. The host imports that exact command at most once, even after interruption or retry.
- Unsupported, encrypted, dangerous, oversized, or unreadable input receives an honest explanation. Minder does not silently upload it, fetch a shared URL, or invent missing fields.
- The first SMS implementation does not claim passive inbox access. The user explicitly shares selected content to Minder.
- Direct email intake is required as a product outcome. Forwarding and scoped mailbox connection are competing mechanisms, not an excuse to omit intake. Both receive provider-neutral contracts and fixtures now. A runtime path activates only with identity, consent, correction, retention, deletion, abuse, and provider evidence.
- Minder never treats receipt of mail as consent to run hosted AI, save an event, or keep an attachment. Every extracted result remains a reviewable proposal.

### FP-15 — See the current action from the Home Screen

As a person moving through my day, I can enable a Home Screen widget and see what I need to do right now without opening Minder.

Acceptance:

- The widget shows **Right Now** when an activity is active; otherwise it shows **Up Next** with its start time or an honest no-upcoming-activity state.
- The first widget keeps notes, people, addresses, access codes, and medical details hidden by default.
- The widget identifies when its information was refreshed and never presents stale information as current.
- Tapping the widget opens the exact activity in Minder.
- Widget data follows the same source authority as Today and never writes to Calendar.
- The widget supports VoiceOver, Dynamic Type, and the available system widget sizes without relying on color alone.

### FP-16 — Identify and prioritize activity sources

As a person combining personal, work, and shared calendars, I can see where each activity came from and decide which calendars should drive my day.

Acceptance:

- Every imported activity on Today identifies its exact source calendar. Minder-owned activities identify Minder as their source.
- Each selected calendar has one independent attention role: **My day** or **Reference**. Calendar visibility and attention role remain separate settings.
- Existing and newly selected calendars default to **My day**. Minder never guesses a role from an account name, calendar title, or event content.
- **My day** activities may lead Right Now, Up Next, and the Home Screen widget.
- **Reference** activities stay visible in chronological Today sections but never displace a My day activity in Right Now, Up Next, or the widget.
- Role changes use the same transactional save boundary as calendar selection. Save and relaunch preserve them; Done and Not now discard draft changes.
- Attention roles affect Minder presentation only. EventKit remains read/refresh-only.

### FP-17 — Choose the sources that define this day

As a person with several calendars, task lists, travel plans, and shared responsibilities, I can use **All sources** or a named Day view without forgetting what I excluded.

Acceptance:

- **All sources** is the default and broadest configured view. “All” never implies a source the person did not connect.
- A saved Day view contains exact source scopes only. Person, category, attention, and record-kind filters remain separate.
- Today always names the active Day view and gives one-action access to **All sources**.
- Excluded-source and affected-item counts are shown only when current evidence can support them. Unknown stays unknown.
- A person-authored Focus, Shortcut, App Intent, time, or location rule may select a view. Minder says why it changed and never lets a model choose silently.

### FP-18 — Know whether the day is complete enough to trust

As a person relying on Today, I can tell whether included sources and cross-view conflict checks are current.

Acceptance:

- Every configured source reports authority, included scope, last successful refresh, and current, refreshing, stale, denied, failed, removed, or unsupported state.
- **View completeness** describes included sources. **Safety coverage** describes all configured sources used for cross-view conflict checking. The interface never fuses the two.
- An unavailable included source makes the view visibly partial. An unavailable excluded source may leave the view current while making conflict checking visibly limited.
- Stale evidence carries its observation time and cannot silently drive a new relationship, readiness plan, alert, or external action.
- Every recoverable state links to the exact permission, account, source, refresh, or configuration action needed.

### FP-19 — Understand duplicate-looking and overlapping records

As a person seeing similar entries from work, personal, family, task, and travel sources, I can understand whether they are the same commitment, related work, a real conflict, a coincidental overlap, or still unresolved.

Acceptance:

- Minder keeps **same commitment**, **related task**, **related milestone**, **conflict**, **separate**, and **unresolved** as different states.
- Same time, similar title, carrier code, hotel name, or shared attendee can generate a candidate. None proves sameness by itself.
- Hard exclusions prevent different record kinds, materially different times, distinct recurrence occurrences, or conflicting locations from being hidden as one item.
- A combined presentation exposes every source member and its exact source route in one action.
- A real overlap remains visible as two obligations and may generate one exact conflict review.

### FP-20 — Review and remember one relationship safely

As a person resolving source clutter, I can compare the evidence and choose how Minder presents the exact records without changing either source.

Acceptance:

- Review shows matching facts, disagreements, privacy-safe source labels, freshness, uncertainty, and the exact presentation effect.
- Choices include **Show together**, **Link as related**, **Keep separate**, **Choose fact for Minder presentation**, and **Decide later** only where semantically valid.
- A choice binds exact source identities, occurrences, evidence versions, and scope. It never becomes a title-wide rule.
- Material source change invalidates the choice and returns it to review.
- Undo, restore, and source inspection remain available. Calendar, task, travel, and shared source records remain unchanged.

### FP-21 — See one provider-neutral travel itinerary

As a traveler, I can understand an ordered trip that includes every relevant reservation and commitment, not only a flight.

Acceptance:

- The travel model supports flight, lodging, rail, rental car, ground transfer, parking, cruise or ferry, activity, restaurant, meeting, and note segments without hard-coding a supplier as the category boundary.
- Provider, carrier, property, agency, confirmation, route, address, phone, source link, time zone, and status remain data with field-level provenance.
- Lodging preserves check-in, stay, check-out, address, phone, and reservation facts. It can relate to a shared-calendar stay block without erasing either record.
- Multiple segments belong to one Trip, retain deterministic order across time zones, and survive a corrected re-share without creating an unexplained duplicate.
- Unsupported providers still work through reviewed generic fields, manual entry, paste, Share, or forwarding. Provider-specific actions fail closed.

### FP-22 — Prepare for travel operations and change

As a traveler moving between home, airport, station, hotel, rental counter, meeting, and return trip, I can see the next operational deadline and what must happen before it.

Acceptance:

- Readiness works backward from each segment's reviewed milestone and explicit allowances. It never uses one generic five-minute event buffer.
- Every leave plan binds a person-reviewed transport mode and route context: driving, transit, walking, cycling, ride service, parking, rental pickup, terminal transfer, or an explicit manual fallback. Vehicle, mobility, accessibility, baggage, parking, and transfer constraints remain typed assumptions instead of hidden model guesses.
- A flight leave plan works backward from a reviewed airport-arrival target, boarding milestone, check-in and security allowances, terminal or parking transfer, and route estimate. Flight departure alone is never the leave-time anchor.
- Route source, origin, destination, selected mode, calculated time, observation time, freshness, expiry, and unsupported state remain visible and correctable. Minder never silently chooses or switches a mode, treats no route as zero travel, or turns stale location or traffic into a current recommendation.
- Connections preserve arrival, transfer, pickup, check-in, boarding, and minimum-change meanings separately.
- Weather may propose a sourced preparation item or reviewed buffer. It never supplies flight or property status.
- Volatile flight, gate, cancellation, delay, rail, rental, or lodging status comes from a versioned provider adapter or an explicit specialist handoff. A model is not a live-data source.
- Offline, stale, unsupported, and conflicting states remain useful through the reviewed itinerary and manual fallback without false precision.

### FP-23 — Include tasks and reminders without flattening them into events

As a person whose obligations span task systems and calendars, I can see and prepare the work without losing its type or completion authority.

Acceptance:

- Minder can read selected Reminders lists through a read-only internal adapter even when the operating-system permission is broader.
- Provider-neutral contracts cover external task and meeting systems before individual adapters are chosen.
- List identity, list purpose, item identity, assignment, recurrence, due date, scheduled time block, meeting start, preparation task, and completion state remain different facts.
- Shared chores, errands, shopping items, packing items, and meal-preparation commitments use the same typed task/list authority. Minder does not flatten them into calendar events or treat a recipe, grocery order, and the work of preparing a meal as the same record.
- External tasks remain source-linked. Completion, scheduling, or edit requires an exact reviewed action with provider result and recovery.
- Permission denial, revocation, refresh failure, and deleted lists update view completeness and safety coverage honestly.

### FP-24 — Ask Minder about an exact thing

As a person who needs help interpreting or preparing one activity, task, Trip segment, or visible day, I can ask in ordinary language and receive a bounded, reviewable answer.

Acceptance:

- The question binds the exact visible target and discloses the fields Minder will use.
- Deterministic extraction and rules run first. An eligible on-device model may produce a typed proposal for unresolved language.
- Hosted AI is a required fallback path to evaluate. A call requires per-item consent, minimum necessary data, a cost/allowance decision, and a complete local/manual alternative.
- The result contains evidence, uncertainty, editable fields, and no mutation tool. Save, notify, send, approve, reschedule, or complete remains a separate reviewed action.
- Minder does not add an unbounded whole-life chat history. Ask Minder is bounded proposal/help over the exact selected activity, task, Trip, review, or visible Day context. Exact scoped retrieval is TD-59 / FP-40, not chat.

### FP-25 — Receive the right help on the right surface

As a person moving through the day, I can receive one timely, privacy-safe action without reopening or rereading the whole plan.

Acceptance:

- Today, widget, Live Activity, local notification, Apple Watch or CarPlay-compatible system surface, Siri, Spotlight, Shortcuts, Focus, and App Intents consume the same privacy-filtered trusted projection.
- A surface carries one current action, readiness plan, or exact review route. It never becomes a second timeline or AI-written summary.
- Every notice has a reason, source/freshness state, expiry, exact target, dismissal, and recovery.
- A user-authored automation may open a view or draft. It cannot bypass review or broaden source scope.
- Locked and glanceable surfaces omit private titles, people, addresses, notes, codes, and medical details by default.

### FP-26 — Bring in email and connected content deliberately

As a person receiving confirmations, appointments, school notices, and instructions by email, I can send or connect the minimum useful content to Minder and correct it before save.

Acceptance:

- Forwarding, explicit Share, selected-message intake, and scoped mailbox connection converge on the same provider-neutral intake envelope and review contract.
- A selected message, thread excerpt, or call note carries the exact source app, account or conversation pointer, selected-content boundary, one-time consent, link-back when supplied by the source, and retention/deletion state. Selecting one item never authorizes ambient inbox, thread, call, or message-history analysis.
- A connected mailbox uses explicit account and folder/query scope, least privilege, visible last access, disconnect, deletion, and replay protection.
- Forwarding has sender verification, abuse controls, duplicate handling, delivery receipts, retention limits, and a recovery path.
- Raw mail and attachments are deleted after the bounded retention need. A reviewed record keeps only necessary fields and provenance.
- No incoming item silently creates, changes, notifies, or shares a record. Hosted interpretation has separate per-item consent.

### FP-27 — Continue the same trusted day across personal devices

As one person using iPhone, iPad, Mac, Watch, or a replacement phone, I can continue with the same Minder-owned state without confusing personal sync with household sharing.

Acceptance:

- Same-person sync covers Minder-owned activities, Day views, relationships, overlays, routines, readiness profiles, receipts, and preferences with explicit schema versions.
- Conflict, offline edit, migration, restore, account change, and device removal behavior is deterministic and recoverable.
- Source records are refreshed from their owning source where possible rather than copied into an unexplained Minder master record.
- A sync outage leaves local Today usable and visibly marks what did not sync.
- Personal sync never grants another person access.

### FP-28 — Share responsibilities without sharing everything

As a household member, I can participate in an explicit shared scope with permissions I understand and can revoke.

Acceptance:

- A household is an authenticated, consented shared projection. It is not another person's private store.
- Roles separately control view, propose, approve, edit Minder-owned fields, complete permitted preparation, and invite or remove people.
- Shared calendars are not the whole household job. Explicitly shared task lists, chores, errands, shopping or packing lists, and meal-preparation commitments preserve list membership, assignee, due or recurrence meaning, completion authority, source, and revocation independently.
- Shared proposals retain proposer, target, exact value, expiry, approval state, and audit history.
- Revocation stops future access, preserves required audit evidence, and explains the treatment of already-shared data.
- Calendar, Reminders, mailbox, and provider permissions do not automatically become household permissions.

### FP-29 — Take an exact external action without losing control

As a person ready to act, I can open, prepare, or perform one exact source action and understand whether it succeeded.

Acceptance:

- A safe handoff opens an exact input-supplied or currently validated destination. Minder never guesses a provider URL or custom scheme from a confirmation number.
- Source writeback is designed per operation: create, edit, reschedule, complete, cancel, check in, send, pay, or delete never share one blanket authority.
- Each enabled operation shows the exact source, record, current value, proposed value, side effects, reversibility, and recovery before confirmation.
- Provider success, rejection, timeout, uncertain result, replay, and later source change receive distinct receipts.
- A model may prepare arguments for review. It cannot invoke the external action.

### FP-30 — Understand the product, price, data, and support boundary

As a customer, I can understand what Minder does locally, what uses a paid or remote service, what data it keeps, and how to recover.

Acceptance:

- Onboarding and Settings distinguish local intelligence, on-device model eligibility, hosted allowance, live-data provider, personal sync, and household sharing.
- Core source explanation, manual review, correction, reset, and recovery remain available without a paid hosted model.
- Entitlements fail closed and never make a previously safe day appear complete when a paid service expires.
- A person can export or reset Day views, relationships, readiness profiles, suggestions, receipts, and shared state according to authority.
- Support receives content-free reason codes by default. Any content-bearing diagnostic requires preview and explicit share.
- The release measures activation, repeated mixed-source use, useful accepted actions, corrections, reversals, trust failures, retention, willingness to pay, and variable service cost as separate outcomes.

### FP-31 — Know whether the day can actually fit

As a person balancing fixed commitments and flexible work, I can see whether the day is realistic and which exact items are at risk.

Acceptance:

- Minder preserves source meanings for due date, do time, deadline, estimate, priority, dependency, project or context, assignee, and completion authority. It never converts them all into event start times.
- Capacity uses fixed commitments, reviewed task estimates, travel and preparation time, availability windows, and personal boundaries. Missing estimates or unavailable sources remain visible unknowns.
- Overload and at-risk states name the exact tasks, commitments, evidence, and assumption that produced them.
- A model may propose an estimate, priority, or order for review. It cannot silently rank a person's obligations, invent a deadline, or decide that an item no longer matters.
- The view remains useful when no estimate is available: the person can add one, keep the item unestimated, or open its source.

### FP-32 — Reserve time without silently rewriting a source

As a person choosing when to do flexible work, I can place, lock, move, split, or remove a reviewed work block without confusing it with the source task or meeting.

Acceptance:

- A task, its due date, a Minder-owned work block, an external calendar event, a focus hold, and a routine remain distinct linked records.
- The safe default is a reversible Minder-owned plan. Writing a block to Calendar or rescheduling a provider task uses FP-29's exact per-operation review and receipt.
- Every proposed block shows the exact task, duration, allowed window, fixed conflicts, travel or preparation effects, target store, and what will change.
- A person can lock, move, split, skip, restore, or Undo a block through visible controls. No model continuously rearranges retained source systems.
- Source changes, missed blocks, completion, permission loss, or a changed Day view invalidate or re-review affected plans instead of leaving false certainty.

### FP-33 — Keep routines, focus, and buffers flexible

As a person with recurring responsibilities and protected time, I can include them in the day without pretending they are fixed appointments.

Acceptance:

- Minder distinguishes a fixed event, deadline task, flexible routine, focus window, travel buffer, preparation buffer, break, and personal boundary.
- A routine or focus plan retains frequency, duration, allowed window, minimum useful duration, priority, skip behavior, and exact scope.
- A conflict may move a flexible Minder plan only through a visible, reversible decision. It never hides the fixed commitment that caused the conflict.
- A suggested habit, routine, focus block, or buffer explains the reviewed evidence and never becomes a source calendar event without an exact FP-29 action.
- Missed and skipped routines remain honest outcomes. Minder does not fabricate completion or streaks.

### FP-34 — Prepare beyond today without creating a second planner

As a person looking ahead, I can prepare tomorrow, the coming week, or an upcoming trip from the same trusted source graph.

Acceptance:

- Today remains the root operating surface. A bounded look-ahead uses the same Day views, source status, relationships, task meanings, Trip graph, and review contract.
- Tomorrow and week preparation show fixed commitments, due work, expected load, travel readiness, unresolved conflicts, and missing evidence without generating a second model-written timeline.
- Each future result carries the source snapshot, time zone, generated time, expiry, and assumptions needed to judge whether it is still useful.
- A person can choose the horizon and return to Today in one action. A model never changes the horizon or active Day view silently.
- A future suggestion can prepare a reviewed task, routine, readiness item, or work block. It cannot mutate a source before the exact review path passes.

### FP-35 — Coordinate availability without leaking the day

As a person arranging time with others, I can understand and share bounded availability or review proposed times without exposing unrelated source details.

Acceptance:

- Availability uses an explicit source set, date range, time zone, working hours, buffers, and privacy policy. Partial or stale sources make the result visibly limited.
- The shared result exposes only the minimum busy/free or offered-slot information. Event titles, notes, people, locations, private calendars, and excluded-source facts remain hidden unless explicitly included.
- Openings, polls, proposals, invitations, RSVP, and proposed-new-time states retain organizer, invitee, response, expiry, and exact source authority.
- Confirming, declining, proposing, or creating an event is a separate FP-29 operation with target, effect, receipt, uncertain state, and recovery.
- Minder never represents an unavailable or excluded source as free time.

### FP-36 — Preserve the full meaning and material of a commitment

As a person inspecting one commitment, I can see its real lifecycle and the supporting information needed to carry it out.

Acceptance:

- All-day state, local and display time zones, recurrence series and occurrence, organizer and invitee roles, RSVP, free/busy state, cancellation, working-location or out-of-office meaning, location, conference link, notes, and attachments remain typed source facts.
- A moved, canceled, detached, or exception occurrence never inherits a title-matched relationship, overlay, attachment, or action.
- Files, photos, and links remain source references where possible. A selected local copy follows the same minimum-content, review, retention, deletion, and consent rules as other intake.
- Today may summarize the next useful action, but one gesture opens the exact source facts, people, material, and recovery route.
- Any invitation, RSVP, conference, attachment, or source edit uses its exact provider authority rather than a general calendar permission.

### FP-37 — Turn a completed commitment into reviewed follow-up

As a person leaving a meeting, appointment, or handoff, I can turn selected outcome material into exact tasks or commitments without passive recording or silent action.

Acceptance:

- Input is explicitly selected text, notes, a transcript, a document, a selected message or thread excerpt, a selected call note, or a source-provided summary. Minder does not begin recording, join a call, or read an inbox or conversation history on its own.
- The input envelope binds the source commitment, source app, exact selected-content boundary, conversation or item pointer when available, one-time consent, retention/deletion policy, and safe link-back. A different message, thread, call, or source requires a new selection.
- Deterministic extraction or a bounded model may propose decisions, follow-up tasks, owners, dates, and related commitments with field-level evidence and uncertainty.
- Every proposal identifies its source commitment and exact input. The person can correct, discard, keep for review, save as Minder-owned state, or invoke a separately authorized source action.
- A proposed owner is not an assignment and a proposed date is not a deadline until the authorized person reviews it.
- Raw selected material is deleted after its accepted retention need. The durable record keeps only reviewed fields, bounded provenance, and a content-minimized receipt.

### FP-38 — Execute the reviewed plan with focus and transition support

As a person doing the work, I can start one reviewed task or work block and remain oriented through interruptions, breaks, and transitions.

Acceptance:

- Focus binds an exact selected task or Minder-owned work block. A visual timer or countdown is a person-controlled aid, not evidence of work.
- A person can review task breakdown, start, pause, resume, switch, complete, stop, take a break, and receive transition cues. Actual time, estimate, and completion remain distinct facts. Every actual-time observation identifies whether it came from a person-controlled timer or a manual entry, and can be corrected or cleared with a visible correction history.
- No passive time tracking, coercive streak, fabricated completion, source mutation, or hidden reprioritization is permitted.

### FP-39 — Review what happened and improve the next plan

As a person ending a day or week, I can compare the reviewed plan with what actually happened and choose what carries forward.

Acceptance:

- Plan-versus-actual distinguishes completed, missed, skipped, moved, and unknown. Each state identifies its exact plan, source snapshot, freshness, and evidence. A source change, unavailable source, or incomplete refresh becomes visible `unknown` or returns to review; a local timer or plan never asserts source completion. A check-in is explicit and may be declined.
- Daily shutdown and a bounded weekly review can carry an item forward only through review. Learning suggestions expose their evidence and remain reviewable.
- Minder does not infer mood, health, or employee performance; produce a productivity score; silently change priority; or automatically create a deadline or action.

### FP-40 — Find an exact fact without widening trust scope

As a person searching a trusted scope, I can find one commitment, task, Trip segment, preparation item, or source fact and inspect its exact record.

Acceptance:

- Deterministic scoped retrieval runs first. Bounded semantic assistance may use only authorized indexed fields. A source deletion, permission revocation, scope exclusion, retention deletion, or reset fail-closes every deterministic index, semantic representation, cache, snippet, count, and exact-record route before another result can be returned.
- Each result exposes kind, source, scope, freshness, and evidence, then opens the exact record.
- No result is distinct from incomplete, unavailable, or excluded sources. Private/excluded details cannot leak in result text or counts. There is no unbounded whole-life chat.

### FP-41 — Keep planning preferences under personal control

As a person, I can control the planning preferences Minder remembers and undo that memory.

Acceptance:

- Typed preferences include hours, boundaries, buffers, default durations, transport mode, route and airport allowances, mobility/accessibility and vehicle constraints, parking and terminal-transfer assumptions, routine windows, notice choices, language, time zone, and comparable planning inputs.
- Minder distinguishes an explicit setting, one-off override, reviewed learned suggestion, and source fact. It shows why, scope, effect, history, and deterministic precedence: an exact source fact is never overwritten; a valid one-off override wins only for its declared scope and expiry; then the most-specific explicit setting wins; a reviewed learned suggestion has no effect until accepted.
- A person can edit, forget, reset, and export. Changed evidence, account, or time zone invalidates a value where appropriate.
- No silent model learning, title-wide or household-wide generalization, sensitive-trait inference, or sync/share beyond separate authority.

### FP-42 — Keep the trusted day useful and honest offline

As a person without a reliable connection, I can keep using the last verified day without mistaking cached or expired facts for current truth.

Acceptance:

- Today, named Day views, source state, relationships, Trip, tasks, capacity, retrieval, review inbox, and the current-action projection can reopen from one versioned local checkpoint. Every source retains its observed time, expiry, completeness, permission state, and last successful refresh.
- Offline and expired are different states. Reviewed local facts remain visible with their age; unavailable live status, traffic, weather, provider actions, and remote approvals are named as unavailable. Expired evidence cannot create a new relationship, readiness claim, availability result, semantic result, or external action.
- A person may continue explicitly local, review-safe Minder-owned work. Any queued intent is versioned, idempotent, inspectable, cancelable, and reconciled before it becomes shared state or a source action.
- Relaunch preserves the same honest offline state. Reconnection refreshes each source, compares exact versions, surfaces changed or conflicting facts, invalidates stale deterministic and semantic material, and requires review where authority or meaning changed.
- Deletion, permission loss, source exclusion, retention deletion, account change, reset, or reconnect invalidates affected caches, snippets, counts, routes, widgets, Live Activities, notifications, Spotlight/App Intent results, and other system projections before another result is shown.
- Offline behavior passes for **All sources** and named Day views across an ordinary mixed day and a Trip day. A blank day, silently current styling, fabricated completion, hidden conflict, or queued source mutation is a stop condition.

## Source authority is visible and predictable

- Minder-owned activities are editable in Minder.
- Imported source fields remain read-only unless one exact operation has its own accepted authority, review, result, and recovery contract. Automatic writeback remains prohibited.
- Calendar attention roles change Minder presentation only; they never change source events.
- A Minder detail is a separate record attached to a family, source event, and exact occurrence.
- The app never matches an overlay by title or array position.
- Recurring-event changes never imply series editing.
- Stale, unavailable, or unmatched source data is visible.
- No model receives a direct calendar or Minder mutation tool.
- Source refresh, trusted projection, personal sync, household sharing, provider handoff, and source writeback remain distinct operations in code and copy.
- Any external action revalidates exact target, current value, permission, and evidence immediately before execution.

## Privacy starts with less data

- Synthetic fixtures contain no real child names, addresses, access codes, medical details, or calendar tokens.
- Voice uses operating-system dictation and stores only reviewed text.
- A hosted model receives only the minimum fields required for a proposal.
- Shared files stay local during deterministic extraction. Cloud AI analysis requires a clear per-item approval and receives only the minimum content needed for the proposed fields.
- Authentication and family membership are checked by the server before any shared change.
- Forwarded or connected mail has explicit source scope, retention, deletion, disconnect, replay, and abuse controls.
- Personal sync and household sharing use separate stores or scopes, permissions, revocation, and incident boundaries.
- Live travel, weather, hosted AI, and external task providers disclose the provider and failure state at the point where their data affects a proposal.
- Feedback notes warn reviewers not to enter private family information.

## Mobile behavior sets the design bar

- Every primary flow works through tap, vertical scroll, normal text entry, and device dictation.
- Touch targets prefer Apple’s 44-point minimum.
- Dynamic Type, VoiceOver, Reduce Motion, increased contrast, and keyboard operation remain supported.
- Swipe, drag, and long press are supplemental accelerators with visible equivalents.
- Desktop widens the same hierarchy. It does not introduce a second information architecture.
- Widgets, Live Activities, notifications, Watch, CarPlay-compatible surfaces, Siri, Spotlight, Shortcuts, Focus, and App Intents use the same exact-target commands and privacy-filtered projection as the app.

## The first iOS device slice has concrete acceptance

The existing SwiftUI device slice covers parts of FP-1 through FP-9 and FP-11 through FP-16. The next-release program adds FP-17 through FP-42. Dependency gates determine whether a lane can use a live provider or shared service. They do not remove the requirement, its contract, fixtures, interaction, fallback, or evidence plan.

Acceptance:

- On a physical iPhone, the app explains calendar access before requesting it and reads only calendars the caregiver explicitly selects.
- Calendar denial shows an honest empty setup state and a Settings recovery path. Synthetic fixtures never appear during a normal launch.
- A Minder detail binds to a source event identifier and one dated occurrence. A moved, deleted, recurring, or unavailable occurrence never silently receives a title-matched overlay.
- The EventKit adapter exposes no source-event create, update, or delete operation. Add, edit, remove, packing, completion, and alert changes leave the source calendar unchanged.
- Apple Maps opens only for an exact destination. Travel estimates show when they were calculated; unavailable travel never appears as live data.
- Set alert shows the intended delivery time before requesting notification permission. A source-time, destination, or occurrence removal cancels the previous alert and requires a fresh estimate before replacement.
- Local overlays, packing state, activity emoji/color, and alert receipts survive termination and relaunch. An unmatched overlay remains visible as needing review.
- The core loop works with large Dynamic Type and VoiceOver. Primary controls retain 44-point touch targets.
- Type, paste, and iOS keyboard dictation enter the same field. The first slice requests no microphone or speech-recognition permission and stores no audio.

## Delivery evidence lives outside the PRD

This document owns the product and business requirements and acceptance criteria. It does not own implementation status.

- [Minder requirements traceability](requirements-traceability.md) is the one FP-0 through FP-42 map for implementation, tests, evidence, status, and remaining gaps.
- [Minder native test strategy](native-test-strategy.md) defines the automated, simulator, device, upload, Beta Review, tester-delivery, and tester-acceptance evidence layers.
- [Minder slice Definition of Done](definition-of-done.md) prevents a slice from being called complete when a required layer remains open.
- [Minder native technical implementation](native-technical-implementation.md) describes the architecture that currently exists.
- [Trusted Day intelligence release plan](ai-native-release-plan.md) maps every intelligence, source, sync, sharing, ingress, travel, system-surface, business, and operations capability to a parallel implementation path.
- [Trusted Day execution board](trusted-day-execution-board.md) owns work lanes, integration order, dispatch state, and receipts.

These files extend Blueprint at the project level. Blueprint continues to own initiative stages, decisions, actor outcomes, and reviewer gates.

## The prototype closes after behavior is understood

The prototype stage is complete when:

1. Harper runs an anonymized realistic day on her phone.
2. She finds Right Now, departure, preparation, and directions without explanation.
3. She adds, reviews, corrects, saves, removes, and restores a detail.
4. A parent understands one proposed change and the source-calendar boundary.
5. Calendar, map, notification, sync, sharing, intake, live-data, and external-action unknowns have bounded evidence or proof-backed removal decisions.
6. Findings update these requirements and the story priorities.

Feedback does not pause the build. Each round changes the next slice while implementation continues.

## The next major release closes one complete Trusted Day program

Work begins in parallel from shared contracts and synthetic fixtures. Integration remains ordered because source authority and review semantics must stay consistent.

```text
shared source, relationship, proposal, action, and receipt contracts
├── source breadth: Calendar, Reminders, tasks, meetings, travel, intake
├── understanding: relationships, field meaning, on-device and hosted fallback
├── execution: preparation, readiness, notices, system surfaces, exact actions
├── continuity: personal sync, household sharing, approval, revocation
├── operations: entitlement, privacy lifecycle, support, incident recovery
└── evidence: comparables, device workflows, interviews, diary, willingness to pay
      -> one trusted Today integration
      -> exact release-candidate and human-acceptance gates
```

The integration order is:

1. Freeze source, relationship, travel, proposal, action, receipt, privacy, and entitlement contracts.
2. Build every source and service path to provider-neutral fixtures with feature flags off.
3. Mount the local trusted projection, review, preparation, travel, and fallback paths.
4. Activate each external path only after its named permission, lifecycle, provider, cost, recovery, and physical evidence passes.
5. Do not close the next-release program until every required outcome is implemented and accepted or removed through the proof rule. A disabled prototype is not a shipped capability.

## Open decisions choose an implementation, not whether the job exists

| Decision | Required outcome while the decision is open | Evidence that chooses the path |
|---|---|---|
| Same-person sync technology | Versioned sync contract, conflict corpus, migration, offline behavior, and local fallback | CloudKit/device tests, account-change recovery, privacy, and multi-device acceptance |
| Household service and identity | Shared projection, permission, proposal, approval, revocation, and audit contracts | Two-person security review, lifecycle decision, incident model, and acceptance |
| Direct email path | Forwarding and scoped-mailbox envelopes, fixtures, correction, retention, deletion, and abuse controls | Real provider capability, permission scope, delivery reliability, correction burden, and user preference |
| Task and meeting providers | Provider-neutral snapshot and action contracts plus selected Reminders | Source-demand interviews, permission scope, lifecycle cost, and proof that the adapter improves the mixed day |
| Hosted AI and bring-your-own-key | Typed adapter, consent receipt, allowance, failure, and manual fallback | Accepted-result improvement, latency, privacy, provider terms, cost, and support burden |
| Live travel data | Provider-neutral status/freshness contract and specialist handoff | Coverage across flight, rail, rental, and lodging; accuracy; terms; cost; outage behavior; and travel-day value |
| Source actions | Exact per-operation review, result, replay, uncertainty, and recovery contract | Named user job, provider support, reversibility, permission scope, and physical end-to-end evidence |
| Price and package | Entitlement seam, no-paywall safety rule, trial measurement, and cost cap | Repeated use, willingness to pay, retention, variable cost, and support load |
| Public name and claim | Evidence-bounded release language | Exact build, public availability, download, observed workflow, and human acceptance |

## Rejected modes have required safer replacements

These are not deferred features. They are implementation shapes that fail Minder's intent.

| Rejected mode | Why it is outside the product intent | Required Minder behavior |
|---|---|---|
| One copied canonical calendar or task database | It erases source authority and makes partial refresh look complete. | Source snapshots, evidence, relationships, and a trusted projection. |
| Automatic duplicate deletion or merging | A false match can hide a real obligation. | Reviewed presentation grouping with every source preserved. |
| Autonomous rescheduling or broad writeback | It changes systems the person still relies on without exact authority or recovery. | Exact proposals, reviewed per-operation actions, provider receipts, and Undo or recovery. |
| Whole-life chat with persistent broad context | It expands data access and adds a second way to understand Today. | Natural-language help bound to an exact item, Trip, review, or visible day. |
| Silent mailbox, message, file, or location-history analysis | It exceeds the minimum data needed to organize a selected day. | Explicit Share, forwarding, scoped connection, one-shot location/route use, consent, and deletion. |
| A Minder-owned live aviation network | Specialist status coverage is a separate data business and language models cannot supply operational truth. | Provider-neutral live-data integration or specialist handoff plus Minder's itinerary and readiness layer. |
| Payroll, caregiver marketplace, or multi-family administration | These serve employment or operator businesses, not the person's job of running one trusted day. | Household roles and approvals only where they directly support the shared day. |
| Passive tracking, employee surveillance, coercive streaks, or fabricated completion | It turns a personal plan into unconsented monitoring and makes execution evidence dishonest. | Exact reviewed focus state with person-authored start/pause/resume/switch/complete/stop and actual time distinct from estimate/completion. |
| Hidden preference learning or title-wide/household-wide generalization | It cannot explain who authorized the memory or why it affects a plan. | Typed, inspectable setting/override/reviewed suggestion/source-fact memory with forget, reset, export, and scoped invalidation. |
| Scope-blind semantic search | It can turn excluded, stale, or unavailable content into a false answer or privacy leak. | Deterministic chosen-scope retrieval first and bounded semantic assistance only over authorized indexed fields with visible partiality and provenance. |
| Inferred mood or health, productivity scoring, or automatic retrospective action | It claims sensitive facts and alters a person's plan without evidence or review. | Explicit optional check-in, evidence-bound reflection suggestion, and reviewed carry-forward only. |

Product naming remains an open release decision. Continuous location history remains rejected; exact one-shot or user-authorized route context is required instead.
