# Design pass — A broken source takes the top slot

**Cold reviewers stop here.** If you are judging this pass's captures cold, read only the five questions in
`docs/design/experience-brief.md` lines 46–50, then the captures. The rest of this file is rationale
(`.claude/agents/blueprint/reviewers/screen-composition-reviewer.md` line 14).

- **Rule.** ADR-0017 § "What Marquee takes from Lede", item 1: "When a source is broken, the failure takes the
  lit slot and the day's next object moves into the quiet list."
  (`decisions/0017-today-visual-system-is-marquee-in-both-appearances.md` lines 71–72). ADR-0019 superseded it
  and kept the original Today (`decisions/0019-today-stays-on-the-original-system.md` lines 13–21). The port:
  "When a calendar is unavailable, the failure replaces Right Now, and the day's next item moves down. Main
  shows source problems as notices instead." (`docs/design/marquee-harvest.md` lines 54–56).
- **Decision.** Nino approved this pass and "Departure as the instruction" on 2026-09-22. Each "needs its own
  brief, device captures, and a cold review" and waits for the next release (`marquee-harvest.md` lines 16–17,
  25–26). 1.0.3 (41) was uploaded on 2026-09-24 without either (`docs/implementation-handoff.md` lines 14, 66).
- **Design intent: `refit`.** `DIRECTION.md` line 14: "A later pass that only changes presentation declares
  `refit` and needs the brief alone." This pass reorders, merges, and restyles surfaces Today already has and
  adds no object, action, or destination; its one predicate change (rule 7) decides what is presented.
  `blueprint.yml` line 41 still declares `rethink`, though line 40 says to return to `preserve` after S6; this
  brief changes neither file. Both intents owe a conformance review beside the cold one
  (`docs/evidence/screen-reviews/README.md` line 21).
- **Status.** Brief only: nothing implemented, captured, or reviewed. Written 2026-09-25; linked from
  `docs/implementation-handoff.md` line 66. **Companion** (forward link, not checked):
  `docs/design/briefs/departure-as-the-instruction.md`; see Open decision 7.

**Citations.** A bare number is a line of `ios/Minder/Minder/ContentView.swift` at `1d07fbe`. `CalendarService`,
`CalendarSetupView`, `UITestFixtures`, `MinderApp`, and other Swift paths are under `ios/Minder/Minder/`.
`MinderUITests` is `ios/Minder/MinderUITests/MinderUITests.swift`. "PRD" is `docs/product-requirements.md`.

**Surfaces.**

- Today: The day, from the current moment forward; the failure moves to its top. State 06 was captured three
  times (`captures/build13-sim/`, `build13-physical/`, `first-empty-day-physical/`), each time the
  removed-calendar notice, scrolled to the bottom.
- Calendar setup: Where recovery lands (`CalendarSetupView` 30). It changes only under Open decision 3. Reviewed
  before permission only (`docs/evidence/screen-reviews/calendar-setup-9a35f95.md` line 9).

## The job in this state

The five questions are `experience-brief.md` lines 46–50. With an included source broken, question 5 leads.

- **5. Can I trust what I am looking at?** Not all of it, and the screen says so first: which source is missing,
  and that the day below is incomplete. PRD line 372: "An unavailable included source makes the view visibly
  partial."
- **1. What is happening now?** What Minder can see. A visible live item stays. With none, "Nothing scheduled"
  (2631) would claim what the broken source hides; PRD line 361: "Unknown stays unknown."
- **2. What is next, and when do I have to move?** The next visible item, with its start time and countdown (PRD
  line 157). It may not be the person's next commitment.
- **3. Who is it with, and where?** Unchanged for visible items; unknown for missing ones.
- **4. What is the one thing I can do about it?** Repair the source. It is the one state where the answer is
  about the app, and anti-goal 3 allows it "only when something is actually broken and the person can act on
  it" (`DIRECTION.md` line 71). An object's own handoff keeps the primary action (rule 3).

## Evidence

Every capture named here was opened for this brief, not relayed (`METHODOLOGY-AMENDMENTS.md` line 42).

**The current Today, reviewed cold.** S1 simulator review, state 06
(`docs/evidence/screen-reviews/today-build13-sim-cold.md` lines 61–68): "Seconds: about 18, and I only learned
the day was incomplete after reading everything above it." Its § 8 (line 281): "06 informs rather than lectures,
and it is honest in the right way: it names the cause, names the consequence, says what happens to your own
data, and gives one action. The problem is position. The card sits below a full height activity card, so the
news that part of your day is now hidden arrives last. When the list on screen is incomplete, that fact outranks
the list." Amber marked Up Next and the failure alike: "The border color no longer carries meaning." (line 141).
The physical review (`today-build13.md` lines 72–80): "Calendar appointment card above and 'Open Calendar setup'
button compete for action focus" (line 79); "may need review" is vague (line 246). A later cold review: "An
empty day and a broken feed look identical here" (`today-sole.md` lines 76–79).

**What S2 decided.** Row C (`experience-brief.md` line 449): "The source-failure notice renders below the day's
items. | The *Minder noticed* shelf, PRD line 160, which is top-of-day | The notice moves above the day." The
repair copy stays: "The defect in `06` is position, not wording" (lines 312–314). S2's rule 1 gives the dominant
slot to an object, "never to a report about the day" (lines 125–127). Rule 2 below reconciles the two.

**Lede and the recommendation.** "On the day the work calendar fails, the failure is the lede and the oxblood
accent lands on it and nowhere else" (`docs/design/concepts/lede/CONCEPT.md` lines 27–30); compare
`build13-sim/06`, "where the same message is a card below the day" (lines 155–158). `concepts/lede/06-lede.png`
counts "3 work events hidden", which PRD line 361 allows only on current evidence. The recommendation adopted the
rule (`docs/design/recommendation-2026-09-01.md` lines 109–116) and called Lede's failure screen "the strongest
single composition in the set" (lines 139–144). `concepts/marquee/06-marquee-light.png` puts the failure above
the lit object, not in its place.

**Marquee built it for one kind.** On tag
`archive/marquee/s8/marquee-conformance` (`6732d85`), `sourceFailureActive` is
`!calendarModel.unavailableCalendarIDs.isEmpty` (tag `ContentView.swift` lines 1284–1286). The failure took the
lit slot under a "Minder noticed" eyebrow and warning glyph (`Today/TodayLitObject.swift` lines 64–68), with no
source line or schedule (tag `ContentView.swift` lines 1319–1337; `Today/TodayPresentation.swift` lines 24–31,
42–44). The object that would have been lit, current or next, joined the quiet list (tag `ContentView.swift`
lines 1523–1528). Reviews of state 06 on the tag:

| Review, on the tag | Commit, device | Kind, verdict on 06 | The fixture's one event | Finding |
|---|---|---|---|---|
| `today-build14-sim-cold.md` lines 11–13, 74–86 | `644f1e0`, simulator | cold, accept | An hour out | "Missing: which calendar by name?" (line 78) |
| `today-build14-physical.md` lines 13, 113–123 | `d0fbcda`, iPhone 16 Pro | cold, accept in both appearances | An hour out: "7:30 AM" at 6:30 | "no way to dismiss or defer the warning" (line 249); "'MINDER NOTICED' (06) personifies the app" (line 225) |
| `today-build14-physical-r2-cold.md` lines 98–110 | `9ca5f85`, iPhone 16 Pro | cold, revise | Live: it starts 15 minutes back (`UITestFixtures.swift` at `9ca5f85`, line 131) and sits under "LATER" at 6:44 PM on a phone reading 6:59 | "Name the calendar in the body copy" (line 110); the list item is "visually subordinate as it should be" (line 106) |
| `today-build14-sim-conformance.md` line 64 | `644f1e0`, simulator | conformance | An hour out | Rule 1 "Implemented and visible, correctly"; the event "demoted to a quiet Later row" |

Event times come from `UITestFixtures.swift` at each commit (line 125 at `644f1e0` and `d0fbcda`, one hour out;
line 131 at `9ca5f85`, 15 minutes back) and from the two physical captures on the tag, `captures/build14-physical/`
and `build14-physical-r2/` `06-calendar-refresh-failure-light.png`, opened for this brief. The live case was
reviewed once, under Marquee's arrangement, and the reviewer did not remark that the item under "LATER" was in
progress. The empty day and the other kinds were never reviewed. The last Marquee cold review
(`today-s8-marquee-conformance-sim-cold.md`, `90c8615`) covered state 02 only; its § 8 reads "Not shown here."
(lines 10, 76–78).

**A false "nothing" on a device.** `captures/reference-2026-09-01/build12-today-0944-a.jpg` and `-b.jpg`
(`MANIFEST.md` line 7 there): build 12 on a physical iPhone, both at 09:44 on 2026-09-01. Frame a shows
"Calendar needs attention" below a Right Now card reading "Nothing else scheduled today". Frame b shows
"Calendar connected" and an 11:30 AM event in Up Next. Their order and frame a's cause are not recorded.

## Current state in source

**Order.** `todayCollection` (1246–1286): day header (1252); the Right Now card when something is live or nothing
is coming (1253–1255, 1632–1634), else the quiet idle line (1256–1258, 1638–1640); routine controls (1259–1261);
the day's sections, schedule controls through Hidden today (1262–1279); `calendarConnectionCard` (1280–1282);
the notices block (1283); `needsReview` (1284); `savedNotes` (1285). The notices block (1366–1394) holds save and
unmatched notices, `calendarAttention` (1373), planning and offline entries, the Trusted Day status surface
(1380–1390), and the Minder noticed shelf (1391–1393), "always after the scheduled commitments they affect"
(1363–1364). Both widths render `todayCollection` (1162–1165, 1203–1210); from 1,120 pt the shelf moves to a
side rail (1182–1192).

| Kind | Condition | Surface, place | What the day loses | Title / message / action | Fixture |
|---|---|---|---|---|---|
| Removed | `unavailableCalendarIDs` not empty (2026): a selected calendar is gone from the store (`CalendarService` 276–279, 519) | `calendarAttention`, gold border (2037), notices block (1373) | That calendar's events; the rest stay while any selected calendar remains (`CalendarService` 405–409). Details on its events go to Needs review, "Saved detail’s calendar is unavailable" (2943–2958, 3065–3066) | "A selected calendar is no longer available" / "Events from that calendar are hidden. Saved Minder details stay local and may need review." / "Open Calendar setup" (2028–2032) | `unavailable-calendar` (`UITestFixtures` 215, 225–233, 251) |
| Unreadable: request error | `errorMessage` set (512) | `calendarConnectionCard`, raised (1979), after the day (1280–1282) | Every calendar event: `isConnected` is false (`CalendarService` 405–409, 587), so `activities` is empty (229) | "Calendar could not refresh" / the error / "Review Calendar setup" (1984, 2000, 2020) | None; the fixture reader never throws (`UITestFixtures` 316–332) |
| Unreadable: access `.unavailable` | `accessState` is `.unavailable` (513–515) | Same card | Same | "Calendar is unavailable" / the system's error text (1995, 2010–2011; `CalendarService` 451) / "Review Calendar setup" | None; the reader offers three access states (`UITestFixtures` 239–247) |
| Pending read, labeled "needs attention" | `.fullAccess`, a selected calendar not unavailable, `!isConnected` (516–519) | Same card | Same, while it lasts | "Calendar needs attention" / "Review the selected calendars and try the read-only refresh again." / "Review Calendar setup" (1991, 2007, 2020) | None |
| Partial (trusted projection) | Status kind `.partial` (1404–1414) | `TrustedDayTrustStatusSurface`, notices block (1380–1390) | "This view may be missing commitments. The affected item count is unknown until the source returns." (`SourceTrustUI/SourceStatusPresentation.swift` 49–55) | "Partial — <source> <reason>" / "<source> <reason>. This view may be missing commitments." (`SourceTrustUI/TrustedDayTrustStatusPresentation.swift` 170–177) | `-uiTestTrustedDayScenario` (`TrustedProjection/TrustedDayDebugRuntimeSeed.swift` 7); no scenario expects Partial (`TrustedProjection/TrustedDayUIScenarios.swift` 91–119) |

- **What a person meets.** The EventKit reader's `availableCalendars` and `refresh` contain no throwing call
  (`CalendarService` 248–262, 264–330), so the `catch` blocks at `CalendarService` 524–527 and 544–547 cannot run
  with it. On a device, `errorMessage` comes only from a thrown access request (`CalendarService` 449–452), which
  also sets `.unavailable` and shows "Calendar could not refresh" over "Minder couldn’t request Calendar access.
  Try again." (1984). Only a new request or a full-access read clears it (`CalendarService` 440, 503).
  `.unavailable` otherwise needs an unknown authorization status (`CalendarService` 231). Removed is the failure
  people meet: a selected calendar deleted, unsubscribed, or gone with its account.
- **The pending row is not a failure.** A completed read always sets `hasCompletedConnectedRefresh`
  (`CalendarService` 505–523). It is false before the first read (`CalendarService` 368; `prepare()` at 1014),
  from each suspension to the next read (`CalendarService` 533–538, 585–589; 1054, 1062–1063), and during each
  refresh (`CalendarService` 501); in those windows Today drops every calendar event (229). The suspension reset
  came in `df4cb5a` (2026-08-30), which is in build 12's source, so frame a fits it. Read from source; no device
  was available for this brief.
- **Trusted status.** Release passes `.calendarTrustMount` (`MinderApp` 78), but "an install with no previously
  accepted policy" uses the original path, because the only control that accepts the freshness policy has not
  been rendered since `e555149` (`docs/implementation-handoff.md` line 33). When mounted,
  `requiresTrustedDayAttention` also renders `.limited` and `.noSources`, and `.refreshing` only with conflicts
  (1404–1414). *Update, 2026-09-25:* ADR-0020 (#46) accepts the policy on every install and fixes a clock defect
  that tore the projection down after each read, so a connected calendar mounts the projection and the P rows
  below become reachable in a Release build from that source. Line numbers here are still those at `1d07fbe`.
- **Fixtures.** `usesPilotFixtures` suppresses `calendarConnectionCard` only (526) and makes `activities` ignore
  the calendar fixture (226–227). Seven `-uiTestCalendarFixture` values exist (`UITestFixtures` 208–216); the
  redesign plan lists six (`docs/design/redesign-plan.md` lines 103–105), and its state 06, "Calendar refresh
  failure" (line 89), produces the Removed notice (`captures/build13-sim/MANIFEST.md` line 81). No other kind
  has been captured.

**The boundary this pass keeps.** "Refresh and unavailable-service failures stay on Today. / Choosing not to
connect a calendar does not: that path stays in More and Settings." (509–510). Not determined, denied,
restricted, and write-only fall to `default: return false` (520–521). #12 (`945e9a4`, carrying `9a35f95`) set
this; two tests assert the card absent under `no-access` and `denied-access` (`MinderUITests` 1913–1931,
1955–2020). Those states reach Calendar setup from the More item that names the state (1749–1752, 1948–1963) and
from Settings (PRD line 146). And: "A refreshing source is normal, not broken: Today stays quiet (Nino,
2026-09-22, PR #28)" (`MinderUITests` 177–178).

## The rule, stated for the original Today

**When Minder has observed that a source included in the day cannot be read in full, the failure is the first
thing after the day header. It names the source, says what is missing, and offers one recovery action. The day
follows in its usual order. The failure leaves when the source recovers or the person stops including it.**

1. **Position.** First after `dayHeader` (1252), on any selected day, at every width; never in the notice rail or
   the inspector (1182–1192, 1212–1244). Wider screens widen the same hierarchy (`DIRECTION.md` line 70; PRD
   line 697).
2. **Above the dominant slot, not in it.** The failure is a source state, not an object. The slot belongs to an
   object (`experience-brief.md` lines 125–127), and Right Now is "the strongest element on Today" (PRD line
   156). A live object keeps its Right Now card, elevation, actions, and "Also happening now" (2498–2526),
   directly below the failure. Here the brief departs from the harvest wording read literally: Open decision 1.
3. **One primary action on screen,** the rule source already keeps (2708–2709). The recovery action is primary
   unless a live or next object offers Join or Directions; then it is secondary, still 44 pt. With no object on
   screen it is primary, and Add activity steps down. Part of Open decision 1.
4. **Nothing claims "nothing".** While the failure shows, the quiet idle line (1256–1258) and the empty titles
   "Nothing scheduled", "Nothing else scheduled today", and "Nothing driving your day right now" (2622–2635) do
   not render. This is the harvest's "replaces Right Now" for the idle and empty cases.
5. **Up Next keeps its card,** directly below the failure, when nothing is live. PRD line 160 keeps Up Next ahead
   of chronological noise, and the harvest says the next item "moves down" (`marquee-harvest.md` line 55).
   Marquee moved it into the quiet list (tag `ContentView.swift` lines 1523–1525), per ADR-0017's superseded
   wording.
6. **One surface.** `calendarConnectionCard`, `calendarAttention`, and the trust surface's partial statement
   become one slot. The broader loss leads: Unreadable over Removed. A mounted projection that covers the same
   source supplies the name, reason, and route (`SourceTrustUI/TrustedDayTrustStatusPresentation.swift` 170–177;
   2303–2315). The trust surface keeps its other jobs and never states the fact a second time.
7. **Only observed failure.** PRD line 370 separates refreshing from failed, and Nino ruled refreshing "normal,
   not broken" (`MinderUITests` 177–178). The pending branch (516–519) stops counting. The slot never appears on
   launch, on return from the background, under Control Center, or during a healthy refresh.
8. **Never leads:** a pending read; `.refreshing`; `.limited`, an excluded source's state (PRD lines 371–372:
   "The interface never fuses the two"); `.noSources`; not connected; access denied, restricted, or write-only.
   The calendar's role does not matter: a Reference calendar never leads Right Now (PRD line 348), but its loss
   still leaves the view partial (PRD line 372).
9. **Clearing never leaves a blank.** The failure leaves with no reserved space. `showsLeadingRightNow` and
   `showsQuietIdleNow` (1632–1640) are exact complements, so the top is always the Right Now card or the quiet
   line. Marquee's "blank top slot above an Earlier list" at 4:59 PM
   (`decisions/0019-today-stays-on-the-original-system.md` lines 34–37) is the case to capture: every item over,
   the failure shown, then cleared.

The Minder noticed shelf keeps its place, behind the failure (1391–1393, 1182–1192); if it moves to top-of-day
per PRD line 160 (Open decision 6), the order is failure, shelf, Right Now. Situations: 1, nothing live and next
exists; 2, something live; 3, nothing live and nothing next (an empty day, or every item over); 4, the shelf
present with 1–3; 5, Accessibility XXXL with 1–3.

| Row | Kind · situation | Leads after the header | Right Now content | Idle line and empty titles | Minder noticed | When it clears |
|---|---|---|---|---|---|---|
| R1 | Removed · 1 | Failure | None live; Up Next card directly below | Idle line withdrawn | Place unchanged, behind the failure | Idle line returns above Up Next |
| R2 | Removed · 2 | Failure | Right Now card directly below, unchanged (Decision 1) | Not rendered in this situation | Unchanged | Right Now card leads |
| R3 | Removed · 3 | Failure | No Right Now card; the routine controls follow (1259–1261) | Empty titles withdrawn | Unchanged | Right Now card returns |
| R4 | Removed · 4 | Failure | As R1–R3 | As R1–R3 | Behind the failure, place unchanged | As R1–R3 |
| R5 | Removed · 5 | Failure; state word, source, and action on the first screen | As R1–R3 | As R1–R3 | Unchanged | As R1–R3 |
| U1 | Unreadable · 1 | Failure | As R1; Up Next is Minder-owned or a trip | As R1 | As R1 | Calendar events return; the ordinary rule picks the top |
| U2 | Unreadable · 2 | Failure | As R2; the live item is Minder-owned or a trip, and a hidden event may also be live | As R2 | As R2 | As U1 |
| U3 | Unreadable · 3 | Failure | As R3; the day may hold events Minder cannot see | As R3 | As R3 | As U1 |
| U4 | Unreadable · 4 | Failure | As U1–U3 | As U1–U3 | As R4 | As U1 |
| U5 | Unreadable · 5 | As R5 | As U1–U3 | As U1–U3 | As R5 | As U1 |
| P1 | Partial · 1 | Failure, with the projection's name, reason, and route | As R1 | As R1 | As R1 | As R1 |
| P2 | Partial · 2 | As P1 | As R2 | As R2 | As R2 | As R2 |
| P3 | Partial · 3 | As P1 | As R3 | As R3 | As R3 | As R3 |
| P4 | Partial · 4 | As P1 | As R4 | As R4 | As R4 | As R4 |
| P5 | Partial · 5 | As R5 | As R5 | As R5 | As R5 | As R5 |
| N | Not a failure (rule 8) · any | Ordinary rule (1632–1640) | Unchanged | Unchanged | Unchanged | — |

## What the slot must say

Semantics, not copy. The Content reads table is empty (`DIRECTION.md` lines 158–160), so nothing here is settled
and no test may assert text (`docs/definition-of-done.md` line 10).

1. **The cause, with the source's name.** "Name the calendar in the body copy" (`today-build14-physical-r2-cold.md`
   line 110). FP-18 links each recoverable state to "the exact permission, account, source, refresh, or
   configuration action needed" (PRD line 374). Minder stores selected calendar IDs only (`CalendarService` 379,
   466), and a removed calendar's title survives only in saved-detail snapshots (2957), so naming it means
   keeping the last-known title with the selection. Without a name, the slot does not guess (PRD line 361).
2. **The consequence.** Removed: that calendar's events are not shown. Unreadable: no calendar event is. No count
   without current evidence; a previous count "becomes **unknown**" (`docs/trusted-day-source-experience.md`
   line 102).
3. **The person's own details.** Kept and unchanged: for Removed, listed under Needs review (2943–2958); for
   Unreadable, back with the calendar, since review candidates need a completed read (544). This replaces "may
   need review".
4. **One recovery action, landing on the fix** (PRD line 158: "Missing information and its repair action appear
   together"). Removed: Calendar setup's "Stop using unavailable calendars" (`CalendarSetupView` 154–163), today
   below the calendar list (`MinderUITests` 2245–2246 scroll to it). Unreadable: Calendar setup, which reads
   again on open (`CalendarSetupView` 42) and offers "Try again" (`CalendarSetupView` 209–220). Partial: the
   projection's route (2303–2315).
5. **A state word and a glyph,** never color alone (`DIRECTION.md` line 72). Not "Minder noticed": PRD line 160
   reserves it for a user-enabled shelf, and a reviewer found it "personifies the app"
   (`today-build14-physical.md` line 225).

| Kind | Current strings | Candidates, not content-read |
|---|---|---|
| Removed | "A selected calendar is no longer available" / "Events from that calendar are hidden. Saved Minder details stay local and may need review." / "Open Calendar setup" (2028–2032) | "Work calendar isn't available" / "Its events aren't shown. Your details for them are kept." / "Review calendars" |
| Unreadable | "Calendar could not refresh" or "Calendar is unavailable" / an error string / "Review Calendar setup" (1984, 1995, 2000, 2010–2011, 2020) | "Minder can't read Calendar" / "No calendar events are shown. Your Minder activities are." / "Try again" |
| Partial | "Partial — <source> <reason>" / "<source> <reason>. This view may be missing commitments." | The projection's own strings |

UI tests assert role, state, and exactly one recovery action, never the text.

## What this pass refuses

| Anti-goal (`DIRECTION.md`) | Applied here |
|---|---|
| 5, no decorative surface (line 73) | The failure earns the only emphasis on the screen, because it separates a day Minder can vouch for from one it cannot. It does not borrow Right Now's elevation, "used exactly once, and correctly" (`today-build13-sim-cold.md` line 263; `RightNowCard.swift` 34 against 1979). It shares no color: "A color that marks a problem marks nothing else" (`experience-brief.md` line 447), and gold already marks Up Next (2717) and Informational rows (3618–3631). Open decision 2. |
| 4, no color-only meaning (line 72) | Words and a glyph; the state word reaches VoiceOver first (`docs/trusted-day-source-experience.md` line 421). |
| 1, no dashboard (line 69) | One statement: no source list, no per-source freshness, no count Minder cannot support. The trust surface's scope row and "View all sources" stay out of the slot. |
| 2, no second information architecture (line 70) | One position at every width (rule 1). |
| 3, no explanatory chrome in the steady state (line 71) | A healthy source adds nothing to the top: no "Calendar connected" line (fixtures only since `9a35f95`, 1688–1693), no "Sources current" row, no last-read time. The failure's presence, not a healthy-state label, tells an empty day from a broken feed. |

Also refused: a dismiss that hides the fact (Open decision 4); animation in or out (`experience-brief.md` lines
354–355); Lede's generated sentences and their risk (`concepts/lede/CONCEPT.md` lines 168–171).

## Object, action, and state

No new object. The failure is the state of a source, in the "Refresh and identity" column of the imported
calendar event row; nothing on it is completable, editable, or attention-bearing.

| Matrix row (`DIRECTION.md`) | What this pass changes | What it leaves |
|---|---|---|
| Imported calendar event (line 99) | How a calendar's missing events are announced: first, once, by name | Actions, read-only authority, refetch on store change |
| Minder activity (line 100) | Nothing on the object; it may be the live item below the failure | Completion and Undo |
| Task, trip segment, per-activity attention (lines 101–103) | Nothing. Release keeps the Reminders read flag off (`IntelligenceContracts/TrustedDayFeatureFlags.swift` 46–52), so Calendar is the source Today reads | Everything |

The two things called attention (`DIRECTION.md` lines 105–116) are untouched: the failure uses neither word and
neither device.

## Accessibility

- **Heading and focus.** The cause carries the heading trait, as Right Now's heading does (`RightNowCard.swift`
  68–76). No UI test reads a heading trait today, so the device VoiceOver pass checks it
  (`docs/native-test-strategy.md` line 148). Order: day title, the failure (cause, consequence, action), the
  first object; VoiceOver follows visual order (same file, line 137; `experience-brief.md` line 373).
- **Announcement.** A failure that appears while Minder is open is announced once, state word and source first,
  and not again on each read.
- **Target.** The action is at least 44 pt tall (PRD line 148; 2034 already sets it for the Removed button).
- **Dynamic Type, the measurable.** At content size Large on the capture iPhone, in R1, R2, U1, and U2, the
  leading object's title and time are fully on the first screen below the failure, counted per
  `experience-brief.md` lines 166–175. At Accessibility XXXL the state word, source name, and action are on the
  first screen and no failure text is truncated (`docs/trusted-day-source-experience.md` line 422). Record in
  points how far below the fold the leading object's title sits.
- **Increase Contrast.** Secondary text and edge step up; the words stay (same file, line 423). No app color set
  in `Assets.xcassets` declares a high-contrast variant and no view reads `colorSchemeContrast` (both searched
  for this brief), and S1 found the setting "indistinguishable" (`today-build13-sim-cold.md` line 275). The
  failure must show a visible response.
- **Reduce Motion:** nothing animates, so nothing degrades. **Appearance:** light only (`MinderApp` 86); dark was
  declined (`marquee-harvest.md` line 17).

## Removed, combined, demoted

For closeout item 6 (`docs/definition-of-done.md` line 56):

- **Removed:** the failure's place after the day (1280–1282, 1373); the raised style on the connection card
  (1979), which gives it Right Now's shadow (`MinderCardStyle.swift` 14–18); the gold border on the Removed
  notice (2037), which Up Next also wears (2717); the add glyph `calendar.badge.plus` on a failure (1967); the
  pending branch as a failure (516–519), with "Calendar needs attention" and its message (1991, 2007); system
  error text as Minder's message (2010–2011); titles and messages unreachable on Today since `9a35f95`
  (1986–1989, 1992–1993, 2002–2005, 2008–2009), removed with the card or kept with a stated reason; the capture
  test's label lookup and 20-swipe scroll (`ScreenReviewCaptureUITests.swift` 61–62).
- **Combined:** three surfaces into one slot (rule 6). **Demoted while a failure shows:** the quiet idle line and
  the empty titles (rule 4); both return when it clears. **Moved:** the failure, to first after the header; the
  comment at 1363–1364 is rewritten to match. **Moved behind disclosure:** nothing.
- **Kept:** the trust surface for `.limited` and conflicts; the More menu's calendar and Sources items
  (1749–1763); Calendar setup's Needs attention section.

## Representative states and capture recipe

The representative state list is S1's table (`docs/design/redesign-plan.md` lines 79–93);
`docs/definition-of-done.md` line 9 and the screen-review README (lines 22–23) send readers to `DIRECTION.md`
for it, which holds none. Captures go under `docs/evidence/screen-reviews/captures/broken-source-top-slot-<device>/`
with a MANIFEST like `captures/build13-sim/MANIFEST.md`: commit, device, build number (never a release's:
`AGENTS.md` lines 13–16), content size, contrast, and arguments. The cold review needs device captures (DoD line
9; `screen-composition-reviewer.md` line 34); fixture launches run on a phone through the UI test runner
(`captures/first-empty-day-physical/MANIFEST.md` line 14). Top-slot frames are taken unscrolled.

| Capture | Row | Launch arguments, or why device only |
|---|---|---|
| 00-healthy | Control | `-resetPilotData -uiTestCalendarFixture connected-event` |
| R1, with Increase Contrast and XXXL variants | R1, R5 | `-resetPilotData -uiTestCalendarFixture unavailable-calendar`, today's state 06 (`UITestFixtures` 215, 225–233, 251) |
| R2 | R2 | `-resetPilotData -uiTestPilotDay -uiTestMixedDay -uiTestCalendarFixture unavailable-calendar`. Read from source, not run: the pilot day keeps the fixture calendar model (`MinderApp` 30–37), the Removed notice has no pilot guard (2026), and the mixed-day activity is live at `PilotFixtures.now` (4868–4873). Pilot chrome shows (1675–1693) |
| R3 | R3 | No fixture: `unavailable-calendar` always seeds one event (`UITestFixtures` 230–233). Needs a new fixture value or a device. Every-item-over is device only |
| R4, and at regular width | R4 | `-resetPilotData -uiTestPilotDay -uiTestCalendarFixture unavailable-calendar -uiTestMinderNoticePacking -uiTestMinderNoticePackingEnabled` (seeds at 4894–4933). Read from source, not run. Capture the top, then the shelf; at 1,120 pt and wider, the rail |
| R-clear | R1, cleared | R1, then "Stop using unavailable calendars" and "Use selected calendars", the path `MinderUITests` 2242–2255 drives |
| U1–U3 | U rows | No fixture: `UITestCalendarReader` never throws and never reports `.unavailable` (`UITestFixtures` 239–247, 314–332), and no device path produces either on demand (`CalendarService` 231, 449–451). Needs new DEBUG fixture values, launched without `-uiTestPilotDay` (redesign plan line 84) |
| P rows | P | No scenario expects Partial (`TrustedProjection/TrustedDayUIScenarios.swift` 91–119); needs a new one |
| N-limited, N-refreshing, N-off | N | `-uiTestTrustedDayScenario excludedPrivateSourceLimited`; `-uiTestTrustedDayScenario refreshingIncluded`; `-uiTestCalendarFixture no-access`; `-uiTestCalendarFixture denied-access` |
| D-arrival | Removed, arriving | Device only: with Today open, delete or unsubscribe a disposable selected calendar; the store change schedules a read (`CalendarService` 556–583). VoiceOver on |
| D-pending | N | Device only, screen recording with healthy calendars: cold launch, return from the background, Control Center over Today. The failure appears in no frame |

XXXL is a per-launch `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`
(`captures/build13-sim/MANIFEST.md` line 82). Increase Contrast is `xcrun simctl ui <udid> increase_contrast
enabled` in the simulator (same file, lines 48–56), or the setting on the device.

## Tests

| Existing UI test | File, lines | Change |
|---|---|---|
| `testUnavailableCalendarCanBeRemovedSavedAndStaysRemovedAfterRelaunch`, `testUnavailableCalendarRemovalCanBeCanceledAndReturnsAfterRelaunch` | `MinderUITests` 2233–2291 | Query the slot's identifier, not `calendar-needs-attention`; add assertion 1 |
| `testCapture06CalendarRefreshFailure` | `ScreenReviewCaptureUITests.swift` 54–64 | Find the slot by identifier, not by the label "Open Calendar setup"; capture unscrolled |
| `testNoAccessShowsNoSyntheticPilotContent`, `testDeniedCalendarCanCreateAnActivityAndTheLessonReturnsWhenTheDayIsEmptyAgain` | `MinderUITests` 1913–1931, 1955–2020 | They assert `calendar-empty-state` absent. With a new identifier they must assert that one absent, or they check nothing |
| `testRightNowPrecedesRoutineTodayControls`, `testClearRightNowNamesTheClearWindowWithoutRepeatingUpNext`, `testConnectedEmptyUsesHonestEmptyState`, and the Trusted Day current, refreshing, limited, and flags-off tests | `VisualCorrectionUITests.swift` 31–57; `MinderUITests` 656–686, 1934–1952, 94–131, 316–328 | None; they hold the steady state. The limited test's label assertion (`MinderUITests` 240) predates this pass |

New assertions, by identifier, frame, count, and hittability:

1. **Position:** the failure lies below the day header and above `right-now-card` or `up-next-card`, the frame
   pattern at `VisualCorrectionUITests.swift` 44–53.
2. **One surface:** exactly one failure element, and the old identifiers are gone.
3. **One action:** exactly one button in the failure, at least 44 pt tall, opening Calendar setup, with the fix
   hittable if Open decision 3 is taken.
4. **Withdrawal:** while it shows, `right-now-quiet` and `right-now-clear` do not exist; in R2 `right-now-card`
   exists below it.
5. **Never blank:** after R-clear, exactly one of `right-now-card` and `right-now-quiet` follows the header.
6. **Refusals:** no N launch shows the failure, nor does a healthy launch sent to the background and reactivated.
   Polling cannot rule out a one-frame flash; D-pending can.
7. **XXXL:** the action is hittable inside the app frame without scrolling (the helper described at
   `captures/build13-sim/MANIFEST.md` lines 65–67).
8. **Unit coverage** (DoD line 10): pending, refreshing, limited, no sources, not determined, and denied yield no
   failure; Removed yields Removed; a thrown request or `.unavailable` yields Unreadable; Unreadable with Removed
   yields Unreadable; a mounted Partial on the same source yields one slot with the projection's name and route.

No test asserts a string until a content read is recorded (`DIRECTION.md` lines 150–160).

## Rendered acceptance

- **Cold** (`kind: cold`, `cold: true`). A reviewer who did not implement the pass and has read nothing here past
  the first paragraph: only the five questions and the captures (`screen-composition-reviewer.md` line 14).
  Device captures of 00-healthy, R1, R2, R3, R4, R5, R1 with Increase Contrast, R-clear, and U1 once a fixture
  exists. The healthy control lets the reviewer compare both days.
- **Conformance** (`kind: conformance`, `cold: false`). A different reviewer, who reads `DIRECTION.md`, ADR-0017
  lines 66–76, ADR-0019, `marquee-harvest.md` lines 12–32 and 54–56, and this brief's rule and table as Nino
  settles them. The same states, plus N-limited, N-refreshing, N-off, and R4 at regular width.
- Neither proves the other (README line 21); frontmatter follows README lines 7–19. D-arrival, D-pending, and the
  VoiceOver pass are device proof under DoD line 12, recorded apart: a screenshot settles appearance and nothing
  else (`screen-composition-reviewer.md` line 120).

## Open decisions for Nino

**Decided 2026-09-25.** Nino accepted the recommendations below ("ok"). As settled:

1. The failure sits above the Right Now card, which stays unchanged below it (a).
2. Position, glyph, words, and weight carry the failure, with no color; gold is tried only
   if the cold review finds that under-reads (a).
3. Calendar setup opens on the fix when a calendar is missing (a). This adds a second changed
   surface with its own captures and cold review.
4. The failure cannot be set aside; it stays until the source recovers or is deselected (a).
5. #12's boundary holds in this pass; access-off-with-a-selection and `.noSources` are settled
   with that boundary later (a).
6. The Minder noticed shelf keeps its place; moving it is its own change (a).
7. Precedence with the departure pass: the failure leads, and the departure instruction stays
   on Up Next below it (the companion brief's decision 5, accepted the same day).
8. Glance surfaces are a separate change.
9. The content read happens before captures. Nino has not yet named the reader, so this stays
   open until he does.

The options and costs below are kept as written.

1. **The live object.** Read literally, the harvest puts the failure in Right Now's place (`marquee-harvest.md`
   line 55), removing a live object's card. (a) The failure above; the Right Now card directly below, unchanged;
   the recovery secondary when the object offers Join or Directions. This is the arrangement of
   `concepts/marquee/06-marquee-light.png`. Cost: the object moves down by the failure's height, and nothing
   built or reviewed shows it. (b) The failure replaces the card and the live object joins the list, as Marquee
   built it (tag `ContentView.swift` lines 1526–1528). Cost: PRD line 156 needs an amendment, and the object's
   actions and "Also happening now" lose their host. The one review of (b) with a live object shows the cost: an
   event in progress listed under "LATER", unremarked (Evidence, the `9ca5f85` row). Recommendation: (a); it
   keeps PRD lines 156, 157, and 160 and matches the harvest wording in every other situation (rules 4, 5).
2. **What marks the failure.** (a) Position, glyph, words, and weight; no color. (b) Gold, with Up Next's border
   (2717) and the Informational row color (3618–3631) changed. (c) Another color; rose is on the shelf's cards
   (`MinderNoticeViews.swift` 138). Cost: (a) may under-read, as the physical review asked for "stronger depth,
   border" (`today-build13.md` line 307), and it forgoes the accent Lede spent there (`concepts/lede/CONCEPT.md`
   lines 27–30); (b) changes two surfaces outside this pass, one a per-activity attention device; (c) the same
   collision. Recommendation: (a) now; (b) if the cold review finds (a) under-reads.
3. **Calendar setup landing on the fix.** (a) It opens with Needs attention first when a calendar is missing.
   (b) Unchanged. Cost: (a) a second changed surface, with its own captures and cold review; (b) PRD line 374
   stays partly unmet, and the "diagnostic trip" the r2 reviewer named remains
   (`today-build14-physical-r2-cold.md` line 110). Recommendation: (a).
4. **Setting the failure aside.** A Marquee reviewer wanted "a lighter-weight acknowledgment"
   (`today-build14-physical.md` line 249). (a) No: it stays until the source recovers or is deselected. (b) It
   collapses to one line for the rest of the day. (c) Dismiss. Cost: (a) it stays all day for someone who cannot
   fix it; (b) a second state to design, persist, test, and review; (c) breaks PRD line 372. Recommendation: (a).
5. **Access turned off after calendars were selected, and `.noSources`.** The selection persists
   (`CalendarService` 379), every calendar event leaves Today, and only the More item changes, to "Calendar access
   off" (1956–1957). The Trusted Day design calls this "Partial — <source> access is off"
   (`docs/trusted-day-source-experience.md` line 139). A mounted projection also renders `.noSources` on Today
   (1409). (a) Keep #12's boundary. (b) Make access off with a selection a failure whose action is Settings (PRD
   line 146). Cost: (a) the incomplete day stays silent; (b) Calendar setup cannot edit the selection while access
   is off (`CalendarSetupView` 24–25, 195–207), so the failure clears only when access returns. Recommendation:
   (a) in this pass; settle (b) and `.noSources` with #12's boundary.
6. **The shelf's position.** PRD line 160 makes Minder noticed a top-of-day shelf; source puts it after the day
   (1391–1393) or in the rail (1182–1192). (a) Leave it. (b) Move it behind the failure in this pass. Cost: (a)
   the divergence stays; (b) two hierarchy changes under one review. Recommendation: (a), then its own change.
7. **Precedence with "Departure as the instruction".** Both passes change what leads Today and must not claim the
   top slot at once. The precedence rule belongs to whichever pass Nino sequences second, written against the
   first as built. One fact for it: a leave time computed while a source is broken uses only the items Minder can
   see.
8. **Glance surfaces.** The widget shows Right Now, Up Next, "or an honest no-upcoming-activity state" (PRD line
   331), and PR #43 adds more glance surfaces (`docs/implementation-handoff.md` line 66). None is in this pass.
   Recommendation: a separate change.
9. **The content read.** A content read is "one person reading every user-visible string on a surface"
   (`DIRECTION.md` lines 153–156); Nino names the reader. Done before captures, the cold review judges final
   words; done after, its copy findings are provisional. Recommendation: before captures.

## Sources

Read at `707310a` and rechecked at `1d07fbe`, the tip of `claude/trusting-newton-jny0dl` (`origin/main` `c028068`
plus one docs commit); every cited line number holds at both. No Swift file and no cited PRD line differs from
`9b2c10c`. `DIRECTION.md`, `AGENTS.md`, `docs/design/redesign-plan.md`, `docs/native-test-strategy.md`,
`docs/implementation-handoff.md`, and `docs/trusted-day-source-experience.md` do, so use the tip's numbers.

- **Docs:** the PRD; `DIRECTION.md`; `docs/definition-of-done.md`; `blueprint.yml`; `AGENTS.md`;
  `METHODOLOGY-AMENDMENTS.md`; in `docs/design/`, `redesign-plan.md`, `experience-brief.md`, `marquee-harvest.md`,
  `recommendation-2026-09-01.md`, `concepts/lede/CONCEPT.md`, `concepts/marquee/CONCEPT.md`; ADR-0017; ADR-0019;
  `docs/trusted-day-source-experience.md`; `docs/native-test-strategy.md`; `docs/implementation-handoff.md`;
  `.claude/agents/blueprint/reviewers/screen-composition-reviewer.md`.
- **Reviews and captures** in `docs/evidence/screen-reviews/`: `README.md`, `today-build13-sim-cold.md`,
  `today-build13.md`, `today-sole.md`, `calendar-setup-9a35f95.md`, and the manifests in `captures/build13-sim/`,
  `first-empty-day-physical/`, and `reference-2026-09-01/`. Opened: the three `06-calendar-refresh-failure.png`
  files, `build12-today-0944-a.jpg` and `-b.jpg`, `concepts/lede/06-lede.png`, `concepts/marquee/06-marquee-light.png`.
- **Swift** in `ios/Minder/Minder/`: `ContentView`, `RightNowCard`, `MinderCardStyle`, `CalendarService`,
  `CalendarSetupView`, `UITestFixtures`, `MinderApp`, `DomainModels`, `MinderNoticeViews`, `SourceTrustUI/`
  (`TrustedDayTrustStatusSurface`, `TrustedDayTrustStatusPresentation`, `SourceStatusPresentation`),
  `TrustedProjection/` (`TrustedDayDebugRuntimeSeed`, `TrustedDayUIScenarios`),
  `IntelligenceContracts/TrustedDayFeatureFlags`, and the `Assets.xcassets` color sets. In
  `ios/Minder/MinderUITests/`: `MinderUITests`, `VisualCorrectionUITests`, `ScreenReviewCaptureUITests`.
- **Tag** `archive/marquee/s8/marquee-conformance` (`6732d85`): `ios/Minder/Minder/ContentView.swift`,
  `Today/TodayPresentation.swift`, `Today/TodayLitObject.swift`; `today-build14-sim-cold.md`,
  `today-build14-physical.md`, `today-build14-physical-r2-cold.md`, `today-build14-sim-conformance.md`,
  `today-s8-marquee-conformance-sim-cold.md`; opened: `captures/build14-physical/` and `build14-physical-r2/`
  `06-calendar-refresh-failure-light.png`. `UITestFixtures.swift` at `644f1e0`, `d0fbcda`, and `9ca5f85`.
- **Commits:** `9a35f95` (in #12, `945e9a4`); `df4cb5a` (receipt invalidation on lifecycle changes, 2026-08-30, in
  build 12's source); `e5551490` (the comment at 1363–1364).
