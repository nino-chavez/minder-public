# Day Ahead — Minder notices

Status: **implemented-open.** The legacy local `Looking ahead` card was replaced
with the bounded **Minder noticed** shelf described here. Current source and
simulator contracts cover exact-target packing notices and reversible
hide/mute/restore/Undo. Physical workflow, accessibility, and human acceptance
remain open. This contract authorizes no Calendar write, provider connection,
account, network request, notification, model call, or release.

## Decision

Day Ahead is not a second version of the timeline. It is a small, local
**Minder noticed** exception shelf at the top of Today, separate from the
chronological plan. It appears only when Minder can state a new, specific fact
that changes what a person can do now or prepare for soon.

The job is: **spot a missing decision or a time-sensitive problem before it
causes friction, then take the person to the exact place to resolve it.**

The normal day has no rail. A chronological event never qualifies merely by
being later today. **Later** remains the one complete chronological list.

```text
selected, visible Today facts
  -> deterministic, exact-target insight checks
  -> 0–2 actionable Minder notices
  -> exact existing detail / review surface
  -> optional local Hide or Mute, each reversible

never: event list -> summary card -> duplicate event list
```

The visible product term is **Minder noticed**. “Day Ahead” remains the feature
and documentation name, not a heading that promises an all-day summary.

## What we took from Gemini, and what we deliberately did not

Google's current Daily Brief separates timely, actionable **Top of mind** items
from longer-term **Looking ahead** suggestions. It supports item source
inspection, chat, complete/dismiss, and helpful/not-helpful feedback. Google's
I/O material describes a connected, background system that organizes and
prioritizes inbox, calendar, and task information after opt-in.

Sources verified 2026-08-26: [Gemini Daily Brief help](https://support.google.com/gemini/answer/17077455?hl=en)
and [Google's I/O Daily Brief announcement](https://blog.google/innovation-and-ai/products/gemini-app/next-evolution-gemini-app/).

Those are useful interaction precedents, not a contract Minder can claim to
match. Gemini's product requires connected apps, Personal Intelligence, memory,
background processing, and a subscription. Minder currently has local,
read-only Calendar facts and reviewed local Trip facts. It must not pretend to
have inbox context, goals, background awareness, learned preferences, a chat
history, or completion authority.

Minder adopts four principles:

1. Put an observation in the person's day only when it is timely and actionable.
2. Show its exact source and the reason it exists.
3. Let the person hide it or say that kind is not useful.
4. Never turn an observation into an automatic change.

It does **not** adopt Gemini's calendar-wide ranking, background collection,
memory, chat, or completion behavior.

## Three competing structures

| Structure | Shape | What works | Why it loses or wins |
| --- | --- | --- | --- |
| A. Dedicated brief sheet | A once-per-day, expandable summary of the day above **Right Now**. | Could work for a future connected, goal-aware assistant. | **Defer.** It asks Minder to summarize a day without enough signal and makes a person open a surface to find a problem. |
| B. Inline cues only | Put every useful observation inside the affected activity card or detail. | The cue is close to its evidence and action. | **Reject as the whole answer.** It hides a time-sensitive problem until the person happens to open the right activity. Keep inline detail as the destination after a shelf action. |
| C. Hybrid exception shelf plus contextual detail | A top-of-day shelf has at most two derived insights; its action opens the exact activity detail or review. | Adds only novel help, preserves chronology, has an honest no-brief state, and lets the person resolve the issue in context. | **Choose.** It is useful on a local, read-only product now and can grow without becoming a duplicate timeline. |

### Scenario check

| Day | A. Forecast strip | B. Morning sheet | C. Minder noticed |
| --- | --- | --- | --- |
| A normal work day: calls at 11 and 1, nothing missing | Repeats both calls. | Says little of value. | No shelf; the plan begins with **Right Now**. |
| AA 4321 comes from a reviewed Trip, Calendar, and Share | Repeats the flight. | Could hide the source story. | One coalesced flight in the timeline; no notice when facts agree. |
| Calendar says `Chicago ORD` but has no exact coordinate | Shows the flight again. | Buries the repair under a summary. | “Review destination” in the shelf links to the exact flight; no route or Maps claim until review resolves a place. |
| A same-day priority activity has local packing incomplete | Lists the activity again. | Requires opening to know what is wrong. | “Finish packing” opens that exact Activity detail. |
| Two reviewed sources disagree on a flight time | May silently show two flights. | Makes disagreement easy to miss. | “Review flight details” names the conflict and opens the reviewed comparison; no silent merge. |
| A low-priority work calendar or family item is informational or hidden | Adds noise to the forecast. | Risks elevating noise in a morning brief. | Never emits a notice. It remains available only in its attention list. |
| Two useful problems at once: missing hotel address and departure packing | A long list gets longer. | A large brief competes with Now. | Shows two compact notices; more live in a deliberate `Minder notices` list. |

## Exact eligibility and insight contract

Only the same-day packing row in the scenario table is Slice 1. The destination
and conflict rows are later test cases, not current eligibility.

An insight is eligible only if all conditions hold:

1. **Slice 1:** it is **Top of mind today** for one exact target visible in the
   selected Today day after source, person, and category filters. It must be a
   same-day timed activity. It does not read tomorrow's or a later day's input.
   **Plan ahead**, including tomorrow or one-to-seven-day packing, is deferred
   until a later slice supplies explicit future-day input and its own evidence
   and review contract.
2. The target is active and **Priority**. For Slice 1 it is timed;
   all-day, completed, canceled, Reference, Informational, and Hidden today
   items cannot emit one.
3. The exact signal type is enabled by the person. This retains ADR-0008's
   opt-in, activity-scoped proactive-help boundary. The obsolete `Show Day
   ahead brief in Today` setting is removed, not silently treated as consent for
   a different capability.
4. The condition has a deterministic, human-readable reason, an exact target,
   and a reachable review or detail action.
5. The same `(kind, exact target, evidence digest)` is not hidden, and the kind
   is not muted.
6. It adds information not already rendered as a competing cue. A target/kind
   appears once across Today; an existing preparation cue or local suggestion
   must be migrated into this rail or suppressed for that evidence.

The shelf shows zero, one, or two insights. When more qualify, it says `See 3
more notices` and opens a deliberate, source-labelled **Minder notices** list;
it never turns Today into an append-forever feed. The list retains the same
exact-target actions and Hide/Mute controls. Ordering is: **Top of mind today**
first, then **Plan ahead**; inside a group, an affected time already inside its
action window, then nearest affected time, then stable kind order. There is no
opaque priority score.

**Top of mind today** has a same-day or immediate action window. In Slice 1 it
is the only group. A later **Plan ahead** group may hold a reviewed travel
blocker due in the next one to seven days only after future-day input exists;
it must not become a weekly event list.

### Slice 1 — the one useful, routable signal

`departurePacking` is the only notice that ships with legacy-card retirement.
It is already supported by a real exact-target detail route, so the first
vertical slice removes the bad surface and replaces it with a useful one in the
same release.

| Kind | Deterministic evidence in the current local model | Window | Visible notice and action | Stop condition |
| --- | --- | --- | --- | --- |
| `departurePacking` | One timed, active Priority Today item has local packing still incomplete: an imported Calendar occurrence qualifies **only** when its exact occurrence has a persisted `MinderOverlay.localPackingItems` row absent from that exact overlay's `packedItems`; a Minder-owned timed activity qualifies when a `packingItems` row is absent from that UUID's `packedItemNames`. | Top of mind on the selected day, before the item starts. | **Review packing** — “3 items left to pack on your Minder packing list.” Opens that exact activity detail. | An imported Calendar occurrence without persisted local `MinderOverlay` packing is excluded. So are Calendar-provided `ActivityOccurrence.packingItems`, a Trip projection, and a parser-suggested list. Do not save, mark packed, or change Calendar from the notice. |

This uses the source model that currently powers `PreparationCue`. It replaces
that competing cue for the same target/evidence. A future reviewed Trip packing
relationship is not implied: the current `LocalSuggestionTodayAdapter` can
prove a lodging address gap, but it deliberately has no reviewed local-packing
relationship for a departure.

### Later signals — blocked until their action routes and evidence exist

| Kind | Dependency before enablement | Intended window and action | Stop condition |
| --- | --- | --- | --- |
| `destinationNeedsReview` | An explicit place-search, selection, save, relaunch, and exact-target review route. This route is currently unproven. | Top of mind within 24 hours; Plan ahead within seven days for reviewed travel. **Review destination** may say it cannot calculate travel time until a place is confirmed. | It is **not part of Slice 1**. Text such as `Chicago ORD` is evidence to review, never a coordinate, route, or Maps action Minder may invent. |
| `lodgingAddressNeedsReview` | A reviewed Trip detail route that can repair and save an exact lodging address. | Plan ahead within seven days. **Review stay address**. | No Maps action, address inference, or provider lookup until a person reviews it. |
| `sourceConflict` | Hardened cross-source comparison that records a reviewed conflicting time, airport, or stay date and has an exact comparison screen. | Top of mind within 48 hours. **Review flight details**. | Never merge, overwrite, choose a winner, or call a conflict a duplicate. A three-source AA 4321 record that agrees is provenance on one timeline item, not an insight. |
| `scheduleTravelConflict` | Reviewed fixed travel readiness/leave boundary plus an exact comparison route. | Top of mind on the selected day. **Review timing**. | No inferred duration, route calculation, event move, or priority change. |
| `leaveTimeReady` | A current exact-target travel-estimate presentation that can retain the estimate's destination fingerprint, calculation time, and source start. | Top of mind until the activity starts. **Check travel**. | It is not part of Slice 1 and cannot cause location access, routing, Maps launch, or an alert. Its freshness and dismissal rules are specified below. |

### Future `leaveTimeReady` freshness contract

[`TravelEstimate.freshnessInterval`](../ios/Minder/Minder/TravelService.swift)
is **10 minutes**, and `isStale` becomes true at that threshold. A
`leaveTimeReady` notice is eligible only when the estimate is less than 10
minutes old, its exact occurrence/segment, destination fingerprint, and source
start still match, and its calculated leave-by time is now or within 30 minutes.

Minder reevaluates that predicate while Today is visible and on ordinary app
foreground refresh. It never refreshes an estimate, asks for location, or runs
in the background to keep a notice alive. At the 10-minute threshold the notice
disappears; the existing travel detail may offer **Recalculate**. It does not
replace the stale result with a guess.

Hiding `leaveTimeReady` persists through countdown ticks and ordinary Today
rerenders. It becomes eligible again only after a person explicitly calculates a
new matching estimate, or the target's start/destination changes; expiry at the
activity start simply removes it. This prevents a dismissed “leave in 25 min”
notice from returning every minute as its wording changes.

## Information hierarchy and interaction

```text
Today header / date / filters
Minder noticed        top-of-day exception shelf, only if 1–2 eligible insights exist
Right Now
Up Next (and its existing direct travel state)
Later                 the sole chronological future list
Informational / Hidden today / Earlier
```

The shelf is visually lighter than **Right Now** and separated from chronology
by the day header, not inserted between a timeline heading and its first row.
It does not interrupt an active detail/review flow. Today-target notices follow
the active source, person, and category filters. Plan-ahead Trip notices follow
source/category filters and are absent when a person filter makes their target
ambiguous. Clearing a filter does not preserve a hidden card from a previous
view.

Each notice contains:

1. a semantic symbol and short kind label, such as `Travel`;
2. a one-line title that states the repair or decision;
3. a one- or two-line exact reason, including the affected activity and time;
4. an explicit source/provenance line; and
5. one primary action plus a More menu.

The primary action always opens the existing exact detail or an explicit review
surface. It does not save, complete, navigate outside Minder, or request a
permission. The More menu provides:

- **Hide this** — hides this unchanged exact insight immediately, shows the
  existing non-blocking exact-target Undo, and persists an opaque local
  dismissal. Changed relevant evidence makes it eligible again.
- **Mute this kind** — turns off this signal kind on this iPhone, removes its
  current notices, and offers the same Undo.
- **Why am I seeing this?** — reveals the deterministic condition, exact
  source labels, and the fact that Minder has not changed Calendar.

There is no “Mark complete.” A person completes packing, a review, or an
activity in that surface; the insight then naturally expires. There is no
thumbs-up/down in v1 because Minder has no learning model or cross-device
preference store. **Hide** and **Mute this kind** are the honest local feedback
controls.

### Settings, hidden notices, and exact Undo

The **Minder noticed** section in Settings is the one owner of notice
preferences. As shipped (checked 2026-09-25 against `MinderSettingsView.swift`
and `LocalSuggestionViews.swift`), it contains:

```text
Notice types
  Packing notices for departures   Enabled / Muted (off by default, shown as Muted)
  More notice types appear only with their implemented routes

Hidden notices
  Finish packing — Flight to Newark, 1:15 PM       Restore
  Earlier Minder notice (target no longer present) Restore
```

Every new kind, including `departurePacking`, defaults **OFF** after install or
migration. Old `minder.day-ahead-brief-enabled` values, whether ON or OFF, and
the old dismissal digest grant no new notice consent. A person explicitly turns
on each kind from this screen before it can appear.

**Mute this kind** sets that kind OFF and displays `Muted` in Notice types. It
does not delete the person's exact hidden-notice records. **Turn on** enables
only that kind; it does not restore a separately hidden unchanged notice.

Hidden-notice rows use current target text only when the current local target
is still resolvable. The persisted record remains opaque. If the kind is ON,
**Restore** removes only that exact dismissal and the notice can reappear if its
current eligibility still holds. If the kind is muted, the row offers **Turn on
& restore**, an atomic preference-plus-dismissal change. A row whose target is no
longer resolvable is titled "Earlier Minder notice" and offers the same
**Restore** or **Turn on & restore**; there is no **Remove record** control.

Hide, Mute, Turn on, Restore, and Turn on & restore each save before updating
the UI. A successful Hide or Mute posts one existing
`LocalUndoQueue` item carrying the exact prior dismissal and/or kind-enabled
state. **Undo** writes only that prior state back; **Keep** leaves the changed
state. If persistence fails, leave the notice and settings unchanged and show a
specific retry error.

`LocalUndoQueue` is an in-memory, short presentation queue, not durable undo
history. The banner auto-dismisses after 30 seconds when VoiceOver is off. With
VoiceOver on, it remains until the person dismisses it or chooses Undo. It does
not survive relaunch. The saved hidden or muted state does survive relaunch and
is recoverable from this Settings surface; Settings restore is a new deliberate
change, not a deferred Undo.

### Slice 1 copy

| Condition | Title | Reason | Primary action |
| --- | --- | --- | --- |
| Packing gap | Finish packing | `Flight to Newark starts at 1:15 PM. 3 items left to pack on your Minder packing list.` | Review packing |

### Future Slice 2 copy — not reachable in Slice 1

| Condition | Title | Reason | Primary action |
| --- | --- | --- | --- |
| Text-only airport | Review destination | `Flight to Newark starts at 1:15 PM. Minder needs an exact place before it can calculate travel time.` | Review destination |
| Source conflict | Review flight details | `Your Trip and Calendar list different departure times for AA 4321.` | Review flight details |
| Existing estimate | Check travel | `Leave in 25 min for Newark Liberty. Apple Maps calculated this 4 min ago.` | Check travel |

Never say “urgent,” “priority,” “AI,” “smart,” “Minder knows,” or “because we
think this matters.” Never say a text location is a destination, a map estimate
is live when stale, or a provider source is current merely because it was
imported.

## Visual design

The surface should feel like one clear interruption, not a decorative feature
card. It uses system semantic colors and hierarchy, never the selected
activity's Appearance color as a full-surface tint. The current lavender
failure came from nesting bordered buttons inside an accent-colored card.

The following wireframes are Slice 1. They show only the live **Review
packing** route. Future destination, conflict, lodging, and travel actions have
no current visual representation: they are unreachable until Slice 2's review
or detail routes are implemented and proven.
- One grouped container, with a subtle separator or semantic material surface.
  No nested pill rows, no large colored blobs, and no colored text used as the
  sole indicator.
- Use `.primary`, `.secondary`, and semantic system colors for text. The symbol
  gets the state color plus a textual kind label; the title and action remain
  readable in every chosen app appearance.
- One primary full-width action per notice. More is a 44-point labelled menu,
  not an unexplained ellipsis. On regular widths, the action may trail the text
  only while its 44-point target and content remain intact.
- A maximum of two notices makes the rail visually lighter than **Up Next**.
  It cannot use title-sized type, hero imagery, pulsing, or an animation that
  competes with the current activity.

### iPhone

```text
MINDER NOTICED
┌──────────────────────────────────────┐
│ [checklist] Packing          More ▾  │
│ Finish packing                       │
│ Flight to Newark starts at 1:15 PM.  │
│ 3 items left to pack on your Minder  │
│ packing list.                        │
│ Local Minder packing · Work ·        │
│ read-only                            │
│ [ Review packing                   ] │
└──────────────────────────────────────┘

┌──────────────────────────────────────┐
│ RIGHT NOW / UP NEXT                  │
│ Flight to Newark · 1:15 PM           │
└──────────────────────────────────────┘

LATER
┌ Flight to Newark · 1:15 PM ─────────┐
```

The rail never repeats the flight title as an independent event card; it names
the affected item only as evidence for the repair. When no notice qualifies,
the shelf is absent and **RIGHT NOW** is the first primary surface.

### iPad

```text
┌──────────── primary day ────────────┬── Minder noticed ───────┐
│ RIGHT NOW / UP NEXT                  │ [Travel] Finish packing │
│                                      │                 [More]  │
│ LATER                                │ reason + source         │
│                                      │ [Review packing]        │
├──────────────────────────────────────┼─────────────────────────┤
│                                      │ selected detail         │
└──────────────────────────────────────┴─────────────────────────┘
```

The adjacent rail is allowed only when the scene is at least **1,120 points**
wide and Dynamic Type is below Accessibility sizes. That leaves at least 420
points for the day, 320 for notices, and 340 for the existing inspector. At
800–1,119 points, in Split View, or at Accessibility Dynamic Type, use the
iPhone-style inline top shelf above **Right Now**. No notice is moved into a
hidden side rail. At `xxLarge` and above, or whenever the measured content will
not fit, stack the primary action and `More` vertically at full width.

### Mac

```text
┌──────────── Today ─────────────┬──── Minder noticed ──────────┐
│ Right Now / Up Next / Later     │ [Travel] Finish packing     │
│                                 │ reason + source [Review]    │
├─────────────────────────────────┼───────────────────────────────┤
│                                 │ Activity detail              │
└─────────────────────────────────┴───────────────────────────────┘
```

Mac uses the same 1,120-point rail threshold, reading order, source language,
and max-two limit. A narrower window falls back to the inline shelf. Keyboard
focus reaches the notice title/action/More in order; Return or Space activates
the focused action. It is not a dashboard or a permanent side widget.

## Accessibility

- Dynamic Type may make title, reason, source, and action stack. At `xxLarge`
  and above, or when the available width cannot preserve 44-point controls,
  action and More stack at full width. Nothing clips, truncates the reason into
  ambiguity, or drops the More controls.
- Every button and menu is at least 44 by 44 points. Use a text-labelled
  `Menu("More", systemImage: "ellipsis.circle")`, retaining the label for
  VoiceOver and Voice Control.
- VoiceOver order is: heading; kind; title; reason; source and source authority;
  primary action and its outcome; More actions. Every action has a unique,
  human-readable target descriptor: carrier plus flight number plus scheduled
  time when available (`Review flight details for American Airlines 4321 at
  1:15 PM`); otherwise title plus scheduled time plus source label. Never use a
  raw UUID, and never rely on a repeated title alone.
- Increased Contrast and Differentiate Without Color use an icon and visible
  kind label, not color alone. Respect Reduce Motion; this surface should need
  no attention-seeking motion.
- An insight has an accessibility identifier based on kind and exact target, not
  its title. UI tests must observe the same semantic route people use.

## Data, privacy, audit, and model roles

The engine is deterministic in v1. It consumes only visible local Today facts,
reviewed Trip fields, existing local packing state, and a current user-requested
Apple Maps estimate. It does not read mail, app content, device location, or
new Calendar facts in the background.

```text
DayAheadInsight {
  kind: departurePacking | destinationNeedsReview | lodgingAddressNeedsReview
      | sourceConflict | scheduleTravelConflict | leaveTimeReady
  exactTarget: dated Calendar identity | Minder UUID | reviewed Trip segment UUID
  affectedAt: Date
  evidenceDigest: opaque versioned digest
  sourceAuthority: Calendar read-only | Minder editable | reviewed Trip
  dismissal: none | hidden(exact digest) | muted(kind)
}
```

Slice 1 does not introduce a Day Ahead preference store. It uses the existing
`LocalSuggestionPreferenceState` through
`UserDefaultsLocalSuggestionStateStore` at
`minder.local-suggestion-preferences.v1`. That store JSON-encodes the Codable
set of enabled kinds and `LocalSuggestionDismissal` records. Each dismissal is
keyed by kind, opaque target, opaque evidence digest, and `expiresAt`; the
existing controller prunes an expired dismissal on load. The Slice-1 migration
clears only obsolete Day Ahead keys and never changes this existing local
suggestion data into consent.

Persist only enabled/muted kind state and these opaque exact-target/evidence
digests. Do not persist titles, locations, addresses, packing text, map routes,
raw Share content, external URLs, or a copy of the timeline for this feature.
The visible source line is provenance, not a claim that a source is fresh or
correct.

An on-device model is not needed for Slice 1 or any listed deterministic
condition. A future
on-device model may suggest a **candidate** category or a conflict for review,
but deterministic validation must establish the exact target, action, and
visible reason. Hosted generative AI remains only the separately consented,
structured proposal path. It may not rank Day Ahead, inspect Calendar broadly,
or change an activity.

The local audit minimum is a contract version, kind, opaque exact target,
opaque evidence digest, enabled/muted state, and hide/restore outcome. No
Calendar write, source mutation, provider action, notification, or external
analytics event is available from the rail.

## Implementation slices and acceptance contract

### Slice 1 — atomic legacy retirement plus useful packing notice

This is one atomic release: remove `DayAheadBrief`, its card, visible Settings
switch, legacy dismissal state, and timeline-derived tests **while adding** the
typed insight model, local preference/dismissal store, top shelf, exact-target
packing route, Hide/Undo, Mute/Undo, settings restore screens, and accessibility
semantics. Do not ship legacy removal as a standalone blank slice.

Migration clears the obsolete preference and dismissal digest. Old ON and OFF
both become no consent. The only new kind in this slice is
`departurePacking`, defaulting OFF until a person explicitly enables **Packing
notices** in Settings. **Later** becomes the only later-event surface.

Slice 1's generator can emit **only** `departurePacking`. Every other
`DayAheadInsight` kind is unreachable in this release: no destination,
lodging, conflict, schedule, or leave-time condition may render, be stored,
appear in Settings as an active option, or expose an action.

Acceptance:

- A mixed day renders each exact timeline activity once across Right Now, Up
  Next, Later, Earlier, Informational, Hidden, and any Trip projection. No
  `Looking ahead`, `After that`, or “follows what Minder already shows” copy is
  reachable in normal or accessibility layouts.
- A normal day, an old setting ON, and an old setting OFF all have no rail,
  empty heading, placeholder, settings nag, or inferred new consent.
- Each visible notice has one novel reason, one exact target, one explicit
  action, source authority, and More controls.
- Same kind/target/evidence appears once; it is neither repeated by a legacy
  cue nor represented as a second timeline event.
- Hide survives relaunch for unchanged packing evidence and returns only after relevant
  packing evidence changes. Undo restores only that hidden insight **while its
  in-memory banner remains before relaunch**; after relaunch Settings is the
  restore path. Mute hides all and only Packing notices; its same temporary
  Undo and later Settings restore the exact former state.
- A clean install and both legacy ON/OFF migrations show **Packing notices for
  departures: Muted** (off). Enabling it is a deliberate action; no other kind turns on with it.
- Settings shows the exact hidden notice; Restore, Mute, Turn on, and Turn on &
  restore have the state transitions specified above, including failed-save
  recovery. Re-enabling a muted kind alone does not resurrect a separately
  hidden notice.
- Source, category, person, and attention filtering are respected. A hidden or
  informational activity cannot leak back through the rail.
- An imported Calendar occurrence without its own persisted local
  `MinderOverlay` packing is excluded. Calendar-provided packing, suggested
  Trip packing, and a Trip projection are also excluded. Exact
  Calendar-occurrence local-overlay packing and Minder-owned packing qualify,
  and their action opens the matching exact Activity detail.
- Compact, 800–1,119-point regular, 1,120-point rail, Accessibility Dynamic
  Type, and `xxLarge` action-stack layouts all retain the exact action and
  settings paths. VoiceOver action labels distinguish same-title flights by
  carrier/flight/time or title/time/source.

### Slice 2 — travel repair and conflict signals

Build explicit text-location place review/persistence, reviewed Trip address
repair, and hardened cross-source travel comparison before enabling
`destinationNeedsReview`, `lodgingAddressNeedsReview`, `sourceConflict`,
`scheduleTravelConflict`, or `leaveTimeReady`. Use current
`TodayTravelDuplicateResolver` coalescing only for agreeing source records;
record conflicts for review rather than merging.

Acceptance:

- `Chicago ORD` can yield **Review destination**, but cannot yield an invented
  coordinate, route estimate, Maps handoff, or a source write.
- A confirmed exact place persists locally for the exact occurrence/segment,
  survives relaunch, and lets existing travel controls calculate only after the
  person requests it.
- Three agreeing sources yield one travel activity and no duplicate notice.
  Conflicting times yield one explicit review notice and no silent winner.
- A `leaveTimeReady` notice needs a current user-requested estimate; it never
  triggers location permission, routing, maps, or an alert, and obeys the
  10-minute freshness/explicit-recalculation/hide contract above.

### Required evidence

| Layer | Required proof | It does not prove |
| --- | --- | --- |
| Unit | Slice-1 exact-Calendar-occurrence local-overlay/Minder-owned packing eligibility; exclusion of imported Calendar items without local overlay ownership, Calendar-provided/Trip/suggested packing; legacy ON/OFF migration; one-instance invariant; exact hide/mute/restore/Undo transitions; no-raw-data persistence. Later kinds add their own positive/negative contracts before enablement. | Rendered layout or phone comprehension. |
| UI | iPhone compact, 800–1,119 inline regular, 1,120-point rail, and Mac regular: no-brief state; up to two notices; exact action route; More/Hide/Mute/Undo/Settings restore; filters; `xxLarge` stack. Add source conflict and destination UI only with their later routes. | VoiceOver understanding or a real route. |
| Accessibility | VoiceOver labels/order, 44-point targets, Increased Contrast, Differentiate Without Color, keyboard focus, and Accessibility Extra Large stack. | Physical device acceptance. |
| Physical device | Slice 1: local-overlay and Minder-owned packing, opt-in, temporary Undo before relaunch, durable hide/mute then relaunch/Settings restore, and iPhone/iPad/Mac layouts. Later: text-only location, reviewed travel data, source agreement/conflict, and Maps calculation after explicit request. | Calendar write, provider connectivity, mail access, or background help. |

Calendar remains read-only. Review remains explicit. No silent mutation is a
release stop, not merely a test case.

## Related contracts

- [Product requirements](product-requirements.md#fp-1--see-what-matters-now)
- [Native technical implementation](native-technical-implementation.md)
- [Native test strategy](native-test-strategy.md)
- [Requirements traceability](requirements-traceability.md)
- [Minder assistant design](minder-assistant-design.md)
- [ADR-0008](../decisions/0008-minder-assistant-boundary.md)
