# Minder trusted-day intelligence release plan

**Status, 2026-09-25:** the Trusted Day code through TD-63 is on `main` and ships inside Minder 1.0.x; 1.0 has been public since 2026-09-20 and 1.0.3 (41) has been the current public version since 2026-09-24. Release builds pass `TrustedDayFeatureFlags.calendarTrustMount` (`MinderApp.swift`), which turns on source snapshots, source health, Day views, the trusted projection, and system surfaces; every other flag stays off. In released builds the projection still needs an accepted 15-minute Calendar freshness policy, and the only control that accepts it (`trustedCalendarStatusSetup` in `ContentView.swift`) has not been rendered since `e555149` (2026-08-31), so an install with no previously accepted policy shows the original Today. ADR-0014 was accepted on 2026-09-24 with that policy for every install ([ADR-0020](../decisions/0020-calendar-freshness-policy-acceptance.md)). Source now applies it and fixes a reference-clock defect that tore the projection down after each read; the evidence is simulator only ([receipt](evidence/trusted-day/fresh-install-projection-2026-09-24.md), [reachability memo](audits/2026-09-25-trusted-projection-reachability.md)). Physical workflow, live-provider, hands-on comparable, pilot, and push gates remain open. The status paragraph below is the 2026-08-31 state.

Status at 2026-08-31: Active — the feature-off Trusted Day implementation through TD-63 is integrated locally at code head `fc35c85`. The exact-product-source serial unit suite passes 1,277 logical tests with 0 failures and 0 skips, and the clean unsigned generic-iOS Release build succeeds with 0 warnings and 0 errors. The repair keeps `SWIFT_DEFAULT_ACTOR_ISOLATION` enabled and reduces the prior `e71c62c` clean-build baseline from 273 warnings to zero. The preceding `cd496a1` broad runs retained a real reflection replay defect; `e71c62c` closes it with a deterministic regression, without erasing those failed receipts. Production defaults every Trusted Day flag to false and planning remains unavailable without validated evidence. Signed-device, physical workflow, live-provider, hands-on comparable, pilot, enablement, push, distribution, and release gates remain separate and open.

Owner: Nino

Updated: 2026-09-25 (status only; the plan body is as of 2026-08-31)

Working release name: **Trusted Day**. The public version number and marketing name are not decided.

Execution is split across three durable companions:

- the [execution board](trusted-day-execution-board.md) owns waves, worktrees, file ownership, exits, merge order, and evidence receipts;
- the [source-experience specification](trusted-day-source-experience.md) owns the visible Day-view, source-status, recovery, relationship-review, privacy, travel, and accessibility behavior; and
- the [research evidence index](evidence/research/README.md) owns current comparable-source receipts and the hands-on, interview, diary, and differentiation-decision protocols.

## Recommendation

Build the next major release as **a trusted operating layer over the person's existing sources**. Minder should let someone view commitments, meetings, tasks, preparation, and travel as one usable day without erasing where a fact came from, collapsing two different obligations, hiding a disagreement, or writing back to a source.

The central question is not “How should Minder detect duplicates?” or “How should Minder calculate a flight leave time?” It is:

> How can Minder form one safe, useful day from several imperfect sources while proving what each fact means, where it came from, how fresh it is, and what Minder changed?

Minder's accepted [product requirements](product-requirements.md) define an everyday planner that should answer what is happening, where to go, when to leave, what to bring, who is involved, and what must be remembered. Those answers are trustworthy only if the product first preserves source identity and meaning.

The reported examples become safety tests for the shared layer:

1. **A mirror tests identity.** The same meeting may appear in work, personal, and shared calendars. Minder may present it once only when it can prove or review the relationship and keep every source inspectable.
2. **A coincidental overlap tests restraint.** A work meeting and family pickup at the same time are two obligations, not duplicates. Minder must keep both and surface the real conflict.
3. **A related task tests structure.** “Prepare deck,” the client meeting, and its video link belong to one commitment but remain different kinds of records with different completion rules.
4. **A flight tests time meaning.** Departure, boarding, bag drop, security, the drive, and a calendar block are related milestones. Treating them as one event or using departure as the leave-time anchor destroys meaning.
5. **A missing or stale source tests honesty.** If a selected calendar, reminder list, route, or Trip cannot refresh, Today must say the view is partial rather than presenting an apparently complete day.

The architecture follows from those tests:

```text
selected sources
  -> source snapshots + refresh status
  -> field-level evidence
  -> commitment relationships
  -> trusted Today projection
  -> exact reviewed action

never: flatten sources -> guess one canonical record -> silently sync it back
```

Today remains the whole-day surface. The release can improve how Today assembles and explains the day, then support preparation and execution from that trusted projection. It must not add a second model-written daily summary that repeats **Right Now**, **Up Next**, **Later**, **Tasks**, or **Minder noticed**.

Use deterministic code for identity, time, source authority, policy, validation, persistence, and mutation. Here, deterministic means ordinary rules that return the same answer from the same reviewed facts. Use a model only where language understanding improves a bounded proposal. Hosted models, mailbox access, shared state, notifications, live data, sync, and external actions remain required workstreams. Their provider-neutral contracts, fixtures, interaction, and fallback can proceed now; runtime activation still requires their named decisions and consent gates.

This plan authorizes no cloud account, provider, credential, deployment, Calendar write, hosted-model call, App Store submission, or public claim. It is the implementation map to approve before those separately gated actions.

### Scope stays in until evidence removes it

The next major release uses inclusion by default.

| Program state | Meaning |
|---|---|
| **Required — active** | Implementation can proceed now from accepted authority and shared contracts. |
| **Required — dependency-gated** | Contract, fixtures, interaction, fallback, and local seam proceed now. Live activation waits for a named authority, provider, privacy, cost, or safety result. |
| **Required — partner or build** | The user outcome must ship. Research decides whether Minder integrates, hands off, or owns the runtime. |
| **Rejected mode** | The mechanism violates the product intent. The user job remains in scope through a named safer implementation. |

No capability becomes “later” because its live provider is unresolved. Removal requires the proof standard in the [product and business requirements](product-requirements.md#scope-is-inclusion-by-default) and the [market baseline](evidence/research/trusted-day-market-baseline-2026-08-29.md#falsifiers-and-removal-proof). Integration order controls risk. It does not narrow product scope.

## The release succeeds by resolving the day, not by adding chat

“AI-native” means the product recognizes a decision the person should not have to formulate from scratch. It then prepares the smallest safe action with evidence.

For this release, it does **not** mean a general chat box, a model with tools, or silent rescheduling. Natural-language questions, planning, source actions, and automation remain in scope through exact-target, user-reviewed implementations that pass the same evidence, privacy, and reversibility gates.

The core loop is:

```text
observe bounded local evidence
  -> detect a useful candidate
  -> explain the evidence and uncertainty
  -> offer an exact, reversible choice
  -> apply only the reviewed Minder-side effect
  -> remember only the approved scope
```

The model may help interpret words. It never decides what record is authoritative, whether two records are the same commitment, when a traveler is safe, who may approve, or whether anything should be saved.

**What it means:** Minder can feel intelligent without making trust depend on model confidence.

## What is true now

The public/base product was rechecked from `origin/main` at `693f315`. Local program source through `39ba4db` adds the feature-off contracts, engines, authority gates, central mount, freshness-policy seam, exact local Calendar-presentation seam, validated private conflict review, milestone-explicit travel summary, exact-payload on-device coordinator, bounded planning and diagnostic seams, canonical synthetic evaluation, safe cross-view disclosure derivation, and locale-semantic tests recorded on the [execution board](trusted-day-execution-board.md). It does not change the App Store build or current production behavior. The states below keep those evidence layers separate.

**Update 2026-09-25.** That program source is now on `main` and in every 1.0.x release. Four rows below were overtaken: Release builds pass `.calendarTrustMount` rather than all-false flags, with the trusted projection gated as the Status line says; **Ask Minder** opens `OnDeviceAssistantSelectedItemReviewHost` with the Foundation Models generator on iOS 26 (`OnDeviceAssistantSelectedItemGeneratorFactory`); `TodayTravelDuplicateResolver` accepts any two-character or three-letter airline designator; and the Trusted Day App Shortcuts are registered (`MinderTrustedDayAppShortcuts`). Each affected row carries a dated note.

| Capability | Current evidence | Current limit |
| --- | --- | --- |
| Trusted Day local program | Contract v1, read-only adapters, relationship and travel engines, Day views, review/recovery, held projection runtime, preservation gates, source-status UI, Calendar lifecycle invalidation, exact local presentation input, privacy-safe conflict review, milestone-explicit readiness, exact-payload on-device coordination, TD-50 through TD-63 local owners, household and personal-sync boundaries, planning and diagnostic seams, canonical evaluation, cross-view disclosure derivation, and locale-semantic tests are integrated locally through `fc35c85`. The exact-product-source full-unit suite and warning-clean unsigned Release build pass. | Production flags remain false; runtime authority remains unavailable without validated evidence. *2026-09-25: Release passes `.calendarTrustMount`; the projection still needs an accepted freshness policy that no rendered control can accept.* Signed-device workflows, live provider and CloudKit authority, spoken VoiceOver, comparable use, interviews, diary pilot, enablement, distribution, and release remain open. |
| Calendar authority | [ADR-0002](../decisions/0002-calendar-authority-and-input-safety.md) keeps imported Calendar facts read-only. | No source-calendar create, update, merge, or delete path is authorized. |
| Assistant authority | [ADR-0008](../decisions/0008-minder-assistant-boundary.md) is Accepted. Every assistant result remains an editable proposal. | No assistant may save, approve, notify, or act on its own. |
| Local intake | Share, manual paste, image/document extraction, review, Trip persistence, and source-safe handoffs exist in source. | Much of the end-to-end physical and human acceptance remains open. |
| Everyday planning | Today already combines mixed imported and Minder-owned activities, an untimed Tasks lane, preparation routines, packing, reminders, and reversible local changes. It has temporary source, category, and person filters for scheduled items. | In the public/base product, the filters are not saved source sets, do not govern the unscheduled Tasks lane, and do not report whether an included source is current or unavailable. The local Trusted Day contract is feature-off and not production persistence. |
| Exact-target help | The exact-target adapter, review flow, audit record, local suggestion system, and one-attempt coordinator exist in source. The coordinator binds affirmative consent to the exact filtered payload, manifest, target, and current-record checks. | The ordinary **Ask Minder** entry still creates a deterministic local fixture. The qualified real-input coordinator is not yet mounted and has no save authority. *2026-09-25: Ask Minder now opens the selected-item review host with the on-device generator; Save stays review-bound and is blocked while a field is unresolved (#29).* |
| On-device model | iOS 26 source can use Apple `FoundationModels` through a one-shot `LanguageModelSession`; the feature-off coordinator can pass one exact manifest-filtered payload with typed fallbacks. | The reachable product entry is still the deterministic fixture path. *2026-09-25: no longer; see the Exact-target help row.* Eligible-device availability, latency, language, prompt quality, physical behavior, and human comprehension are not accepted. |
| Duplicate presentation | `TodayTravelDuplicateResolver` can coalesce a reviewed Trip and a Calendar flight for display. | It is travel-only, recognizes only `AA` and `UA` flight-number text, and cannot reconcile ordinary family/work/personal records. This is a current parser limit, not the intended carrier scope. *2026-09-25: the pattern now accepts any two-character or three-letter designator, and calendar-only copies of one flight with no parsed route collapse (#26). It is still travel-only.* |
| Travel ETA | MapKit can calculate a drive ETA to one reviewed exact destination and preserve calculation freshness. | `ActivityTravelModel` asks MapKit to arrive five minutes before the activity start. For a flight event, that anchors travel to departure instead of airport readiness. |
| Proactive help | Opt-in local suggestions and **Minder noticed** cues are bounded, dismissible, and reversible. | Required conflict, destination, and leave-time notices cannot activate until their exact repair routes exist. Their producers, routes, fixtures, and disabled states remain in the program. |
| Trips | Local `Trip` and exact `TripSegment` structures exist in source under Proposed [ADR-0009](../decisions/0009-local-trip-and-assistance-architecture.md). | Proposed status does not establish acceptance, provider connectivity, or live flight truth. |
| Cloud and direct intake | [ADR-0010](../decisions/0010-cloud-event-gateway-architecture.md), the [hosted AI contract](minder-ai-consent-proposal-contract.md), and the [forwarding contract](minder-email-forwarding-contract.md) define gates. | No backend, provider, mailbox, forwarding receiver, hosted model, or remote data lifecycle is authorized. |
| Personal sync and household approval | [ADR-0011](../decisions/0011-separate-personal-sync-from-household-collaboration.md) and [ADR-0012](../decisions/0012-authenticated-shared-approval-service.md) keep these as separate systems. | Both are Proposed. Neither is evidence of a working or accepted shared feature. |

The two reported failures are therefore explained by current code, not by an unknown model defect:

- [`TodayTravelDuplicateResolver.swift`](../ios/Minder/Minder/TodayTravelDuplicateResolver.swift) requires a matching flight number and a bounded departure window. It does not compare ordinary commitments.
- [`TravelService.swift`](../ios/Minder/Minder/TravelService.swift) defines a five-minute default arrival buffer and calculates `arriveBy` from `activity.start`. It has no flight milestone model.

**What it means:** this is why the local release program added a source-projection contract, relationship engine, and travel-milestone model over the product that already exists. Prompt tuning alone cannot fix either reported problem.

## The market requires breadth and leaves a trust opening, but it does not prove demand

The initial desk scan was checked against first-party product or help pages on 2026-08-29. The [comparable source matrix](evidence/research/comparable-source-matrix.md) is the claim ledger. The current 2026-08-30 refresh is recorded in the [market refresh](evidence/research/trusted-day-market-refresh-2026-08-30.md) and the [63-record retrieval receipt](evidence/research/vendor-source-refresh-2026-08-30.json) covers every current matrix citation. Product statements remain vendor claims. No paid trial, connected-account test, customer interview, retention study, willingness-to-pay study, or independent performance comparison has been completed.

The retrieval receipt proves that its cited pages resolved; it does not prove reading, account behavior, demand, or a product outcome. The matrix distinguishes vendor claims from Minder hypotheses. The [evidence gaps ledger](evidence/research/trusted-day-market-evidence-gaps.md) names the smallest hands-on, interview, and diary work that could change the release decision.

The planning conclusion is:

- multi-source calendars, named views, duplicate treatment, tasks beside events, natural-language help, email intake, same-person sync, household roles, system surfaces, full itineraries, live-data outcomes, exact actions, and paid packaging remain required;
- automatic scheduling, blanket writeback, broad-context chat, copied canonical records, and provider-specific category boundaries are rejected mechanisms with safer required replacements; and
- the proposed differentiation is one inspectable trust loop across those jobs, not any single feature.

The market evidence supports one bounded statement:

> In the product and help pages reviewed, no single product described the full combination of named source scope; visible completeness and safety coverage; source-preserving semantic relationships; one mixed day across commitments, tasks, household work, preparation, and a full travel itinerary; and exact reviewed actions with recovery.

That is credible whitespace. It is not yet a right to win.

The same research makes the minimum breadth clear: calendars, tasks, intake, sync, household scope, system surfaces, a complete itinerary, a live-data path, and business packaging remain in the program. The proposed differentiation is how Minder makes them trustworthy.

**What it means:** the release must match the baseline and prove the trust advantage through hands-on and pilot evidence. A competitor table alone cannot justify the product claim.

## Four strategic shapes were tested; one fits Minder

The choice is not between “more AI” and “less AI.” It is where Minder should own the job and where it should stop.

| Strategic shape | What it would ship | Why it is attractive | Why it is not the plan |
| --- | --- | --- | --- |
| Specialist patch release | Calendar cleanup plus flight leave-time repair | Smallest scope; both problems are concrete and testable. | It makes an everyday planner feel like two unrelated utilities. Value may be episodic, and the release would leave activities, tasks, routines, intake, and the existing Today hierarchy largely untouched. |
| Unified-record sync engine | Copy every source into one canonical schema, choose a winner, and synchronize changes across providers | Produces one apparently clean dataset and can support broad automation. | It destroys field meaning, inherits blanket write authority, and makes conflicts or partial refreshes look resolved. Minder can support exact reviewed source actions without adopting this architecture. |
| General personal agent | Broad chat, tool calling, connected accounts, automatic planning, and cross-app actions | Uses the widest set of current model capabilities and produces an easy “AI assistant” story. | It competes directly with platform assistants and connected productivity suites. It also conflicts with Minder's accepted review, source-authority, privacy, and no-silent-action boundaries. |
| **Trusted source projection** | Read selected sources into an evidence ledger, relate records without merging them, show one inspectable day, and prepare only exact reviewed actions | Fits Minder's original job, uses the current product foundation, and turns duplicates, tasks, conflicts, travel, and source failure into proof cases for one reusable trust architecture. | It succeeds only if the integrated experience feels simpler than the underlying graph. Review burden, incomplete source access, model availability, and feature sprawl are the main failure risks. |

**Decision:** pursue the trusted source projection. Keep overlap handling, full-itinerary travel, and operational readiness as mandatory safety benchmarks, not as standalone pillars or the release ceiling. Include natural-language help and exact external actions through bounded review. Reject blanket cross-provider writeback, general whole-life chat, and autonomous scheduling as implementation modes.

**What it means:** the right level of breadth is more source types and daily jobs passing through one conservative trust layer, not a larger authority surface.

## The trust layer becomes a small set of obvious features

[Fantastical's Calendar Sets](https://flexibits.com/fantastical/help/calendar-sets) are the right interaction class to study: a person can group calendars, filter the visible schedule, and optionally switch sets by context. Minder should adopt the clarity of saved views, then extend the idea across events, tasks, Trips, source health, and reviewed relationships.

### The working user-facing name is Day views

| Candidate label | Strength | Problem | Decision |
| --- | --- | --- | --- |
| Calendar Sets | Familiar to people who know advanced calendar clients. | Too narrow for tasks, Trips, selected intake, and preparation. It also reads as a copy of one competitor's term. | Do not use as the working label. |
| Source sets | Technically accurate. | Describes system plumbing rather than what the person gets. | Use only inside architecture if needed. |
| **Day views** | Describes a saved way to see the day across record types. | Needs one line of setup copy so people know it controls included sources. | Use as the working label; validate in task-based research. |

### Six features make many sources easy, understandable, and trustworthy

| Feature | What the person sees | Trust behavior |
| --- | --- | --- |
| **Day views** | Built-in **All sources** plus user-created saved views such as Work, Family, School, or Travel. A Day view is one named selection of exact sources: calendars, reminder/task lists, Trips, and Minder-owned records. People, category, and record-kind filters remain separate visible controls. | A view changes presentation only. The active view is always named, its excluded-source count is visible, and its affected-item count is shown only when known; otherwise it says unknown. **All sources** is one action away. No source record or relationship is changed or synchronized elsewhere. |
| **Source status** | A compact status beside the active view: **Sources current**, **Refreshing**, **Partial — Work calendar unavailable**, or **Conflict check limited — Family calendar unavailable**. | Minder distinguishes an unavailable source inside the active view from an unavailable configured source outside it. The first makes the visible view partial. The second limits cross-view conflict protection. Both open the exact source and recovery path. |
| **One commitment, all evidence** | One clean card for a reviewed commitment, with a source count and an expandable **Sources** section. Related tasks and milestones remain visibly different rows. | Presentation can be combined; records and fields are never merged. Each visible fact remains traceable to its source and observed time. |
| **Needs review** | One bounded place for likely same commitments, material conflicts, changed relationships, and unmatched imported detail. | Ambiguity never disappears inside Today. Each review shows why Minder asked, the exact effect, scope, and the option to keep records separate. |
| **Why and Undo** | **Why this is here**, source/freshness labels, and a narrow recovery action after every Minder-side choice. | A person can inspect the evidence, correct the relationship or preferred presentation, and reverse the exact local change. |
| **Sources** | One screen listing selected calendars, task/reminder sources, Trips, Minder-owned data, access state, last successful refresh, and read-only/editable authority. | “Sync” is explained as source refresh. The screen does not imply cross-provider writeback, household sharing, or multi-device Minder sync. |

Three scopes must remain separate:

```text
Configured sources = what Minder may read and check
Day view           = which configured sources Today normally shows
Quick filters      = temporary refinements inside the visible view
```

**All sources** means every source the person explicitly configured in Minder. It does not mean every account, app, calendar, or commitment in their life. **Sources current** means the active view and cross-view safety check are current within that configured universe. It does not claim that reality itself is complete.

The normal Today header should make the state legible without opening settings:

```text
Today     Work ▾     Partial — Work calendar unavailable
          3 sources on · 2 off · View all sources
```

If an unavailable configured source sits outside the Work view, the visible schedule may remain current while the header says **Conflict check limited**. The exact copy and layout require design testing. The information does not: configured universe, active view, included and excluded scope, view completeness, safety coverage, and one-action recovery must remain visible.

Manual view selection is the safe baseline. The required TD-46 path lets an explicit Shortcut, App Intent, Focus, time, or location rule select a Day view once its reason, recovery, platform, and usefulness gates pass. The person authors that rule and can see why the view changed. A model never switches the visible day on its own.

### The simple-use acceptance bar

- A first-time person can stay on **All sources** and receive the broadest available day without creating a view.
- A person can name the active Day view and tell whether its content or cross-view safety coverage is limited within five seconds.
- A Day view never silently hides a conflict involving an included commitment; the active-view summary explains excluded sources and affected items.
- A combined card reveals every source member in one action.
- A cross-view warning obeys the excluded source's privacy fields. A private mirror remains **Busy**; the warning does not pull hidden content into the active view.
- An unavailable source never leaves a precise affected-item count on screen. The count becomes unknown until current evidence returns.
- A partial view or limited conflict check cannot use the same appearance or copy as **Sources current**.
- **All sources**, **Keep separate**, and Undo are reachable through tap, keyboard, and VoiceOver.

**What it means:** the evidence graph is infrastructure. Day views, source status, inspectable cards, and review are the product people can understand.

## Minder's right-to-win hypothesis is the intersection

Minder should not try to be the broadest calendar, family organizer, work scheduler, or flight tracker.

Its proposed advantage is the intersection of eight behaviors:

1. **Coexist with the sources people cannot abandon.** Work, personal, family, school, and travel records stay identifiable.
2. **Know what “complete” covers.** View completeness and cross-view safety coverage are separate. Permission, refresh, stale, removed, and unsupported states remain visible at the source and whole-day level.
3. **Model relationships instead of flattening records.** The same commitment, a related task, a milestone, a conflict, and a coincidental overlap remain different states.
4. **Preserve field meaning.** A due date, meeting start, boarding time, departure time, and leave deadline cannot substitute for one another because they are all timestamps.
5. **Make the mixed day coherent.** Activities, tasks, preparation, and travel become one inspectable projection rather than separate AI features.
6. **Prepare the commitment, not just display it.** Selected information and reviewed routines become exact details, tasks, and packing proposals.
7. **Show why it reached the suggestion.** The person sees source, matching facts, conflicts, assumptions, freshness, and any missing input.
8. **Keep authority with the person.** Suggestions are exact, editable, reversible, and local by default. Source systems remain unchanged.

The compounding product asset is not a secret model or a copied master calendar. It is a reviewed local evidence and relationship graph:

- which sources were configured, which Day view was active, when each source last refreshed, and whether the visible view or cross-view safety coverage was limited;
- which source records the person considered the same, related, or separate;
- which field meaning and source remained authoritative when records disagreed;
- which source they prefer for display while preserving every original;
- which travel assumptions they confirmed for a trip or personal profile;
- which exact activity or task they linked, corrected, or prepared;
- which user-authored routine they chose for an exact activity;
- which suggestions they accepted, rejected, hid, or corrected; and
- which model, parser, rules, and evidence produced the proposal.

This data should improve that person's product behavior. It must not silently become a global rule or training corpus.

## The SWOT says the direction is right and the experience needed widening

This SWOT evaluates the recommended trusted source projection, not the earlier two-feature framing.

| Quadrant | Evidence or hypothesis | Product consequence |
| --- | --- | --- |
| **Strengths** | Minder already has a mixed-source Today view, local activities and tasks, reviewed intake, routines, packing, exact-target help, reversible attention controls, MapKit travel, Vision extraction, and a bounded Foundation Models adapter. Its accepted authority rules are unusually explicit. | Build on working product nouns and one review contract. Trust, provenance, and recovery can be product behavior rather than launch copy. |
| **Strengths** | The duplicate and flight examples came from actual use and expose reusable failures: source identity and operational deadlines. | Keep both as mandatory end-to-end benchmarks even after broadening the release. |
| **Weaknesses** | The trusted source layer is not implemented. Current runtime breadth is mainly selected EventKit calendars, Minder-owned records, Trip data, and user-selected intake; external task systems remain absent. | Freeze a source-neutral snapshot and relationship contract before feature work. Build every required source path against provider-neutral fixtures in parallel; activate live adapters only when permissions, lifecycle, and value pass. |
| **Weaknesses** | Review-first behavior can become repetitive. The on-device model path is not available on every supported iOS 17 device, language, or region, and current source has only synthetic inference evidence. | Use deterministic defaults, exact-scope memory, and complete manual paths. Measure review time and corrections, not just suggestion accuracy. |
| **Weaknesses** | Minder has no live travel-data network, broad connected-account graph, or population-level learning advantage. | Do not compete on owning live flight prediction or autonomous rescheduling. Deliver specialist truth through a versioned provider adapter or handoff and keep deterministic fallback. |
| **Opportunities** | People increasingly operate across work, personal, shared-family, school, task, message, and travel systems that they cannot replace with one calendar. Current comparables cover parts of that job but use different authority models. | Own the layer that makes retained sources understandable and actionable. Validate this through hands-on comparisons and diary evidence, not vendor copy. |
| **Opportunities** | Apple's current frameworks support local calendar and reminder retrieval, structured language proposals, semantic similarity, on-device OCR, system actions, glanceable live surfaces, route estimates, and weather context. | Use the platform to broaden selected source coverage, reduce entry, and surface the right reviewed action. Do not translate a broad operating-system permission or technical capability into permission for Minder to write or retain more data. |
| **Opportunities** | The reviewed local decision record can improve one person's future presentation, preparation, and timing without a cloud profile. | Treat corrections and explicit routine choices as a durable personal asset with narrow scope and reset/export behavior. |
| **Threats** | Apple, Google, calendar clients, family organizers, work schedulers, and travel specialists can bundle isolated AI features quickly. | Differentiate on the complete trust loop and mixed-day execution, not access to a model or one feature checkbox. |
| **Threats** | One false grouping or unsafe travel recommendation can destroy trust faster than many correct suggestions build it. | Keep hard exclusions, visible assumptions, stale-state invalidation, exact review, and recovery as release gates. |
| **Threats** | A denied, offline, stale, or removed source can make an incomplete view or cross-view check look complete. Some operating-system grants, including Reminders full access, are broader than Minder's intended read-only adapter. | Show per-source state, active-view completeness, and cross-view safety coverage; fail closed; expose no write method in the adapter; and test permission loss. Reject the adapter if people cannot understand the permission boundary. |
| **Threats** | A broad feature list can recreate the complexity Minder exists to remove. “AI-native” can also read as a gimmick if it adds prose without action. | Cap the release to one coherent loop. Every suggestion must resolve to an existing exact screen or reviewed Minder-side action. |
| **Threats** | Platform model eligibility, APIs, competitor behavior, provider terms, and App Store privacy expectations can change. | Version adapters and evidence, keep provider seams replaceable, and recheck current sources before implementation or public claims. |

### SWOT verdict

- **The direction is right:** a trusted projection of a mixed-source day matches Minder's intent and avoids competing as a replacement calendar or generic agent.
- **The earlier feature framing was inverted:** duplicate review and flight readiness are proof that source identity, relationships, field meaning, and freshness work.
- **The safe expansion is clear:** add source-neutral snapshots, a reviewed commitment graph, partial-day status, selected task/reminder sources, deliberate inbox intake, same-person sync, household scopes, a full itinerary, live-data handoff, preparation, exact source actions, and system surfaces around the same Today loop.
- **The wrong expansion is also clear:** canonical-record flattening, blanket or autonomous writeback, whole-life chat, broad model tool calling, passive unscoped inbox access, and silent cross-app action stay out. Their user jobs remain served through bounded alternatives.

**What it means:** Minder can use more of the available technology without becoming a less trustworthy product.

### Falsifiers

The right-to-win hypothesis is wrong or too weak if any of these remain true after the pilot:

- pilot diaries show no repeated need to switch among source combinations or understand a mixed-source day;
- people cannot tell which Day view is active, what it excludes, whether its visible content is partial, or whether cross-view safety coverage is limited;
- the current temporary filters or a conventional calendar set solve the whole job with less effort;
- cross-view warnings and source-health states add more noise than safety;
- people cannot understand or trust the proposed relationship review;
- safe matching produces too few useful candidates;
- participants prefer a shared-family-calendar migration over coexistence;
- travel specialists already satisfy the whole mixed-day job through acceptable handoff;
- people do not correct or use readiness assumptions before travel;
- people receive useful help in only one specialist case and not across at least two of understanding, preparation, and execution;
- reviewed capture, preparation, or routine suggestions take longer than entering the same information directly;
- the Today integration makes the day harder to scan or repeats information already visible in the timeline;
- the local-first boundary prevents enough useful input that the experience feels manual; or
- the feature improves demo appeal but not repeated daily use.

**What it means:** product development and comparable research are one program. Each can stop or reshape the other.

## View, refresh, sync, share, and writeback are different operations

The word “sync” is too broad to carry product authority. Minder must name the exact operation.

| Operation | Meaning in Minder | Release position |
| --- | --- | --- |
| Source refresh | Read the latest selected records and status from an available source into an in-memory or bounded local snapshot. | **Required — active.** It preserves source identity, observed time, permission state, and failure. |
| Trusted projection | Relate source evidence and render one usable Day view without changing the source. | **Required — active.** This is the center of the release. |
| Minder personal sync | Move Minder-owned relationships, Day views, overlays, routines, readiness, and preferences between the same person's devices. | **Required — dependency-gated.** ADR-0011, migration, conflicts, account changes, offline behavior, and privacy govern activation. |
| Household sharing | Publish an explicit subset of Minder-owned state to another authenticated person. | **Required — dependency-gated.** It stays separate from personal sync and uses ADR-0012 authority. |
| Provider handoff | Open the exact source or specialist with a reviewed target and no claimed completion. | **Required — active.** It is the safe minimum action path when direct provider mutation is not accepted. |
| Source action | Create, edit, complete, reschedule, cancel, send, check in, pay, or delete one exact provider record. | **Required — dependency-gated per operation.** Blanket or model-driven writeback is rejected. Each operation needs accepted authority, current-value review, provider result, replay protection, and recovery. |

The core release is safe only if all of these remain true:

1. Every imported record retains a stable source identity and observation time.
2. Every projected fact is traceable to one or more source fields.
3. Same, related, separate, and conflicting relationships are distinct states.
4. A missing, denied, stale, or failed included source makes the active Day view visibly partial and cross-view safety coverage limited. The same state on an excluded configured source can leave the visible view current while still making safety coverage limited. The primary labels remain distinct.
5. Source refresh cannot call a write API through the adapter exposed to the product.
6. A reviewed presentation rule has exact scope, invalidates on material change, and can be undone or recovered.
7. Widgets, Live Activities, notifications, and shared surfaces receive a privacy-filtered projection, not raw source records.
8. Feature-off, permission-loss, offline, and migration paths leave the underlying sources unchanged.

**What it means:** Minder can make many systems feel like one day without pretending they became one database.

## The Apple stack supports a broader product, not broader authority

The project still targets iOS 17. The current Foundation Models adapter is conditionally available on iOS 26. Every newer capability needs an availability check and a complete older-device path. Framework availability is not evidence that a feature works on Minder's supported devices.

| Platform capability | What Apple currently provides | Minder implementation path | Release position |
| --- | --- | --- | --- |
| [EventKit events and reminders](https://developer.apple.com/documentation/eventkit/retrieving-events-and-reminders) | Fetches Calendar events and Reminders records by selected calendars, predicates, or stable identifiers. Reminder access uses a separate [full-access request](https://developer.apple.com/documentation/eventkit/ekeventstore/requestfullaccesstoreminders%28completion%3A%29) that grants read and write capability at the operating-system boundary. | Keep the existing event reader read-only. Build a separate Reminders reader that exposes no save, complete, or delete method inside Minder. Explain the broader system permission before asking, support selected lists and denial, and show the active Day view as partial when an included source is unavailable. | **Required.** Event refresh is active; Reminders activation is dependency-gated by permission comprehension and read-only boundary proof. |
| [Foundation Models](https://developer.apple.com/documentation/foundationmodels/generating-content-and-performing-tasks-with-foundation-models) | Language understanding, guided structured output, and optional tool calling when the selected model is available. Apple requires availability handling and documents a bounded per-session context. | Use fresh, task-specific sessions and generated Swift structures for selected activity/task extraction, preparation candidates, and bounded explanation. Do not give the model mutation tools. Private Cloud Compute, server providers, and tool-driven actions remain separately gated even though the framework can support them. | Core typed-proposal adapter on eligible devices; deterministic/manual fallback is core everywhere. |
| [Natural Language embeddings](https://developer.apple.com/documentation/naturallanguage/nlembedding) | Built-in word and sentence similarity primitives. | Add a local semantic signal after exact identity, time, recurrence, source, and hard-exclusion checks where evaluation proves lift. It may route a pair to review; it may never establish sameness. Freeze language/revision behavior in the evaluation corpus. | **Required evaluation path.** Ship it only when it improves review routing without hiding records; otherwise retain the deterministic implementation with an evidence-backed exclusion decision. |
| [Vision text recognition](https://developer.apple.com/documentation/vision/recognizing-text-in-images) | Multilingual on-device text recognition for selected images. | Keep the existing bounded image intake. Map recognized text into the same editable activity/task proposal used by type, paste, document text, and device dictation. Never retain the source image for intelligence history. | Core existing input path; expand evaluation, not authority. |
| [App Intents](https://developer.apple.com/documentation/appintents) | Structured app actions and entities discoverable through Apple Intelligence, Siri, Spotlight, Shortcuts, widgets, controls, and other system experiences. | Expose exact, user-owned actions such as **Open Today**, **Add to Minder draft**, **Review next suggestion**, and **Show leave plan**. Each intent opens or returns a reviewed Minder result. No intent writes Calendar or performs an external action. | Core read/open and draft seam; each mutation-like intent needs its own review and physical acceptance. |
| [ActivityKit](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities) | Glanceable current data on the Lock Screen, Dynamic Island, CarPlay, Apple Watch, and Mac. A Live Activity cannot fetch network or location data itself. | Show one opted-in, reviewed current action or leave plan with source/freshness and a route back to Minder. The app updates or ends it; stale data must look stale. Do not turn it into a second timeline. | **Required system-surface path.** Integration is dependency-gated by privacy, stale-state, accessibility, battery, and diary evidence; removal requires the formal proof rule. |
| [MapKit directions](https://developer.apple.com/documentation/mapkit/mkdirections) | Server-provided directions and ETA for a specified route. | Keep explicit, exact-destination requests. Apply the ETA only after the deterministic readiness engine chooses the reviewed arrival milestone. Preserve freshness and throttling failures. | Core for route-backed leave time; no background route surveillance. |
| [WeatherKit](https://developer.apple.com/documentation/weatherkit) | Current conditions, forecasts, and severe-weather alerts, including destination-airport use cases. | Offer a sourced preparation or extra-buffer review when weather is relevant. Weather never supplies flight status, changes a milestone silently, or creates false precision. Capability setup, attribution, network behavior, privacy, and evaluation must pass first. | **Required contextual path — dependency-gated.** The release must implement and evaluate it or record proof-backed exclusion. |

The system model's broader tool-calling and server-model capabilities are technically available. They do not change ADR-0008 or authorize a cloud call, Calendar write, account connection, external action, or general agent.

**What it means:** the technology map widens where Minder can understand input and surface reviewed help. It does not widen what Minder may do without the person.

## One trust architecture serves every feature

All source, intelligence, view, and action work should use the same boundary.

```text
selected source adapters -> SourceSnapshot -> SourceEvidence
SourceEvidence -> RelationshipCandidate -> DeterministicPolicy -> CommitmentGraph

DayView + SourceSnapshot + CommitmentGraph
  -> TrustedProjection       visible day + source status + unresolved work
  -> ReviewProposal          evidence + exact effect + scope + choices
  -> ReviewedApplication     presentation or Minder-owned change only
  -> DecisionReceipt         version + outcome + Undo or recovery
```

### Deterministic code always owns

- source and occurrence identity;
- configured source scope, active-view membership, permission, refresh, per-source completeness, view completeness, and cross-view safety coverage;
- record kind and field meaning, including start, due, boarding, departure, arrival, and leave deadlines;
- recurrence and timezone handling;
- candidate blocking and hard exclusions;
- exact duplicate, conflict, and stale-state rules;
- travel milestone arithmetic;
- source authority and allowed actions;
- save, transaction, idempotency, migration, and rollback;
- consent, entitlement, expiry, and revocation;
- notification eligibility and cancellation;
- trusted projection membership, source-status copy, excluded-source counts, known-versus-unknown affected-item counts, and privacy-filtered surface payloads;
- all Calendar and external-action prohibitions; and
- the final explanation assembled from known evidence.

### A model may only help with

- extracting typed fields from one user-selected item;
- ranking already-bounded candidate pairs for review;
- classifying whether two short labels may describe the same topic or commitment role;
- turning one exact activity's facts into structured preparation candidates;
- finding a likely travel fact inside bounded reviewed text; and
- rewriting a deterministic explanation into clearer local copy when the factual template is retained.

### A model never receives

- a Calendar or Minder mutation tool;
- an unbounded Calendar, Reminders, task-provider, or commitment search;
- silent access to Mail, messages, location history, contacts, or files;
- authority to resolve a duplicate, source conflict, timezone, or travel deadline;
- authority to select another target by title;
- permission to notify, invite, send, book, cancel, pay, check in, or navigate; or
- permission to retain or reuse content outside the disclosed task.

### Shared contracts

The first implementation change introduces versioned, model-neutral contracts. The local Wave 0 candidate is integrated, cross-reviewed, and its local gates pass. Nino accepted [ADR-0013](../decisions/0013-trusted-day-projection-contract.md) on 2026-08-29 as the shared contract baseline. The central Today selector now reads `trustedProjectionEnabled`, but the default remains false and `MinderApp` supplies no trusted projection, so no new behavior is enabled. (That was the Wave 0 state. Since 2026-08-31 Release builds pass `.calendarTrustMount`, which sets it true.)

```text
SourceSnapshot {
  id, adapterKind, configuredScope, permissionState,
  refreshState, completeness, observedAt, lastSuccessfulObservedAt?,
  retainedEvidencePolicy, issue?, recoveryRoute?, sourceVersion,
  evidenceIDs, contractVersion
}

SourceEvidence {
  id, sourceKind, exactSourceIdentity, occurrenceIdentity?,
  recordKind, fieldEvidence { meaning, boundedValue?, visibility,
  provenance, fingerprint }, observedAt, sourceVersion, contractVersion
}

IntelligenceCandidate {
  id, kind, proposedRelationship?, evidenceIDs, exactTargetIDs,
  deterministicSignals, modelSignals?, hardExclusions,
  confidenceBand, createdAt, expiresAt, contractVersion
}

CommitmentRelationship {
  id, memberEvidenceIDs, relationship,
  preferredPresentation?, scope, evidenceSignature,
  reviewedAt, invalidatedAt?, contractVersion
}

DayView {
  id, name, membership { allConfigured | exactSourceScopeIDs }, isBuiltIn,
  sortOrder, createdAt, updatedAt, contractVersion
}

TrustedProjection {
  id, dayViewID, includedSnapshotIDs, relationshipVersion,
  visibleCommitmentIDs, projectedSourceStatus,
  excludedSourceCount, affectedItemCount, affectedItemCountState,
  privacyFilteredCrossViewConflicts, unresolvedIDs,
  viewCompleteness, safetyCoverage,
  generatedAt, expiresAt
}

ReviewProposal {
  id, candidateID, exactTargets, explanation,
  visibleEffect, scope, hardExclusions,
  assumptions, uncertainty, choices, generatedBy,
  promptVersion?, modelVersion?, state
}

DecisionReceipt {
  proposalID, exactTargets, evidenceSignature, chosenAction,
  ruleScope, reviewedAt, appliedAt?, undoOrRecoveryReceipt?, result
}
```

A `SourceSnapshot` is a versioned interface, not permission to retain a raw calendar, reminder list, document, or provider payload. The privacy section still governs what can exist after projection. A `DayView` has one axis: source membership. Existing person, category, and record-kind filters remain separate presentation state so a saved view cannot accumulate invisible meanings.

`confidenceBand` is an internal routing state, not a percentage or label shown as truth:

- `exact`: deterministic shared identity or an inspected mirror relationship;
- `likely`: strong independent signals; review required;
- `ambiguous`: more than one plausible interpretation; route to a user-facing **Compare records** review and do not imply a match;
- `conflicting`: records disagree on a material fact; never group as a duplicate; and
- `rejected`: a hard exclusion prevents a suggestion.

**What it means:** every lane can build against one contract while keeping model and provider choices replaceable.

### Four safety rules block release

These are executable contracts, not design principles. Every implementation lane must point to the deterministic owner, the failing state, and the receipt that proves its rule before integration.

| Rule | The only allowed implementation path | What blocks or requires review | Required proof before the feature can advance |
| --- | --- | --- | --- |
| **Relationship and presentation** | Deterministic code applies hard exclusions and policy to versioned `SourceEvidence`. A projection may show records together only after exact shared identity or a current reviewed `sameCommitment` receipt. Every member and source remains inspectable. | `likely`, `ambiguous`, `conflicting`, expired, or changed-signature evidence stays separate. It routes to exact-target review and never edits, deletes, completes, reschedules, or silently hides a source record. | The same evidence replays to the same route. A changed material fingerprint invalidates the receipt. Fixtures prove exact, likely, ambiguous, conflict, keep-separate, recurrence, source-loss, and recovery paths. |
| **Travel authority and calculation** | Each boarding, gate, check-in, bag-drop, airport-arrival, departure, route, and allowance value carries its own meaning, source, observation time, and version. Deterministic code works backward from the earliest safe reviewed milestone. `leaveBy` is a Minder-owned projection, never a source fact. | A missing or conflicting required milestone produces a visible fallback, unresolved state, or blocked plan. Departure cannot silently stand in for boarding or airport readiness. A stale departure update alone cannot move `leaveBy` later. | Tests name the selected target milestone, every allowance, source freshness, fallback label, invalidation input, and final calculation. The exact physical-build workflow must show why the time was chosen before an alert is enabled. |
| **Model authority** | A model may only rank bounded candidates or propose a typed `IntelligenceCandidate` or `ReviewProposal`. Deterministic parsing validates exact targets, offered choices, visible effect, scope, evidence signature, hard exclusions, expiry, and retained explanation before display. | A model cannot create a relationship, projection, decision receipt, source record, Day view activation, alert, or mutation command. Missing or invalid fields fail closed. Deterministic policy owns the final route even when the model is unavailable. | Feature-off and provider-outage tests preserve current behavior. Adversarial fixtures prove that prompt text, title similarity, invalid targets, stale candidates, and malformed output cannot cross the contract. |
| **Evidence and release** | Every claim retains its evidence layer: source, build, test, simulator workflow, physical workflow, pilot use, distribution, and public release. A gate advances only from the exact receipt it requires. | Missing evidence means **not proven**. It cannot be replaced by a document assertion, model confidence, successful lower-layer check, or another lane's receipt. | Wave 1 requires deterministic replay. Wave 2 integration reruns the full serial suite. Wave 3 requires the exact archived build, physical workflow, participant observation, and distribution receipt named by its gate. |

The relationship router is deliberately small:

```text
hard exclusion or material conflict  -> keep separate + exact review
exact shared identity                -> may group presentation; retain members
likely or ambiguous match            -> keep separate + exact review
reviewed same commitment             -> may group until evidence changes
reviewed keep separate               -> suppress the unchanged suggestion
missing or stale source              -> mark partial; never imply current truth
```

`RelationshipPolicy` is the sole planned code owner for the route above. It is a pure mapping from versioned evidence, deterministic signals, hard exclusions, and a current reviewed receipt to one exhaustive `RelationshipRoute`. A new or unsupported contract value fails to `unresolved`; it never falls through to grouping. `RelationshipRoute` has no initializer callable outside the policy boundary. `TrustedProjectionBuilder` accepts that route rather than candidate or model signals, and Today receives projected rows rather than raw grouping inputs. This makes the projection and UI unable to construct a second relationship path from titles, times, model output, or presentation state.

The Wave 1 relationship branch cannot integrate until automated tests exercise every `RelationshipRoute`, replay every fixture, prove changed-signature invalidation, and prove that the projection and UI have no second grouping path. A build-time boundary check enumerates every route-construction site and fails when one exists outside the policy owner. The integration review must name the owner file, test receipt, and boundary-check receipt. A missing receipt or another grouping path is a failed gate.

**What it means:** a later provider, model, or UI can change without changing who owns identity, source truth, user authority, or release proof.

## Multi-source reconciliation should model relationships, not erase records

### The product must distinguish seven cases

| Case | Example | Minder behavior |
| --- | --- | --- |
| Exact mirror | A privacy block copied from personal to work by a sync tool. | Show together after deterministic proof or a reviewed mirror rule. Keep both sources inspectable. |
| Same commitment | “Family dentist” and “Dentist — Nino” overlap with matching place or participants. | Offer **Show as one commitment** with the matching facts. Review is required. |
| Related task | “Prepare board deck” supports a board meeting but has its own due and completion state. | Offer **Link task to commitment**. Keep the task and meeting as different record kinds. |
| Related milestones | A flight segment, its Calendar block, boarding, and “Drive to ORD.” | Offer **Link as related**. Preserve every milestone and its time meaning on one readiness view. |
| Material conflict | Two records name the same flight but disagree on departure time or airport. | Offer **Review conflict**. Never choose or merge. |
| Coincidental overlap | A work meeting and a family pickup happen at the same time. | Show both and identify the schedule conflict. Never suggest they are duplicates. |
| Missing or stale source | A Work Day view includes a calendar whose permission was revoked or whose refresh failed. | Mark the Day view **Partial**, name the source, preserve the last reviewed relationship receipt, and do not present stale facts as current. |

### Candidate generation is layered

```text
1. Source and record semantics
   source kind, stable record ID, record kind, field meaning,
   permission, observed time, refresh and completeness state

2. Hard identity
   exact source IDs, known mirror metadata, exact conferencing IDs,
   exact confirmation/flight IDs, provider task IDs, exact recurrence occurrence

3. Deterministic same-commitment blocking
   bounded time overlap, duration, all-day state, timezone,
   normalized place, participants, recurrence shape, source pair,
   compatible record kinds and compatible time meanings

4. Deterministic related-record candidates
   explicit source links, exact selected target, reviewed Trip membership,
   task-to-activity link, milestone role, shared confirmation identity

5. Hard exclusions
   different recurrence occurrences, incompatible status,
   materially different place, impossible duration, canceled vs active,
   two distinct conferencing IDs, multiple plausible targets

6. Optional on-device semantic rank
   short title/location/participant labels only, after redaction

7. Deterministic policy
   exact / likely / ambiguous / conflicting / rejected

8. Human review
   show together / keep separate / link task / link milestone / review conflict
```

No title match can bypass the other layers. A similar title is weak evidence. A different title is not proof of a different commitment.

### The safe user choices are presentation-side

- **Show together today.** One Today card represents several sources. Details list every member and source.
- **Always show these mirror sources together.** Create a rule for the exact source pair and verified mirror shape. Never create a global title rule.
- **Keep separate.** Store the candidate signature so unchanged evidence does not nag again.
- **Link as related.** Keep separate milestones under one commitment or Trip.
- **Link task to commitment.** Preserve the task's source, due/completion state, and separate row.
- **Use this source for the card.** Choose the display title/location while preserving every record and conflict.
- **Hide this source today.** Reuse the current reversible attention boundary and keep the active Day view and temporary hidden-item count visible.
- **Review conflict.** Compare field by field; no winner is inferred.

Illustrative surface — synthetic content:

```text
These may be the same commitment

Shared Family · School pickup · 4:30 PM
Personal      · Pick up at school · 4:30 PM

Why Minder asked: same time and reviewed place
Needs review: the notes differ

[Show together]  [Keep separate]  [Link as related]
Scope: This occurrence
No calendar will be changed.
```

The rule scope must always be visible:

```text
this occurrence
this recurring source event
this exact source pair
this Trip
never: every event with this title
```

### Persistence

Add a Minder-owned relationship layer and saved Day views. Do not modify EventKit or provider records.

```text
CommitmentRelationship {
  id
  memberEvidenceIDs
  relationship: sameCommitment | related | separate | conflict | unresolved
  preferredPresentation?
  scope
  evidenceSignature
  reviewedAt
  invalidatedAt?
  contractVersion
}

DayView {
  id
  name
  membership: allConfigured | exactSourceScopeIDs
  isBuiltIn
  sortOrder
  createdAt
  updatedAt
  contractVersion
}

DayViewActivationRule {
  id
  dayViewID
  kind: shortcut | focus | time | location
  explicitParameters
  enabled
  lastActivatedAt?
  contractVersion
}
```

The activation rule is a separate, user-authored object because it answers a different question from source membership and remains evidence-gated. A person may choose not to create one. People, category, and record-kind filters are not persisted inside either object.

A source change invalidates the prior decision only when it changes a material matching fact. The prior receipt remains inspectable. Recurrence identity stays occurrence-specific unless the person explicitly chooses the series scope.

### Multi-source reconciliation acceptance

The deterministic fixture set must cover:

- a true provider mirror with a private busy copy;
- the same family appointment on personal and shared calendars;
- a work meeting and family obligation that merely overlap;
- a meeting with a related Minder task that retains a separate due/completion state;
- two same-title tasks with different sources, targets, or due semantics kept separate;
- a selected Reminders list denial and refresh failure when the gated adapter is enabled;
- one recurring series with moved and canceled occurrences;
- all-day versus timed records;
- timezone and daylight-saving boundaries;
- matching video-call links with different titles;
- similar titles with different people or locations;
- one flight from Calendar, Trip, and selected confirmation;
- agreeing flight sources and material flight conflicts;
- source removal and reappearance;
- an active Day view whose included source becomes denied, stale, or unsupported and makes the view visibly partial with affected-item count labeled unknown;
- **All sources**, a saved Work view, and a saved Family view with explicit excluded-source and affected-item counts plus one-action recovery;
- a changed record that invalidates a prior decision;
- keep-separate suppression and changed-evidence reappearance; and
- Undo, relaunch, migration, and inaccessible-source recovery.

The release must have no path that deletes, edits, completes, reschedules, or silently hides an imported source record.

**What it means:** Minder turns overlapping records into a reviewed commitment graph and a simple Day view. It does not pretend the source systems became one clean database.

## Travel must model the whole itinerary and work backward from operational milestones

Travel is not a separate product pillar. It is the strictest test of whether the commitment graph preserves relationships and field meaning. A Calendar flight block, hotel stay, Trip segment, boarding deadline, rental pickup, rail departure, ground transfer, packing task, and route may all belong together. None is interchangeable.

### The itinerary is provider-neutral

Minder's travel category cannot be defined by American, United, any other carrier, or even by flights. Provider names and codes are data. Segment kind and milestone meaning are product semantics.

| Segment kind | Facts that remain distinct | Readiness or relationship job |
|---|---|---|
| Flight | check-in, bag drop, airport arrival, security, gate, boarding, departure, arrival, baggage, cancellation | work backward from the earliest required reviewed milestone and connect safely to prior/next segments |
| Lodging | check-in opening, check-in deadline when supplied, stay, check-out, address, phone, reservation, property policy | route to the exact property, prepare arrival, preserve the stay interval, and avoid combining it with a shared-calendar block without evidence |
| Rail | station arrival, platform/gate when supplied, boarding, departure, arrival, connection | keep station readiness and connection allowances separate from scheduled departure |
| Rental car | counter or pickup location, reservation window, pickup, return, fuel/charge, driver requirement | connect arrival to pickup and return to the next segment without inventing operating rules |
| Ground transfer, rideshare, parking | pickup window, meeting point, route, traffic, drop-off, parking, handoff | bridge two exact segments with freshness and fallback |
| Cruise or ferry | terminal, check-in, boarding close, departure, arrival | use the same operational-deadline model without pretending it is a flight |
| Activity, restaurant, meeting | reservation time, opening/closing, meeting start, address, contact, cancellation terms | relate trip commitments to the whole day while preserving ordinary event semantics |

The intake contract supports unknown providers through generic reviewed fields. A provider-specific parser or action is an optimization behind a versioned catalog, never the scope boundary. The frozen corpus must include an unsupported airline, a lodging provider, rail, rental, and ground transfer.

### The current anchor is wrong for flights

The ordinary event rule is reasonable for a dentist appointment: arrive shortly before the event starts. It is unsafe as the only flight rule.

The travel engine needs an explicit activity kind and milestone graph.

```text
scheduled departure
  -> known or reviewed boarding start
  -> gate-ready deadline
  -> security-clear deadline
  -> check-in / bag-drop deadline
  -> terminal / parking / drop-off deadline
  -> airport-arrival target
  -> route ETA + traffic freshness
  -> leave-home time
```

### The travel facts stay separate from the recommendation

```text
FlightReadinessFacts {
  segmentID
  scheduledDeparture
  boardingStartsAt?
  gateClosesAt?
  checkInClosesAt?
  bagDropClosesAt?
  originAirport
  terminal?
  domesticity: domestic | international | unresolved
  bagPlan: carryOnOnly | checked | unresolved
  travelerNeeds: standard | extraTime | unresolved
  sourceEvidence
}

ReadinessProfile {
  scope: thisFlight | thisAirport | personalDefault
  preferredAirportArrivalLead
  parkingOrDropOffAllowance
  terminalTransitAllowance
  securityAllowance?
  personalContingency
  reviewedAt
  evidenceOrAssumptionLabel
}

TravelReadinessPlan {
  targetMilestone
  airportArrivalTarget
  leaveBy
  routeEstimate
  assumptions
  freshness
  blockedReasons
}
```

Known carrier, airport, boarding pass, or official deadline facts may tighten the plan. They cannot loosen a person's reviewed safety preference without confirmation.

### Deadline selection is deterministic

1. Use an explicit reviewed airport-arrival target when the person entered one.
2. Otherwise, derive candidate deadlines from reviewed boarding, gate-close, check-in, bag-drop, and departure facts.
3. Use the earliest safe candidate after applying the relevant reviewed process allowances.
4. If only departure is known, show a clearly labeled fallback based on a reviewed profile or an official general recommendation. Do not label it live or exact.
5. Subtract current route time, parking or drop-off, terminal transfer, and personal contingency to produce `leaveBy`.
6. Recalculate or invalidate when the flight, destination, route, location, or readiness profile changes.

The implementation should express that calculation as named deadlines, not one accumulated “buffer”:

```text
gateReadyBy = reviewed boarding start
              or a visibly labeled departure-based fallback

terminalProcessReadyBy = gateReadyBy
                         - reviewed security allowance
                         - reviewed walk-to-gate allowance

airportCurbArrivalBy = earliest of:
  - explicit airport-arrival preference
  - terminalProcessReadyBy
  - check-in close minus reviewed check-in allowance
  - bag-drop close minus reviewed bag-drop allowance

leaveBy = airportCurbArrivalBy
          - parking or drop-off allowance
          - current route ETA
          - reviewed personal contingency
```

If a flight is delayed, Minder must not move `leaveBy` to a less conservative time from the departure change alone. Boarding, check-in, bag-drop, and gate deadlines may move differently. A revised recommendation requires a reviewed milestone change or a provider contract that supplies the relevant deadline with freshness.

American's current [conditions of carriage](https://www.aa.com/web/i18n/customer-service/support/conditions-of-carriage.html) distinguish check-in, gate-ready, boarding-end, and door-close deadlines. This is one direct example of why a single five-minute event buffer is insufficient. Carrier and airport rules vary; every general, provider-specific, or airport-specific fallback requires current source evidence and an evidence version.

### Safe local fallback and live provider truth are both required paths

The deterministic fallback can work from reviewed facts while a live provider is unavailable:

- use boarding time when the selected source includes it;
- otherwise ask the person to confirm a visible airport-arrival target;
- offer a clearly labeled general fallback when only departure is known;
- calculate the route only after the airport destination is exact;
- show the full milestone chain and assumptions;
- schedule a local leave alert only after the person confirms the current plan; and
- keep the airline or specialist app as the source for live flight truth and expose an exact handoff.

Illustrative surface — no real trip values:

```text
Leave by [calculated time]

Target: arrive at the airport by [reviewed target]
Flight: boarding [reviewed time] · departure [source time]
Includes: route · parking/drop-off · security · walk to gate · contingency
Assumption needing review: [domestic/international, bags, or terminal]

[Review assumptions]  [Calculate again]  [Set local alert]
Source flight unchanged.
```

Live flight, rail, rental, transfer, and lodging status are a **required partner-or-build outcome**. Provider selection, credentials, terms, cost, privacy, and activation remain dependency-gated. TripIt, Flighty, and Wanderlog show the advertised benefit and breadth; their existence is not authority to ingest data, but it prevents the product from treating the outcome as optional. Until activation passes, Minder shows reviewed facts, freshness, fallback, and an exact specialist handoff.

### Travel readiness acceptance

Fixtures and physical tests must cover:

- an unsupported airline with the same provider-neutral fields and no generated provider action;
- a domestic flight with reviewed boarding time and carry-on only;
- a domestic flight with a checked bag;
- an international flight;
- departure-only input with the fallback visibly labeled;
- a boarding-time or departure change after a plan exists;
- a gate-close or check-in deadline earlier than another candidate;
- unknown terminal, unresolved domesticity, and unresolved bag plan;
- parking, curb drop-off, and public-transit handoff;
- one-way timezone and daylight-saving changes;
- location denied, inaccurate, stale, offline, or unavailable;
- route estimate expiry and alert replacement;
- canceled or removed flight;
- a lodging reservation related to a shared-calendar stay block, with check-in, stay, check-out, address, and confirmation kept distinct;
- a lodging change or cancellation that invalidates route and preparation without erasing the original evidence;
- one rail segment with station-arrival and connection meaning distinct from departure;
- one rental-car pickup/return and one ground-transfer or parking handoff;
- an ordered flight, lodging, ground, and return itinerary across time zones;
- offline access to the reviewed itinerary with live status visibly unavailable;
- conflicting Calendar and Trip facts;
- source correction, explicit review, relaunch, and unchanged Calendar; and
- VoiceOver, largest Dynamic Type, increased contrast, and interruption recovery.

No release candidate may calculate a flight leave time solely from `event.start - five minutes`, hard-code supported travel to named carriers, or treat a hotel stay block as one generic event-start deadline.

**What it means:** Minder owns the trustworthy itinerary and readiness model. A specialist may own volatile status. Flights, hotels, and transfers still belong to one understandable mixed day.

## Every AI-related capability has a named place

The following catalog is the complete next-release program. Every row is required until the product and market proof rule removes it. **Required — active** work can implement and integrate now. **Required — dependency-gated** work builds contracts, fixtures, interaction, fallback, and local seams now while live activation waits for the named authority. **Required — partner or build** means the user outcome must ship, while research decides who owns the volatile runtime.

| ID | Capability | Release track | Implementation path and boundary |
| --- | --- | --- | --- |
| TD-01 | Trust contract | Required — active | Add versioned source snapshot, evidence, source-only Day view, relationship, projection, proposal, action, and receipt types. No raw-source log or canonical copied record. |
| TD-02 | Cross-source relationship engine | Required — active | Deterministic identity, record/field semantics, blocking, exclusions, and confidence bands across imported and Minder-owned records. |
| TD-03 | Commitment review | Required — active | Compare sources; show together, link task/milestone, keep separate, or review conflict; exact scope and Undo. |
| TD-04 | Reviewed commitment graph | Required — active | Persist Minder-owned relationships and invalidation signatures. Never merge or alter EventKit/provider records. |
| TD-05 | Local correction memory | Required — active | Remember exact reviewed scope. Do not infer a title-wide or household-wide rule. |
| TD-06 | Overlap and schedule-conflict insight | Required — active | Distinguish the same commitment, a related record, and a true overlap. Route to exact compared records. |
| TD-07 | Provider-neutral travel classification | Required — active | Support flight, lodging, rail, rental, ground transfer, parking, cruise/ferry, activity, restaurant, meeting, and note. Deterministic types first; bounded proposal for ambiguous selected text; visible unresolved state. |
| TD-08 | Operational travel milestone model | Required — active | Keep flight, lodging, rail, rental, ground, connection, check-in/out, pickup/return, boarding, departure, arrival, and evidence meanings separate. |
| TD-09 | Readiness profile and plan | Required — active | Reviewed assumptions; deterministic milestone arithmetic; editable per-segment, per-trip, place, and personal scope. |
| TD-10 | Leave-time calculation and alert | Required — active | MapKit route to a reviewed target; freshness, recalculation, local alert confirmation, cancellation, and ordinary/travel-specific semantics. |
| TD-11 | Travel relationship and conflict review | Required — active | Compare Calendar, Trip, selected intake, and live-provider facts across flight, lodging, and ground segments. Agreeing sources add provenance; conflicts never auto-resolve. |
| TD-12 | Real selected-item on-device analysis | Required — active | Replace the reachable synthetic-only input with selected local content. Typed output, versioned prompt, no persistence before review. |
| TD-13 | On-device availability and fallback | Required — active | Support eligible, model-not-ready, unsupported device/region, context limit, safety refusal, timeout, and cancellation. Manual/deterministic path remains complete. |
| TD-14 | Activity-scoped Ask Minder | Required — active | Use the exact selected activity, task, Trip segment, review, or visible day for structured proposal/help. Never use it as broad retrieval or free-running chat; TD-59 owns exact scoped retrieval. |
| TD-15 | Proactive exception notices | Required — active | Add only routable destination, source-conflict, schedule-travel-conflict, preparation, and leave-time-ready signals after their repair routes pass. |
| TD-16 | Explanation and provenance UI | Required — active | Show matched facts, conflicting facts, assumptions, source labels, model/parser version class, freshness, and effect preview. |
| TD-17 | Review, defer, dismiss, restore, and Undo | Required — active | One shared interaction contract across reconciliation, travel, Ask Minder, notices, and provider actions. |
| TD-18 | Local evaluation harness | Required — active | Versioned synthetic fixtures, frozen expected decisions, prompt/rule regression, latency/memory checks, and failure corpus. |
| TD-19 | Privacy and data lifecycle | Required — active locally; dependency-gated remotely | Local raw input disposal, bounded receipts, reset/export behavior. Any remote retention needs the lifecycle ADR. |
| TD-20 | Accessibility and localization | Required — active | Dynamic Type, VoiceOver, focus, plain copy, locale calendars, timezones, 12/24-hour time, right-to-left layout, and model-language availability. |
| TD-21 | Product research and comparable testing | Required — active | Desk scan, hands-on task comparison, interviews, diary pilot, outcome review, pricing, and removal falsifiers run beside development. |
| TD-22 | Business and entitlement | Required — active | Implement local/on-device eligibility, hosted/live-data allowance, paid-package experiments, cost caps, trial measurement, and the rule that core safety cannot require payment. |
| TD-23 | Same-person personal sync | Required — dependency-gated | Keep [ADR-0011](../decisions/0011-separate-personal-sync-from-household-collaboration.md) separate. Build schemas, conflict corpus, migration, offline, account-change, restore, and local fallback before live sync. |
| TD-24 | Household collaboration and approval | Required — dependency-gated | Use explicit shared projections and the [shared approval contract](shared-approval-contract.md) for commitments, chores, errands, shopping, packing, and meal-preparation work. Preserve list membership, assignee, recurrence, due/do meaning, completion authority, permissions, audit, revocation, and deletion. AI may draft; authenticated people approve or complete only within their exact role. |
| TD-25 | Direct email forwarding | Required — dependency-gated | Build contract, sender verification, duplicate/replay behavior, correction, delivery receipts, abuse controls, retention, deletion, and transport fixtures now. Runtime waits for lifecycle and provider authority. |
| TD-26 | Scoped mailbox connection | Required path decision now; activation dependency-gated | Build the competing provider-neutral contract and consent/revocation fixtures beside forwarding. Source-demand, permission, reliability, privacy, and correction evidence select one or both live paths. |
| TD-27 | Hosted AI fallback | Required — dependency-gated | Build provider-neutral fixtures, typed adapter, consent receipt, allowance, failure states, and manual fallback. A call requires local insufficiency, accepted provider/data authority, and per-item consent. |
| TD-28 | Signed automation ingress | Required — dependency-gated | Local App Intents live in TD-37. Build inbound command, identity, lifecycle, replay, rate, audit, and exact-target token contracts before remote activation. |
| TD-29 | Assistant notifications | Required — dependency-gated | Build candidate, privacy-filtered payload, opt-in, quiet-hour, expiry, cancellation, usefulness, and recovery paths before delivery. |
| TD-30 | External actions | Required — dependency-gated per operation | Exact handoff is the safe baseline. Design send, edit, reschedule, complete, cancel, payment, check-in, unlock, and Calendar/task writes as separate reviewed actions with provider receipts and recovery. |
| TD-31 | Live travel provider or specialist handoff | Required — partner or build | Evaluate provider coverage across flight, lodging, rail, rental, and ground facts. Implement a versioned adapter or exact specialist handoff; do not recreate a live network without evidence. |
| TD-32 | Support, diagnostics, and incident handling | Required — active locally; dependency-gated remotely | Content-free local reason codes and exportable debug receipt. Remote logging or incident access requires lifecycle authority and App Privacy review. |
| TD-33 | Trusted Today projection | Required — active | Deterministically project the active Day view, per-source state, view completeness, safety coverage, commitments, tasks and shared-list work, preparation gaps, conflicts, full-itinerary travel readiness, and at most two novel exceptions into Today. Preserve each item's source, list, assignee, recurrence, completion authority, and privacy. No second model-written timeline. |
| TD-34 | Activity and task draft/correction | Required — active | Converge type, paste, device dictation, Share input, Vision text, forwarded/connected intake, and selected text on one typed editable proposal. Preserve whether work is a personal task, shared chore, errand, shopping item, packing item, or meal-preparation commitment; never silently assign or complete it. Save only after review. |
| TD-35 | Preparation-routine suggestion | Required — active | For one selected activity or Trip segment, compare only Minder-owned routines and reviewed facts. Show why, choose scope, and apply through review and Undo. |
| TD-36 | Task linkage and readiness | Required — active | Propose related tasks, shared-list work, or missing preparation for one exact commitment or Trip segment. Preserve source, list, assignee, recurrence, and completion authority; completion or scheduling uses TD-30 review. |
| TD-37 | App Intents and system discovery | Required — active seam | Add exact commands for Today, named Day view, Add-to-Minder draft, next review, and one leave plan. Siri, Spotlight, Shortcuts, widgets, controls, Watch, or CarPlay-compatible surfaces use the same command; no review bypass. |
| TD-38 | Live current-action surface | Required — dependency-gated | Implement one opted-in ActivityKit surface for a reviewed current action or leave plan with bounded display data, freshness, expiry, and a deep link. Removal requires comparative and diary proof. |
| TD-39 | Weather-aware preparation | Required — dependency-gated | Implement and evaluate sourced preparation or buffer proposals at an exact place and time. Weather cannot supply operational travel status or silently change a milestone. |
| TD-40 | Multi-source adapter and refresh ledger | Required — active | Define a read-only adapter that returns configured scope, stable source identity, observed time, permission, refresh, per-source completeness, and bounded evidence. It exposes no source mutation method. |
| TD-41 | Partial-source trust engine | Required — active | Derive per-source refresh state, active-view completeness, and cross-view safety coverage. Never reuse stale data without a visible label and policy. |
| TD-42 | Device Reminders reader | Required — dependency-gated | Build selected EventKit reminder lists behind their separate full-access permission. Minder's adapter remains read-only, imported reminders stay immutable, and denial/permission-loss behavior must pass before activation. |
| TD-43 | External task and meeting adapters | Required — dependency-gated; provider order evidence-led | Freeze provider-neutral snapshots, action contracts, and synthetic fixtures now. Source-demand research and OAuth/data lifecycle evidence choose provider order; do not create divergent private schemas. |
| TD-44 | Day views | Required — active | Add **All sources** and saved selections of exact source scopes. Keep person, category, and record-kind filters separate. Show active view, excluded-source and affected-item counts, manual order, and one-action return to All. |
| TD-45 | Source status and recovery experience | Required — active | Add compact current, refreshing, partial-view, and limited-conflict-check states plus the **Sources** screen with configured scope, authority, last successful refresh, failure reason, and exact recovery. |
| TD-46 | Explicit Day-view automation | Required — dependency-gated | Let a person-authored App Intent, Shortcut, Focus, time, or location rule select a named Day view. Show why it changed and offer one-action return. A model never changes the active view. |
| TD-47 | Full-itinerary Trip graph | Required — active | Persist ordered provider-neutral flight, lodging, rail, rental, ground, parking, cruise/ferry, activity, restaurant, meeting, and note segments with timezone-safe ordering, exact update comparison, and offline fallback. |
| TD-48 | Lodging and ground readiness | Required — active | Preserve check-in, stay, check-out, address, phone, pickup, return, transfer, parking, route, and preparation meanings; relate them to Calendar without flattening or title matching. Consume TD-62's reviewed transport mode, route authority, mobility/vehicle constraints, freshness, and unsupported/manual fallback instead of assuming driving. |
| TD-49 | Travel intake and action catalog | Required — active locally; dependency-gated providers | Replace carrier-specific scope with generic reviewed fields and a fail-closed versioned provider capability catalog. Exact input-supplied links win; generated provider actions require current evidence. |
| TD-50 | Task and shared-list semantics, capacity, and risk | Required — active | Preserve task/list kind, list identity and purpose, membership, due, do time, deadline, estimate, priority, dependency, project/context, assignee, recurrence, and completion authority across personal tasks, chores, errands, shopping, packing, and meal preparation. Derive visible load and at-risk states from exact commitments, available windows, travel/preparation time, boundaries, and explicit unknowns. Recipe discovery, ordering, delivery, and automatic assignment remain separate reviewed mechanisms. |
| TD-51 | Reviewed time placement | Required — active locally; dependency-gated source actions | Propose, lock, move, split, skip, restore, and Undo Minder-owned work blocks. Keep the source task, due date, calendar event, focus hold, and plan distinct. Any source write uses TD-30. |
| TD-52 | Flexible routines, focus, and buffers | Required — active | Model recurring routines, focus windows, breaks, preparation buffers, and personal boundaries with frequency, duration, allowed window, minimum useful duration, priority, skip behavior, and exact scope. Never fabricate completion or hide a fixed conflict. |
| TD-53 | Bounded look-ahead | Required — active | Reuse the trusted graph for tomorrow, week, and trip preparation. Carry source snapshot, time zone, generation time, expiry, unknowns, and review; keep Today as the root and add no second model-written timeline. |
| TD-54 | Privacy-safe availability and scheduling | Required — dependency-gated per operation | Derive busy/free or offered slots from explicit source scope, range, time zone, boundaries, buffers, privacy, and source health. Preserve openings, polls, proposals, invitations, RSVP, expiry, and exact provider actions without interpreting a missing source as free. |
| TD-55 | Complete commitment lifecycle and material | Required — active locally; dependency-gated provider actions | Preserve all-day/time-zone, recurrence occurrence/series, organizer/invitee role, RSVP, free/busy, cancellation, working-location/OOO, location, conference, notes, attachments, and source links as typed facts with minimum-content handling. |
| TD-56 | Reviewed outcome follow-up | Required — active locally; dependency-gated remote input and actions | From explicitly selected notes, transcript, document, selected message/thread/call note, or source summary, propose decisions, tasks, owners, dates, and related commitments with field evidence. Consume TD-63's exact selected-content envelope. No passive recording, broad conversation access, assignment, or action before authorized review. |
| TD-57 | Focus execution and transitions | Required — active locally | Bind focus to an exact reviewed task or Minder-owned work block. Model reviewed breakdown, start/pause/resume/switch/complete/stop, break/transition cues, and actual time separately from estimate and completion. Every actual-time observation is timer or manual, editable/clearable, and correction-auditable. No passive tracking, streaks, fabricated completion, source mutation, or hidden priority change. |
| TD-58 | Reflection and reviewed carry-forward | Required — active locally | Compare plan versus actual as completed, missed, skipped, moved, or unknown with exact plan/source snapshot/freshness/evidence. Changed, unavailable, or incomplete external state becomes visible unknown or review, never inferred source completion. Support explicit check-in, daily shutdown, bounded weekly review, evidenced learning suggestion, and reviewed carry-forward. No mood/health inference, surveillance, productivity score, hidden priority change, or automatic deadline/action. |
| TD-59 | Provenance-safe scoped retrieval | Required — active locally | Deterministic retrieval over the chosen trusted scope first; bounded semantic assistance only over authorized indexed fields. Every result carries kind, source, scope, freshness, evidence, and exact-record route. Source deletion, permission revocation, scope exclusion, retention deletion, and reset fail-close deterministic/semantic indexes, caches, snippets, counts, and routes. No-result differs from incomplete/unavailable/excluded; private/excluded details never leak through text or counts. |
| TD-60 | Controlled preference memory | Required — active locally | Typed planning preferences distinguish explicit setting, one-off override, reviewed learned suggestion, and source fact. Include hours, boundaries, buffers, durations, reviewed transport mode, airport/route allowances, mobility/accessibility and vehicle constraints, parking/terminal-transfer assumptions, routine windows, notices, language, and time zone. Show why/scope/effect/history and deterministic precedence: exact current source facts never yield; valid exact-scope overrides win only to expiry; then the most-specific setting; suggestions have no effect until accepted. Edit, forget, reset, export, and invalidate on changed evidence/account/time zone. No silent learning, broad generalization, sensitive inference, or sync/share without separate authority. |
| TD-61 | Offline Trusted Day continuity | Required — active locally | Persist one versioned, privacy-filtered checkpoint for Today, Day views, source state, relationships, Trip, tasks, capacity, retrieval, review inbox, and current action. Preserve per-source age, expiry, coverage, and permission state; distinguish offline from expired; permit only explicit local review-safe work; queue idempotent inspectable intent; invalidate every affected deterministic, semantic, and system projection; reconcile exact changes/conflicts on reconnect. No expired evidence creates new authority. |
| TD-62 | Transport-mode and route authority | Required — active locally; dependency-gated live routing | Bind readiness to a reviewed mode and exact route context across drive, transit, walk, cycle, ride service, parking, rental pickup, terminal transfer, and manual fallback. Preserve origin, destination, mobility/accessibility and vehicle constraints, route source, observation time, freshness, expiry, correction, and unsupported/no-route state. Never infer or silently switch mode. A flight leave plan works backward from airport-arrival and boarding/check-in/security milestones, not departure alone. |
| TD-63 | Selected communication intake | Required — active locally; dependency-gated source links | Represent a person-selected message, thread excerpt, or call note as an exact minimum-content envelope with source app/account or conversation pointer, selected-content boundary, one-time consent, dedupe, retention/deletion, and safe link-back. A different item requires a new selection. No ambient inbox, conversation, call, or history access. |

### Wave 21 — execution, reflection, retrieval, and preference control

Wave 21 is four feature-off, value-only implementation lanes. Each lane has exclusive source/test ownership, an independent P0/P1 review, two focused serial runs with unique xcresults, an unsigned Release build, and then exact-head combined/full serial gates after integration. No lane adds a provider, UI mount, mutation, passive capture, or hidden inference.

| Owner | Worktree / branch | Exclusive paths | Dependency and result |
| --- | --- | --- | --- |
| TD-57 focus execution | `.worktrees/minder-trusted-day-wave21-focus`; `codex/minder-trusted-day-wave21-focus` | `DayExecution/Focus/**`; `TrustedDayFocusExecutionTests.swift` | After reviewed TD-51/52 and TD-17/20/37/38; exact focus/transition/actual-time observations, including timer/manual provenance and corrections. |
| TD-58 reflection | `.worktrees/minder-trusted-day-wave21-reflection`; `codex/minder-trusted-day-wave21-reflection` | `DayReflection/**`; `TrustedDayReflectionTests.swift` | After TD-50/51/57 and TD-17/19/23; source-reconciled plan/actual, explicit check-in, and review-only carry-forward values. |
| TD-59 trusted retrieval | `.worktrees/minder-trusted-day-wave21-retrieval`; `codex/minder-trusted-day-wave21-retrieval` | `TrustedRetrieval/**`; `TrustedDayRetrievalTests.swift` | TD-40/41/42/43/47/55 and TD-20; may start concurrently with TD-60 from accepted baseline; scope-revocation/deletion invalidation is local to this owner. |
| TD-60 preference memory | `.worktrees/minder-trusted-day-wave21-preferences`; `codex/minder-trusted-day-wave21-preferences` | `PreferenceMemory/**`; `TrustedDayPreferenceMemoryTests.swift` | TD-05/09/17/19/23/41/50/52; may start concurrently with TD-59 from accepted baseline; typed precedence and expiry are local to this owner. |

### Wave 22 — offline continuity, mobility context, and literal communications

Wave 22 begins from the accepted FP-0 through FP-42 / TD-01 through TD-63 contract. Its three feature-off contracts have disjoint ownership and can proceed concurrently. Runtime composition waits for the named upstream authorities; contract, fixtures, failure behavior, tests, and local fallback do not.

| Owner | Worktree / branch | Exclusive paths | Dependency and result |
| --- | --- | --- | --- |
| TD-61 offline continuity | `.worktrees/minder-trusted-day-wave22-offline`; `codex/minder-trusted-day-wave22-offline` | `OfflineContinuity/**`; `TrustedDayOfflineContinuityTests.swift` | Consume accepted TD-23/40/41/44/45/47/50/54/59 value contracts. Start the sealed checkpoint/invalidation/reconciliation contract now; integrate only after any consumed authority pair is independently accepted. |
| TD-62 transport and route authority | `.worktrees/minder-trusted-day-wave22-transport`; `codex/minder-trusted-day-wave22-transport` | `TransportReadiness/**`; `TrustedDayTransportReadinessTests.swift` | Consume TD-09/10/31/48 and TD-60 preference values. Start provider-neutral modes, constraints, route evidence, milestone arithmetic, stale/no-route behavior, and manual fallback now; live MapKit/provider work stays behind its separate gate. |
| TD-63 selected communication intake | `.worktrees/minder-trusted-day-wave22-selected-communications`; `codex/minder-trusted-day-wave22-selected-communications` | `SelectedCommunications/**`; `TrustedDaySelectedCommunicationTests.swift` | Consume TD-12/13/14/17/19/25/26/34/55/56 envelopes. Start exact selection, source pointer, consent, dedupe, retention/deletion, and link-back values now; no provider, mailbox, message-history, or recording access. |

### Rejected implementation modes have required safer replacements

| Rejected mode | Why it fails Minder's intent | Required program behavior |
|---|---|---|
| Autonomous calendar optimization or task rescheduling | It changes retained source systems without exact authority. | Reviewed plan and exact per-operation source action with provider result and recovery. |
| General whole-life chat or a second AI-written day | It broadens context and duplicates Today. | Natural-language help bound to an exact item, Trip, review, or visible Day view. |
| One canonical copied record | It hides authority, field meaning, and partial refresh. | Source snapshots, evidence, relationships, and a trusted projection. |
| Blanket Calendar, task, reminder, travel, or provider writeback | Different operations have different permissions and recovery. | Operation-specific review for create, edit, complete, reschedule, cancel, send, check in, pay, or delete. |
| Model-selected view or silent scope change | It can hide a real obligation. | Person-authored Day-view automation with visible reason and one-action return. |
| Replacement family calendar | People already have work, personal, family, and school systems they cannot abandon. | Explicit shared Minder projection that coexists with retained sources. |
| Silent mailbox, message, file, or location-history analysis | It exceeds the minimum data needed for a selected job. | Explicit Share, forwarding, scoped connection, one-shot route context, consent, retention, deletion, and disconnect. |
| Title-based global learning or automatic duplicate deletion | A false rule can hide unrelated records. | Exact reviewed relationship scope, evidence signature, invalidation, and Undo. |
| Model-generated live travel facts | A model is not an operational data source. | Reviewed local facts plus versioned live-data provider or specialist handoff. |
| Automatic routine application, task completion, or another person's approval | These are consequential mutations with distinct authority. | Exact proposal, authorized human decision, result receipt, and recovery. |
| Claiming unavailable capability on an older device | On-device model and system surfaces vary by device and operating system. | Complete deterministic/manual fallback and honest capability status. |
| Public “AI-powered” copy before acceptance | Source, build, install, use, and acceptance are different evidence layers. | Claim only exact released behavior with device and human evidence. |

**What it means:** every user job has an implementation path now. Safety gates constrain authority and activation; they do not create a deferred product backlog.

## Parallel development starts with one frozen contract

Parallel work is safe only after the shared contract and fixtures merge. Each implementation lane uses its own branch and linked worktree. One lane owns each cross-cutting file.

```text
TD contract v1 + fixture schema
├── Source adapters and refresh ───────┐
├── Commitment relationships ──────────┤
├── Day views and source status ───────┤
├── Full itinerary and readiness ──────┤
├── On-device proposal adapter ────────┤
├── Everyday planning intelligence ────┼─> Review shell -> Today integration -> release gate
├── Capacity, time placement, horizon ─┤
├── Availability and commitment life ─┤
├── System surfaces ───────────────────┤
├── Evaluation harness ────────────────┤
├── Proactive insights ────────────────┤
├── Market and pilot research ─────────┤
├── Personal sync ─────────────────────┤
├── Household sharing and approval ────┤
├── Email, mailbox, hosted AI ─────────┤
├── Live data and provider actions ────┤
└── Business, support, and operations ─┘   live activation remains independently gated
```

### Lane ownership

Most suggested feature directories do not exist yet. A lane creates only its owned paths after the shared contract baseline is accepted locally.

| Lane | Owns | May edit | Must not edit | Independent exit |
| --- | --- | --- | --- | --- |
| 0. Contract and integration | `IntelligenceContracts/*`, `TrustedProjection/*`, shared fixture schema, feature flags, additive store migration, `Minder.xcodeproj`, and entitlement changes | Shared types, build settings, and final projector composition in one integration branch | Feature-engine internals and `ContentView.swift` | Base exit: contract v1 compiles, old stores migrate, and flags preserve old behavior. Integration exit: frozen snapshots, graph, and Day view produce the expected projection. |
| 1. Commitment relationships | `CommitmentIntelligence/*`, replacement seam for `TodayTravelDuplicateResolver`, relationship tests | Frozen `SourceEvidence` only through the adapter contract | `CalendarService.swift`, source refresh, travel, model, cloud, central UI | Exact/same/related/separate/ambiguous/conflict fixtures route deterministically with no source mutation. |
| 2. Itinerary and travel readiness | `TravelIntelligence/*`, provider-neutral Trip segments, `TravelService.swift`, `TravelGuidanceView.swift`, travel tests | Trip adapters and leave-alert interface | Calendar matcher, live provider implementation, model adapter, central UI | Flight, lodging, rail, rental, ground, and connection fixtures preserve distinct milestones; MapKit uses a reviewed target; ordinary activities retain ordinary behavior. |
| 3. On-device understanding | Existing `OnDeviceAssistant*` files or `Assistant/OnDevice/*`, prompt manifests, model tests | Proposal mapper and availability UI adapter | Identity, save, relationship, travel arithmetic | Real bounded input produces typed proposals; all unavailable and invalid-output paths pass. |
| 4. Review experience | `IntelligenceReview/*`, shared review presentation, final `ContentView.swift` wiring, dedicated UI tests | Central navigation only in this lane | Domain engines and project settings | Every proposal exposes evidence, exact effect, scope, correction, defer/dismiss, Undo, and focus return. |
| 5. Proactive insights | `IntelligenceNotices/*`, evolution of local suggestion rules | Notice views and settings | Candidate engines and central navigation | Only current, novel, routable signals appear; dismiss/restore/changed-evidence behavior passes. |
| 6. Evaluation and quality | `IntelligenceEvaluation/*`, test fixtures, benchmark runner, evidence templates | Test targets and content-free metrics | Production decisions except testability seams | Frozen corpus runs deterministically; prompt/rule/model-version deltas are visible. |
| 7. Personal sync | Personal-sync models, migration/conflict engine, offline queue, account-change and restore tests | Local sync adapter through versioned store interfaces | Household membership, provider credentials, central UI, source records | Feature-off same-person sync survives conflict, offline, migration, removal, and restore fixtures; live CloudKit/account activation remains separately gated. |
| 8. Household sharing and approval | Shared projection, membership, permission, proposal, approval, audit, revoke, and deletion modules | Authenticated service adapter through frozen contracts | Personal sync store, Calendar permission, AI approval, central UI | Deny-first and two-person synthetic contract tests pass; no local simulation claims a working shared service. |
| 9. Market and pilot | This plan's research protocol and durable evidence receipts | `docs/evidence/research/*` after observations | Product code | Comparable task receipts, interviews, diary evidence, and decision memo distinguish observed outcomes from claims. |
| 10. Everyday planning | `PlanningIntelligence/*`, activity/task/shared-list draft mapping, routine candidate engine, planning tests | Existing activity, task, household-role, and routine adapters only through reviewed interfaces | Calendar matcher, travel arithmetic, Today UI, model implementation | Type/paste/dictation/Share fixtures converge on one proposal; personal tasks, chores, errands, shopping, packing, meal preparation, and routines stay exact-source, exact-list, exact-assignee, editable, and reversible. |
| 11. System surfaces | `MinderIntents/*`, new intent tests, and ActivityKit-specific files under `MinderWidget/*` | Widget projection and deep-link adapters through versioned contracts | Domain engines, `ContentView.swift`, `Minder.xcodeproj`, entitlements, source Calendar, cloud runtime | Read/open and draft intents preserve review; the evidence-gated Live Activity carries bounded current data and expires safely. |
| 12. Source adapters and refresh | `SourceAdapters/*`, `SourceRefresh/*`, source snapshot tests, and the narrow EventKit mapping seam in `CalendarService.swift` | Selected Calendar, Minder, Trip, and gated Reminders readers through the frozen contract | Relationships, Today UI, `Minder.xcodeproj`, entitlements, source writes | Every source reports exact scope, identity, freshness, completeness, denial, failure, and removal; no adapter exposes mutation. |
| 13. Day views and source experience | `DayViews/*`, `SourceTrustUI/*`, `TodayQuickFilterBar.swift`, `TodayFilterChip.swift`, dedicated tests | Existing source filtering through the frozen view contract; existing person/category filters remain separate | `ContentView.swift`, domain engines, source adapters, project settings | All sources plus saved source-only views preserve explicit scope, excluded counts, partial status, source inspection, and one-action recovery. |
| 14. Email, mailbox, hosted AI, and automation ingress | Provider-neutral ingress schemas, forwarding receiver contract, mailbox adapter contract, hosted-model adapter, signed-command validation, and fixtures | Isolated local/server modules with no credentials | Provider choice, deployment, production endpoint, central UI, source mutation | Consent, identity, dedupe, replay, retention, revoke, allowance, outage, and exact-target fixtures pass with network/runtime disabled. |
| 15. Live travel and provider actions | Live-status adapter, specialist-handoff catalog, provider-action contracts, result receipts, replay and recovery tests | Versioned provider interfaces and the fail-closed travel catalog | Deterministic itinerary arithmetic, central UI, credentials, production calls | Flight/lodging/rail/rental/ground fixtures distinguish current, stale, unavailable, rejected, uncertain, and recovered results; no model or guessed link can act. |
| 16. Business, entitlement, support, and operations | Entitlement models, allowance/cost instrumentation, package experiments, content-free diagnostics, export/reset, circuit-breaker and incident contracts | Shared capability status through contract v1; project changes mediated by lane 0 | Pricing claims, production telemetry, remote content, provider credentials | Expiry and outage never remove safety or make the day look complete; local support receipt and cost-accounting fixtures pass. |
| 17. Capacity and planning horizon | `DayPlanning/*`, task-semantics adapter, capacity/risk engine, Minder-owned time-placement plan, look-ahead projector, planning fixtures and tests | Frozen commitment/task/Trip snapshots and reviewed routine interfaces | Source-provider writes, relationship engine, central Today UI, model implementation | Due/do/deadline and fixed/flexible meanings remain distinct; overload and at-risk results expose exact evidence and unknowns; proposed blocks are reversible and look-ahead reuses the trusted graph. |
| 18. Availability, lifecycle, and follow-up | `CommitmentCoordination/*`, `CommitmentFollowUp/*`, availability/privacy policy, invitation and proposal models, supporting-material adapter, selected-outcome proposal tests | Frozen source snapshots, selected-input contract, review contract, and TD-30 action interface | Calendar/provider mutation, passive recording, mailbox access, central Today UI | Partial sources never become free time; lifecycle and material remain occurrence-specific; selected follow-up is typed, evidenced, reviewable, and content-minimized. |

Only lane 4 edits `ContentView.swift`. Only lane 0 changes shared enums, the Xcode project, or entitlements after contract v1. Any proposed contract change gets a version bump, migration note, and fixture update before another lane consumes it.

### Primary capability ownership

Every catalog item has one primary lane. A secondary consumer uses the frozen contract and does not take ownership of the capability.

| Lane | Primary capability IDs |
| --- | --- |
| 0. Contract and integration | TD-01, TD-19, TD-33 |
| 1. Commitment relationships | TD-02 through TD-06 |
| 2. Itinerary and travel readiness | TD-07 through TD-11, TD-47, TD-48 |
| 3. On-device understanding | TD-12 through TD-14 |
| 4. Review experience | TD-16, TD-17 |
| 5. Proactive insights | TD-15, TD-29 |
| 6. Evaluation and quality | TD-18, TD-20 |
| 7. Personal sync | TD-23 |
| 8. Household sharing and approval | TD-24 |
| 9. Market and pilot | TD-21 |
| 10. Everyday planning | TD-34 through TD-36 |
| 11. System surfaces | TD-37 through TD-39 |
| 12. Source adapters and refresh | TD-40 through TD-43 |
| 13. Day views and source experience | TD-44 through TD-46 |
| 14. Email, mailbox, hosted AI, and automation ingress | TD-25 through TD-28 |
| 15. Live travel and provider actions | TD-30, TD-31, TD-49 |
| 16. Business, entitlement, support, and operations | TD-22, TD-32 |
| 17. Capacity and planning horizon | TD-50 through TD-53 |
| 18. Availability, lifecycle, and follow-up | TD-54 through TD-56 |
| 19. Execution, reflection, retrieval, and preference memory | TD-57 through TD-60 |
| 20. Offline Trusted Day continuity | TD-61 |
| 21. Transport-mode and route authority | TD-62 |
| 22. Selected communication intake | TD-63 |

### Branch and merge order

1. Keep the frozen FP-0 through FP-42 / TD-01 through TD-63 contract and disabled capability values as the integration baseline.
2. Complete and independently review Wave 20 TD-50 through TD-56 in dependency order: TD-50 before TD-51/53, TD-52 before TD-53, and TD-55 before TD-54/56. Preserve each exact-head integration receipt.
3. Branch the four Wave 21 owners from the accepted baseline. TD-59 and TD-60 start concurrently; TD-57 starts after reviewed TD-51/52; TD-58 starts after accepted TD-57. Their named folders and focused tests remain disjoint.
4. Integrate TD-57, then TD-58, and independently integrate TD-59 and TD-60. After every accepted integration run its combined focused serial suite, full serial suite, and unsigned Release build.
5. Branch TD-61, TD-62, and TD-63 concurrently from the accepted expanded contract. Their value contracts and fixtures proceed immediately. Integrate each only after its consumed upstream authority is accepted, then run its combined, full, and unsigned Release gates.
6. Continue runtime composition only from accepted immutable authority pairs. Keep every runtime capability false until its separate provider, privacy, physical, accessibility, and human-acceptance gates pass.
7. Independently run hands-on comparables, accessibility, interviews, diary pilot, pricing/support, and release gates. Preserve every blocked, failed, and adverse receipt.

### Contract-change protocol

Every lane receives:

- contract version and commit;
- owned paths;
- allowed dependency seams;
- fixture subset;
- required focused and full tests;
- evidence layer it may claim; and
- stop conditions.

An engine may return `unsupported`, `unresolved`, `ambiguous`, or `unavailable`. It may not broaden access or invent a fallback to satisfy its UI.

**What it means:** the engines can be built concurrently without parallel branches rewriting the same source of truth.

## Implementation slices deliver useful behavior early

### Slice 0 — freeze truth before building intelligence

Deliver:

- contract v1 and additive persistence schema;
- feature flags defaulting off;
- source-evidence and decision-receipt redaction rules;
- frozen source-snapshot, relationship, Day-view, partial-source, planning, and travel fixture corpus;
- a content-free debug receipt;
- migration, reset, and rollback tests; and
- an architecture decision accepting or revising this plan.

Exit when the existing product behaves identically with every flag off and a previous store opens without loss.

### Slice 1 — make many sources safe to see as one day

Deliver:

- read-only source snapshots and per-source refresh/completeness status for configured Calendar, Minder, Trip, and selected-intake evidence;
- **All sources** plus saved Work and Family Day-view fixtures over exact source scope only;
- persistent active-view name, excluded-source and affected-item counts, and one-action return to All;
- exact mirror plus same/related-task/related-milestone/separate/conflict candidate generation;
- field-by-field review, source stack, and preferred presentation;
- per-source refreshing, current, stale, denied, failed, removed, and unsupported states; separate active-view completeness and cross-view safety coverage; and exact recovery;
- local relationship and Day-view persistence, invalidation, restore, and Undo; and
- a Today card that never hides a material conflict or makes a partial view look complete.

Start with deterministic exact and high-signal cases. Add on-device semantic ranking only after the deterministic set passes and only for review routing.

The Device Reminders adapter is a required, dependency-gated source path. Its contract, selected-list scope, read-only boundary, denial behavior, fixtures, and product presentation proceed in parallel behind a feature flag. Live activation waits for permission-comprehension, usefulness, and physical permission-loss evidence; a proof-backed removal decision is required if those gates cannot be met.

Exit when Nino can switch between All, Work, and Family views; understand their scope and health; resolve his actual overlapping examples; inspect every contributing source; and recover from one unavailable source without changing a source record.

### Slice 2 — make the whole trip understandable and ready

Deliver:

- provider-neutral flight, lodging, rail, rental-car, ground-transfer, parking, cruise/ferry, activity, restaurant, and meeting segment types;
- one Trip graph that preserves booking identity, source, status, local time zone, sequence, connection, check-in/check-out, pickup/drop-off, cancellation, and change evidence;
- reviewed travel facts and readiness profiles for people, bags, documents, security, check-in, parking, transfers, lodging arrival, and onward connections;
- departure-only fallback with a visible assumption;
- airport-arrival, station-arrival, pickup, check-in, check-out, and connection targets with deterministic leave-time calculation;
- refreshed itinerary presentation, missing-segment and overlap review, readiness tasks, and local alert confirmation;
- source-conflict and changed-segment invalidation across the whole trip; and
- migration from existing travel estimates without treating them as current.

Exit when the reported flight example uses boarding or an explicit airport-arrival target, includes security/check-in/parking assumptions, and never uses the generic five-minute event buffer. The same fixture must relate the hotel and ground plan without collapsing them into the flight. Additional rail, rental, lodging-change, connection, and provider-unsupported fixtures must remain understandable and actionable without carrier-specific code.

### Slice 3 — make the ordinary day intelligent

Deliver:

- one activity-and-task proposal contract across type, paste, device dictation, Share input, selected text, Vision text, and readable documents;
- deterministic field extraction first, with unresolved values kept visible for review;
- one exact-target routine candidate path using only Minder-owned routines and reviewed activity facts;
- reviewed related-task, household-work, and missing-preparation proposals that never schedule, assign, purchase, or complete work;
- typed personal and shared-list semantics for chores, errands, shopping, packing, and meal preparation, including source/list membership, assignee, recurrence, due/do meaning, completion authority, and revocation;
- a deterministic trusted projection of the active Day view through **Right Now**, **Up Next**, **Later**, **Tasks**, and at most two **Minder noticed** exceptions;
- correction, Save, defer, dismiss, restore, and Undo through the shared contract; and
- complete manual behavior when the on-device model is unavailable.

In parallel, the capacity lane preserves source task meaning, shows whether the chosen work fits around fixed commitments and readiness time, and proposes only reversible Minder-owned blocks. It also adds bounded tomorrow/week preparation, flexible routines/focus/buffers, and explicit unknowns. Calendar or provider writes remain separate exact actions.

Do not add an AI-written morning summary. Today already owns the whole-day scan.

Exit when one mixed work/personal/family/travel fixture can become a reviewed activity or task, can receive one useful preparation or routine proposal, shows whether the day fits, can place one reversible work block, and remains easy to scan in Today and look-ahead without a duplicated timeline or hidden source fact.

### Slice 3B — coordinate the commitment without flattening it

Deliver:

- privacy-safe availability from an explicit source set, range, time zone, boundaries, buffers, and source-health state;
- typed openings, polls, proposals, invitations, RSVP, proposed-new-time, expiry, and exact-action contracts;
- occurrence-specific recurrence, cancellation, organizer/invitee, free/busy, working-location/OOO, conference, location, notes, attachment, and source-link semantics;
- local reference and minimum-content rules for supporting material; and
- selected notes, transcript, document, or source-summary follow-up proposals with decision, task, owner, date, evidence, correction, retention, and deletion behavior.

Exit when an unavailable source cannot become free time, a private event cannot leak through availability, a moved or canceled occurrence retains the right lifecycle and material, and selected follow-up produces only reviewed proposals. Provider scheduling, RSVP, assignment, and source writes stay feature-off until their TD-30 authority passes.

### Slice 4 — turn the existing on-device spike into a product feature

Deliver:

- real user-selected input instead of the fixed synthetic sample;
- task-specific prompt manifests and generated output schemas;
- one-shot sessions with no cross-item memory;
- exact input preview and output evidence;
- availability, cancellation, context-limit, refusal, and invalid-output states;
- a complete deterministic/manual path when unavailable; and
- a versioned evaluation report across supported languages and device classes.

Exit when a real selected item produces a schema-valid typed proposal, can be corrected, saved or deferred, survives relaunch, and is traceable to its exact input without any network request. Unavailable, invalid, cancelled, and over-context cases must complete through the deterministic or manual path.

### Slice 5 — make assistance arrive at the point of decision

Deliver:

- exact-target Ask Minder on a real activity or Trip segment;
- App Intents for opening Today or a named Day view, starting a reviewed draft, reviewing the next proposal, and showing one leave plan;
- source-conflict, travel-conflict, destination-review, and leave-time-ready notices;
- shared explanation and review components;
- local preference learning with explicit scope;
- visible stale/changed evidence behavior; and
- no-suggestion empty states that do not duplicate Today.

Exit when each notice has one working repair route and no unchanged dismissal reappears.

Under separate feature flags, this slice also builds explicit Day-view automation, an ActivityKit current-action path, and a WeatherKit preparation path. Each is a required evaluation path because comparable products and the Apple platform make quick access, current status, and context-aware preparation expected. Live inclusion still requires that the path beat or materially extend the manual view selector, current widget/alert, or manual preparation path in the diary pilot and pass its authority, platform, freshness, privacy, and accessibility gates. A path that fails must receive a proof-backed removal decision; it does not silently return to an unowned backlog.

### Slice 6 — run research and release evidence on the integrated product

Deliver:

- comparable hands-on task receipts;
- pilot interviews and diary observations;
- exact-source simulator and physical receipts;
- accessibility and language checks;
- privacy/App Store disclosure review;
- product and market falsifier decision; and
- release notes that claim only accepted behavior.

Exit when the integrated release earns the outcome gates below. Source, tests, install, use, and acceptance remain separately recorded.

### Slice 7 — close every dependency-gated product path

Personal sync, shared approval, forwarding or scoped mailbox intake, hosted AI, external task and meeting adapters, signed automation, notifications, live travel data, and reviewed external actions each keep their own ADR, privacy, authority, cost, failure, and acceptance gates. Their provider-neutral contracts, fixtures, local fallbacks, review experience, entitlement states, and support behavior are required release work. Live credentials, deployment, remote processing, source mutation, and other people's data remain disabled until the exact path passes its gate.

Exit when every dependency-gated outcome has one of two durable records: accepted end-to-end evidence on the exact implementation, or a proof-backed removal decision showing that it is neither table stakes nor a Minder differentiator and that removing it preserves the product promise. “Provider undecided,” “credential missing,” “cost unknown,” and “not enough time” are sequencing facts, not removal evidence.

**What it means:** the program can ship dependency-gated code safely without pretending the product job disappeared.

## Research runs in parallel and uses the same real tasks

### Desk research — complete for planning, not for proof

The refreshed 2026-08-30 scan covers:

- automatic work scheduling: Reclaim and Motion;
- platform calendar, reminder, sharing, assignment, sync, widget, control, and Focus behavior: Apple Calendar and Reminders;
- daily planners and system-surface planners: Structured, Akiflow, Sunsama, and Motion;
- task/calendar integration: Todoist, Morgen, Sunsama, and Notion Calendar;
- multi-calendar clients, saved views, and calendar mirroring: Fantastical, Morgen, Reclaim, Notion Calendar, and TimeTree;
- family organizers and family assistants: Ohai, Jam, and Cozi, including shared chores, errands, shopping, packing, and meal-preparation work beside the calendar;
- email, forwarded-confirmation, and connected-account intake: Fantastical, Motion, TripIt, Wanderlog, Ohai, and Jam;
- personal sync and household collaboration: Apple, Fantastical, Morgen, Structured, Todoist, TimeTree, Ohai, Jam, and Cozi;
- full-itinerary and operational travel: TripIt, Flighty, and Wanderlog;
- paid packaging and entitlement claims across the comparable set; and
- Apple platform feasibility: EventKit events/reminders, Foundation Models, Natural Language, Vision, App Intents, ActivityKit, MapKit, and WeatherKit.

Refresh the pages before a public claim or provider decision. Competitor behavior can change after this date.

### Hands-on comparable tasks — not yet run

Use disposable data and a written observation sheet. Do not grant real family, work, or travel access for a comparison.

Every comparable is tested only on the job it claims to solve:

1. Connect or import a work, personal, and shared-family calendar.
2. Find its equivalent of **All sources**, then create Work and Family source sets or saved views when supported.
3. Switch views and identify the active scope, excluded sources, hidden-item effect, and route back to All without opening settings.
4. Deny, disconnect, or simulate one unavailable included source and observe whether the view becomes visibly partial, safety-limited, and recoverable.
5. Repeat with an unavailable configured source outside the active view and observe whether conflict coverage becomes visibly limited without claiming the visible view is partial.
6. Present an original event and a privacy mirror of the same commitment.
7. Present two coincidentally overlapping commitments and inspect whether a view hides the conflict.
8. Inspect every source behind a combined presentation and correct a wrong relationship when supported.
9. Scan a mixed day and identify what is current, what is next, what needs preparation, and what remains unresolved.
10. Create or correct one activity and one task from natural-language input.
11. Reuse or suggest preparation for one recurring real-world activity.
12. Import one flight, lodging booking, and ground or rail segment through calendar and confirmation paths, then inspect whether the product relates them without collapsing their different jobs.
13. Ask when to leave for the airport when departure and boarding differ, then test hotel check-in, a changed reservation, and an onward connection.
14. Forward or connect one synthetic confirmation and revoke that path; verify identity, duplicate intake, retention, and deletion behavior.
15. Sign into a second same-person device or account when supported and test offline change, conflict, removal, and restore.
16. Share one commitment plus a chore, errand, shopping item, packing item, and meal-preparation commitment with another household member when supported; inspect list membership, assignment, recurrence, completion authority, roles, approval, revoke, audit, and whether unassigned work stays unassigned.
17. Reach the current or next action, or select a named view, from a supported system surface.
18. Correct one wrong extracted field, preparation choice, relationship, or travel assumption.
19. Attempt one exact external action when supported; inspect review, permission, receipt, timeout, uncertain result, and recovery.
20. Inspect source, freshness, uncertainty, privacy, authority, entitlement, and Undo or recovery.
21. Record whether the product reads, refreshes, copies, hides, combines, schedules, writes, shares, acts, or charges for the job.
22. Fit fixed commitments, estimated tasks, deadlines, priorities, dependencies, travel/preparation time, and a shutdown boundary into one overloaded day; remove one estimate and one source.
23. Place, lock, move, split, skip, restore, and Undo one work block; add one routine, focus window, buffer, and missed plan while tracking which store changes.
24. Prepare tomorrow and the coming week; inspect whether source freshness, unknowns, overload, and Trip readiness remain understandable without a second generated timeline.
25. Offer availability from explicit Work, Personal, and Family sources; make one source unavailable and inspect what a recipient can infer from one private busy period.
26. Exercise one invitation, RSVP, proposed time, moved/canceled recurrence occurrence, conference link, time zone, and attachment/source reference.
27. Select synthetic meeting notes, propose one decision and task, correct owner/date, inspect retention/deletion, and verify that no recording, assignment, deadline, or external action happened before review.
28. Start one reviewed task or work block; pause, resume, switch, break, stop or complete, correct actual time, interrupt/relaunch, and inspect whether estimate, actual, and completion stay distinct.
29. Run daily shutdown and weekly review with completed, missed, skipped, moved, and unknown work; change or remove one source and inspect whether carry-forward remains reviewed.
30. Search the chosen day for one exact commitment, task, Trip segment, preparation item, and source fact; revoke a source and inspect text, count, semantic, cache, and exact-route invalidation.
31. Set, override, accept, reject, edit, forget, export, and reset one planning preference; change source evidence, account, and time zone and inspect precedence/history/invalidation.
32. Put an ordinary mixed day and a Trip day offline, relaunch, inspect source age/expiry and unavailable live facts, make one local-only reviewed change, reconnect, and resolve one exact change/conflict.
33. Compare drive, transit, walking, cycling, ride service, parking, rental pickup, and terminal transfer for synthetic routes; change mobility/vehicle constraints and test stale, inaccessible, and no-route fallback without silent mode switching.
34. Select one synthetic message, thread excerpt, and call note; inspect exact source pointer, selection boundary, consent, link-back, dedupe, retention/deletion, and whether any unselected conversation content becomes visible.

For each task record:

- product, version, platform, plan, and date;
- setup and permissions required;
- observed result, not marketing description;
- source treatment and mutation behavior;
- saved-view scope, active-state visibility, and missing-source behavior;
- correction and recovery path;
- time to understand and complete the job;
- inaccessible or untested behavior; and
- screenshot or screen recording when terms allow.

### Participant discovery — not yet run

Recruit around the problem, not enthusiasm for AI. The initial proposed cohorts are:

- people who actively view at least work, personal, and shared/family calendars;
- the family member who converts school, sports, medical, and travel messages into plans; and
- travelers who currently use a mix of Calendar, airline apps, TripIt, Flighty, or manual reminders.

Ask for recent behavior:

- Show how you decided what to do next on a recent mixed day.
- Show how you choose which calendars, reminder lists, or task sources are visible for work, family, travel, or everything.
- How do you know which view or set is active? How do you get back to everything?
- Show the last time a calendar, reminder list, or task source was missing, stale, disconnected, or accidentally hidden. What happened?
- Show the last time two calendar entries looked like the same thing.
- What did you do to decide which one mattered?
- Which source must remain the authority for that commitment, and which source would you never let another app change?
- Show the last time you turned a message, image, document, or thought into an activity or task.
- Show the last day when your tasks could not fit around meetings or family commitments. How did you decide what moved, what was at risk, and what you stopped doing?
- Show the last task you put on a calendar. Was it a task, a calendar event, a focus block, or something else after you moved it?
- Show one recurring routine or protected-time block that needed to stay flexible. What happened when a fixed commitment collided with it?
- Show how you prepared tomorrow or the coming week. Which source or missing estimate made that plan unreliable?
- Show the last time you offered times or responded to an invitation across work and personal calendars. What information were you unwilling to reveal?
- Show the last recurring meeting that moved or was canceled. Where did the right conference link, attachment, or follow-up live?
- Show the last time notes from a meeting, appointment, or handoff became a task. Who decided the owner and deadline?
- Show the last time you forgot something, created a preparation list, or reused one from an earlier activity.
- Show the last trip where you decided when to leave.
- Which time did you trust: departure, boarding, bag drop, or a personal rule?
- What happened when a source changed?
- Which calendar or travel app could not be removed, and why?
- What did you correct, hide, or re-enter by hand this week?

Do not ask whether they “would use AI.” Observe the workaround and cost.

### Diary pilot — starts with feature-flagged builds

For each opted-in participant, capture only reviewed, content-minimized outcome receipts unless they explicitly share an example for research.

Record:

- job attempted: choose the day, understand a commitment, prepare it, or execute it;
- active Day view and the exact sources it included and excluded;
- whether the participant could identify the configured universe, active scope, view completeness, and safety coverage without help;
- any partial, stale, denied, removed, or failed source and whether recovery succeeded;
- candidate shown and confidence band;
- relationship type shown: same commitment, related task, milestone, separate, conflict, or unresolved;
- action taken, correction, or dismissal;
- scope chosen;
- time until action;
- whether the person could identify current, next, preparation, and unresolved items in Today;
- whether the person could tell what fit, what was at risk, what was fixed or flexible, and which estimates or sources were unknown;
- any proposed work block, routine, focus window, buffer, look-ahead result, move, split, skip, or Undo;
- any availability scope, private busy period, missing-source limit, invitation, RSVP, or proposed-time result;
- any supporting material or selected follow-up proposal, correction, retention/deletion result, and whether a source or person changed;
- input method and time to a reviewed activity/task draft;
- routine or related-task proposal outcome;
- changed-evidence reappearance;
- travel target and assumptions reviewed;
- whether the leave plan was used;
- system surface used, if any;
- reported usefulness or harm; and
- any source, privacy, or trust surprise.

No remote analytics are assumed. The current App Privacy state must be reviewed before any collection. The safe baseline is local receipts plus explicit participant export.

### Proposed outcome gates — targets, not measured results

The thresholds below are proposed release gates. They are invented planning targets and must not be presented as achieved evidence.

| Outcome | Proposed gate |
| --- | --- |
| Source authority | Zero Calendar, Reminders, or provider writes, completions, merges, deletes, or reschedules from the trusted-projection path in automated, physical, and pilot evidence. |
| Projection provenance | 100% of visible commitment facts in the frozen corpus identify their exact source, field meaning, and observed time; every combined card expands to all members in one action. |
| View-scope comprehension | At least 90% of pilot tasks identify the configured source universe, active Day view, included/excluded scope, and route to **All sources** within five seconds and without help. |
| Partial-day honesty | 100% of denied, refreshing, stale, failed, removed, and unsupported included-source fixtures produce the required non-current state, limited safety coverage, and recovery path; no partial projection uses **Sources current** copy or styling. |
| Safety-coverage honesty | 100% of unavailable configured-source fixtures produce limited safety coverage. Included-source failure leads with **Partial**; excluded-source failure leads with **Conflict check limited** and does not falsely label the visible view partial. Neither claims cross-view checking is current. |
| Cross-view conflict safety | Zero known conflicts between a visible commitment and an excluded-source commitment disappear without an active-view warning and route to inspect both; the warning never reveals fields the excluded source marks private. |
| Harmful grouping | Zero known ambiguous or conflicting pairs automatically presented as one commitment. |
| Exact mirror correctness | 100% of the frozen deterministic exact/mirror fixture corpus routes to the intended review or presentation outcome. |
| Candidate trust | At least 80% of participant-rated reconciliation suggestions are described as correct or useful after review. |
| Relationship comprehension | At least 90% of pilot tasks correctly distinguish same commitment, related task/milestone, separate overlap, material conflict, and unresolved state without help. |
| Correction control | 100% of reviewed decisions expose exact scope, source members, and a recovery path. |
| Reminders permission comprehension | 100% of permission-request tasks disclose that iOS grants broader access than Minder uses, preserve a useful decline path, and show selected-list loss as partial rather than complete. |
| Today clarity | At least 90% of the mixed-day pilot tasks identify the current item, next item, visible preparation need, and unresolved conflict without help or a second summary surface. |
| Capacity honesty | 100% of frozen task fixtures preserve due, do time, deadline, estimate, priority, dependency, assignee, and completion authority; unavailable or unestimated work stays visibly unknown and never disappears from risk. |
| Realistic-plan comprehension | At least 90% of pilot tasks identify what fits, what is fixed, what is flexible, what is at risk, and which exact assumption can be changed without help. |
| Time-placement control | 100% of Minder-owned work-block fixtures preserve the source task and due date, expose target store and effect, and support move, split, skip, restore, and Undo; zero source writes occur outside TD-30. |
| Flexible-time meaning | 100% of routine, focus, buffer, break, and boundary fixtures remain distinct from fixed events and task deadlines across conflict, miss, skip, and relaunch. |
| Look-ahead honesty | 100% of tomorrow/week/Trip preparation fixtures carry exact scope, freshness, generated time, expiry, unknowns, and review; no result creates a second model-written day or claims stale inputs are current. |
| Availability privacy | Zero private titles, notes, people, locations, or excluded-source facts leak through offered slots; 100% of unavailable included-source fixtures limit the result and never appear free. |
| Commitment lifecycle integrity | 100% of recurrence exception, move, cancellation, organizer/invitee, RSVP, free/busy, time-zone, conference, attachment, and source-link fixtures remain bound to the exact occurrence and authority. |
| Follow-up authority | 100% of selected-outcome fixtures preserve input/evidence, treat owner/date as proposals, delete raw material per policy, and perform no passive recording, assignment, deadline creation, or source action before review. |
| Selected communication boundary | 100% of selected message/thread/call-note fixtures bind one literal content selection, source pointer, one-time consent, retention/deletion, and link-back; zero fixtures widen into an inbox, conversation history, call, or recording. |
| Draft efficiency | Median time from selected input to reviewed activity/task save is lower than the same participant's manual-entry baseline without increasing correction or abandonment. |
| Preparation value | At least 70% of participant-rated routine, packing, or related-task proposals are accepted or described as useful after correction. |
| Flight target safety | 100% of accepted flight leave plans use a reviewed airport-arrival target or visibly labeled fallback, never the generic event-start buffer. |
| Transport-mode honesty | 100% of readiness fixtures expose the reviewed mode, route source, origin/destination, constraints, observation time, freshness, and expiry; zero unsupported, inaccessible, missing-route, or stale-route fixtures silently become driving or zero travel. |
| Full-itinerary coverage | 100% of frozen flight, lodging, rail, rental, ground, and connection fixtures preserve their distinct segment job, source, status, time zone, and required milestone; no unsupported provider becomes a generic event. |
| Travel comprehension | At least 90% of pilot tasks can identify the current segment, target milestone, next connection or lodging action, missing evidence, and why a leave or readiness time was chosen without help. |
| On-device fallback | 100% of model-unavailable fixtures retain a complete manual or deterministic path. |
| Intent safety | 100% of App Intent fixtures preserve exact target, review, source authority, and feature-disabled behavior. |
| Personal continuity | Same-person sync fixtures preserve reviewed state across conflict, offline change, removal, restore, migration, and account change without sharing it with another person. |
| Offline continuity | 100% of All-sources and named-view offline fixtures reopen the last verified checkpoint with per-source age/expiry/coverage, preserve only review-safe local work, invalidate affected retrieval/system projections, and reconcile exact changes or conflicts before renewed authority. |
| Focus execution authority | 100% of focus fixtures bind an exact reviewed task or Minder-owned block and keep timer/manual actual time, estimate, and completion distinct across pause/resume/switch/stop, correction, relaunch, and interruption. |
| Reflection honesty | 100% of plan-versus-actual fixtures preserve completed/missed/skipped/moved/unknown, return changed or unavailable external state to unknown/review, and require review before carry-forward or learning effect. |
| Retrieval scope safety | 100% of retrieval fixtures run deterministic chosen-scope matching first, constrain semantic ranking to exact authorized indexed fields, disclose provenance, distinguish no-result states, and clear text/count/route material on every invalidation. |
| Preference control | 100% of preference fixtures preserve exact-current source-fact, scoped override, most-specific setting, and accepted-suggestion precedence with history, edit/forget/reset/export, expiry, and evidence/account/time-zone invalidation. |
| Household authority | 100% of shared-action fixtures enforce role, subject, approver, expiry, revocation, and audit boundaries; one person's suggestion never counts as another person's approval. |
| Ingress control | Every email, mailbox, or hosted path proves explicit scope, identity, dedupe, retention, deletion, revoke, outage, and local fallback behavior before activation. |
| External-action control | 100% of enabled create, edit, complete, reschedule, cancel, send, check-in, pay, or delete operations expose the exact target and effect, require the named authority, and produce a result or uncertain-state receipt with recovery. |
| System-surface value | Each required App Intent, ActivityKit, WeatherKit, widget, control, or notification path either improves a measured decision job without hiding freshness and scope or receives a proof-backed removal decision. |
| Business viability | Every paid or provider-backed path has an allowance, entitlement, marginal-cost, outage, support, expiry, and downgrade test before its public package or price is selected. |
| Privacy comprehension | At least 90% of pilot tasks correctly identify whether content stayed local or was proposed for remote processing. |
| Daily-loop breadth | A majority of active pilot participants use or act on helpful Trusted Day behavior in at least two jobs: choosing or understanding the day, preparing a commitment, and executing it. |
| Repeated value | A majority of active pilot participants use or act on Trusted Day help in more than one week. |

Sample size and confidence intervals must accompany any result. A percentage without the numerator, denominator, cohort, and task is not proof.

**What it means:** the release earns differentiation through observed corrections and repeated use, not feature count.

## Evidence gates keep claims honest

| Layer | Required evidence for Trusted Day | It does not prove |
| --- | --- | --- |
| Contract | Versioned source-snapshot, Day-view, relationship, projection, proposal, receipt, authority, and fixture schemas plus an accepted decision | Compilation or behavior |
| Source | Bounded implementations and feature flags in the named commit | Build, install, or usefulness |
| Unit/service | Per-source refresh/completeness, view completeness, safety coverage, Day-view membership, projection provenance, relationship routing, capacity, task semantics, time placement, flexible-time meaning, look-ahead, availability privacy, commitment lifecycle/material, selected communication and follow-up, focus execution, reflection, retrieval, preference precedence, offline checkpoint/reconciliation, transport-mode/route authority, time arithmetic, persistence, failure, consent, and migration cases | SwiftUI, live EventKit/MapKit, model quality, or human understanding |
| Simulator UI | All/Work/Family switching, configured versus visible scope, excluded counts, partial-view versus limited-safety status, source expansion, cross-view conflict, exact review, correction, save/defer/dismiss/Undo/relaunch, accessibility hooks, and feature-disabled behavior | Physical permissions, frameworks, live route, notification delivery, or acceptance |
| Model evaluation | Frozen input/output rubric across prompt/model versions and unavailable paths | Correctness for unseen personal data or product usefulness |
| Physical device | Real Calendar read and permission loss/recovery, selected Share input, dependency-gated Reminders permission/denial, on-device availability, live MapKit, local alert, relaunch, Dynamic Type, and VoiceOver on named hardware/build | Another device, distribution, or human acceptance |
| Distribution | Archive, upload, processing, review status, and tester availability as separate receipts | Installation, use, or acceptance |
| Pilot behavior | Named participant selects and explains a Day view, recognizes source health, inspects a combined commitment, and completes integrated preparation and execution tasks on the exact build | Broader market fit or retention |
| Market evidence | Hands-on comparable receipts, interviews, diary data, and outcome analysis | A universal or permanent competitive advantage |
| Public release | Approved version manually released, listing observed, and download/install verified | Long-term retention or right to win |

### Minimum release scenarios

The exact release candidate must prove:

1. **All sources** over one mixed work/personal/family/task/travel day where Today keeps current, next, preparation, and unresolved work clear without a second summary;
2. saved Work and Family Day views whose membership contains exact sources only, while person/category filters remain visibly separate;
3. switching among All, Work, and Family with the active view, excluded sources, affected items, and route back to All understandable within five seconds;
4. one visible commitment conflicting with an excluded-source commitment, with the conflict disclosed rather than silently filtered away;
5. one included Calendar source denied or removed after setup, making the view visibly partial, labeling the affected-item count unknown, and offering the exact recovery path;
6. one configured Calendar source outside the active view denied or removed, leaving the visible view current while **Conflict check limited** names the missing coverage and labels the excluded-item effect unknown;
7. one stale or failed refresh whose prior evidence is labeled stale and never presented as current;
8. one real work/personal/family same-commitment review whose combined card expands to every source record;
9. one real coincidental overlap kept separate;
10. one related task and one related milestone linked without being merged into their commitment;
11. one changed source that invalidates a prior relationship and returns it to review;
12. selected Reminders-list permission, decline, read-only behavior, and permission-loss recovery;
13. one activity and one task drafted or corrected from selected natural-language input through the shared review;
14. one exact activity receiving a useful reviewed routine, packing, or related-task proposal without automatic application;
15. one flight with reviewed boarding or airport-arrival target;
16. one departure-only flight with the fallback visibly labeled;
17. one lodging segment related to the flight and shared-calendar records without being merged into either;
18. one changed or cancelled lodging segment, one rail segment, one rental or ground segment, one connection, and one unsupported-provider fallback;
19. one travel conflict between sources and one whole-trip readiness review;
20. one real selected-item on-device proposal and one unavailable fallback;
21. one consented email or mailbox intake, dedupe, revoke, deletion, outage, and local fallback path;
22. one same-person two-device sync conflict, offline change, removal, restore, and account-change path;
23. one two-person shared proposal, approval, decline, expiry, revoke, and deletion path;
24. one external task or meeting source read path and one exact reviewed action path with success, rejection, timeout, uncertain result, replay, and recovery;
25. one App Intent read/open action, one named-Day-view open action, and one draft action that preserve exact target and review;
26. one ActivityKit current-action path and one WeatherKit preparation path through physical stale, expiry, denial, and recovery behavior, unless either has a proof-backed removal decision;
27. one hosted-model allowance, entitlement expiry, cost, outage, disclosure, and local-fallback path before hosted activation or paid packaging;
28. correction, defer/dismiss, save, Undo, force-close, and relaunch where applicable;
29. unchanged imported Calendar, Reminders, and provider records unless an exact operation-specific action was reviewed and receipted;
30. Dynamic Type, keyboard, and VoiceOver completion;
31. feature-off behavior and migration from the v1 store;
32. support export/reset, circuit-breaker, and content-free diagnostics; and
33. one overloaded day that preserves due/do/deadline, estimate, priority, dependency, fixed-versus-flexible meaning, unknowns, and one reversible Minder-owned work block;
34. one routine, focus window, buffer, missed plan, and bounded tomorrow/week preparation path without a second generated timeline;
35. one privacy-safe availability result with a missing source, one scheduling proposal/invitation/RSVP lifecycle, and one exact provider-action fallback;
36. one recurring exception with cancellation, time zone, people/roles, conference, attachment/source link, and no title-matched carryover;
37. one selected outcome follow-up from notes or a document that proposes a decision and task, preserves evidence, requires correction/review, deletes raw material, and performs no passive capture or assignment;
38. one exact focus session across breakdown review, start, pause, resume, switch, break, complete/stop, actual-time correction, interruption, and relaunch without passive tracking or fabricated completion;
39. one daily shutdown and bounded weekly review across completed, missed, skipped, moved, and unknown, including changed/unavailable source evidence and reviewed carry-forward;
40. exact and term retrieval across commitment, task, Trip, preparation, and source fact, including partial/unavailable/excluded/no-match states, bounded semantic reordering, deletion/revocation/reset invalidation, and no private text or count leak;
41. create, override, accept/reject suggestion, edit, forget, export, reset, expiry, and invalidation for typed preferences, including transport/mobility assumptions and deterministic precedence;
42. one ordinary mixed day and one Trip day opened offline and after relaunch in All sources and a named view, with honest age/expiry/live-data limits, safe local intent, source loss, reconnect refresh, conflict review, and system-surface invalidation;
43. drive, transit, walk, cycle, ride, parking, rental, and terminal-transfer readiness fixtures, including mobility/accessibility and vehicle constraints, stale/no route, manual fallback, and a flight leave plan anchored to airport arrival and boarding rather than departure;
44. one selected message, thread excerpt, and call note through exact source pointer, literal selection boundary, one-time consent, dedupe, review, safe link-back, retention/deletion, and proof that no broader conversation was read; and
45. one human comprehension and usefulness run across choosing the day, understanding it, planning realistic work, coordinating a commitment, preparing it, executing it, recovering offline, and reviewing what happened.

## Privacy, cost, and operations are product behavior

### Local data

- Retain reviewed fields and bounded provenance, not raw mail, screenshots, documents, or selected text.
- Persist model/parser/prompt version and evidence references needed for correction.
- Keep logs content-free. Use reason codes, counts, duration buckets, and opaque local IDs.
- Provide reset and export behavior for relationship decisions, readiness profiles, suggestions, and receipts.
- Never reuse a personal correction as a global matching rule without an explicit, separate decision.

### Remote data

Any remote path requires accepted values for provider, region, retention, deletion, backups, training use, human access, incident access, authentication, entitlement, cost cap, outage behavior, and App Privacy disclosure.

Mail receipt is not AI consent. General cloud consent is not consent for a different item or task. A hosted result remains a proposal with no tools.

### Cost and entitlement

- The defining safety behavior must work without a paid hosted model.
- On-device eligibility may improve convenience but cannot remove the manual path.
- Implement candidate hosted allowances, entitlements, downgrade behavior, cost accounting, and bring-your-own-key policy tests now. Select and publish the final package or price only after task-level value and marginal cost are measured.
- Live travel data is a required provider-or-partner path with a safe specialist handoff and local fallback. Compare providers, direct integrations, and handoffs before activating a production ingestion service.
- Record cost per accepted proposal, not cost per model call alone, when hosted work is activated.

### Operations

- Every engine emits a stable, content-free failure reason.
- Every provider or model adapter has a circuit breaker and a visible unavailable state.
- A stale source, route, model response, or consent receipt cannot be applied.
- Remote outages degrade to local review, not a blank day.
- Support can export a bounded receipt the person inspects before sharing.

**What it means:** privacy and failure behavior are part of differentiation. They cannot be deferred to launch copy.

## Risks and controls

| Risk | Control | Stop condition |
| --- | --- | --- |
| Saved Day view hides a required commitment | Source-only membership, persistent active-view label, excluded-source and affected-item counts, one-action **All sources**, and cross-view conflict checks | A person can mistake a scoped view for All, or a conflict with an excluded source disappears without warning. |
| View or safety coverage looks complete when it is not | Source refresh ledger, separate `viewCompleteness` and `safetyCoverage`, stale labels, exact recovery, and fail-closed copy/styling | An unavailable included source uses **Sources current**, or an unavailable excluded configured source leaves cross-view conflict checking unlabeled. |
| False duplicate hides a real commitment | Hard exclusions, confidence bands, review, source list, no auto-group for ambiguous/conflict | Any ambiguous pair appears as one commitment without review, or any source record becomes unavailable from the grouped view. |
| Model invents a match or travel fact | Model only ranks bounded candidates or extracts typed fields; deterministic validation and evidence required | Output without field evidence can affect presentation or timing. |
| Flight recommendation is falsely precise | Visible milestone, assumptions, source, freshness, and fallback label | Leave time derives only from departure minus generic buffer. |
| Recurrence decision leaks across dates | Exact occurrence by default; explicit series scope | Title or series match changes an unreviewed occurrence. |
| Source update makes prior decision stale | Material evidence signature and invalidation | Changed time/place/status retains an unexplained old grouping or alert. |
| Local model is unavailable | Complete deterministic/manual path and eligibility messaging | Core job becomes inaccessible on an eligible release device state. |
| Today becomes an AI dashboard instead of a simple day | Existing hierarchy stays primary; at most two novel exception cues; no generated daily recap | A person must read duplicate prose or open a second summary to know what the timeline already says. |
| Routine or task proposal attaches to the wrong activity | Exact selected target, bounded user-owned candidates, field evidence, review, and Undo | A title match or model guess can apply, schedule, prioritize, complete, or move a task without exact review. |
| Capacity model creates false certainty | Preserve source task semantics, explicit estimates and boundaries, visible unknowns, and exact evidence | An unestimated or unavailable item disappears from load, or a model-invented estimate/priority is treated as fact. |
| Time placement becomes silent rescheduling | Minder-owned reversible plan by default; exact TD-30 review for every source write | A source event or task moves, splits, completes, or changes due date without its operation-specific authority and receipt. |
| Availability leaks private commitments or missing-source gaps | Explicit source scope, minimum busy/free disclosure, partial-source state, expiry, and revalidation | A title/person/location leaks through a slot, or an unavailable source is interpreted as free. |
| Recurrence, invitation, or attachment follows the wrong occurrence | Typed lifecycle/material facts and exact occurrence identity | A moved, canceled, detached, or exception occurrence inherits title-matched status, material, or action. |
| Follow-up invents ownership or records passively | Explicit selected input, field evidence, typed proposal, review, retention, and deletion | Minder records a call, reads a mailbox, assigns a person, creates a deadline, or acts without explicit selection and authorization. |
| App Intent bypasses in-app authority | Intents call the same versioned domain command and return/open review | Siri, Shortcut, widget, or control can save or act through a path unavailable in the app's normal review flow. |
| Live or weather context is stale or overtrusted | Opt-in, visible source/freshness, explicit expiry, app-owned updates, and specialist handoff | Stale weather, route, or Live Activity data silently changes a deadline or appears current. |
| Cloud scope grows through convenience | Package gates in ADR-0010 and per-item consent | Provider, credential, endpoint, or retained data appears before accepted authority. |
| Shared state confuses personal authority | Keep personal sync, household sharing, and authenticated approval separate | One sync flag silently shares or approves data. |
| Reminders permission is broader than Minder's intended behavior | Separate pre-permission explanation, selected-list scope, read-only adapter surface, mutation-deny tests, and a useful decline path | Minder requests access before explaining the boundary, exposes a reminder mutation method, or cannot remain useful after denial. |
| Evaluation leaks real content | Synthetic/redacted corpus and explicit research export | Raw family, work, travel, location, or child data enters fixtures or logs. |
| Parallel lanes drift | Frozen contract, path ownership, fixture version, integration owner | Two active lanes edit a shared contract or central view independently. |
| Market claim outruns evidence | Vendor claims labeled; hands-on and pilot states separate | Public differentiation copy relies only on the desk scan. |

## Local feature-off work through Wave 13 is integrated; external and production decisions remain gated

Nino's 2026-08-29 instruction to dispatch this plan authorized the local architecture, parallel-development shape, and feature-off implementation. His later **Go** accepted ADR-0013 and authorized the shared local baseline. Local product and test work is integrated through `39ba4db`; the [execution board](trusted-day-execution-board.md) carries the exact commits, qualified receipts, adverse evidence, and remaining stop conditions. That authority did not open a provider or cloud runtime, authorize a source write, enable production flags, authorize a new physical-device installation or distribution, or make the public release name final.

Before Trusted Day becomes reachable in production, the implementation decision must lock:

- the working **Day views** name or its tested replacement;
- which built-in sources appear in **All sources** and how Minder-owned Tasks, Trips, selected intake, and Calendar sources are named;
- the exact meaning and expiry policy for per-source state, active-view completeness, and cross-view safety coverage, including user-facing current, partial, and limited labels;
- the exact Trip and local-overlay inputs required before trusted Today may replace legacy rows on those days;
- the TD-42 Reminders activation plan, selected-list scope, permission-comprehension result, and read-only boundary evidence;
- the evidence-led order for external task and meeting adapters, with provider-neutral contracts already frozen;
- the exact TD-46 Day-view automation path and its acceptance evidence, or a proof-backed removal record; and
- the permanent prohibition on blanket or automatic cross-provider writeback, plus the separately authorized operations TD-30 may support.

The one-axis Day-view model is already frozen locally: saved views contain exact source membership only; people, category, and record-kind remain temporary filters. That is source and test evidence, not a production feature claim.

Wave 9 makes three boundaries concrete without turning them on. Proposed ADR-0014 (accepted 2026-09-25) recommends lifecycle invalidation plus a bounded age for Calendar evidence. EventKit store changes and app lifecycle transitions now invalidate the held receipt, and a store change also schedules one coalesced replacement read (`f2d0a23`), but the maximum age remains unset and production freshness remains `nil`. (Later, `TrustedDayCalendarLifecycleOwner.releasePolicy` set a 15-minute maximum age that applies once the person accepts it; ADR-0014 is still Proposed.) Proposed ADR-0015 accepts only exact caller-resolved Calendar appearance and destination inputs; the reviewed destination remains bound to the persisted review's occurrence key and source-location fingerprint. Trip remains on a typed legacy fallback until a configured adapter can prove scope, evidence, projection identity, and person semantics.

The exact local candidate passes 64 focused Wave 13, projector, and locale tests; 660 logical full-unit tests / 670 device and parameterized runs; ten separately attributable standard/Accessibility XXXL mounted UI cases; and a generic Simulator build with 0 errors and 71 existing Swift concurrency warnings. That is source, automated test, simulator, and build evidence. It is not a physical workflow, spoken VoiceOver order, comparable observation, participant report, human acceptance, production enablement, distribution, or release.

Wave 11 established three parallel-safe seams: a privacy-safe exact conflict review, a milestone-explicit travel readiness summary, and an exact-target on-device proposal coordinator. Wave 12 mounted only the exact conflict review, added a fail-closed travel-fact resolver, and added an unmounted read-only assistant review host. The exact integration caught and corrected incomplete travel evidence binding, an unsafe assistant-host intermediate, a false standard-text UI receipt, and an undersized conflict-review control before accepting `ec1a868`.

Wave 13 added exact planning readiness, a content-free diagnostic receipt, canonical source/view, relationship, and travel evaluation, safe cross-view disclosure derivation, an aggregate fail-closed evaluator, and locale-semantic tests. The accepted evaluator derives from the frozen fixture inputs and real product policies. It keeps the rejected generic harness at `6f49f0d` and `f87b715`, plus the intermediate failing receipts, as adverse evidence rather than rewriting them as passes.

The evaluator also keeps two product gaps visible. Selected intake still has no production `TodayCardItem` or projector representation. Cross-view cases TD-FX02, TD-FX03, and TD-FX05 still lack real relationship inputs in the canonical evaluator. Product disclosure derivation does not close that gap by itself, and `ContentView` still supplies an empty relationship list. No runtime relationship producer or accepted durable reviewed-relationship lifecycle exists.

Locale tests cover Foundation-equivalent en_US and en_GB formatting, nonempty Arabic and Hebrew time/source/accessibility semantics, and a cross-zone date-boundary projection. They do not prove translated product copy, visual right-to-left layout, spoken VoiceOver order, physical-device behavior, or human acceptance. Notice delivery and real App Intent registration remain blocked on current candidate producers and mounted recipients, so no unavailable behavior is advertised. (App Intent registration has since landed: `MinderTrustedDayAppShortcuts` in `TrustedDayAppIntents.swift`.)

The privacy-safe cross-view conflict has corrected standard and Accessibility XXXL simulator proof in a DEBUG scenario. Its Compare action reaches the exact current review only when route, visible target, and presentation agree. **Open All sources** changes only the local Day view; **Keep separate** explicitly saves nothing and changes no Calendar. A later filter-suppression correction prevents a matching temporary filter from creating a false cross-view disclosure.

After Nino's explicit authorization, an earlier signed local device build replaced the developer copy with the same bundle identifier, version, and build number on his paired iPhone. That install succeeded before the Wave 12 and Wave 13 source existed. Its automatic DEBUG preview launch was denied because the phone was locked, so it proves no current physical behavior, visible preview, human acceptance, distribution, or release.

Separate decisions remain required for:

- whether the working release name becomes public;
- any production persistence or additive SwiftData migration for reviewed relationships, Day views, readiness profiles, and receipts;
- acceptance or revision of ADR-0009 for the Trip work already in source;
- any change to ADR-0010's cloud gate;
- personal CloudKit sync;
- household collaboration or authenticated shared approval;
- remote lifecycle, retention, deletion, backup, export, and incident access;
- email-forwarding or mailbox provider;
- hosted-model provider and per-item task;
- remote analytics or research collection;
- assistant push notifications;
- the final App Intent set and any action that creates a Minder-owned draft outside the app;
- the ActivityKit implementation and comparative evidence, or a proof-backed removal decision against the existing widget and local alert;
- the WeatherKit implementation, setup, attribution, network behavior, pilot evidence, or a proof-backed removal decision;
- live travel-data provider;
- external actions;
- pricing and entitlement;
- TestFlight distribution (made: uploads since include builds 12, 35, 36, and 39 to 41); and
- public release and marketing claims (made: 1.0 went public 2026-09-20; the site at `mindyourday.app` launched as its product site on 2026-09-24).

## Wave 0 froze the trust contract and source-projection fixtures

The dispatched program followed this order. The execution board records which later waves completed and which gates remain open:

1. Record a proposed architecture decision for source identity, per-source state, active-view completeness, cross-view safety coverage, relationship types, source-only Day views, trusted projection, authority, and recovery.
2. Add the versioned `SourceSnapshot`, `SourceEvidence`, `DayView`, relationship, projection, proposal, and receipt contracts plus feature flags with no reachable behavior.
3. Capture sanitized All/Work/Family fixtures with an unavailable source, a mirror, a coincidental overlap, a related task, a changed relationship, and the flight-milestone example.
4. Write failing deterministic tests from snapshot to projection to review: view membership, excluded counts, cross-view conflict, partial-state copy, source expansion, same/related/separate/conflict routing, and airport-readiness timing.
5. Merge the evaluation harness and evidence templates.
6. Open source-adapter, relationship, Day-view, travel, everyday-planning, on-device, review, system-surface, proactive, evaluation, and research lanes from that shared commit.
7. Keep Reminders behind its own permission and read-only flag until its gate passes.
8. Keep all remote/shared runtime lanes at contracts and fixtures until their gates are accepted.

This was the smallest start that enabled parallel work without allowing independent implementations to invent different meanings of “source,” “complete,” “same commitment,” or “safe to show.”

## Provenance

Checked in the repository on 2026-08-29:

- [`TodayTravelDuplicateResolver.swift`](../ios/Minder/Minder/TodayTravelDuplicateResolver.swift)
- [`TravelService.swift`](../ios/Minder/Minder/TravelService.swift)
- [`OnDeviceAssistantProposalGeneratorFactory.swift`](../ios/Minder/Minder/OnDeviceAssistantProposalGeneratorFactory.swift)
- [`SystemOnDeviceAssistantProposalGenerator.swift`](../ios/Minder/Minder/SystemOnDeviceAssistantProposalGenerator.swift)
- [`OnDeviceAssistantSyntheticInput.swift`](../ios/Minder/Minder/OnDeviceAssistantSyntheticInput.swift)
- [Product requirements](product-requirements.md)
- [Implementation handoff](implementation-handoff.md)
- [Native technical implementation](native-technical-implementation.md)
- [Minder assistant design](minder-assistant-design.md)
- [Day Ahead local slice](day-ahead-local-slice.md)
- [Local assistance roadmap](proactive-assistant-roadmap.md)
- [Hosted AI contract](minder-ai-consent-proposal-contract.md)
- [Email forwarding contract](minder-email-forwarding-contract.md)
- [Shared approval contract](shared-approval-contract.md)
- [Native test strategy](native-test-strategy.md)
- [ADR-0008](../decisions/0008-minder-assistant-boundary.md), [ADR-0009](../decisions/0009-local-trip-and-assistance-architecture.md), [ADR-0010](../decisions/0010-cloud-event-gateway-architecture.md), [ADR-0011](../decisions/0011-separate-personal-sync-from-household-collaboration.md), and [ADR-0012](../decisions/0012-authenticated-shared-approval-service.md)

The [comparable source matrix](evidence/research/comparable-source-matrix.md) owns researcher-authored paraphrases of bounded first-party claims. Its [retrieval receipt](evidence/research/vendor-source-refresh-2026-08-30.json) records 63 page-level HTTP results from 2026-08-30 and proves reachability only; it is not proof of reading, product behavior, demand, or a market conclusion. Re-fetch the exact market or Apple platform page before a claim drives implementation, removal, or public copy.

Not checked or not yet observed:

- paid product trials and connected-account behavior for the comparables;
- customer interviews or diary use for Trusted Day;
- current real-calendar duplicate frequency beyond Nino's report;
- current physical-device behavior of the proposed engines;
- Minder compilation, permission copy, entitlement setup, or physical behavior for the proposed Reminders, App Intents, ActivityKit, Natural Language, or WeatherKit paths;
- provider commercial terms, data processing terms, or API fitness;
- a selected live-flight data source;
- hosted-model cost or quality for a named task; and
- retention, adoption, willingness to pay, or public-market differentiation.
