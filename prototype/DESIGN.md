# Prototype design contract

The release goal, screen inventory, user stories, and acceptance criteria live in [`docs/product-requirements.md`](../docs/product-requirements.md). This file owns the prototype's visual and interaction contract.

## Controlling point

The web prototype expresses the caregiver-heavy first slice inside Minder's broader everyday-planner contract. It shows how an imported family calendar can become an executable day without duplicate entry or unsafe edits. It does not narrow the native product to caregiving or override the PRD's mixed personal-and-caregiving direction. It is a product-design and feedback surface, not a go/no-go experiment. Each route shows one confident take.

## Five visual and behavior rules

1. **Match what already exists or mark it proposed.** Calendar provenance, time, recurrence, and system permission patterns follow the device conventions. Every Minder product surface is labeled PROPOSED because no production product exists.
2. **Use customer terminology.** Use Minder, activity, things to bring, handoff, source calendar, one-day change, review, and unresolved. Avoid Family Plan, Capture, agent, payload, workflow engine, or synchronization jargon in family-facing copy.
3. **Savings-first / positive framing.** Lead with what is ready, what happens next, and which repeated instruction or preparation step the run sheet saves. Show what needs attention without fear, surveillance, or manufactured urgency.
4. **One primary action per page.** Today promotes the next action. Review Change promotes Save change. Activity Detail promotes the context-appropriate action. This rule becomes a structural lint check.
5. **Use progressive disclosure.** The run sheet shows the next necessary facts. Source metadata, history, recurrence, and secondary notes appear on demand.

## Planned experience

```text
/today
  -> /activity/:id
  -> /capture-review
  -> /today

/pilot-summary
  -> feedback -> product priorities
```

The first view contains Next, Happening now, Completed, and Needs attention. Add to Minder accepts typed, pasted, or dictated text. Every input method produces the same editable review fields. The source calendar remains visibly authoritative.

## Product information architecture

Three structures were compared against preparing a shift, capturing a parent message, correcting an imported event, packing, handoff, parent review, and older-child participation.

| Candidate | Strength | Failure |
|---|---|---|
| Day-first and role-adaptive | Preserves the caregiver's immediate next action while supporting later parent and child views | Requires explicit role-shaped navigation and permissions |
| Object-first workspace | Strong desktop browsing across calendars, activities, packing, messages, and people | Makes a caregiver choose a data section before running the day |
| Person-first family hub | Gives an older child a clear personal space | Fragments one caregiver shift across separate child views |

Use the day-first, role-adaptive structure. **Minder** presents one shared day through role-shaped views instead of creating separate nanny, parent, and child products.

```text
Minder
├── Today / My day             Run today's permitted activities
├── Plan                       Parent view of upcoming activities
├── Add to Minder              Message, typing, or dictation into a reviewed proposal
├── Review                     Parent decisions on pending proposals
├── Routines                   Reusable packing, handoff, and activity details
└── Activity detail
    ├── Source calendar facts  Read-only
    ├── Minder details         App-owned overlays
    └── Status and handoff     Role-scoped contribution
```

The current prototype exposes Today, activity detail, Add to Minder, review change, routines, parent Plan/Review, and product feedback. The older child's My day/My prep does not enter the pilot merely to demonstrate the future taxonomy.

The core content unit is an **activity occurrence**: one dated instance of a source event. It carries source identity, occurrence time, recurrence scope, freshness, family identity, and permitted contributors. Packing, completion, handoff, and caregiver notes are separate local overlays.

## Mobile interaction contract

- Ordinary taps, vertical scrolling, standard text entry, and operating-system dictation must complete every primary flow.
- A packing row is a full-width semantic toggle. Checking it creates a reversible local completion overlay and announces the new state.
- Mark done, remove detail, and packing completion provide Undo. No state is inferred from time or location.
- Swipe, long press, and drag may accelerate an action only after the same action is visible and keyboard-accessible.
- Defer swipe-to-complete until direct use proves the visible action too slow. Never use swipe delete for a calendar-linked activity.
- Drag may reorder app-owned routine or packing items. It may never reorder source-calendar activities.
- Long press may open the same visible More menu. It is never the only way to find an action.
- Source recurrence controls never imply that the app can edit the family calendar series.
- Offline views show source freshness. They never silently reattach an overlay to a similar event.
- Prototype feedback supports both page-level and section-level comments. A reviewer can comment on the overall layout and design with a screenshot of the visible page, or choose a specific section and receive a numbered on-screen marker. Keyboard users can focus a section and press Enter.
- Prototype annotations remain browser-local until an authenticated feedback service exists. Saving a note captures a numbered screenshot of the selected section. Reviewers can share the notes and screenshots through the device share sheet, copy the text, or download the files, and are warned not to include private family data.

## Visual system

- Use native system typography and controls where possible.
- Let the family choose one emoji and one stable color for each person or activity. Always pair that identity with a visible name; never make emoji or color the only cue.
- Express state with words, icons, and badges: Ready, Needs detail, Changed today, From family calendar, Done.
- Use large touch targets and preserve Dynamic Type or browser text scaling.
- Keep motion functional: confirm capture, save, completion, and live-state change.
- Desktop widens the same hierarchy; it does not introduce a second information architecture.
- Today uses a chronological single-column timeline at every current prototype width. Right Now is the dominant card, followed by compact preparation disclosures, then Coming Up. Desktop widens the same hierarchy instead of turning it into a dashboard.
- Activity detail and feedback cards may use two columns from 760px because their columns are equal and independent.
- At constrained widths or high text scale, the header shows the current section and moves secondary destinations into an accessible overflow control.
- The visible map action says **Open Maps**. Its accessible name includes the exact destination and map service.
- The next activity shows both its start time and a relative countdown. When travel data is available, it also shows a labeled leave time and estimated drive duration.
- Things to bring and notes/reminders use separate semantic disclosures. Both remain collapsed until opened and retain keyboard and screen-reader operation.
- Today places the week rail first, then visible person filters, then Car, Quick info, Contacts, and Add shortcuts.
- The week rail and person filters stay compact, light, and visually secondary to Right Now. Their 44px targets remain intact even when their typography and decoration are reduced.
- Missing-detail copy and its repair action remain adjacent on mobile. Source time and place follow them.
- Feedback evidence uses a neutral information accent, not the amber attention color used for missing caregiver details.
- Spacing uses 4, 8, 12, 16, 24, 32, and 48px. Controls use a 14px radius, panels 22px, and chips the pill radius (`apps/portal/src/styles/prototype.css:10`; `prototype/artist-brief.md:11`, `:43-44`).

## Component library direction

Keep the component set small and domain-shaped:

- `ResponsiveHeader` owns role navigation, the current section, and high-text-scale overflow.
- `DayTimeline` orders activity occurrences and renders Right Now, Next, later, and completed groups.
- `ActivityOccurrenceCard` composes person, status, missing detail, action, source facts, packing, and handoff without owning calendar data.
- `SourceFactsPanel` and `LocalDetailsPanel` preserve the authority boundary everywhere.
- `PackingToggleRow` exposes a full-row semantic checked state, pending state, and Undo event.
- `ProposalReview` shows the exact candidate change, uncertainty, scope, provenance, and approval action.
- `FreshnessBadge` expresses fresh, stale, unavailable, or unmatched with an icon and label.
- `UndoNotice` announces a reversible local mutation and returns focus to the changed occurrence.
- `MoreMenu` is the visible equivalent for any later long-press or swipe accelerator.
- `FeedbackAnnotations` owns site-wide annotation selection, numbered markers, browser-local review, and copy/download export without changing product data.

Prefer variants and composition over parallel caregiver, parent, and child component families. Role differences change data and allowed actions; they do not create three visual systems.

## Architectural invariants

1. **Boundary parsing is required.** Calendar input, dictated text, and stored fixture data are parsed at their boundaries; internal libraries receive constrained types.
2. **Pages declare their own metadata.** Each prototype route sets `window.PROTO_PAGE = { id }` for navigation, review, and smoke tests.
3. **Cross-cutting concerns use one Providers interface.** Fixture data, time, navigation, capture, and instrumentation enter through a single replaceable boundary.
4. **One primary call to action is structural.** A lint or test checks that each route promotes no more than one primary action.
5. **Activity occurrence is the identity boundary.** Overlays attach to a family, source event, and exact dated occurrence rather than an array position or title match.
6. **Roles shape capabilities.** Parent, caregiver, and older-child tool and navigation availability derive from active membership and permission, not hidden prompt instructions or client-only labels.
7. **Gestures have visible equivalents.** No gesture is the sole path to navigation, mutation, confirmation, or recovery.

## Data and privacy rules

- Fixture data is synthetic and labeled as such.
- No child name, birthdate, home address, calendar token, or private event text enters the repository.
- Source facts and local overlays are different types and different visual sections.
- Voice input stores reviewed text, not audio.
- No prototype control writes to a real calendar.
- Location permission is not requested. Directions open an address in the installed map app.

## Testing baseline

The current web portal and fixture prototype use:

- **Linting and typing:** ESLint plus strict TypeScript checks
- **Unit:** Vitest only for parsing, recurrence scope, overlay matching, and priority-rule logic
- **End-to-end:** Playwright with one `@smoke` happy path for Today → Review → Save → Today; WebKit covers the mobile viewport
- **Performance:** Lighthouse CI on the stakeholder preview, using repeated runs; this applies to the web review surface, not a future native binary
- **Security:** Gitleaks on pull requests and main, Dependabot, `npm audit --audit-level=high`, and a reporting path in `SECURITY.md` before any public repository

Skip coverage gates, mutation testing, Snyk, CodeQL, and a broad UI unit suite during the fixture prototype. ADR-0006 resolved the native framework. [Minder native test strategy](../docs/native-test-strategy.md) now owns the automated, simulator, physical-device, and TestFlight acceptance layers.

## Prototype continuation

The current pilot-led revision keeps Today chronological while making Right Now the dominant visual anchor. Don’t Forget and Notes & Reminders sit directly below as compact disclosures. The first upcoming activity moves into Coming Up with its start time, countdown, leave time, drive estimate, arrival buffer, Maps action, and alert control; remaining activities become condensed rows. The week rail, person filters, and supporting person labels are visually quieter without shrinking their touch targets. The palette is soft ivory with muted periwinkle, butter yellow, and dusty sage rather than the earlier icy blue-gray and bright purple. The hosted web prototype still labels travel and alert behavior as synthetic. The native iOS slice now has EventKit-coordinate, MapKit, one-shot location, and local-notification adapters; physical travel and notification acceptance remains open. Feedback from the pilot user and family changes priorities and interactions through `research/funnel/pilot-week.md`; it does not gate continued development. Calendar safety and privacy invariants still block unsafe implementations.
