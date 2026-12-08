# Trusted Day source experience

**Status:** Proposed implementation specification
**Serves:** TD-33, TD-40, TD-41, TD-44, TD-45, TD-46
**Depends on:** contract version 1 and the frozen Trusted Day corpus
**Does not authorize:** source writeback, automatic view switching, Reminders access, provider integration, sync, sharing, notification delivery, or release

## The source scope must be obvious before the day asks for trust

Today should always answer four questions without making the person open Settings:

1. Which sources am I looking at?
2. Is this visible view current?
3. Could an excluded source still contain a conflict Minder cannot check?
4. How do I inspect or recover the exact source?

The answer is a compact **Day view and source-status row** between the week rail and temporary filters. A healthy state stays quiet. A partial or safety-limited state expands in place with one clear recovery action.

This is the visible product expression of the Trusted Day architecture. The relationship graph, snapshots, and projector remain implementation details until a person asks why a card or warning exists.

## Three source-control shapes were compared

| Candidate | What it looks like | Strength | Failure against real cases | Decision |
| --- | --- | --- | --- | --- |
| **Toolbar-only view menu** | The navigation title or one toolbar icon selects All, Work, or Family | Saves vertical space | Source state disappears while scrolling. A partial Work view can look identical to a current one. Excluded-source safety cannot fit without another hidden screen. | Reject as the primary shape. It may become a secondary shortcut on wide layouts. |
| **Persistent source card** | A full card above every day shows view, sources, status, counts, and recovery | Makes scope and health unmistakable | Competes with Right Now on every healthy day. Repeated detail turns a trust aid into dashboard noise. | Reject for healthy state. Use the expanded card only when action is needed. |
| **Adaptive trust row** | A named Day-view control and status line stay compact when current; the row expands only for partial, limited, refreshing, or conflict states | Keeps scope visible without taking over Today. Preserves room for exact recovery when risk appears. | Requires careful Dynamic Type stacking and distinct control semantics. | Use. |

The distinctive element is structural, not decorative: the row changes depth with the evidence. Color never carries the status alone.

## Today keeps one hierarchy

```text
Today
├── day title and date controls
├── week rail
├── Day view and source status       new
│   ├── active view selector
│   ├── current / refreshing / partial / limited state
│   └── Sources and recovery route
├── temporary filters               person, category, record kind
├── Tasks
├── Minder noticed                  at most two novel exceptions
├── Right Now
├── all-day
├── Up Next
├── Later
├── Informational
└── Hidden today
```

**Note, 2026-09-25:** this tree is the 2026-08-29 proposal, and the shipped order differs. `todayCollection` in `ios/Minder/Minder/ContentView.swift` renders the day header first. Right Now comes next: the raised card when something is happening or when nothing is coming, or a quiet Right Now line when now is idle and something is coming. The routine controls (the Add activity and Add task actions, the ••• menu, and the week rail) sit in one of two places. On a day with nothing happening and nothing coming, they follow Right Now directly. On any day with a current or upcoming item (`demotesRoutineControlsBelowSchedule`), the order is: the Schedule filters, shown only with more than one scheduled item or an active filter (`showsScheduleControls`); all-day items; Up Next; then the routine controls; then Later, Informational, Earlier, Unscheduled, Tasks, and Hidden today. Right Now leads, the controls never sit above Up Next, and Tasks sits near the end. The category review (`8200f5c`) kept Right Now ahead of the routine controls.

Day views change source membership before Today projects its content. Temporary filters refine the resulting content. **Clear filters** never changes the active Day view.

When the Trusted Day flag is off, the existing Today source filter remains unchanged. When the flag is on, source selection leaves `TodayQuickFilterBar` and moves to the Day-view row. The filter menu keeps Person and Category and may add Record kind. It must not retain a second source-scope control.

## The compact healthy state stays readable in one glance

```text
┌──────────────────────────────────────────┐
│  All sources  chevron        Sources current  checkmark │
│  6 sources · showing the broadest configured day        │
└──────────────────────────────────────────┘
           Filters
```

The row contains two controls, not one ambiguous card:

- **All sources** opens the Day-view selector.
- **Sources current** opens the Sources screen and current refresh detail.

The second line is descriptive text. It is not a third control. On compact widths it may wrap under the first row. At large Dynamic Type the two controls stack vertically without truncating the active view or status.

For a saved view:

```text
┌──────────────────────────────────────────┐
│  Work  chevron               Sources current  checkmark │
│  3 included · 3 excluded · 8 items outside this view    │
└──────────────────────────────────────────┘
```

Show an affected-item count only when the current snapshots support it. Use **items outside this view**, not **hidden items**; Minder is changing presentation, not hiding source records.

## The degraded state says what is safe and what is not

### An included source is unavailable

```text
┌──────────────────────────────────────────┐
│  Work  chevron                                        │
│  warning  Partial — Work calendar unavailable         │
│  This view may be missing commitments. The affected   │
│  item count is unknown until the source returns.       │
│                                  Review source         │
└──────────────────────────────────────────┘
```

- `viewCompleteness` is non-current.
- `safetyCoverage` is also limited because one configured source cannot participate in conflict checking. The user-facing lead remains that the visible view is partial.
- A previously calculated affected-item number disappears. It becomes **unknown**.
- **Review source** opens the exact source row and its recovery action.
- **All sources** remains one selection away. Switching cannot make the failed source look current.

### An excluded configured source is unavailable

```text
┌──────────────────────────────────────────┐
│  Work  chevron                                        │
│  warning  Conflict check limited — Family unavailable │
│  Work is current. Minder cannot fully check it against│
│  the excluded Family source.                          │
│                                  Review source         │
└──────────────────────────────────────────┘
```

- `viewCompleteness` may remain current.
- `safetyCoverage` is limited.
- The copy explicitly says the visible Work view is current if that is true.
- The warning never reveals a private excluded title, notes, participants, or location.

### A source is refreshing

```text
Work
Refreshing Family…
Last current 8:42 AM · Today remains visible with its freshness label
```

Refreshing is not current. The product may continue to display retained evidence only when the contract's freshness policy allows it and the retained state is labeled. It must not flash to **Sources current** before the refresh ledger confirms every required source.

## Status vocabulary stays stable

| Derived state | Primary copy | Supporting copy | Tone and symbol | Primary recovery |
| --- | --- | --- | --- | --- |
| all included and configured safety evidence current | **Sources current** | optional last refresh on the Sources screen | neutral or sage checkmark plus text | **View sources** |
| refresh in progress with no trust failure yet resolved | **Refreshing <source>…** | last successful refresh and retained-evidence policy | neutral progress plus text; Reduce Motion uses a static symbol | **View source** |
| included source denied | **Partial — <source> access is off** | this view may be missing commitments; safety coverage is also limited | gold warning plus text | **Open Settings** or exact permission route |
| included source unavailable, failed, removed, stale, or unsupported | **Partial — <source> <reason>** | affected count is unknown when the unavailable evidence prevents a reliable total; safety coverage is limited | gold warning plus text | reason-specific action |
| excluded configured source denied or unavailable | **Conflict check limited — <source> <reason>** | visible view state remains separately named | gold warning plus text | reason-specific action |
| current evidence contains a material cross-view issue | **Possible conflict outside <view>** | privacy-safe time or generic description only | rose conflict symbol plus text | **Compare records** |
| no configured sources | **No sources configured** | Minder-owned items may still appear | neutral source symbol plus text | **Choose sources** |

Do not use **Syncing** for source refresh. Source refresh, Minder personal sync, household sharing, and provider writeback are separate operations.

## The Day-view selector changes presentation only

The selector is a sheet on iPhone and an anchored menu or sheet on regular width. It keeps the same information order.

```text
Choose a Day view

selected  All sources
          Every configured source

          Work
          3 sources

          Family
          2 sources

          Travel
          4 sources

          Manage Day views
```

Rules:

- **All sources** is built in and always first.
- All sources dynamically contains every currently configured source.
- Saved views contain exact stable source IDs. They do not match by source title.
- The saved-view order is authored by the person.
- Selecting a view immediately changes presentation and announces the new scope and status.
- A model never selects a view.
- A person-authored Shortcut, App Intent, Focus, time, or location rule is the required TD-46 automation path. While its live rule is dependency-gated, the row, reason, **Return to All sources** action, disabled state, and fixtures are built with the Day-view experience. A model never selects the rule or view.
- The selector never changes source permission, source configuration, attention priority, a relationship, or any source record.

At least one direct route to **All sources** remains visible in a degraded saved view. The menu is one action away; a recovery banner may also offer **Show All sources** when that helps inspect the day, but the copy must not imply the failed source recovered.

## Managing a saved Day view has one classification axis

```text
Work

Included sources
  selected  Work calendar
  selected  Work tasks
  unselected Personal calendar
  unselected Family calendar
  unselected Trips

Save Day view
```

The editor allows:

- name;
- exact configured-source membership;
- manual order among saved views; and
- local rename, duplicate, or delete with recovery.

The editor does not allow:

- person;
- child;
- activity category;
- record kind;
- keyword or title rule;
- attention priority;
- automatic model rule;
- source writeback; or
- hidden privacy behavior.

Person, category, and record-kind controls remain temporary filters. If research shows a repeated need to save those combinations, that becomes a separate feature and contract rather than extra fields smuggled into `DayView`.

Deleting a saved view changes Minder-owned presentation state only. If it was active, Today returns to All sources and explains the recovery. Undo restores the exact view when safe. It never adds, removes, or edits a configured source.

## The Sources screen is the trust ledger people can inspect

```text
Sources

Configured for Minder
┌ Work calendar ───────────── Current ┐
│ Calendar · read-only in Minder      │
│ In All sources, Work                │
│ Last current 8:42 AM                │
└──────────────────────────── Details ┘

┌ Family calendar ─────── Unavailable ┐
│ Calendar · read-only in Minder      │
│ In All sources, Family              │
│ Last current Yesterday 9:10 PM      │
└─────────────────────── Review source ┘

Manage Day views
Choose configured sources
```

Every source row exposes:

- person-recognizable source name;
- adapter kind;
- exact configured scope in plain language;
- source authority, such as **Calendar · read-only in Minder**;
- permission state;
- refresh state;
- last successful observation time;
- completeness or limitation reason;
- Day-view membership;
- retained-evidence policy when stale;
- exact recovery route; and
- removal behavior and consequence.

Technical identifiers, raw provider payloads, tokens, internal confidence, and private fields do not appear.

**Choose configured sources** opens the existing source-configuration flow or an adapter-specific equivalent. **Manage Day views** changes presentation membership. These actions must remain separate even if they live on the same screen.

## A combined card keeps every source inspectable

A reviewed same-commitment relationship may reduce duplicate-looking cards. It does not merge records.

```text
Flight to Denver                         2 sources
Boards 8:10 AM · Terminal 3
Work calendar + Trip

Sources  chevron
```

Expanded source evidence:

```text
Sources

Work calendar · read-only
  8:45 AM departure · observed 8:42 AM

Trip · reviewed in Minder
  8:10 AM boarding · observed 8:40 AM

Minder uses boarding for airport readiness.
Calendar and Trip records stay unchanged.
```

Rules:

- The clean card uses the reviewed preferred presentation only within its exact scope.
- **2 sources** is a button with an accessible label such as **View 2 sources for Flight to Denver**.
- Each visible fact can identify source, field meaning, and observation time.
- Material disagreement replaces the combined presentation with a conflict review. It never hides inside the expansion.
- Related tasks, packing, check-in milestones, and leave plans stay distinct rows or sections. They are linked, not called duplicates.
- If evidence changes enough to invalidate the relationship signature, the card returns to separate or review-needed presentation according to deterministic policy.

## Cross-view warnings preserve privacy

A commitment inside Work can conflict with an excluded Family source. Today must warn without copying private content into Work.

```text
Possible conflict outside Work
Another configured source overlaps 3:00–4:00 PM.
Compare records
```

The warning may show only fields allowed by the excluded source's privacy projection. If the excluded record is private, default to:

- generic source category or a user-approved source name;
- overlap window when policy allows it;
- generic relationship reason;
- freshness and limitation state; and
- route to an authenticated in-app comparison.

It must not show:

- title;
- notes;
- participants;
- location;
- attachment;
- conference URL; or
- model-generated guess about the private event.

If even the source name is private, use **another configured source**. The comparison screen may reveal more only under the source's established local privacy and access rules.

## Needs Review explains one decision at a time

```text
Needs Review

Are these the same commitment?

Work calendar                  Personal calendar
Quarterly planning             Planning meeting
2:00–3:00 PM                   2:00–3:00 PM
Office                         Office

Why Minder asked
Same time and place. Titles differ. No shared source identity.

Show together
Keep separate
Decide later
```

Each review shows:

- exact records involved;
- relationship being proposed;
- deterministic signals;
- model signal, if one assisted, labeled as assistance rather than truth;
- hard exclusions or material conflict;
- exact visible effect;
- scope and expiry;
- how to correct fields without editing the source;
- **Keep separate**;
- defer or dismiss; and
- Undo or recovery after a Minder-owned decision.

Available choices depend on relationship kind:

| Case | Safe choices |
| --- | --- |
| likely same commitment | **Show together**, **Keep separate**, **Decide later** |
| related task or milestone | **Link as related**, **Keep separate**, **Decide later** |
| material conflict | **Choose fact for Minder presentation**, **Keep separate**, **Review source**, **Decide later**; never **Show together** as a duplicate |
| unresolved | correction or more evidence, **Keep separate**, **Decide later** |
| changed reviewed relationship | **Review changes**, **Keep prior presentation** only if still safe and visibly stale, **Keep separate** |

Choosing one fact for Minder presentation does not alter either source. The comparison continues to show the disagreement and the chosen local presentation rule.

## The Trip experience keeps every segment distinct and names the operational target

Trip cards and reviews use segment and field meaning, not a single generic start time. Flights, lodging, rail, rental cars, ground transfers, parking, cruise or ferry, activities, restaurants, meetings, and notes may belong to one Trip while retaining different source, status, time-zone, and action semantics.

```text
Airport readiness

Flight departs        9:00 AM
Boarding              8:20 AM
At the gate by        8:05 AM
Security/check-in     45 min
At the airport by     7:20 AM
Parking and walk      20 min
Drive estimate        35 min · current at 6:25 AM
Personal buffer       10 min

Leave by              6:15 AM
Uses boarding and your reviewed airport plan.
```

The selected milestone and every buffer remain inspectable and editable where Minder owns the value. A source-owned departure, boarding, check-in, check-out, pickup, return, connection, address, or status fact opens its source or a local correction overlay according to existing authority rules.

If boarding is absent, Minder asks the person to review an assumption. It does not quietly substitute departure and present the result as safe. Ordinary non-flight activities keep the existing event-start travel behavior.

A hotel stay and a shared-calendar stay block can be related. They are not duplicates by title alone and they are not merged into the flight. The review keeps check-in, stay, check-out, property, confirmation, address, phone, people, and source facts distinct. A changed or cancelled reservation invalidates affected routes, preparation, and alerts without erasing the earlier evidence.

The itinerary shows the next operational step across segment boundaries: leave for the airport, reach the gate, collect a rental car, check in, make a rail connection, or return the vehicle. Missing, stale, unsupported, offline, and conflicting live data remain visible. The reviewed offline itinerary and manual fallback remain usable.

## Empty and failure states direct the next action

| State | Copy | Action |
| --- | --- | --- |
| no configured sources, no Minder items | **Build your day from the sources you already use** | **Choose sources** |
| no source records for selected day, sources current | **Nothing scheduled in this Day view** | **Show All sources** when not already All; **Add to Minder** remains elsewhere in Today |
| saved view has no included sources after configuration change | **This Day view has no available sources** | **Edit Day view** or **Show All sources** |
| all included sources denied | **This view is unavailable until source access returns** | exact Settings or provider recovery |
| source removed | **<source> is no longer configured** | remove it from the saved view or reconfigure the source |
| refresh failed | **Minder could not refresh <source>** | **Try again** and provider-specific recovery |
| adapter unsupported on this device | **<source> is not available on this device** | explanation and safe removal; no sample substitution |

Errors do not apologize or replace missing source facts with synthetic content in a normal launch.

## Accessibility and divided attention are release behavior

- The active Day view and source status are text, symbol, and structure. No state relies on color.
- Every control keeps a 44-point preferred target.
- VoiceOver encounters the active-view control before the status control. Each has one outcome-focused label and hint.
- After a view switch, announce: **Work selected. 3 sources included. 3 excluded. Sources current.** Omit counts that are unknown.
- A partial state announcement says **Partial** before the reason. A limited state says **Conflict check limited** before the reason.
- Dynamic Type stacks view, status, counts, and action. It never truncates the source name or recovery action into ambiguity.
- Increase Contrast strengthens borders and text without replacing words.
- Reduce Motion replaces spinning or animated refresh with a static progress symbol and updated text.
- Keyboard focus order matches visual order. `Command-F` keeps opening temporary filters. The required Day-view keyboard shortcut must not collide with existing navigation and requires its own test before activation.
- Swipe and long press may accelerate view or source actions only when a visible keyboard-accessible path already exists.
- Focus returns to the Day-view row after selection, recovery cancellation, or a removed active view.

## Visual treatment extends the existing Minder system

Use the current soft family-utility system:

- ivory canvas and near-white surfaces;
- deep plum-neutral text;
- muted violet for selected controls and navigation;
- sage or neutral for current state;
- gold for partial or limited states;
- rose only for a current material conflict;
- Apple system type with rounded short headings;
- existing `MinderCard`, `MinderStatusBadge`, `MinderLayout`, and button styles where their semantics fit.

The healthy trust row should not become a new full card with a shadow. Use a quiet bordered surface or grouped row. The expanded degraded state may use the existing notice-card depth because it requires attention.

Do not add gradients, glass, chat bubbles, autonomous-agent imagery, decorative confidence percentages, or a second design system. The product signature is the inspectable source stack, not an AI visual effect.

## Contract fields own every visible state

| Visible element | Contract source | UI may not infer |
| --- | --- | --- |
| active view name and order | `DayView` | a view from the current time, location, title, or model output |
| included source count | active view resolved against configured scope | membership from labels or provider titles |
| excluded source count | `TrustedProjection.excludedSourceCount` | whether exclusion is safe |
| affected item count | `affectedItemCount` and count state | a precise count when state is unknown |
| current, partial, or limited status | `viewCompleteness` and `safetyCoverage` | one combined healthy boolean |
| source row | `SourceSnapshot` plus privacy-filtered source metadata | raw payload or provider token |
| combined source count | reviewed relationship member evidence IDs | destructive merge or guessed members |
| cross-view warning | privacy-filtered conflict projection | excluded private fields |
| review explanation | deterministic evidence and retained bounded model signal | causal story not present in the contract |
| Undo or recovery | `DecisionReceipt` | a title-wide reversal or source edit |

Copy is assembled from deterministic templates over these states. A model may rewrite local explanation copy only when the factual template remains available and the rewrite cannot change the action, scope, status, or evidence.

## Implementation ownership prevents UI drift

Lane 13 owns:

```text
DayViews/
  DayViewSelection.swift
  DayViewStore.swift
  DayViewSelectionPresentation.swift

SourceTrustUI/
  TrustedDayScopeRow.swift
  SourceStatusPresentation.swift
  SourceStatusDetailView.swift
  SourceListView.swift
  DayViewPicker.swift
  DayViewEditor.swift
  CrossViewConflictCard.swift

existing files
  TodayQuickFilterBar.swift
  TodayFilterChip.swift
```

These names are suggested responsibility boundaries, not required file counts. Minimum complexity wins.

Lane 13 does not edit `ContentView.swift`. It exposes a versioned view and callback seam. Lane 4 owns final navigation and `ContentView.swift` wiring. Lane 0 owns shared contract changes, project settings, feature flags, and migration. Source adapters own recovery actions as typed commands; the UI does not call EventKit or a provider directly.

## Feature-off and migration behavior are boring on purpose

- With Trusted Day off, existing Today source filtering and presentation remain reachable.
- Turning the development flag on creates built-in All sources in memory from configured sources. It does not create saved views silently.
- Existing temporary selected-source state is not promoted into a saved Day view.
- A person explicitly creates Work, Family, or another saved view.
- If a stored source identity becomes unavailable, the view keeps that exact membership until the person repairs or removes it. It does not reattach by title.
- Store migration is additive and fail-closed. A failed migration leaves the previous experience reachable and source systems unchanged.

## Focused acceptance scenarios

1. A first-time person remains on All sources without configuration beyond selecting sources.
2. The person identifies the active view and current status within five seconds.
3. The person switches All → Work → Family → All and can name included and excluded scope.
4. Clear filters removes Person and Category selections but leaves Work active.
5. An unavailable included Work calendar produces Partial, limited safety coverage, unknown affected count, and the exact recovery route.
6. An unavailable excluded Family calendar leaves Work current while producing Conflict check limited.
7. A private excluded Family event produces a generic cross-view overlap warning without revealing content.
8. A reviewed mirror displays one card, reveals both sources in one action, and leaves both source records unchanged.
9. A coincidental overlap stays as two cards and offers Keep separate if reviewed.
10. A related task stays visibly distinct from its commitment.
11. Changed source evidence invalidates the reviewed relationship and returns it to review.
12. A flight leave plan identifies boarding or the reviewed airport-ready target as its anchor.
13. A generic appointment continues to use ordinary start-based travel behavior.
14. VoiceOver and keyboard users select a view, inspect status, compare sources, keep separate, and return focus.
15. Trusted Day off preserves the existing Today flow.

Simulator results can prove the visible hierarchy, copy, actions, local persistence, and accessibility hooks. They cannot prove physical permissions, live source refresh, MapKit quality, real Apple Intelligence behavior, pilot comprehension, distribution, or release.

## The UI should be removed or narrowed if it does not earn its space

Revisit this specification if task-based testing shows any of these:

- most people interpret Day views as another category filter;
- the healthy trust row competes with Right Now;
- people cannot explain partial view versus limited conflict checking;
- the source count and outside-item count create more work than reassurance;
- a conventional source menu solves the job without loss of safety;
- cross-view warnings reveal too little to act or enough to violate privacy;
- source status becomes frequent non-actionable noise; or
- people cannot understand the relationship choices without facilitation.

The response is to simplify or narrow the surface, not to hide a trust state that still affects the day.

## Handoff

Implementation begins after contract version 1 and the frozen corpus are inspected together. Lane 13 then builds the source experience behind the default-off flag without central navigation changes. Lane 4 integrates it into Today after source and relationship fixtures pass.

The release plan remains the authority for capability scope, market evidence, privacy, outcomes, and stop conditions. The execution board remains the authority for worktree ownership and merge order.
