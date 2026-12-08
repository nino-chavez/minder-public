# Minder Trusted Day execution board

**Status, 2026-09-25:** the Trusted Day code through TD-63 is on `main` and ships inside Minder 1.0.x. 1.0 has been public since 2026-09-20; 1.0.3 (41) is the current public version and 1.0.4 (42) is uploaded. 1.0.4 is the first build that mounts the trusted projection on every install (#46). Release builds pass `TrustedDayFeatureFlags.calendarTrustMount` (`MinderApp.swift`): source snapshots, source health, Day views, the trusted projection, and system surfaces are on, and every other flag is off. The projection still needs an accepted 15-minute Calendar freshness policy (`TrustedDayCalendarLifecycleOwner`), and the only control that accepts it has not been rendered since `e555149` (2026-08-31). The Trusted Day App Shortcuts are registered. Releases are cut from `main`; the worktree and branch lanes below are history. The status paragraph that follows is the 2026-09-01 state. *2026-09-24, later:* ADR-0020 accepted the release freshness policy on every install, so the projection mounts on a connected calendar without any control; see [the receipt](evidence/trusted-day/fresh-install-projection-2026-09-24.md). Two later changes, #48, were built and tested on 2026-09-25, in the simulator only: Today keeps the original path when a takeover would split a row it combined, and the App Shortcuts treat a missing Day-view preference as All sources.

**Status at 2026-09-01:** The feature-off Trusted Day implementation through TD-63 is integrated locally at code head `fc35c85`. The exact-product-source serial unit suite passes 1,277 logical tests with 0 failures and 0 skips, and the clean unsigned generic-iOS Release build succeeds with 0 warnings and 0 errors. The repair keeps `SWIFT_DEFAULT_ACTOR_ISOLATION` enabled and reduces the prior `e71c62c` clean-build baseline from 273 warnings to zero. The preceding `cd496a1` broad runs retained a real reflection replay defect; `e71c62c` closes it with a deterministic regression, without erasing those failed receipts. The later category-review presentation work is integrated locally through exact product source `8200f5c`; its final deterministic, visual-correction, and simulator-build gates pass. An Apple Development-signed build with that product code is installed and listed on the test iPhone, but launch was blocked by the locked device. Production defaults every Trusted Day flag to false and the planning coordinator starts unavailable without validated evidence. Physical launch and workflow, live-provider, complete hands-on comparable, pilot, enablement, push, distribution, and release gates remain separate and open.
**Program source:** [`ai-native-release-plan.md`](ai-native-release-plan.md)
**Source baseline:** `693f31536a15cacad11d71198dcafbcc8caad9ec`
**Prepared:** 2026-08-29
**Scope rebaseline:** 2026-08-30

## The first release builds trust before intelligence

The next major Minder release should make a day assembled from several sources easy to read, easy to question, and safe to act on.

Duplicate-looking entries and flight timing are not separate product bets. They are hard tests of one promise: Minder can preserve every source, explain what it thinks belongs together, show what it cannot verify, and prepare the person without changing outside systems.

This board turns the accepted direction into parallel work. It does not replace the release plan. The release plan owns product meaning, capability scope, market hypotheses, SWOT, privacy boundaries, and outcome gates. This board owns execution order, file ownership, lane exits, and handoff evidence.

## Reader contract

- **Reader:** Nino and contributors building or reviewing this release
- **Job:** know what can start, which files each lane owns, what must be true before integration, and what evidence a result may claim
- **Assumed knowledge:** basic Swift, SwiftUI, git worktrees, and the existing Minder product
- **Plainness:** lay-language outcomes with exact code, type, branch, and test names preserved
- **Precision locks:** source authority, configured scope, active Day view, view completeness, safety coverage, relationship state, privacy, feature flags, evidence layer, commit state, and release state
- **Copy sources:** this board, the release plan, the accepted ADRs, product requirements, native test strategy, and the implementation itself

## One dependency controls the whole program

No feature lane may invent its own meaning of source, complete, duplicate, conflict, or safe to show.

```text
before
  feature lane -> private source model -> private UI meaning

after
  frozen contract + fixtures
  ├── source adapters
  ├── relationship engine
  ├── Day views
  ├── full itinerary and readiness
  ├── everyday planning
  ├── on-device understanding
  ├── system surfaces
  ├── personal sync
  ├── household sharing and approval
  ├── email, mailbox, hosted AI
  ├── live data and external actions
  └── business, entitlement, and support
       -> shared review -> Trusted Today -> dependency gates -> evidence gate
```

The first merge point is therefore contract version 1, feature-off behavior, and a frozen fixture corpus. Parallel feature implementation starts only from that inspected baseline.

## The program has four integration phases

| Wave | Outcome | Parallel work | Exit before the next wave |
| --- | --- | --- | --- |
| **0. Freeze truth** | One versioned contract and one shared set of examples | architecture decision, Swift contracts, feature flags, fixture schema and corpus, evaluation runner, source-view interaction specification, market research protocol | contract compiles; existing behavior stays reachable with flags off; fixtures cover the minimum safety cases; no lane has a private definition |
| **1. Build independent engines** | Each source or intelligence engine can produce or consume the frozen contract without owning the central UI | source adapters, relationship engine, Day-view model, full itinerary and readiness, everyday planning, on-device understanding, system surfaces, personal sync, household, ingress, provider-action, and business seams | each lane passes its focused deterministic exit, preserves its local/manual fallback, and exposes no unauthorized mutation path |
| **2. Review and compose** | One review language and one trusted projection feed the existing Today hierarchy | review experience, projector integration, source status, proactive notices, privacy-filtered widget and notification payloads | All/Work/Family fixtures project correctly; every proposal has evidence, effect, scope, correction, defer or dismiss, and recovery |
| **3. Prove the release** | The exact candidate survives full regression, dependency closure, physical workflows, hands-on comparable tasks, and a diary pilot | evaluation, accessibility, device checks, remote-path evidence, research synthesis, pricing, support, and incident receipts | every required outcome has accepted evidence or proof-backed removal; distribution, installation, use, and human acceptance remain separate receipts |

Personal sync, household collaboration, hosted AI, email ingress, live travel data, external task providers, and external actions are required product paths. Their contracts, schemas, fixtures, local fallbacks, interfaces, entitlement states, and support behavior advance now. Their runtime, credentials, retention, deployment, provider calls, and source mutation remain disabled until the exact authority and acceptance gates pass.

## Wave 0 established the shared baseline

Wave 0 produced four disjoint artifacts. Each worker used its own linked worktree. No worker commits, pushes, merges, resets, stashes, cleans, or edits another lane's files without explicit authority.

| Work item | Owns | Must produce | Must not touch | Exit |
| --- | --- | --- | --- | --- |
| **W0-A — Contract foundation** | `decisions/0013-trusted-day-projection-contract.md`, `ios/Minder/Minder/IntelligenceContracts/*`, contract-focused tests | proposed ADR; Codable and Sendable version-1 value types; stable enums; validation and round-trip tests; feature-off compatibility note | `ContentView.swift`, source adapters, travel arithmetic, persistence schema, entitlements, external APIs | focused tests and unsigned build pass; types contain no source mutation method; old behavior remains unchanged |
| **W0-B — Frozen corpus and evaluator** | `ios/Minder/MinderTests/Fixtures/TrustedDay/*`, `ios/Minder/MinderTests/TrustedDayFixture*`, `docs/evidence/trusted-day/*` | versioned fixture manifest; sanitized All/Work/Family corpus; schema validation; deterministic expected outcomes; local evidence receipt template | production UI, domain engines, project settings, real personal data | corpus validates; all required cases exist; expected results distinguish same, related, separate, conflict, unresolved, partial view, and limited safety coverage |
| **W0-C — Source-view interaction specification** | `docs/trusted-day-source-experience.md` | screen and state specification for All sources, saved Day views, quick filters, source status, source inspection, recovery, cross-view warning, privacy redaction, keyboard, and VoiceOver | Swift source, project settings, product strategy outside the accepted plan | every state maps to a contract field and action; no UI hides a safety limit or changes a source |
| **W0-D — Market and pilot evidence** | `docs/evidence/research/*` | primary-source comparable refresh; hands-on task protocol; participant interview guide; diary template; differentiation decision memo template | product code, unsupported market claims, paid sign-ups or external submissions | vendor claims are labeled as claims; hands-on observations have receipts; the protocol can falsify Day views, reconciliation, and readiness hypotheses |

The integration owner reviews all four outputs together. A local file existing in a worker worktree is not an integrated change. A passing focused test is not a full regression, device result, pilot result, or release.

### Dispatch receipt — 2026-08-29

| Work item | Worktree | Branch | Observed state at dispatch |
| --- | --- | --- | --- |
| Integration board and W0-C | `.worktrees/minder-ai-native-release-plan` | `codex/minder-ai-native-release-plan` | in progress; local uncommitted documentation only |
| W0-A | `.worktrees/minder-trusted-day-contract-foundation` | `codex/minder-trusted-day-contract-foundation` | dispatched from `693f315`; no commit or push authorized |
| W0-B | `.worktrees/minder-trusted-day-fixtures` | `codex/minder-trusted-day-fixtures` | dispatched from `693f315`; no commit or push authorized |
| W0-D | `.worktrees/minder-trusted-day-research` | `codex/minder-trusted-day-research` | dispatched from `693f315`; no commit or push authorized |

This table records source and ownership. It does not claim that a worker completed, tested, integrated, committed, or published its output.

### Local integration receipt — 2026-08-29

Wave 0 is now reconciled in the integration worktree. This receipt supersedes no dispatch-state fact above; it records the later local integration state.

| Work item | Integrated result | Local evidence | Still open |
| --- | --- | --- | --- |
| **W0-A** | proposed ADR-0013, versioned model-neutral contracts, inert feature flags, and contract tests | combined contract and fixture run passed; contract source imports only Foundation and exposes no source-mutation method | ADR acceptance, commit, runtime use, migration, device behavior |
| **W0-B** | 14 synthetic cases covering mixed-source views, relationships, travel milestones, and feature-off behavior | JSON lint passed; production-enum-derived fixture validation caught and corrected `viewCompleteness: complete` to contract v1's `current` before the final green run | real-data behavior, simulator UI, physical workflow, pilot |
| **W0-C** | one source-experience contract for healthy, partial, limited, review, recovery, privacy, travel, accessibility, and feature-off states | every visible state maps to a contract field; local Markdown links pass | rendered UI, VoiceOver workflow, divided-attention observation |
| **W0-D** | refreshed first-party comparable matrix plus hands-on, interview, diary, and decision protocols | vendor claims remain labeled; the protocols preserve observation, participant report, and hypothesis as separate evidence | hands-on trials, interviews, diary pilot, differentiation decision |

Integrated local gates on the exact worktree state:

- focused contract and fixture run: 11 tests, 15 device or parameterized runs, 0 failures or skips;
- full serial `MinderTests`: 388 tests, 392 device or parameterized runs, 0 failures or skips;
- unsigned generic iOS Simulator build: passed;
- fixture JSON lint, local Markdown links, and `git diff --check`: passed; and
- Xcode project file: unchanged; and
- independent local non-Codex adversarial review: four initial concerns were converted into explicit relationship, travel, model-authority, and evidence gates; the final focused review returned `NO MATERIAL FINDINGS`.

Latest exact test receipts after the final documentation review:

- focused contracts and fixtures: `(a local Xcode result bundle)` — 11 of 11 logical tests passed;
- full serial `MinderTests`: `(a local Xcode result bundle)` — 388 of 388 logical tests passed; and
- final unsigned generic iOS Simulator build: passed after both test runs.

Nino accepted ADR-0013 and authorized the shared local baseline on 2026-08-29. The baseline is not pushed. No runtime feature, source adapter, provider call, simulator workflow, physical workflow, participant use, TestFlight distribution, or public release is claimed.

## Contract version 1 freezes these meanings

The ADR and Swift types must preserve the following decisions from the release plan.

| Term | Frozen meaning |
| --- | --- |
| **Configured sources** | the exact source scopes Minder is allowed to read and check; not every calendar, app, account, or commitment in the person's life |
| **Day view** | a named selection of configured sources shown by Today; source membership is its only classification axis |
| **Quick filter** | temporary person, category, or record-kind refinement inside the active Day view; never saved inside source membership |
| **View completeness** | whether every included source has current enough evidence for the visible view |
| **Safety coverage** | whether every configured source has current enough evidence for cross-view conflict checking |
| **Source evidence** | an observed field with exact source identity, occurrence identity when applicable, field meaning, observation time, and source version |
| **Relationship** | one of same commitment, related, separate, conflict, or unresolved; it never deletes or rewrites source evidence |
| **Trusted projection** | a deterministic, privacy-filtered view of the active Day view, source status, commitments, unresolved work, preparation, and readiness |
| **Review proposal** | bounded evidence, exact targets, exact effect, scope, choices, uncertainty, and expiry presented before a Minder-owned change |
| **Decision receipt** | the chosen action, evidence signature, exact scope, result, and Undo or recovery route |

Required user states remain distinct:

```text
all needed evidence current
  -> Sources current

included source unavailable or stale beyond policy
  -> Partial — <source> unavailable
     safety coverage is also limited; Partial is the primary visible warning

excluded configured source unavailable or stale beyond policy
  -> Conflict check limited — <source> unavailable
```

When a source is unavailable, an affected-item count may be unknown. The product must not preserve an old precise count as if it were current.

## The frozen corpus represents the real safety problem

The corpus uses synthetic or sanitized data only. It must include these connected cases, not isolated happy paths:

1. **All sources:** work, personal, family, Minder task, Trip, and selected intake in one day
2. **Saved Work view:** family excluded, with a real cross-view conflict and privacy-safe warning
3. **Saved Family view:** work excluded, with no private work title leaked
4. **Unavailable included source:** visible day becomes partial, safety coverage becomes limited, and the affected count becomes unknown
5. **Unavailable excluded source:** visible day may remain current while conflict checking becomes limited
6. **Inspected mirror:** two provider records may display as one reviewed commitment while both sources remain inspectable
7. **Coincidental overlap:** same time or similar title stays separate
8. **Related task:** preparation or task remains a distinct row linked to one commitment
9. **Material conflict:** boarding, location, timezone, or start facts disagree and cannot be grouped
10. **Changed evidence:** a prior reviewed relationship invalidates and returns to review
11. **Keep separate:** the exact pair stays separate until its evidence signature changes
12. **Flight readiness:** departure, boarding, bag-drop or check-in target, airport-ready time, route buffer, parking or transit buffer, and personal buffer remain separate facts
13. **Ordinary travel:** a non-flight activity retains normal leave-by behavior
14. **Feature off:** existing Today behavior remains reachable without migration loss

The flight expected result works backward from the selected operational milestone. It never uses departure time as a generic event start when boarding, security, check-in, or airport arrival is the real constraint.

## Wave 1 opens only from the shared baseline

After W0-A and W0-B are reconciled and accepted locally, create every Wave 1 worktree from that exact commit. The branch names below are routing names, not evidence that a branch or implementation already exists.

| Lane | Suggested branch | Owned paths | Primary capabilities | Independent exit |
| --- | --- | --- | --- | --- |
| 12. Source adapters | `codex/minder-trusted-day-sources` | `SourceAdapters/*`, `SourceRefresh/*`, narrow EventKit read mapping | TD-40–TD-43 | each configured source reports scope, identity, permission, freshness, completeness, denial, failure, and removal; no mutation method exists |
| 1. Relationships | `codex/minder-trusted-day-relationships` | `CommitmentIntelligence/*`, resolver seam and tests | TD-02–TD-06 | exact, likely, ambiguous, conflicting, rejected, changed, and keep-separate fixtures route deterministically |
| 13. Day views | `codex/minder-trusted-day-views` | `DayViews/*`, `SourceTrustUI/*`, filter controls and tests | TD-44–TD-46 | All/Work/Family scope, status, counts, inspection, recovery, keyboard, and VoiceOver pass without touching central navigation |
| 2. Travel readiness | `codex/minder-trusted-day-travel` | `TravelIntelligence/*`, `TravelService.swift`, `TravelGuidanceView.swift`, tests | TD-07–TD-11, TD-31, TD-39 | airport milestone math and MapKit target pass; generic activities do not regress; live provider and weather remain gated |
| 10. Everyday planning | `codex/minder-trusted-day-planning` | `PlanningIntelligence/*`, reviewed activity, task, shared-list, and routine adapters | TD-24, TD-34–TD-36, TD-50 | capture sources converge on one editable proposal; personal tasks, chores, errands, shopping, packing, meal preparation, and routines preserve exact source/list/assignee/completion authority and remain reversible |
| 3. On-device understanding | `codex/minder-trusted-day-on-device` | existing `OnDeviceAssistant*` or `Assistant/OnDevice/*` and tests | TD-12–TD-14 | real bounded inference and every unavailable, cancellation, timeout, invalid-output, and manual fallback path pass |
| 11. System surfaces | `codex/minder-trusted-day-intents` | `MinderIntents/*`, intent tests, bounded widget or ActivityKit adapters | TD-37–TD-38 | intents open or prepare exact reviewed actions; no intent bypasses review; ActivityKit remains evidence-gated |
| 9. Market and pilot | `codex/minder-trusted-day-pilot-research` | `docs/evidence/research/*` | TD-21 | comparable, interview, and diary receipts distinguish source claims, observed behavior, participant reports, and hypotheses |

Reminders is required inside the source-adapter lane, behind a separate activation flag. EventKit's permission may allow writes at the operating-system boundary even though Minder's adapter exposes only reads. Permission comprehension, denial, loss, and source-unchanged evidence decide when the reader can activate; they do not decide whether the capability belongs in the release program.

### Wave 1 foundation integration receipt — 2026-08-29

The first independent-engine slice is reconciled on `codex/minder-ai-native-release-plan` from exact baseline `b4cc3fd`. It is local source and test evidence only. It does not enable Trusted Day in the app or prove a simulator workflow, physical-device behavior, participant use, distribution, or release.

| Lane | Integrated local result | Evidence on the combined branch | Still open |
| --- | --- | --- | --- |
| **12. Source adapters** | read-only Calendar adapter, stable configured scope, canonical occurrence identity, permission/freshness/completeness states, and immutable refresh ledger | canonical identity matches `ActivityIdentity.occurrenceKey`; focused source tests pass; no source mutation entry point exists | Reminders decision and permission workflow; external provider selection; runtime composition |
| **1. Relationships** | sealed deterministic routing for exact, uncertain, conflicting, reviewed, invalidated, and keep-separate cases | every route is constructed by `RelationshipPolicy`; frozen relationship fixtures and focused tests pass | proposal UI, reviewed graph persistence, local correction memory, projection composition, Undo workflow |
| **13. Day views** | All/saved source-only view state, temporary filters, source list/status presentation, privacy-safe cross-view warning, and accessible controls | mixed included/excluded unavailable, failed, or refreshing regressions keep excluded source names and exact recovery routes private; focused model/presentation tests pass | central navigation, rendered workflows, keyboard and VoiceOver acceptance, included-source recovery mapping |
| **2. Travel readiness** | typed flight classification, source-fact conflict checks, exact-flight airport/profile binding, milestone arithmetic, reviewed fallback, MapKit arrival target, freshness-bound leave plan, and local alert validation | departure-only shortcuts, stale or mismatched evidence, another-flight assumptions, and changed signatures fail closed; ordinary travel tests remain green | review/profile UI and persistence, central wiring, real itinerary/device checks, live provider and weather decisions |
| **10. Everyday planning** | type/paste/dictation-equivalent editable proposals, exact task links, and reviewed routine candidates | blank evidence bindings and ambiguous or missing targets fail closed; focused tests pass | capture/review UI, persistence, routine application and Undo workflow |
| **3. On-device understanding** | one-shot selected-item input, versioned bounded prompt/schema, typed validation, Trusted Day proposal bridge, and explicit manual fallbacks | imported activity targets use the canonical occurrence key; on-device focused tests and unavailable paths pass | feature entry point, physical Foundation Models eligibility/latency/language checks, human review workflow |
| **11. System surfaces** | typed feature-gated requests for Today, exact named Day view, exact review/draft, current leave plan, and display-only ActivityKit seam | a leave-time invocation carries only an opaque app-owned plan ID plus exact target; the router resolves authoritative facts, evidence signature, and freshness; no request has save, schedule, send, or source-write authority | App Intent registration, navigation wiring, Shortcut/Siri/Spotlight checks, ActivityKit entitlement and usefulness decision |
| **9. Market and pilot** | baseline-first comparator runbook, source-mutation receipts, pilot prerequisites, diary fields, and falsifiable proceed/narrow/redirect/stop rules | local links pass; changed vendor claims remain explicitly labeled as claims | approved synthetic accounts, hands-on comparable runs, interviews, consented diary, feature-flagged build, differentiation decision |

Adversarial integration review found and corrected seven defects across its initial and final passes:

1. Calendar evidence used an identity shape that could not resolve through existing exact-item paths.
2. A partial-view status could expose the name of an excluded private source.
3. Planning could create review-ready proposals from blank evidence signatures.
4. A reviewed airport or flight-scoped readiness profile was not bound to its exact flight;
5. the on-device bridge serialized imported activity identity differently from the rest of Minder;
6. a refreshing source outside the active Day view could still reveal its private display name and exact recovery route; and
7. a system caller could supply fresh-looking leave-plan facts instead of resolving an app-owned current plan.

Combined local gates on the reconciled source:

- initial focused Trusted Day and affected legacy suites: 89 logical tests, 99 device or parameterized runs, 0 failures or skips;
- final intent-authority regression: 5 of 5 tests passed; final source-privacy regression: 6 of 6 tests passed;
- final full serial `MinderTests` after both audit fixes: 445 logical tests, 455 device or parameterized runs, 0 failures or skips;
- unsigned iPhone 17 Pro simulator build on iOS 26.5: passed;
- Xcode project, entitlements, and frozen contract files: unchanged by Wave 1 lanes;
- relationship-route ownership and source-mutation boundary scans: passed;
- changed research-document local links and `git diff --check`: passed.

Exact combined receipts:

- initial focused: `(a local Xcode result bundle)`;
- final intent-authority regression: `(a local Xcode result bundle)`;
- final source-privacy regression: `(a local Xcode result bundle)`;
- final full serial: `(a local Xcode result bundle)`; and
- final unsigned simulator build: passed after both test runs.

Wave 2 independent lanes were dispatched only after this final gate. Their work remains separate until inspected and reconciled. The review shell and one Trusted Today projector must compose these feature-off engines before any user-facing claim. Provider writeback, feature-flag enablement, entitlement changes, deployment, App Store work, and push remain unauthorized by this receipt.

## Wave 2 has three integration owners

| Lane | Owns | Opens when | Exit |
| --- | --- | --- | --- |
| **Review experience** | `IntelligenceReview/*`, final `ContentView.swift` wiring, review UI tests | at least one engine passes against contract v1 | every proposal shows evidence, effect, scope, choices, correction, defer or dismiss, Undo, and focus return |
| **Trusted Today integration** | `TrustedProjection/*`, projector composition, feature flags, additive migration, project file changes | source, relationship, and Day-view outputs pass independently | one projection feeds Right Now, Up Next, Later, Tasks, and at most two novel Minder-noticed exceptions |
| **Proactive insights** | `IntelligenceNotices/*`, local suggestion rules, bounded notification fixtures | exact review and recovery routes exist | only current, novel, actionable signals appear; stale, duplicate, unroutable, dismissed, and expired notices do not |

Only the review lane edits `ContentView.swift`. Only the integration owner changes shared enums, the Xcode project, entitlements, migrations, or feature-flag composition after contract v1.

### Wave 2 dispatch receipt — 2026-08-29

Every lane below started from exact local baseline `83a29cc91ad7d12d6d24b963a1ba32f3a825834d`. Each worker owns only new, lane-named files. Central Today composition, shared types, persistence migrations, entitlements, and runtime flag wiring stay with the integration owner after lane review.

| Lane | Worktree | Branch | Dispatched ownership | State recorded here |
| --- | --- | --- | --- | --- |
| **Review and recovery** | `.worktrees/minder-trusted-day-review` | `codex/minder-trusted-day-review` | `IntelligenceReview/*` and focused tests | dispatched; no result, integration, or push claimed |
| **Trusted Today projection** | `.worktrees/minder-trusted-day-projection` | `codex/minder-trusted-day-projection` | `TrustedProjection/*` and focused tests | dispatched; no result, integration, or push claimed |
| **Proactive-signal eligibility** | `.worktrees/minder-trusted-day-notices` | `codex/minder-trusted-day-notices` | `IntelligenceNotices/*` and focused tests | dispatched feature-off; no delivery, persistence, integration, or push claimed |

The notices lane may define pure eligibility and history seams in parallel. It cannot schedule or display anything until the exact review/recovery and projection outputs are integrated. The review worker does not edit `ContentView.swift` during parallel implementation; the integration owner retains the board's final central-wiring responsibility so only one branch changes the existing Today composition.

### Wave 2 feature-off integration receipt — 2026-08-29

All three Wave 2 foundations are reconciled locally on `codex/minder-ai-native-release-plan`. They remain unreachable from the running app. This receipt proves source, focused tests, the full serial unit/service suite, and one unsigned build. It does not prove central Today wiring, a rendered simulator workflow, installation, physical-device behavior, participant use, distribution, or release.

| Lane | Integrated local result | Audit closures and evidence | Still open |
| --- | --- | --- | --- |
| **Review and recovery** | authoritative typed effect resolution, exact-target review state, atomic store seam, fingerprint idempotency, bounded private-safe copy, and recovery receipts that cannot invent Undo | integrated as `cb1f11b` and `c6b508e`; independent re-audit closed forged effect, forged Undo, stale authority, raw-text disclosure, and actionable non-ready-state paths; final focused receipt passed 10 of 10 tests | production schema and store, Today host, effect resolver implementation, local Undo queue bridge, rendered focus return, and runtime flag |
| **Trusted Today projection** | deterministic source-only Day-view composition into existing `TodayCardItem` types; exact source/evidence/occurrence binding; current-source display gating; reviewed relationship presentation; readiness filtering; stable ordering; and fail-closed collision handling | integrated as `54ea1ca`, `59e4a7b`, `1a45aa7`, `06b02a1`, `4c70167`, and `0c3342f`; integration hardening landed as `a252c6e`; final independent audit found no open P0 or P1 | `ContentView` composition, persisted active view or reviewed graph, feature-flag reachability, retained last-known card design, rendered hierarchy checks, and user comprehension |
| **Proactive-signal eligibility** | one immutable authority resolution, current and novel eligibility, closed disclosure templates, exact recovery target and route binding, an atomic claim/history seam, and the two-notice cap | integrated as `51e5d21`, `4488403`, `8cedca6`, and `88daa2a`; independent re-audit closed authority drift, disclosure injection, route ambiguity, and non-atomic claim paths; final focused receipt passed 9 of 9 tests | persistence, notification scheduling, widget or Today delivery, dismissal UI, rendered privacy checks, and runtime flag |

The combined projection audit found and corrected these additional trust defects before the final receipt:

1. a snapshot could name the right scope while carrying evidence from another source or occurrence;
2. duplicate configured scopes or evidence identifiers could crash composition instead of degrading safely;
3. non-current, denied, failed, removed, or retained source records could render as ordinary current cards;
4. an unknown source still named by a saved Day view could be silently ignored;
5. relationship policy could use a caller-supplied stale clock, a future review receipt, a missing application time, or a non-applied result to compose records;
6. overlapping relationships or duplicate card identities could transfer presentation state between records;
7. a foreign source item could masquerade as a Minder-owned task and bypass Day-view membership; and
8. a readiness plan could cite no evidence, duplicate evidence, hidden evidence, or evidence for a different occurrence, or pair the route with the wrong operational milestone.

Final combined local gates on exact source `a252c6e`:

- focused relationship, source-trust, projection, and travel suites: 46 logical tests, 47 device or parameterized runs, 0 failures or skips;
- full serial `MinderTests`: 487 logical tests, 497 device or parameterized runs, 0 failures or skips;
- unsigned iPhone 17 Pro simulator build on iOS 26.5: passed;
- Xcode project, entitlements, and frozen contract fixtures: unchanged by the integration hardening;
- source-mutation scan and `git diff --check`: passed; and
- final independent closure audit: no open P0 or P1 findings.

Exact final receipts:

- focused: `(a local Xcode result bundle)`; and
- full serial: `(a local Xcode result bundle)`.

One earlier attempt stopped before test execution because the named simulator rejected app preflight as busy. Resetting only that simulator and rerunning produced the passing receipts above. That infrastructure attempt is not counted as a product failure or a passing test.

The branch has local commits only. Nothing in this receipt was pushed, installed on hardware, enabled for users, submitted to Apple, or released. Physical, comparable-product, and pilot evidence remain open gates on the exact integrated candidate.

### Wave 3 central Today selection receipt — 2026-08-29

Code commit `9116c3d` adds the one feature-off takeover point for the existing Today hierarchy. `ContentView` still receives the default `TrustedDayFeatureFlags()` and no trusted projection from `MinderApp`, so the running product remains on the existing path.

When `trustedProjectionEnabled` is false, the selector returns the exact legacy presentation, Task objects, and Unscheduled objects. When the integration owner supplies one immutable projection snapshot and enables the flag, the selector accepts it only when all of these are true:

- the projection is current, has complete safety coverage, is not future-generated, and is not expired;
- every timed or all-day row belongs to the selected day;
- every visible combined card retains its exact presented rows and distinct source-evidence bindings;
- together cards account for the complete reviewed relationship evidence, while distinct rows retain one visible member each;
- the complete set of local Tasks and Unscheduled activities is still present; and
- visible primary identities are unique.

The accepted projection replaces the inputs to the existing Right Now, Up Next, Later, informational, Task, and Unscheduled sections. It is not passed through `TodayTravelDuplicateResolver` again and it does not create another timeline. Existing source filters, context filters, review candidates, provenance labels, and travel-guidance lookup consume the same exact member rows.

The independent central audit found two P1 defects before commit. A callable provider could have returned different projections to different sections during one render. A malformed card could have inflated its represented members. The committed fix uses one immutable projection snapshot per `ContentView` value, seals card-member construction inside the projector, binds each presented member to source evidence, and validates the together, distinct-row, and Minder-owned shapes. The re-audit found no remaining P0 or P1.

Final local gates on exact code commit `9116c3d`:

- focused projection, travel-duplicate, mixed-Today, context-filter, and feature-flag matrix: 82 logical tests, 86 device or parameterized runs, 0 failures or skips;
- full serial `MinderTests` with `MinderUITests` explicitly excluded: 490 logical tests, 500 device or parameterized runs, 0 failures or skips;
- unsigned iPhone 17 Pro simulator build on iOS 26.5: passed;
- `git diff --check` and source-mutation scan: passed;
- Xcode project, entitlements, and frozen fixtures: unchanged; and
- final independent closure audit: no open P0 or P1 findings.

Durable local receipts:

- focused: `.artifacts/test-results/trusted-today-seam-9116c3d-focused.xcresult`; and
- full unit: `.artifacts/test-results/trusted-today-seam-9116c3d-full-unit.xcresult`.

One broader command accidentally included the full legacy `MinderUITests` catalog. It was stopped after 1,252 seconds once the live result already showed 24 passes, 10 failures across existing UI surfaces, and one canceled case. No case enabled the Trusted Day projection. The temporary result was `(a local Xcode result bundle)` and was later pruned by Xcode. This attempt is a failed and interrupted UI receipt. It is neither a simulator pass nor a diagnosed product regression. A dedicated feature-on hierarchy fixture, accessibility run, and causal review of any relevant legacy UI failure remain open.

Still open: a production snapshot owner, source adapters and refresh, persisted Day views and relationship graph, source-status UI, retained last-known design, the review host, notice delivery, a feature-on rendered fixture, physical-device workflows, comparable-product research, diary evidence, pilot use, flag enablement, distribution, and release. Nothing in this slice was pushed, installed on hardware, enabled for users, distributed, submitted, or released.

### Wave 4 dispatch receipt — 2026-08-29

The pre-existing source, Day-view, travel, planning, on-device, intent, relationship, and research lane commits were mechanically checked with `git cherry` and are already patch-equivalent in `codex/minder-ai-native-release-plan`. Their historical worktrees remain preserved. Wave 4 therefore starts only the missing integration and evidence work from exact baseline `7e8eb81`.

| Lane | Worktree and branch | Exclusive ownership | Stop before |
| --- | --- | --- | --- |
| **Runtime assembly** | `.worktrees/minder-trusted-day-runtime-assembly` on `codex/minder-trusted-day-runtime-assembly` | pure source-neutral projection assembly under `TrustedProjectionRuntime/*` plus dedicated unit tests | `ContentView`, `MinderApp`, EventKit calls, permissions, persistence, schema, flags, project settings, source mutation, or push |
| **Feature-on UI proof** | `.worktrees/minder-trusted-day-ui-proof` on `codex/minder-trusted-day-ui-proof` | one DEBUG-only projection fixture, narrow `MinderApp` injection, fixture support, and one named UI test | production enablement, `ContentView`, shared contracts, persistence, unrelated UI repair, full UI catalog, device install, or push |
| **Market baseline** | `.worktrees/minder-trusted-day-market-baseline` on `codex/minder-trusted-day-market-baseline` | one current official-source market baseline and only necessary comparable-matrix corrections | signup, trial, purchase, account connection, permission grant, hands-on claim, product code, release-plan rewrite, or push |

Each lane is local and independently owned. Dispatch proves only that the worktrees and instructions exist. It does not prove implementation, tests, market differentiation, simulator behavior, device behavior, human understanding, merge, push, enablement, distribution, or release.

### Wave 4 integration receipt — 2026-08-29

The three Wave 4 lanes are integrated locally on `codex/minder-ai-native-release-plan`. Production behavior remains feature-off.

| Lane | Integrated commits | What the exact integrated source now contains | What remains unproven |
| --- | --- | --- | --- |
| **Runtime assembly** | `7220637`, `6d8ff41` | one source-neutral, value-only owner that combines the refresh ledger, selected Day view, exact source rows, Minder-owned rows, reviewed relationships, and readiness plans into one immutable projection; duplicate, unknown, mismatched, future, and wrong-day inputs fail closed | production snapshot ownership, refresh scheduling, persistence, permissions, physical use, or enablement |
| **Feature-on UI proof** | `b0f6787`, `32c42fc` | one explicit DEBUG launch fixture that feeds the existing Today hierarchy; fixed evidence and decision identities; one grouped two-source commitment; both contributing source filters; one informational row that cannot lead Today | normal production enablement, accessibility completion, device behavior, human comprehension, or broader UI regression |
| **Market baseline** | `d4638d7` | a first-party vendor-claim baseline across calendar sets, sync and mirror handling, task/calendar scheduling, household systems, day planners, and travel specialists; exact hands-on falsification tasks start with Apple Calendar/Focus and Fantastical | connected-account behavior, permission and privacy behavior, observed comparator outcomes, interviews, diary use, willingness to pay, or a proven right to win |

The independent runtime audit found one P1 before integration: a prior-day event ending exactly at midnight could enter the selected day. Commit `6d8ff41` makes day membership half-open and adds a boundary test. The independent UI audit rejected the first green fixture because its records could cross into tomorrow late at night and its source-filter check only proved that menu buttons existed. Commit `32c42fc` fixes the time and identity determinism, selects Family and School in turn, and proves the same single grouped commitment remains visible. Both re-audits found no remaining P0 or P1.

Final serialized gates on exact integrated UI commit `32c42fc`:

- focused projector and runtime assembly: 32 tests, 0 failures or skips;
- full serial `MinderTests` with `MinderUITests` excluded: 497 logical tests, 507 device or parameterized runs, 0 failures or skips;
- named `MinderUITests.testTrustedDayProjectionUsesTheExistingTodayHierarchy` on iPhone 17 Pro simulator, iOS 26.5: 1 pass in 24.383 seconds;
- unsigned iPhone 17 Pro simulator build: passed;
- `git diff --check`: passed;
- Xcode project, entitlements, and schema scan: unchanged; and
- source-mutation scan: no production write authority added. The UI fixture writes only its isolated `Minder.UITests.Calendar` selection in a DEBUG test launch.

Durable local receipts:

- focused: `.artifacts/test-results/trusted-day-wave4-focused-32c42fc.xcresult`;
- full unit: `.artifacts/test-results/trusted-day-wave4-full-unit-32c42fc.xcresult`; and
- named UI: `.artifacts/test-results/trusted-day-wave4-ui-32c42fc.xcresult`.

Earlier worker runs remain adverse or inconclusive evidence, not hidden successes. Two UI attempts failed while diagnosing an incorrect provenance assertion and a disconnected Calendar fixture. The next green UI run was rejected by audit as time-dependent and too weak. One worker-local full unit run overlapped the UI simulator and ended after 232 passes with a terminated runner; it was not treated as a product failure or a suite pass. The final receipts above were produced serially from the integrated branch and supersede those attempts only for the exact gates they reran.

Nothing in Wave 4 was pushed, installed on hardware, enabled for users, distributed, submitted to Apple, or released. The simulator result is not physical-device use or human acceptance. The market baseline is desk research, not observed differentiation.

### Wave 5 dispatch receipt — 2026-08-29

Wave 5 starts from exact local baseline `3abbb84`. The lanes are deliberately separate: one owns the Calendar read snapshot, one owns local Day-view preferences, and one owns presentation-only trust status.

| Lane | Worktree and branch | Exclusive ownership | Stop before |
| --- | --- | --- | --- |
| **Projection snapshot owner** | `.worktrees/minder-trusted-day-snapshot-owner` on `codex/minder-trusted-day-snapshot-owner` | retained raw Calendar read snapshot, exact evidence-to-row mapper, immutable production projection owner, and focused tests | `ContentView`, `MinderApp`, flags, persistence, permission requests, EventKit writes, contracts, project settings, entitlements, install, or push |
| **Day-view preferences** | `.worktrees/minder-trusted-day-view-preferences` on `codex/minder-trusted-day-view-preferences` | versioned local Codable state for saved source-only views and active saved-view ID, runtime-built All sources, reset, and focused tests | SwiftData schema or migration, sync, Calendar selection, temporary-filter persistence, central UI, flags, install, or push |
| **Trust/status surface** | `.worktrees/minder-trusted-day-trust-surface` on `codex/minder-trusted-day-trust-surface` | presentation-only authority gate and reusable active-view, source-status, inspection, recovery, privacy-safe conflict, and accessibility surface | production mounting, `ContentView`, `MinderApp`, adapters, persistence, raw private conflict data, direct recovery execution, flags, install, or push |

The Day-view lane uses local preferences because saved views are presentation configuration. A SwiftData migration remains reserved for persistent relationships, decision receipts, or personal-sync integration. The trust surface cannot certify legacy, future, expired, mismatched-view, or mismatched-scope content as current. The snapshot owner cannot recreate provenance from display rows or omit a selected unavailable source to make coverage look complete.

Dispatch proves only branch, worktree, scope, and instruction state. It does not prove implementation, focused tests, full regression, simulator behavior, accessibility, physical use, persistence recovery, production wiring, enablement, push, distribution, differentiation, or release.

### Wave 5 local integration receipt — 2026-08-29

Wave 5 is reconciled on `codex/minder-ai-native-release-plan` at exact product source `3ae2629`. It remains local, disabled, and unmounted. No push, device install, participant use, distribution, or release is claimed.

| Lane | Integrated result | Audit corrections closed | Still open |
| --- | --- | --- | --- |
| **Projection snapshot owner** | `CalendarRefresh` retains the exact raw EventKit values in memory; one mapper binds each raw occurrence to its evidence; one owner projects the selected day without source mutation | unread-day coverage can no longer certify an empty day; `unavailableCalendarIDs` overrides contradictory current input; partial left or right day coverage now stays authorized but visibly incomplete, emits no records, and keeps an opaque recovery route | the refresh receipt still needs the exact selected Calendar IDs before a production mount can bind an old read to a changed selection |
| **Day-view preferences** | versioned local Codable state persists saved exact source views and the active saved-view ID; All sources is rebuilt at runtime; temporary filters remain in memory | reserved All-sources ID collision and direct malformed `.saved + .allConfigured` restoration now fail closed; missing source IDs remain exact rather than broadening | no editor or production mount; persistence recovery has deterministic tests, not a relaunch UI or physical receipt |
| **Trust/status surface** | one presentation seam validates projection authority, active scope, source identity, counts, freshness, conflicts, privacy, picker state, and typed recovery before rendering reusable SwiftUI | dangling membership, stale picker options, invalid conflict routes, excluded-source leakage, unreachable included recovery, invalid counts, future or missing current observations, and vague or broken recovery copy now fail closed or render exact safe status | the surface has no production call site; source inspection and Day-view management need real routes before mounting |

The integrated tests ran serially on the exact source above:

- focused Day-view, Calendar snapshot/mapper/owner, runtime projector, and trust presentation set on iPhone Air, iOS 26.5: 73 passed, 0 failed or skipped;
- full `MinderTests` target on the same simulator: 534 logical tests, 544 device or parameterized runs, 0 failed or skipped;
- named `MinderUITests.testTrustedDayProjectionUsesTheExistingTodayHierarchy` on the same simulator: 1 passed, 0 failed or skipped;
- unsigned iPhone Air simulator build: succeeded with 0 errors or warnings;
- `git diff --check`, secret-pattern scan, source-write scan, and changed-file scope scan: passed; and
- Xcode project, entitlements, persistence schema, `ContentView`, and `MinderApp`: unchanged.

Durable local receipts:

- focused: `.artifacts/test-results/trusted-day-wave5-focused-rerun-3ae2629.xcresult`;
- full unit: `.artifacts/test-results/trusted-day-wave5-full-unit-3ae2629.xcresult`;
- named UI: `.artifacts/test-results/trusted-day-wave5-ui-regression-3ae2629.xcresult`; and
- unsigned build: `.artifacts/build-results/trusted-day-wave5-unsigned-3ae2629.xcresult`.

The first integrated focused attempt is preserved separately at `.artifacts/test-results/trusted-day-wave5-focused-3ae2629.xcresult`. It compiled, then the iPhone 17 Pro simulator rejected the test runner as Busy during preflight. It recorded no product test pass and is infrastructure failure evidence, not a product failure or suite pass. The valid 73-test rerun used a separate free simulator and a new result path.

Read-only Wave 6 exploration found three mount gates. `CalendarRefresh` must bind the exact selected Calendar IDs to the read receipt. Today and the trust surface must consume one held immutable projection instead of computing separate results. The mounted surface must provide a real source-inspection route and omit unavailable Day-view management rather than exposing dead controls. Feature flags remain production-off until those gates and the named DEBUG-only accessibility scenarios pass.

### Wave 6A dispatch receipt — 2026-08-29

Wave 6A starts from exact local baseline `b795a13`. It closes mount prerequisites in three isolated lanes before any `ContentView` or `MinderApp` integration begins.

| Lane | Worktree and branch | Exclusive ownership | Exit and stop boundary |
| --- | --- | --- | --- |
| **Refresh selection receipt** | `.worktrees/minder-trusted-day-refresh-receipt` on `codex/minder-trusted-day-refresh-receipt` | exact selected Calendar IDs on `CalendarRefresh`, owner binding, narrow initializer call sites, focused tests | stale old-selection reads, missing or extra IDs, and changed selection cannot certify current; stop before UI, flags, persistence, permission changes, EventKit writes, project settings, install, or push |
| **Flags-off mount gate** | `.worktrees/minder-trusted-day-mount-gate` on `codex/minder-trusted-day-mount-gate` | one pure render decision, optional unavailable management callback, focused tests | any required flag off renders nothing new; all-on may return the exact trusted or unavailable presentation; stop before `ContentView`, `MinderApp`, state mutation, adapters, persistence, install, or push |
| **Deterministic trust scenarios** | `.worktrees/minder-trusted-day-ui-scenarios` on `codex/minder-trusted-day-ui-scenarios` | DEBUG-only immutable current, saved, refreshing, private-limited, and dangling-partial bundles plus focused tests | stable synthetic scenarios prove scope and privacy without Calendar reads, launch wiring, persistence, source mutation, real data, install, or push |

All three worktrees were observed clean at `b795a13` when dispatched. The later central mount is deliberately not assigned yet. It waits for these lanes to integrate and pass together, then must hold one immutable result for both Today and source status, provide a real source-inspection destination, keep DEBUG fixture precedence explicit, and remain disabled by default.

### Wave 6A local integration receipt — 2026-08-29

Wave 6A is reconciled locally at exact product source `46dc21d`. It closes the three mount prerequisites without mounting the feature in `ContentView` or `MinderApp`. Production flags remain false. No push, hardware install, participant use, distribution, or release is claimed.

| Lane | Integrated result | Audit correction | Still open |
| --- | --- | --- | --- |
| **Refresh selection receipt** | every `CalendarRefresh` carries the full requested Calendar selection; the snapshot owner requires an exact, order-independent match before records can appear | old, missing, extra, empty, and unconfigured reads now become status-only; an explicitly unavailable source still wins | a source-age policy is not yet defined, so a once-current read can otherwise remain current indefinitely |
| **Flags-off mount gate** | one pure gate requires all four source, health, Day-view, and projection flags; any missing flag returns no new surface | legacy or mismatched authority becomes explicit unavailable; `nil` management removes the dead control throughout the surface | no central runtime, source-inspection callback owner, or validated recovery owner is mounted yet |
| **Deterministic trust scenarios** | five DEBUG-only bundles carry one exact projection/store pair, fixed identities, explicit day, clock, and calendar, plus expected status, privacy, source labels, and opaque routes | a drifting default clock, contradictory unavailable-refreshing state, and self-confirming expectations were removed | launch arguments, mounted UI, accessibility inspection, physical behavior, and human acceptance remain unproved |

Serial proof on the exact integrated source:

- focused refresh, snapshot-owner, Day-view, projection, trust-presentation, mount-gate, and scenario set on iPhone Air, iOS 26.5: 78 passed, 0 failed or skipped;
- full `MinderTests` target on the same simulator: 548 logical tests and 558 device or parameterized runs, 0 failed or skipped;
- named `MinderUITests.testTrustedDayProjectionUsesTheExistingTodayHierarchy`: 1 passed, 0 failed or skipped;
- clean unsigned simulator build: succeeded with 0 errors; it surfaced 70 existing Swift concurrency warnings in files outside the Wave 6A change set, so this receipt does not claim a warning-free build; and
- `git diff --check` and changed-file scope checks passed; `ContentView`, `MinderApp`, the Xcode project, entitlements, and the persistence schema stayed unchanged.

Durable local receipts:

- focused: `.artifacts/test-results/trusted-day-wave6a-focused-46dc21d.xcresult`;
- full unit: `.artifacts/test-results/trusted-day-wave6a-full-unit-46dc21d.xcresult`;
- named UI: `.artifacts/test-results/trusted-day-wave6a-ui-regression-46dc21d.xcresult`; and
- unsigned build: `.artifacts/build-results/trusted-day-wave6a-unsigned-46dc21d.xcresult`.

Earlier lane-local bundles remain adverse or inconclusive evidence. Two scenario runs passed 21 of 22 tests because the test contract confused an absent route with `.none`; the final explicit absent-or-opaque contract supersedes them for that gate. One scenario build used a workspace path that does not exist and never tested product behavior. Two refresh attempts produced incomplete bundles, and a later refresh test failed only because it asserted an order the product does not promise. None is relabeled as a product pass or failure.

### Freshness is a production enablement blocker

The integrated read receipt proves which sources and interval were read. It does not say how long that read remains trustworthy. `CalendarRefresh.fetchedAt` has no accepted age limit, the projector can rebuild old evidence with a later `generatedAt`, and `expiresAt` is currently absent. A long-running app could therefore treat “read once” as “current now.”

This does not change current users because production flags remain false. It is a P0 stop before any production enablement. Wave 6B may mount a disabled runtime and deterministic DEBUG seeds, but the production runtime must fail closed until a separate freshness authority supplies an evidence-backed validity decision. The UI cannot invent a timeout. Rebuilding a projection must not make its source observation newer.

The chosen central shape is one `ContentView`-owned runtime that holds one immutable pair:

```text
Trusted Day runtime
├── exact DayViewStore
└── exact TrustedTodayProjector.Result
    ├── existing Today selector
    └── source-status mount gate
```

The runtime may compose an already-completed read. It may not call EventKit, parse opaque routes, silently ignore stale actions, or write a source. A DEBUG seed must carry both values and have explicit precedence. Production remains legacy Today plus no new trust surface until the complete flag gate and freshness authority both pass.

### Wave 6B dispatch receipt — 2026-08-29

Wave 6B starts from exact local baseline `8b9839f`. Three independent lanes close the contracts the central mount will consume. `ContentView` and `MinderApp` remain unassigned until these lanes integrate and pass together.

| Lane | Worktree and branch | Exclusive ownership | Exit and stop boundary |
| --- | --- | --- | --- |
| **Held runtime pair** | `.worktrees/minder-trusted-day-runtime-core` on `codex/minder-trusted-day-runtime-core` | one main-actor runtime holding the exact `DayViewStore` and projection result; explicit freshness authority; selected unavailable placeholders; owned-record day filtering; write-first view selection; focused tests | no EventKit call, DEBUG seed, recovery execution, UI, production flag, permission, source write, project, schema, install, or push |
| **Total recovery routing** | `.worktrees/minder-trusted-day-recovery-router` on `codex/minder-trusted-day-recovery-router` | exact current-presentation route validation and typed owner decisions for refresh, setup, inspection, exact review, unsupported, and stale actions | no callback execution, opaque-ID parsing, private-field output, UI change, preference change, source access or write, install, or push |
| **Exact DEBUG seed** | `.worktrees/minder-trusted-day-debug-seed` on `codex/minder-trusted-day-debug-seed` | projection-plus-store seed for the existing relationship fixture and five named scenarios; explicit argument precedence; isolated four-flag enablement; focused tests | no `ContentView`, `MinderApp`, UI-test target, Calendar read, persistence, production default, install, or push |

All three worktrees were created clean at `8b9839f`. Dispatch proves only isolated ownership and instruction state. It does not prove implementation, integration, runtime mounting, simulator UI, accessibility, physical behavior, pilot value, freshness policy acceptance, differentiation, or release.

### The central mount has two authority decisions, not one

Wave 6B review found that the current mount contract joins two separate questions:

```text
held projection + exact Day-view store
├── source-status authority: may Minder explain what was read and what is missing?
└── Today-content authority: may that result replace the existing Today rows?
```

A partial, refreshing, or privacy-limited result can be valid source-status evidence while remaining ineligible to replace Today. Requiring `.trustedProjection` Today authority before showing source status would hide the warning precisely when the legacy Today fallback is necessary. Scenario fixtures that force trusted Today authority do not prove this real composition.

The mount must therefore validate the exact held pair once, then derive the two decisions independently. A valid partial pair may render honest status beside legacy Today. A future, expired, mismatched, or malformed pair renders neither trusted status nor trusted Today. The status surface may never call an incomplete view current, and the Today selector may never treat a visible warning as permission to take over.

### Today takeover must preserve the existing product before it can simplify it

The existing selector proves exact Task and Unscheduled membership, but that is not enough for central mounting. Trusted Today takeover stays disabled until a pure preservation gate proves all of these on the same selected day:

- every legacy scheduled Minder activity identity remains represented;
- every reviewed Trip segment that legacy Today would show remains represented;
- a non-All person filter cannot be bypassed by trusted output;
- local activity appearance remains applied; and
- a reviewed Calendar destination remains available to travel guidance.

The smallest safe first mount may fall back to legacy Today whenever one of these inputs cannot yet be represented. It may still show a separately authorized source-status warning from the same held pair. It must not broaden a filter, discard a local overlay, invent a Trip adapter, or hide missing rows to make takeover succeed.

### Wave 6C prerequisite dispatch — 2026-08-29

The two pure prerequisite lanes are dispatched before central mounting so their authority checks can be reviewed independently. The central mount remains unassigned until Wave 6B and both prerequisite lanes integrate and pass together.

| Lane | Worktree, branch, and base | Exclusive ownership | Required proof before central mounting |
| --- | --- | --- | --- |
| **Source-status authority split** | `.worktrees/minder-trusted-day-source-status-authority` on `codex/minder-trusted-day-source-status-authority`, base `0f68aa3` | pure trust-presentation and mount-gate decision types plus focused test call sites | a valid partial, refreshing, privacy-limited, or current pair can explain source status without Today takeover; mismatched or expired pairs fail unavailable; no source call or mutation |
| **Today preservation gate** | `.worktrees/minder-trusted-day-takeover-preservation` on `codex/minder-trusted-day-takeover-preservation`, base `0164f6f` | pure selector-side expanded-member preservation plus focused tests | one reviewed combined card may preserve multiple exact members; any missing, extra, changed, or duplicate scheduled Minder, Trip, person-filtered, appearance, or reviewed-destination value returns legacy unchanged |
| **Central disabled mount** | not dispatched | `ContentView`, `MinderApp`, exact held-runtime ownership, source inspection host, DEBUG launch wiring, and named UI/accessibility scenarios | all flags off preserves the current app exactly; named DEBUG scenarios prove one held pair, real partial fallback, total recovery, and existing Today hierarchy; production defaults remain off |

The first two lanes were dispatched in parallel. Dispatch proves only isolated ownership and instructions. It does not prove implementation, tests, integration, mount behavior, accessibility, physical use, or human acceptance. The central disabled mount starts only after both are integrated. Freshness-policy acceptance remains a separate P0 before production enablement even if every DEBUG scenario passes.

### Wave 6B and Wave 6C feature-off integration receipt — 2026-08-29

The runtime and both authority gates are integrated locally through exact source `9845cb9`. They remain unmounted. `ContentView`, `MinderApp`, the Xcode project, entitlements, and the persistence schema are unchanged from the Wave 6B baseline. No push, install, device workflow, participant use, distribution, or release is claimed.

| Integrated lane | Local commits | Result on exact integrated source | Remaining stop |
| --- | --- | --- | --- |
| **Held runtime pair** | `0b0f445`, `7527059`, `8715638` | one observable main-actor owner holds the exact projection and Day-view store; missing or invalid freshness, selection mismatch, duplicate metadata, and disabled prerequisite flags clear the pair; view selection persists first, rechecks the original receipt against a current clock, and cannot mint a new deadline | no accepted production freshness policy; nonempty relationship/readiness flag-off inputs are code-reviewed but lack dedicated output tests |
| **Total recovery routing** | `a2a315d`, `0164f6f` | current exact presentation authority is required; source actions and conflict review have separate opaque-route authority; empty, stale, unknown, cross-authority, and duplicate routes produce visible non-mutation decisions | the central host is not mounted; exact review and unsupported Day-view editing have no product owner yet |
| **Exact DEBUG seed** | `01803b7`, `0f68aa3` | named scenarios carry one exact projection/store pair with fixed UTC day, clock, and calendar; malformed and duplicate arguments fail closed; the legacy result-only path cannot consume named or mixed launches | launch wiring and rendered accessibility scenarios remain open |
| **Source-status authority** | `f8fb27e` | a valid exact partial, refreshing, privacy-limited, or current pair may explain source status while Today remains legacy; future, expired, malformed, or mismatched pairs fail unavailable | an old receipt with no lifecycle expiry can still look current, so production enablement remains stopped |
| **Today takeover preservation** | `896952a`, `9845cb9` | takeover compares every expanded trusted member with every fully resolved legacy member; reviewed grouping may compact exact rows, while any missing, extra, duplicate, changed, person-filtered, appearance, destination, scheduled Minder, or Trip value returns legacy unchanged | the runtime has no exact Trip input and raw Calendar mapping lacks local overlays, so those states intentionally keep legacy Today |

Serialized local proof on exact source `9845cb9`:

- focused projector, runtime, recovery, DEBUG seed, source-status, mount-gate, and scenario suites on iPhone Air, iOS 26.5: 100 passed, 0 failed or skipped;
- full `MinderTests` target on the same simulator: 577 logical tests and 587 device or parameterized runs, 0 failed or skipped;
- `git diff --check`: passed; and
- changed-file inspection: no `ContentView`, `MinderApp`, project, entitlement, or schema change.

Durable local receipts:

- focused: `.artifacts/test-results/trusted-day-wave6bc-focused-9845cb9.xcresult`; and
- full unit: `.artifacts/test-results/trusted-day-wave6bc-full-unit-9845cb9.xcresult`.

The existing legacy relationship UI fixture is not counted as a regression pass on this source. Its trusted projection contains rows while its legacy Calendar fixture contains none, so the new preservation gate correctly refuses takeover. A separate DEBUG-only fixture-alignment lane is dispatched from `80e494f` in `.worktrees/minder-trusted-day-legacy-fixture-alignment`. It must derive both sides from one deterministic fixture and pass the named UI test before the central mount is assigned. The gate will not be weakened to make the old fixture green.

### Wave 6C fixture alignment and Wave 7 central dispatch receipt — 2026-08-29

The DEBUG fixture mismatch is closed and integrated locally as `c2cc2e4`. The repair does not weaken the Today preservation gate. It derives the trusted projection and legacy Calendar rows from one deterministic builder, preserves Family and School as My Day sources, keeps the informational reminder in a distinct Reference source, rejects malformed or mixed launch arguments, and caches the legacy launch instant so the two DEBUG entry points cannot straddle midnight.

Independent read-only review found no selector, runtime-pair, launch-boundary, or changed-file-scope defect. `ContentView`, `MinderApp`, the Xcode project, entitlements, and the persistence schema remained unchanged by this prerequisite.

Serialized proof on exact integrated source `c2cc2e4`, using iPhone 17 Pro on iOS 26.5:

- fixture and preservation suites: 30 passed, 0 failed or skipped; and
- named `MinderUITests.testTrustedDayProjectionUsesTheExistingTodayHierarchy`: 1 passed, 0 failed or skipped.

Durable local receipts:

- focused: `.artifacts/test-results/trusted-day-fixture-integration-focused-c2cc2e4.xcresult`; and
- named UI: `.artifacts/test-results/trusted-day-fixture-integration-ui-c2cc2e4.xcresult`.

Wave 7 is now dispatched from this exact source in `.worktrees/minder-trusted-day-central-mount` on `codex/minder-trusted-day-central-mount`. Its bounded ownership is the `ContentView`-owned held runtime, the trust-surface host, total recovery handling, exact DEBUG launch wiring, and focused rendered and accessibility proof. It may consume the existing Calendar refresh but may not perform a second source read, mint a freshness timeout, add Trip data, expose Day-view management without an owner, mutate a source, edit the schema or entitlements, enable production flags, install, push, distribute, or release.

Dispatch is not implementation proof. Production remains exact legacy Today with no Trusted Day surface because all four production flags are still false and no accepted freshness policy exists.

### Wave 7 feature-off central mount integration receipt — 2026-08-29

The central mount is integrated locally through exact source `482275c`. It is still disabled for production. This receipt proves source, tests, named simulator workflows, and one unsigned simulator build. It does not prove installation, physical-device behavior, VoiceOver speech order, comparable-product use, participant use, distribution, or release.

The integration landed as these local commits:

- `e8b8a5b` mounts one `ContentView`-owned held runtime, source-status host, recovery routes, and exact DEBUG launch seam;
- `23ac12b` rejects mixed named and legacy DEBUG launches;
- `c33b05c` makes degraded status wrap, removes repeated scope counts, and derives the DEBUG Calendar state from the exact trusted pair;
- `a1a04af` makes one process-lifetime seed feed both runtime and Calendar fixture;
- `8da1cc3` scrolls source rows into reach at Accessibility XXXL;
- `58c9b0c` scrolls the recovery control into reach before tapping; and
- `482275c` removes the four warnings introduced during mounting and restores the prior clean-build warning count.

The mounted behavior is deliberately narrow:

```text
existing completed Calendar refresh receipt
  -> one held DayViewStore + TrustedTodayProjector.Result pair
     ├── source-status authority -> explain current, refreshing, partial, or limited
     └── Today-content authority -> preserve exact legacy rows or keep legacy Today
```

- The runtime consumes `CalendarSetupModel.lastCalendarRefresh`; it does not perform a second EventKit or provider read.
- A missing receipt, nil freshness authority, future or expired authority, malformed pair, or failed preservation gate clears trusted content. Production supplies nil freshness and default-false flags, so current users see exact legacy Today and no trust surface.
- The source-status surface sits after Calendar attention and before Filters. It can explain a valid partial or limited state while Today remains legacy.
- Recovery uses the existing read-only Calendar refresh, setup, source inspection, or exact-review route. Unknown, stale, cross-authority, or unsupported routes fail visibly and do not mutate a source.
- Trip absence, person-filter mismatch, local appearance or destination mismatch, missing or extra members, and unsupported Day-view selection retain legacy Today.
- A named DEBUG scenario supplies one immutable projection/store/Calendar pair. Mixed or duplicate arguments fail closed, and a legacy launch takes one clock and calendar snapshot for the whole process.

Independent UI review first found a truncated refreshing label, repeated counts that hid the day, and a contradictory DEBUG connect-calendar banner. Those defects were corrected before integration. The final normal-size review showed Filters and the first Today content remain scannable; the privacy-limited state names only `another configured source`. Accessibility XXXL wraps and remains scrollable without clipping. VoiceOver speech order is still unverified.

Serial proof on exact source `482275c`:

- focused runtime, scenario, authority, recovery, fixture, and presentation suites on iPhone 17 Pro, iOS 26.5: 70 passed, 0 failed or skipped;
- full `MinderTests` on the same simulator: 582 logical tests and 592 device or parameterized runs, 0 failed or skipped;
- four named Trusted Day UI tests on iPhone Air, iOS 26.5: 4 passed, 0 failed or skipped; each test launches both standard and Accessibility XXXL variants;
- existing Today hierarchy UI: 1 passed, 0 failed or skipped;
- clean unsigned generic iOS Simulator build: succeeded with 0 errors and 70 warnings, matching the prior clean Wave 6A warning count; this is not a warning-free claim; and
- `git diff --check` and changed-file scope passed; the Xcode project, entitlements, and persistence schema remained unchanged.

Durable local receipts:

- focused: `.artifacts/test-results/trusted-day-wave7-final-focused-482275c.xcresult`;
- full unit: `.artifacts/test-results/trusted-day-wave7-final-full-unit-482275c.xcresult`;
- standard and Accessibility XXXL UI scenarios: `.artifacts/test-results/trusted-day-wave7-final-ui-standard-and-xxxl-482275c.xcresult`;
- existing Today hierarchy: `.artifacts/test-results/trusted-day-wave7-final-ui-hierarchy-482275c.xcresult`; and
- unsigned build: `.artifacts/build-results/trusted-day-wave7-final-unsigned-482275c.xcresult`.

Earlier UI runs remain adverse or diagnostic evidence. They exposed the mixed launch, unreadable result bundle, truncated status, contradictory seed banner, off-screen source-row assertion, and off-screen recovery assertion. Two integration reruns were stopped after XCTest waited indefinitely on the off-screen recovery tap; their incomplete bundles are not counted as product failures or passes. The final scroll-aware exact-commit receipt supersedes them for this gate without deleting the adverse record.

The production stop remains unchanged. No accepted Calendar freshness age or expiry policy exists, no rendered exact conflict-review scenario is in the four-scenario UI set, real Trip and every local overlay do not yet enter the held runtime pair, and VoiceOver, physical use, hands-on comparables, interviews, and a diary pilot remain open. No flag, source permission, entitlement, install, distribution, App Store state, or public product claim changed.

## Gated lanes stay useful without becoming runtime

| Lane | Work allowed now | Stop before |
| --- | --- | --- |
| Personal sync | additive schema and conflict fixtures aligned to ADR-0011 | CloudKit container, entitlement, migration, or multi-device launch |
| Household approval | deny-first authority and two-person decision fixtures aligned to ADR-0012 | service, identity, invitation, or shared runtime |
| Cloud and ingress | provider-neutral envelope, consent, replay, revoke, retention-state, and deletion fixtures | credentials, SDK, endpoint, deployment, mailbox, or hosted model |
| Live travel and weather | capability comparison, data contract, freshness and attribution fixtures | provider account, purchase, API call, or release dependency |
| External actions | exact handoff and draft contracts | send, book, change, cancel, pay, check in, unlock, navigate automatically, or source writeback |

Any runtime step needs its named accepted decision and a separate authorization. The local Trusted Day release does not silently inherit that authority.

## Each lane reports the same receipt

Every handoff must state:

```text
lane and capability IDs
worktree and branch
base contract commit and contract version
owned files changed
behavior implemented
focused commands run and exact result
full commands run and exact result
evidence layer proven
evidence layers still open
contract change requested, if any
stop condition reached, if any
commit, push, merge, build, install, distribution, and acceptance state
```

Allowed evidence labels are precise:

- **source present** — files exist and were inspected
- **focused tests pass** — named deterministic cases passed
- **full local suite passes** — the full serial local suite passed on exact source
- **simulator workflow passes** — named UI flow passed on a named simulator
- **build passes** — one target compiled; it does not prove tests, signing, installation, or behavior
- **physical workflow passes** — named behavior passed on named hardware and build
- **pilot report** — a named person reported an outcome; it is not mechanically verified
- **distribution state** — archive, upload, Apple processing, review, tester availability, installation, launch, and acceptance stay separate

## Contract changes stop the lane

A lane that needs a shared type change does not edit the type in place.

It submits:

1. the exact missing use case;
2. a fixture that cannot be represented;
3. the smallest contract delta;
4. compatibility and migration effect;
5. affected lanes; and
6. proposed version bump.

The integration owner accepts or rejects the change. Accepted changes land with the fixture and migration note before dependent lanes continue.

An engine may return `unsupported`, `unresolved`, `ambiguous`, or `unavailable`. It may not broaden access, guess a target, reveal private evidence, or create a write path to satisfy its UI.

## The release gate measures trust, not output volume

The complete outcome gates live in the release plan. These are the blocking summaries:

- no source record is created, edited, completed, merged, deleted, rescheduled, or silently hidden by the trusted-projection path;
- every visible combined fact can reveal its exact source and observation time;
- included-source failure never looks current;
- excluded-source failure never claims conflict checking is complete;
- ambiguous or conflicting records never group automatically;
- cross-view warnings reveal no private field;
- travel readiness uses the reviewed operational milestone;
- every accepted Minder-side decision has exact scope and Undo or recovery;
- the manual path remains complete when the model is unavailable;
- the active Day view, its scope, its safety state, and the route to All sources are understandable in the pilot;
- hands-on comparable evidence tests whether a conventional calendar set already solves the job with less effort; and
- the exact release candidate passes local, simulator, physical, pilot, and distribution gates without treating one as proof of another.

Counts of candidates, suggestions, or generated fields are diagnostics. They are not release outcomes.

## What would stop or redirect the program

Pause feature expansion and revisit the product direction if the pilot shows any of these:

- most people stay on All sources and do not need saved views;
- existing temporary filters or a conventional calendar set solve the whole job more clearly;
- source-health and cross-view warnings create more anxiety or noise than safety;
- people cannot understand the difference between same, related, separate, conflict, and unresolved;
- safe matching produces too little value without broad private-data access;
- operational readiness adds no value beyond standard travel time and specialist apps;
- the manual path is too cumbersome when on-device intelligence is unavailable; or
- the integrated product makes Today harder to scan.

These are not reasons to hide adverse evidence. They are the tests that keep the release from becoming an AI feature collection in search of a job.

## Wave 8 closes three code-level gates without enabling production

Wave 8 was dispatched from exact local base `8785dcb` on 2026-08-30. Each lane has its own worktree and branch. Dispatch proves only that the work was isolated and assigned. It does not prove implementation, integration, test success, build success, physical use, pilot value, distribution, or release.

| Lane | Worktree and branch | Exclusive result | Stop boundary |
| --- | --- | --- | --- |
| Calendar freshness | `.worktrees/minder-trusted-day-freshness-policy` on `codex/minder-trusted-day-freshness-policy` | compare three lifecycle policies; add one pure authority decision seam and tests; record the accepted or still-blocked decision in ADR-0014 | no unevidenced timeout, production wiring, flag change, EventKit read, persistence, install, push, or release |
| Rendered conflict | `.worktrees/minder-trusted-day-conflict-ui` on `codex/minder-trusted-day-conflict-ui` | add one deterministic privacy-safe cross-view conflict scenario and standard plus Accessibility XXXL UI proof for its exact opaque review route | no raw excluded record, product UI rewrite, invented review owner, production enablement, install, push, or release |
| Trip and local presentation | `.worktrees/minder-trusted-day-local-inputs` on `codex/minder-trusted-day-local-inputs` | preserve exact Calendar appearance and reviewed destination when source facts still match; either prove a contract-correct Trip input or retain a typed legacy fallback and name the smallest contract change | no Trip-as-owned shortcut, broadened Day view, weakened equality, central UI wiring, install, push, or release |

The integration owner will cross-review the three results before selecting commits. A passing lane may still remain feature-off. Production freshness stays `nil`, every production flag stays false, and existing Today remains authoritative until the integrated source passes its own focused, full-unit, rendered UI, accessibility, and clean-build receipts.

### Wave 8 feature-off integration receipt — 2026-08-30

Wave 8 is integrated locally through exact product and test source `39108b7`. It closes three representation and proof gaps without making Trusted Day reachable in a normal launch.

| Integrated result | Local commits | What is now true | What is still stopped |
| --- | --- | --- | --- |
| **Calendar freshness policy seam** | `79298c7`, `2415172`, `8e9300d` | Proposed ADR-0014 compares fixed-age, active-session-only, and lifecycle-plus-age policies. The pure seam binds authority to the original `CalendarRefresh.fetchedAt` and mints nothing without an injected accepted configuration. | No maximum age is accepted. Minder has no `EKEventStoreChangedNotification` observer. `ContentView` still passes `freshness: nil`, so production clears the held pair and keeps legacy Today. |
| **Private cross-view conflict proof** | `e2b186b` | One deterministic DEBUG scenario renders a generic conflict outside Work, exposes one opaque Compare route, withholds the excluded private record, and routes to a visible “Calendar was not changed” fallback because no exact-review owner exists. | This is simulator proof for a DEBUG seed, not production reachability, a real comparison screen, physical use, or human comprehension. |
| **Exact local Calendar presentation** | `fcd5180`, `6fc35f1` | The Calendar mapper may accept only a caller-resolved occurrence that still equals the raw source fact. Appearance stays app-owned. A reviewed destination must be bound to the exact occurrence key and fingerprint of the raw source location, then rechecked before coordinates apply. | The central `ContentView` caller does not yet supply this input. Missing, extra, duplicate, changed, forged, or unbound values retain legacy Today. |
| **Trip authority** | `fcd5180` | A typed `reviewedTripNotBound` result keeps legacy Today when a reviewed Trip is not represented by the trusted input. | Trip is not disguised as a Minder-owned row. A versioned configured Trip adapter still needs scope, evidence identity, projection identity, person semantics, and one snapshot shared by legacy and trusted Today. |
| **Accessibility receipt repair** | `39108b7` | The UI test now uses UIKit's actual `UICTContentSizeCategoryAccessibilityXXXL` value. The new conflict card, Compare control, and no-mutation fallback are readable and reachable in corrected standard and Accessibility XXXL screenshots. | The earlier six-test bundle used a nonfunctional category value and is not large-text proof. The corrected all-scenario rerun contains an XCTest idle-timeout failure while scrolling the animated refreshing state at true XXXL, then was interrupted. Its incomplete bundle is not a pass, and this runner failure is not classified as a product defect. |

The local-presentation cross-review first found a P1: a caller could supply bare arbitrary coordinates beside a matching occurrence. `6fc35f1` replaced that input with an immutable binding derived from the persisted review. A second independent review found no remaining P0, P1, or P2 in that lane. Independent visual review found no P0 or P1 in the new conflict surface. It did find a separate P2 in the pre-existing Right Now card: at Accessibility XXXL, the status row collapses into fragmented vertical words. That defect is recorded rather than hidden inside the new-surface pass.

Serialized proof:

- integrated focused suites before the UI-test-only category repair: 136 passed, 0 failed or skipped on iPhone 17 Pro, iOS 26.5;
- full `MinderTests` on exact source `39108b7`: 592 logical tests and 602 device or parameterized runs, 0 failed or skipped on iPhone 17 Pro, iOS 26.5;
- exact cross-view conflict UI on `39108b7`: 1 logical UI test passed, 0 failed or skipped on iPhone Air, iOS 26.5; the test launches both standard and corrected Accessibility XXXL variants and captures the conflict and fallback;
- clean unsigned generic iOS Simulator build: succeeded with 0 errors and 70 warnings, matching the Wave 7 warning count; this is not a warning-free claim;
- Apple Development-signed Debug device build: signature verification passed for `com.ninochavez.Minder`, version 1.0, build 11; and
- `git diff --check`, changed-file review, and production-default scans passed. The Xcode project, entitlements, persistence schema, source permissions, source writes, and production flag defaults are unchanged.

Durable local receipts:

- focused: `.artifacts/test-results/trusted-day-wave8-focused-6fc35f1.xcresult`;
- full unit: `.artifacts/test-results/trusted-day-wave8-full-units-39108b7.xcresult`;
- corrected conflict UI: `.artifacts/test-results/trusted-day-wave8-conflict-standard-and-axxxl-39108b7.xcresult`;
- conflict screenshots: `.artifacts/test-results/trusted-day-wave8-conflict-standard-and-axxxl-39108b7-attachments/`;
- interrupted-run diagnostic: `.artifacts/test-results/trusted-day-wave8-ui-39108b7-interrupted-runner.log`;
- unsigned build: `.artifacts/build-results/trusted-day-wave8-final-unsigned-39108b7.xcresult`;
- signed local app: `.artifacts/derived-data/trusted-day-wave8-device-39108b7/Build/Products/Debug-iphoneos/Minder.app`; and
- current installed-app query: `.artifacts/test-results/nino-iphone-installed-minder-2026-08-30.json`.

After Nino's explicit `go`, the signed Debug build replaced the existing developer copy on the paired test iPhone. `devicectl` reported a successful install of `com.ninochavez.Minder`, and the follow-up app query reported Minder 1.0 (11) at the new installation path. The automatic `crossViewExactConflict` preview launch was then denied because the phone was locked. The app has therefore been installed but not launched, viewed, physically exercised, or accepted by a person. This check does not identify either copy as the App Store binary.

Device receipts:

- install: `.artifacts/device-results/minder-preview-install-39108b7-2026-08-30.json`;
- installed state: `.artifacts/device-results/minder-preview-installed-state-39108b7-2026-08-30.json`; and
- locked-device launch denial: `.artifacts/device-results/minder-preview-launch-cross-view-39108b7-2026-08-30.json`.

Installation is not a physical workflow, human acceptance, distribution, or release receipt. The smallest next action is to unlock the test iPhone, then relaunch the DEBUG conflict scenario without `-resetPilotData`.

## Wave 9 hardens one exact candidate without enabling it

Wave 9 was dispatched on 2026-08-30 from exact local base `5a9b70a`. The three code lanes have separate branches and linked worktrees. The integration owner keeps the comparable preflight read-only until a named product, account, tier, fixture, and action are authorized. Dispatch is not implementation, test, build, device, research, pilot, distribution, or release evidence.

| Lane | Worktree and branch | Exclusive result | Stop boundary |
| --- | --- | --- | --- |
| **Calendar lifecycle invalidation** | `.worktrees/minder-trusted-day-lifecycle-invalidation` on `codex/minder-trusted-day-lifecycle-invalidation` | reader-owned EventKit store-change signal, invalidation of the held read receipt, and deterministic permission, selection, refresh, and lifecycle tests | no maximum age, production freshness, `ContentView`, source write, schema, project, entitlement, install, push, or release change |
| **Exact runtime inputs** | `.worktrees/minder-trusted-day-runtime-inputs` on `codex/minder-trusted-day-runtime-inputs` | supply the exact Calendar appearance and reviewed destination state already used by legacy Today; prove a configured Trip adapter or retain the typed fallback with the smallest versioned contract request | no weakened equality, Trip-as-owned shortcut, production flag, source write, schema, project, entitlement, install, push, or release change |
| **Accessibility hardening** | `.worktrees/minder-trusted-day-accessibility-hardening` on `codex/minder-trusted-day-accessibility-hardening` | repair the pre-existing Right Now Accessibility XXXL layout, make the refreshing UI scenario deterministic, and preserve explicit reading order and standard layout | no central `ContentView` edit, fake content size, unrelated redesign, product enablement, install, push, distribution, or physical-acceptance claim |
| **Comparable preflight** | integration worktree `codex/minder-ai-native-release-plan` | re-check the approved synthetic protocol, available local tooling, current first-party claims, and the smallest named owner action for the first hands-on baseline | no signup, trial, purchase, form submission, real account, new permission, synthetic fixture mutation, or hands-on claim without separate authority |

The integration order is lifecycle invalidation, exact runtime inputs, then accessibility/UI proof. A lane with a passing focused test may still remain unintegrated if its authority or preservation boundary fails cross-review. Production freshness stays `nil` and every production flag stays false throughout Wave 9.

### Wave 9 integration and Wave 10 local evidence receipt

Wave 9 is integrated through exact local commit `85ab44e`:

- `df4cb5a` invalidates the Calendar receipt after EventKit store changes and named lifecycle transitions; superseded for store changes by `f2d0a23`, where a store change still drops the receipt at once but now also schedules one coalesced replacement read (250 ms window), so a rescheduled event leaves Today without a foreground or manual refresh. The last displayed occurrences stay in place until that read lands;
- `0556489` supplies exact Calendar presentation inputs while retaining the typed Trip fallback;
- `2b92dd1` connects suspension to app lifecycle and closes duplicate-input review gaps;
- `f4ef175` repairs the Right Now large-text layout and adds explicit accessibility labels; and
- `85ab44e` moves the 44-point minimum onto the recovery button label, freezes the deterministic Trusted Day debug clock, and gives each of the five mounted scenarios its own standard and Accessibility XXXL test.

Independent cross-review found no P0 or P1 defect. The automated accessibility claim remains limited to labels, reachability, layout, and tap-target size. Spoken VoiceOver order and physical use still require a person on the exact device build.

Qualified exact-commit receipts:

- full unit suite: `.artifacts/test-results/trusted-day-wave9-full-units-85ab44e.xcresult` — 599 logical tests, 609 device and parameterized runs, 0 failed, 0 skipped;
- mounted standard/Accessibility XXXL UI set: `.artifacts/test-results/trusted-day-wave9-ui-10-scenarios-85ab44e.xcresult` — 10 passed, 0 failed, 0 skipped; and
- generic Simulator build: `.artifacts/build-results/trusted-day-wave9-generic-build-85ab44e.xcresult`.

Adverse receipts remain evidence. The first Wave 9C run passed three cases and failed the current-source query plus the 34.33-point recovery target. Later iPhone Air reruns exhausted their three-minute idle allowance. The corrected cases passed on iPhone 17 Pro Max; the failed and incomplete bundles were not relabeled or deleted. A lane also performed an unauthorized simulator-only DEBUG install while capturing a diagnostic screenshot. It did not touch a physical device, distribution, or release, and it is not acceptance evidence.

### Wave 11 opens three parallel feature-off jobs

These lanes were dispatched from exact `85ab44e`. Each owns a pure authority or presentation seam and focused tests. They may be implemented in parallel, but integration remains behind independent cross-review and the exact combined regression gate.

| Lane | Worktree and branch | Exclusive result | Stop boundary |
| --- | --- | --- | --- |
| **Privacy-safe conflict review** | `.worktrees/minder-trusted-day-conflict-review` on `codex/minder-trusted-day-conflict-review` | revalidate one opaque route and one visible target, then show only authorized context with nonmutating **All sources**, **Keep separate**, and **Close** choices | no excluded-record fields, compact-card change, projector/contract change, `ContentView` mount, persistence, source write, flag, install, or release work |
| **Travel readiness summary** | `.worktrees/minder-trusted-day-travel-readiness` on `codex/minder-trusted-day-travel-readiness` | make the existing validated milestone math explicit: operational anchor, airport-ready time, route-arrival time, buffers, freshness, and honest departure-only fallback | no Trip adapter, provider, `TravelGuidanceView`, alert, live-travel claim, `ContentView`, flag, schema, install, or release work |
| **Exact-target on-device proposal coordinator** | `.worktrees/minder-trusted-day-assistant-coordinator` on `codex/minder-trusted-day-assistant-coordinator` | turn one exact selected record into a revalidated review-ready local proposal or a closed unavailable/cancelled/invalid/failed result | no generic chat, network/provider, retry/background run, save, review UI, `ContentView`, source write, flag, install, or release work |

Comparable execution did not open with these code lanes. The read-only inventory found Apple Calendar but not Fantastical on the Mac or paired iPhone. The smallest separate owner action remains approval to create three temporary **On My Mac** calendars with synthetic `TD-CMP-01` data and run only T1, T2, T5, T6, and T9. Fantastical install, account, tier, and trial decisions remain separate and require their own authority.

### Wave 11 seam integration and exact regression receipt — 2026-08-30

The first three Wave 11 foundations are reconciled locally through exact commit `f7b582f`. They remain feature-off or unmounted. This receipt proves source review, focused tests, the full unit suite, the existing mounted DEBUG scenarios, and one generic Simulator build. It does not prove a reachable conflict-review screen, production travel readiness, a reachable real-input assistant, physical use, spoken VoiceOver order, human acceptance, comparable behavior, participant use, distribution, or release.

| Lane | Integrated commits | Qualified result | Still open |
| --- | --- | --- | --- |
| **Privacy-safe conflict review** | `4673562`, `1cf1296`, `893b8d6` | the current trusted presentation, unique opaque review route, and exact visible target must agree; excluded-source data never enters the review; construction cannot bypass validation | the review is not yet mounted; **Keep separate** has no persistence or Undo authority |
| **Travel readiness summary** | `fd1b473`, `fe8ce63`, `9c55b7c`, `b761968` | check-in, bag-drop, boarding, airport-ready, route-arrival, buffers, fallback, freshness, and arithmetic fail closed when their typed shape is inconsistent; unverifiable gate-ready input yields no guidance | exact Calendar/Trip fact resolution, route ownership, mounting, alerts, physical behavior, and any live provider remain open |
| **Exact-target on-device coordinator** | `75a07e3`, `81bcd80`, `0ac8250`, `b4b83f7`, `2d03826`, `0e1188d`, `19f0245`, `f7b582f` | consent binds the exact manifest-filtered payload and digest; current-record validation runs before and after one local model attempt; typed fallbacks and structural validation add no save authority | the coordinator and real-input review are not mounted; eligible-device behavior, latency, language, and human comprehension remain open |

Independent review stopped unsafe intermediate assistant states before integration. The first exact affected-suite rerun at branch commit `682455c` failed nine cases and is retained at `.artifacts/test-results/assistant-coordinator-exact-682455c.xcresult`. Later review found same-length payload substitution and pre-generation stale-record exposure; the final chain adds payload-digest validation, pre/post exact-record checks, and non-consent structural validation. A one-test selector later matched zero tests and is not evidence. Final cross-review found no P0, P1, or P2.

Qualified exact-commit receipts for `f7b582f`:

- combined focused suites: `.artifacts/test-results/trusted-day-wave11-focused-f7b582f.xcresult` — 55 passed, 0 failed, 0 skipped;
- full unit suite: `.artifacts/test-results/trusted-day-wave11-full-units-f7b582f.xcresult` — 615 passed, 0 failed, 0 skipped;
- existing mounted standard/Accessibility XXXL scenarios: `.artifacts/test-results/trusted-day-wave11-ui-10-scenarios-f7b582f.xcresult` — 10 passed, 0 failed, 0 skipped; and
- generic Simulator build: `.artifacts/build-results/trusted-day-wave11-generic-build-f7b582f.xcresult` — succeeded with 0 errors and 71 warnings.

All production `TrustedDayFeatureFlags` defaults remain false. Production still supplies `freshness: nil`, `relationships: []`, and `readinessPlans: []`, so it clears the trusted runtime instead of presenting an unproven projection. Nothing in this receipt was pushed, installed on hardware, distributed, submitted, or released.

### Wave 11 core-route follow-through dispatch — 2026-08-30

These three isolated lanes start from exact `f7b582f`. Dispatch proves branch, worktree, scope, and instructions only. It does not prove implementation, tests, integration, simulator behavior, physical use, research readiness, enablement, or release.

| Lane | Worktree and branch | Exclusive result | Stop boundary |
| --- | --- | --- | --- |
| **Exact conflict-review mount** | `.worktrees/minder-trusted-day-wave12-conflict-mount` on `codex/minder-trusted-day-wave12-conflict-mount` | mount the validated current route/visible-target review and prove privacy, stale fallback, 44-point controls, standard text, and Accessibility XXXL | no source write, relationship persistence, excluded fields, flag/default/freshness change, install, or release |
| **Exact travel-fact resolver** | `.worktrees/minder-trusted-day-wave12-travel-facts` on `codex/minder-trusted-day-wave12-travel-facts` | pure Calendar/Trip fact resolution into one verifiable readiness target or a typed unresolved/conflict result | no `ContentView`, MapKit/provider call, alert, title inference, Trip shortcut, source write, flag, install, or release |
| **Host-ready on-device review UI** | `.worktrees/minder-trusted-day-wave12-assistant-review-ui` on `codex/minder-trusted-day-wave12-assistant-review-ui` | one exact target, explicit manifest-bound consent, one coordinator attempt, and review/unavailable/manual fallback presentation | no `ContentView` mount, raw-content retention, retry/background work, save, provider/network, source write, flag, install, or release |

### Wave 12 feature-off integration and corrected evidence receipt — 2026-08-30

The three follow-through lanes are reconciled locally through exact product and test source `ec1a868`. The mounted conflict review is reachable only when the existing trusted presentation supplies one current, unique, exact review route and visible target. The travel resolver and on-device assistant host remain unmounted. Production freshness remains `nil`, every Trusted Day production flag remains false, and normal launches retain legacy Today.

| Lane | Integrated source | Qualified result | Still open |
| --- | --- | --- | --- |
| **Exact conflict-review mount** | `baa96b4`, `ea42338`, `abdba9c`, `ec1a868` | route and target are revalidated before presentation and every action; excluded-source fields stay private; **Open All sources** uses the existing local view selector; **Keep separate** states that nothing was saved; explicit standard and Accessibility XXXL scenarios prove scroll reachability and 44-point controls | production freshness and route supply, focus return, spoken VoiceOver order, physical workflow, and any persisted relationship/Undo decision |
| **Exact travel-fact resolver** | `99490fe`, `7551bcd` | current, nonconflicting exact flight facts resolve to the earliest verifiable operational milestone; the target binds the complete deterministic fact-evidence set and keeps security, parking/transit, and personal buffers separate; gate-ready fails closed until the versioned target can retain `gateReadyAt` | Calendar/Trip runtime composition, mount, live provider, alert, MapKit behavior, and physical travel validation |
| **Host-ready on-device review UI** | final safe state squashed as `2c65dc0` | exact manifest-bound consent precedes one coordinator attempt; the exact record is checked before and after generation; included and excluded field names are shown without excluded values; fallback copy is bounded; the scrollable result is read-only and has no save, audit, persistence, provider, or source-write authority | production input owner, mount, rendered standard/Accessibility XXXL proof, eligible-device behavior, latency, language, spoken VoiceOver order, and human comprehension |

Qualified exact-commit receipts for `ec1a868`:

- combined focused suites: `.artifacts/test-results/trusted-day-wave12-focused-ec1a868.xcresult` — 33 passed, 0 failed, 0 skipped;
- full unit suite: `.artifacts/test-results/trusted-day-wave12-full-units-ec1a868.xcresult` — 626 logical tests, 636 device and parameterized runs, 0 failed, 0 skipped;
- corrected mounted standard/Accessibility XXXL set: `.artifacts/test-results/trusted-day-wave12-ui-10-scenarios-rerun-ec1a868.xcresult` — 10 passed, 0 failed, 0 skipped on an iPhone 17 Pro Max Simulator; and
- clean generic Simulator build: `.artifacts/build-results/trusted-day-wave12-generic-build-ec1a868.xcresult` — succeeded with 0 errors and 71 existing Swift concurrency warnings.

Adverse and insufficient receipts remain evidence. The assistant lane first reused a save-capable fixture flow, then lacked excluded-field proof and a large-text scroll path; only the final safe state was squashed into integration. Travel review found that the first target bound only the selected milestone's evidence; `7551bcd` binds the full emitted fact set. Conflict evidence exposed that the nominal standard run could inherit Accessibility XXXL and then revealed a 34.3-point Close target; both defects were fixed before the final UI gate. `.artifacts/test-results/trusted-day-wave12-ui-10-scenarios-ec1a868.xcresult` matched zero tests and remains an unknown, non-evidence receipt rather than a pass.

Nothing in this receipt was pushed, installed on hardware, enabled for production, distributed, submitted, or released. Automated accessibility remains limited to labels, order in the view tree, reachability, layout, and tap-target size. It does not prove spoken VoiceOver order, physical behavior, or human acceptance.

### Wave 13 is integrated locally and remains feature-off

Wave 13 converted the frozen synthetic cases into canonical, fail-closed evaluation paths. It also added bounded planning and diagnostic seams, safe cross-view disclosure derivation, and locale-semantic tests. None of this work mounts a new production path or changes a source.

| Result | Integrated source | Qualified evidence |
| --- | --- | --- |
| **Planning readiness and content-free diagnostics** | `e4b027e`, `9b15641`, `8fb65e7`, `0efc8b8` | `trusted-day-wave13-planning-diagnostics-all-9b15641.xcresult` — 23 passed, 0 failed, 0 skipped |
| **Relationship and travel evaluation** | `595d46b`, `cbf4575`, `2cd7600`, `96e5ab1`, `5c17746` | `trusted-day-wave13c-partial-2cd7600.xcresult` — 31 passed, 0 failed, 0 skipped |
| **Canonical source and Day-view evaluation** | fixture/count correction `44044f8`; canonical authority chain `2d3fe5e` through `b5f011d` | `wave13c-source-integration-b5f011d.xcresult` — 37 passed, 0 failed, 0 skipped |
| **Safe cross-view disclosure derivation** | `3421841`, then filter-suppression correction `483c72b` | `wave13e-integration-483c72b.xcresult` — 30 passed, 0 failed, 0 skipped |
| **Canonical aggregate evaluator** | `8e202a8`, then authority repair `2f52b1f` | `wave13d-integration-2f52b1f.xcresult` — 47 passed, 0 failed, 0 skipped |
| **Locale semantics** | `39ba4db` | `.artifacts/test-results/wave13-locale-semantics.xcresult` — 3 passed, 0 failed, 0 skipped; this covers formatter semantics, not visual RTL, translated copy, spoken VoiceOver, hardware, or human acceptance |

Qualified exact-head receipts for `39ba4db`:

- focused Wave 13, projector, and locale suites: `.artifacts/test-results/wave13-final-focused-39ba4db.xcresult` — 64 passed, 0 failed, 0 skipped;
- full unit suite: `.artifacts/test-results/wave13-final-full-units-39ba4db.xcresult` — 660 logical tests and 670 device and parameterized runs, 0 failed, 0 skipped;
- mounted standard/Accessibility XXXL UI set: `.artifacts/test-results/wave13-final-ui-10-39ba4db.xcresult` — 10 passed, 0 failed, 0 skipped on an iPhone 17 Pro Max Simulator running iOS 26.5; and
- generic Simulator build: `.artifacts/build-results/wave13-final-generic-39ba4db.xcresult` — succeeded with 0 errors and 71 existing Swift concurrency warnings.

Adverse evidence remains preserved. The isolated `codex/minder-trusted-day-wave13-evaluation-harness` branch at `6f49f0d` and `f87b715` did not derive canonical fixture inputs and was not integrated. The source/view lane retains failing `wave13c-v3-root-4399feb.xcresult`, `wave13c-v3-root-72ec138.xcresult`, `wave13c-v3-root-c453b45.xcresult`, and `wave13c-final-root-a46120a.xcresult` receipts that exposed missing time evidence, source binding, semantic assertions, and feature-off authority. Aggregate commit `8e202a8` qualifies only with repair `2f52b1f`.

### Wave 14 breadth and Wave 15 continuity foundations are integrated locally

The first scope-completion code lanes are reconciled through exact code head `4f5b294`. They are value-only, feature-off foundations. They do not mount a new screen, create a cloud or household account, persist a new Trip graph, read another source, call a provider, mutate a source, or change a production flag.

| Lane | Integrated source | Qualified local behavior | Still open |
| --- | --- | --- | --- |
| **Provider-neutral itinerary breadth** | `354d2c2`, `bd2e9bd`, `df71375`, `4f5b294` | flight, lodging, rail, rental car, ground transfer, parking, cruise/ferry, activity, restaurant, meeting, and note retain exact source occurrence, evidence-bound facts, explicit milestones, changed/cancelled/stale/conflicting/offline/unavailable states, correction lineage, and deterministic timezone-safe order | persistence and migration; source and selected-intake mapping; Calendar relationship production; readiness/profile composition; Trip UI; provider status/action; physical and human proof |
| **Same-person sync reconciliation** | `0ce6b6e`, `f1e4716`, `552eace`, `af1cb87` | schema, exact operation replay, causal field conflicts, delete/restore ancestry, device removal, account reset, corrupt-state fallback, and local preservation fail closed without a provider or another-person type | SwiftData/CloudKit private-store mapping; authenticated same-person scope; transport; migration/recovery UI; real offline queue; two-device and replacement-device proof |
| **Household authority** | `d9bbfe2`, `ac88f94`, `c59a409`, `f3fbb50` | exact member and Minder-owned subject authority; separate view/propose/approve/edit/complete/invite/remove permissions; least-privilege role grants; exact proposal/value digests; expiry; replay; revoke; self-leave; delete; and content-free audit receipts | authenticated identity and membership; durable shared projection/service; retention and incident access; native consent/recovery surface; App Privacy; two-person use |

Combined integration receipt:

- `.artifacts/test-results/wave14-15-combined-4f5b294.xcresult` — 34 passed, 0 failed, 0 skipped on an iPhone 17 Pro Simulator running iOS 26.5.

Review rejected unsafe intermediate states before integration. Device-ID ordering could silently choose a sync winner; replay IDs were not bound to exact content; deletes lacked observed ancestry; household invitations could grant authority the inviter did not hold; people-management receipts lacked an exact person; travel connections and lodging deadlines were collapsed; provider/status fields lacked exact evidence; and itinerary replay could ignore changed lineage. The integrated commits above repair those defects. Earlier lane receipts remain bounded to their named intermediate commits and do not qualify the combined head.

Nothing in this receipt was pushed, installed on hardware, enabled, distributed, submitted, or released. It proves deterministic local contracts and simulator tests only.

### Wave 15 ingress and business contracts and the Wave 16 provider-action contract are integrated locally

The next three feature-off contracts are reconciled through exact code head `aa603a0`. They define safe local boundaries. They do not create a remote bridge, call a provider, schedule a notification, mutate a source, mount a user interface, or change a production flag.

| Lane | Integrated source | Qualified local behavior | Still open |
| --- | --- | --- | --- |
| **Forwarding, mailbox, hosted, and signed ingress** | `f6f78cd`, `8eaff3a`, `5dd64dd`, `aa603a0` | exact source, scope, target, content/source digests, capability, nonce, lifecycle, replay, retention, and purge values fail closed; signed and hosted input remain unavailable because no real local verifier or business-authority issuer exists | provider choice; issuer/verifier bridge; crypto; mailbox/email transport; persistence and migration; consent UI; lifecycle service; abuse controls; physical and human proof |
| **Business, entitlement, measurement, and support policy** | `b0d0a22`, `d590628`, `f185641`, `3e5a336` | one validated capability circuit governs access and cost; corrupt cost, entitlement, and measurement ledgers fail closed; content-bearing support requires exact consent/authority; typed observations cannot silently become price or value claims | StoreKit or package design; durable entitlement and circuit runtime; provider cost; telemetry; repeated-use and willingness-to-pay evidence; support identity and operations; App Privacy; human acceptance |
| **Operation-specific provider actions** | `a50f5fa`, `b298562`, `c6fc2fd`, `34c5736` | create, edit, reschedule, complete, cancel, check-in, send, pay, delete, and unlock remain separate exact-target reviewed commands with source/provider authority, current values, evidence, capability, expiry, reversal, result, replay, and corrupt-ledger checks | provider coverage and credentials; permission truth; URL ownership; live network execution; provider result truth; recovery UI; source-unchanged control; physical and human proof |

Combined exact-head receipt:

- `.artifacts/test-results/wave14-16-combined-aa603a0.xcresult` — 64 logical tests, 77 device or parameterized runs, 0 failed, 0 skipped on an iPhone 17 Pro Simulator running iOS 26.5.

Independent review rejected caller-constructed signature and hosted authority, mismatched same-capability business circuits, forged decoded measurement receipts, generic provider writes, unbound command/result receipts, and replay state that could not be rederived. The integrated head closes those paths. Ingress intentionally stays unavailable until real issuer bridges exist; a value placed into local state cannot authorize it.

Nothing in this receipt was pushed, installed on hardware, enabled, distributed, submitted, or released. It proves deterministic local contract behavior and one focused simulator gate only. A full serial suite and generic build have not yet qualified `aa603a0`.

### Wave 16 source and itinerary breadth and the first Wave 17 system contracts are integrated locally

The next reviewed slice is reconciled through exact code head `a40d765`. It converts more required outcomes into compiled, feature-off code without pretending that fixtures are operating-system, provider, or user authority.

| Lane | Integrated source | Qualified local behavior | Still open |
| --- | --- | --- | --- |
| **Reminders and external task/meeting semantics** | `92d1a55`, `e798171` | exact selected account/list/source/record/occurrence/version identity; due, scheduled block, meeting start, completion, assignee, and provider status remain distinct; denial, revoke, stale, failed, removed, unsupported, replay, and collision fail closed; the runtime accepts no caller state and remains unavailable until a real adapter exists | EventKit selected-list adapter; provider adapters and OAuth lifecycle; permission ceremony and loss/recovery; persistence/projection; UI; physical and human proof |
| **Full-itinerary persistence and projection** | `a4bff93`, `eef6a44`, `42a6623` | all eleven provider-neutral segment kinds persist with exact occurrence/version/evidence, status, review, availability, moments, and timezone-safe order; unknown kinds never default to flight; a literal historical Trip store containing flight and lodging opens unchanged and coexists with the additive graph record | reviewed intake/source mapping; relationship and readiness composition; live status/handoff; mounted Trip/Today UI; installed-store migration; physical and human proof |
| **Assistant notification eligibility and lifecycle** | `0338d72`, `2c7a16f`, `d0b1a9a`, `d878fdf` | fixture validation covers closed eligible kinds, privacy-safe fixed payloads, exact target/evidence/recovery, opt-in, quiet hours, expiry, changed-evidence cancellation, mute/restore, replay/collision, and monotonic lifecycle receipts; the no-input runtime stays unavailable until the trusted projection exists | central projection and flag; `UNUserNotificationCenter`; permission and delivery; mounted recovery route; accessibility, device, usefulness, and human proof |
| **System commands and Day-view automation** | `2287985`, `a40d765` | fixture validation binds exact command/rule/schema identity, exact Day-view ID/name/membership/version, closed person-authored trigger/reason pairs, expiry, replay/collision, normal review, and return to All sources; fixture authorship remains explicitly untrusted and the no-input runtime reports every missing authority bridge | verified person-authored rule store; central navigation; App Intent registration; Siri, Spotlight, Shortcut, Focus, time/location callbacks; visible reason/recovery; device and human proof |

Qualified receipts:

- combined exact-head gate: `.artifacts/test-results/wave14-17-combined-a40d765.xcresult` — 126 logical tests, 139 device or parameterized runs, 0 failed, 0 skipped on an iPhone 17 Pro Simulator running iOS 26.5;
- historical Trip migration run 1: `.artifacts/test-results/wave16-full-itinerary-migration-r2.xcresult` — 4 passed, 0 failed, 0 skipped; and
- independent historical Trip migration run 2: `.artifacts/test-results/wave16-full-itinerary-migration-r3.xcresult` — 4 passed, 0 failed, 0 skipped.

Review rejected caller-switchable source and system flags, caller-attested permission/currentness, simulated person authority, mismatched automation reasons, forgeable notification receipts, invalid cancellation chronology, a migration fixture with no old Trip records, unordered fetch assumptions, and incomplete legacy-value assertions. The integrated source closes those paths.

Nothing in this receipt was pushed, installed on hardware, enabled, distributed, submitted, or released. It proves local source, migration, and focused simulator behavior only. The EventKit reader, ActivityKit surface, WeatherKit preparation path, live provider/handoff, external provider adapters, runtime mounts, and full acceptance gates remain required work.

### The EventKit, ActivityKit, and WeatherKit implementation seams are integrated but remain unavailable

The first platform-specific Wave 17 code is reconciled through exact code head `15a6c18`. The Apple frameworks compile in the real targets. None of the three paths can activate from a caller-created flag or fixture.

| Lane | Integrated source | Qualified local behavior | Still open |
| --- | --- | --- | --- |
| **Selected-list EventKit Reminders reader** | `bd7f9dc`, `009a8bf` | observes EventKit authorization, resolves exact selected list IDs, queries only those lists, and maps one-off reminders with opaque identity/version/provenance plus separate due/start/completion/status/priority/notes meanings; there is no permission-request or write API; recurring reminders fail the whole read closed rather than sharing an occurrence identity | reviewed recurrence expansion and occurrence policy; permission explanation/selection UI; persistence/projection; live authorization and loss/recovery; physical and human proof |
| **ActivityKit current action** | `c31607e`, `fbbe7cc` | the existing Home Screen widget remains registered beside a real `ActivityConfiguration` and Dynamic Island presentation; payload copy is fixed and privacy-filtered; deep links use opaque exact IDs; leave time bounds stale/end behavior; the host accepts no caller payload and reports missing projection, opt-in, authorization, and plan authority | `NSSupportsLiveActivities` capability decision; trusted projection and exact plan resolver; persisted opt-in; authorization lifecycle; installed widget, lock-screen/Dynamic Island, deep-link, accessibility, usefulness, and human proof |
| **WeatherKit preparation** | `51ce679`, `3be1c9f`, `15a6c18` | an actual `WeatherService` adapter is compile-checked behind a non-issuable runtime authority; exact reviewed place, coordinate, timezone, window, moment evidence, forecast hour, attribution, and bounded freshness are required; weather can create only an editable preparation/buffer fixture and cannot claim operational status or mutate an itinerary | WeatherKit entitlement/capability and live response; attribution display; accepted freshness policy; trusted projection; UI, device, usefulness, and human proof |

Exact-head receipts:

- focused platform and affected migration gate: `.artifacts/test-results/wave16-17-platform-15a6c18.xcresult` — 64 passed, 0 failed, 0 skipped on an iPhone 17 Pro Simulator running iOS 26.5; and
- unsigned app plus embedded-widget build: `.artifacts/build-results/wave16-17-platform-15a6c18.xcresult` — succeeded.

Review rejected ambiguous recurring-reminder occurrence identity, a past leave deadline shown as current, unbound weather place/time/evidence, stale forecasts accepted through a future expiry, direct WeatherKit calls that bypassed the feature-off boundary, and mismatched reviewed-moment evidence. The integrated head closes those paths.

Nothing in this receipt proves a physical permission grant, live framework response, installed Live Activity, visible Dynamic Island, source refresh, user comprehension, usefulness, or acceptance. No capability was removed. Recurring Reminders, platform activation, UI, and proof remain required work.

### Wave 18 makes provider breadth and production blocking explicit

The first Wave 18 provider and runtime slice is reconciled through exact code head `a75b600`. It adds provider-neutral interfaces and one complete TD-01 through TD-49 readiness registry. It does not select a vendor or equate implemented contracts with available product behavior.

| Lane | Integrated source | Qualified local behavior | Still open |
| --- | --- | --- | --- |
| **External task and meeting providers** | `9a12a6d`, `7ef6fe5`, `c48258e`, `bda42c5` | provider, account/workspace/project/list/team/source, read-versus-operation scope, OAuth lifecycle, immutable refresh snapshot, page/cursor/retry/cancel/partial/remove/replay/collision, and exact task-or-meeting identity are separate; removals bind provider, kind, record, occurrence, prior version, and snapshot across pages; runtime is unavailable and exposes no write method | evidence-selected provider order; canonical OAuth, credentials, lifecycle/privacy/cost authority; selected-scope persistence; network refresh; projection/UI; device/provider and human proof |
| **Live travel provider and specialist handoff** | `8840af8`, `7f70534`, `a75b600` | provider-neutral flight, lodging, rail, rental, and ground coverage; global kind-specific fact/milestone constraints; exact provider/segment/source occurrence/version/evidence; bounded field freshness; changed/cancelled/stale/unavailable/rejected/uncertain/recovered states; exact correction lineage; offline fallback; supplied-HTTPS specialist handoff; runtime unavailable with no network or action API | provider and catalog selection; credentials; lifecycle/privacy/cost authority; live network data; Trip/readiness/UI composition; device, usefulness, and human proof |
| **Complete production readiness registry** | `e60f2bc`, `6ec270f`, `2aeccfa` | every TD-01 through TD-49 row has one owned family, dependency IDs, evidence class, readiness state, and recovery owner; fixture graphs reject duplicate/unowned/mismatched/unknown/cyclic/stale states; the production mount decision accepts no input and marks TD-33 and every contract-only row blocked | lifecycle evidence issuers; enabled and accepted core projection; central navigation/UI mount; platform and provider authority; physical, research, business, and human acceptance proof |

Combined exact-head receipt:

- `.artifacts/test-results/wave16-18-provider-runtime-a75b600.xcresult` — 84 logical tests, 92 device or parameterized runs, 0 failed, 0 skipped on an iPhone 17 Pro Simulator running iOS 26.5.

Review rejected provider identity omitted from task snapshots, mixed snapshot pages, inexact cross-page removals, task-versus-meeting removal ambiguity, semantically impossible live-travel provider coverage, unversioned or stale field evidence, cross-target correction lineage, fixture data that could claim a production mount, dependency readiness that was not checked, and TD-33 marked available from contract existence alone. The integrated source closes those paths.

Nothing in this receipt proves OAuth, credentials, live provider data, a provider choice, a source change, an enabled runtime, a visible product surface, device behavior, or human acceptance. Every blocked row remains required work with an owner and recovery path.

### Wave 19 adds durable local continuity and keeps remote authority closed

Wave 19 is reconciled through exact local code head `a3b5284`. It adds durable local and runtime-shaped foundations without activating sync, sharing, forwarding, mailbox, hosted AI, or signed automation.

| Lane | Integrated source | Qualified local behavior | Still open |
| --- | --- | --- | --- |
| **Personal-sync persistence** | `bf20470`, `d940bb3`, `60783ac`, `0b22ba1`, `2fd85c1` | versioned file-backed checkpoint, one-way v0 migration, journal-before-replace recovery, offline queue/backoff, replay, corrupt fallback, persistence-failure freeze, account reset, device removal, export, deletion marker, and compile-checked private CloudKit database scope | accepted SwiftData/private-store mapping; iCloud entitlement and observed account identity; fetch/modify transport; recovery UI; phone/iPad offline, removal, restore, and replacement-device proof |
| **Household runtime-shaped contract** | `e403484`, `9686e02`, `1a28f7c`, `fe400d2` | Minder-owned shared projection, bound participant identity values, invitation lifecycle, expiry/replay/conflict, exact lifecycle actors, deletion retention/audit lineage, source-authority non-inheritance, and compile-checked read-only `CKShare` metadata inspection | authenticated identity and membership; durable shared store; service/client invitation and lifecycle operations; retention/incident authority; native UI; App Privacy; two-person proof |
| **Ingress provider and cryptographic seams** | `83e5869`, `14223e0`, `63a5875`, `184ac9a`, `2ff4151`, `a3b5284` | provider verification is required before forwarding; canonical signed bytes include every execution-relevant value and signature-material identity; verification receipts are non-Codable, process-local, and dropped on restore; fixture signer/verifier/issuers are Debug-only; Release exposes only unavailable runtime authority; replay, lifecycle, retention, purge, and local fallback remain fail-closed | trusted provider/key registry; production issuer/verifier; forwarding/mailbox transport; hosted authority; deployment; consent/lifecycle/business authority; abuse and outage operations; persistence/UI; physical/provider/human proof |

Exact-head receipts:

- focused Wave 19 suites: `.artifacts/test-results/wave19-integration-focused-a3b5284.xcresult` — 50 passed, 0 failed, 0 skipped on an iPhone 17 Pro Max Simulator running iOS 26.5;
- full serial unit suite: `.artifacts/test-results/wave19-full-units-a3b5284.xcresult` — 832 logical tests, 859 device or parameterized runs, 0 failed, 0 skipped; and
- unsigned Release Simulator build: `.artifacts/build-results/wave19-integration-release-a3b5284.xcresult` — succeeded.

Independent review rejected a persistence failure that could accept later mutations, unbound household actors and deletion audit lineage, caller-constructed or decoded cryptographic authority, multiple canonical encodings, unsigned signature-material substitution, production fixture key injection, and an obsolete caller-constructible receipt type. The integrated commits close those paths. Two earlier parallel-simulator result bundles failed before product tests because the test runner could not install or launch after CoreSimulator Mach error `-308`; they remain invalid infrastructure evidence and are not counted as product failures or passes.

Nothing in this receipt was pushed, installed, launched, enabled, connected to an account, sent to a provider, shared with another person, distributed, or human-accepted. Production sync, household, hosted, and signed-ingress boundaries still return unavailable.

### Waves 20–28 integrate the required local owners and close the Release diagnostics without granting remote authority

Code head `fc35c85` contains the TD-50 through TD-63 local owners, their central review surfaces, and the accepted warning-repair integrations. Capacity, reviewed placement, flexible time, bounded look-ahead, private availability, commitment lifecycle, selected follow-up, focus, reflection, retrieval, preference memory, offline continuity, transport readiness, and selected communications now have production-compiled contracts, durable local state where required, and focused tests. Household, personal-sync, provider-action, business/support, and native review surfaces are also integrated. The app still preserves source identity and does not silently write Calendar, task, provider, household, or communication sources.

The production initializer uses `TrustedDayFeatureFlags()` with every flag false. (Superseded 2026-08-31 by `5fe8226`: Release passes `.calendarTrustMount`.) `TrustedDayPlanningCoordinator` starts unavailable and accepts only current, evidence-bound artifacts. Its native review sheet records and undoes Minder-owned review receipts; it has no external mutation authority. Live CloudKit, provider, StoreKit purchase, OAuth, source-write, and hosted-processing paths remain unavailable or dependency-gated.

Exact evidence retained for this integration:

- focused integration groups: `/tmp/minder-wave27-integration-focused-a-20260831.xcresult` — 50 passed; `/tmp/minder-wave27-integration-focused-b-20260831.xcresult` — 24 logical tests and 30 device runs passed; `/tmp/minder-wave27-integration-core-20260831.xcresult` — 106 logical tests and 110 device runs passed;
- full unit suite before the final production-clock repair: `/tmp/minder-wave27-full-unit-20260831-c.xcresult` — 1,276 passed, 0 failed, 0 skipped;
- exact `cd496a1` broad unit result: `.artifacts/test-results/wave27-full-unit-cd496a1.xcresult` — one failure in `TrustedDayReflectionTests.terminalLineageNeverEvictsAfterMoreThan256CompactionsAndRelaunch()`;
- exact `cd496a1` focused rerun: `.artifacts/test-results/wave27-reflection-terminal-cd496a1.xcresult` — the failed reflection stress test passed; and
- exact `cd496a1` unsigned generic-iOS Release build: `.artifacts/build-results/wave27-release-cd496a1.xcresult` — succeeded with no reported build warning or error;
- exact `e71c62c` reflection replay stress: `/tmp/minder-wave27-reflection-lineage-fix-20260831-a.xcresult` — the failing stress case passed for 10 iterations; the full reflection suite `/tmp/minder-wave27-reflection-lineage-fix-20260831-b.xcresult` also passed;
- exact `e71c62c` full serial unit result: `.artifacts/test-results/wave27-full-unit-reflection-fix.xcresult` — 1,277 logical tests passed, 0 failed, 0 skipped; and
- exact `e71c62c` unsigned generic-iOS Release build: `.artifacts/build-results/wave27-release-e71c62c.xcresult` — succeeded with 273 warnings. The audit groups 239 as Swift 6 actor-isolation diagnostics, 4 as deprecated ActivityKit API uses, 5 as unused results/locals, and 25 as other compiler warnings;
- accepted repair integrations `f1d20c9`, `b030680`, `d34c44e`, `e996b13`, `437efcb`, `6df3afa`, `f6bcda3`, `f4376b4`, and `fc35c85` close the warnings by preserving actor boundaries, isolating pure values, updating deprecated ActivityKit calls, and keeping mutable model comparison on the main actor;
- exact-product-source `fc35c85` full serial unit result: `.artifacts/test-results/wave28-final-full-unit-warning-clean.xcresult` — 1,277 logical tests passed, 0 failed, 0 skipped; and
- exact `fc35c85` clean unsigned generic-iOS Release build: `.artifacts/build-results/wave28-release-warning-clean-fc35c85.xcresult` — succeeded with 0 warnings and 0 errors.

The `cd496a1` proof remains composite and includes the retained failure. Investigation found that `issue` rejected retired consumed IDs but not IDs whose receipts remained active; UUID-ordered compaction made the gap intermittent. `e71c62c` rejects both active and retired consumed IDs and adds a deterministic active-record replay regression. `fc35c85` preserves that repair and closes the subsequent clean-build warnings without disabling default actor isolation.

Nothing in this receipt proves a push, signed build, phone install, physical launch, visible physical behavior, human acceptance, live CloudKit/provider/StoreKit use, OAuth, source write, distribution, or public release.

### The category review changed presentation, then closed its rendered defects

The two-pass category review is reconciled locally through exact product source `8200f5c`. It adds no capability, tab, dashboard, provider, source connection, or automatic action.

| Decision or correction | Exact source | Qualified evidence | Still open |
| --- | --- | --- | --- |
| **Today hierarchy** | `d658620` | Right Now precedes routine and schedule controls; standard and Accessibility XXXL frame-order/reachability tests pass | five-second human scan, spoken VoiceOver, keyboard, physical use |
| **State versus identity** | `d658620`, `f049ae8` | Priority, Informational, and Hidden today keep explicit words and accessibility values; one narrow state accent no longer competes with the activity identity cue; synthetic light, DEBUG dark-palette, and Increased Contrast fixtures pass | production ships light appearance; broader device and human state comprehension remain open |
| **Review hierarchy and effect** | `53d5de5`, `ecac1d6`, `8200f5c` | present facts lead; omitted fields are collapsed but individually inspectable; exact prospective local Save effect remains pinned beside Save; duplicate omission and effect copy is removed | physical create -> inspect -> edit -> save -> relaunch, Calendar unchanged observation, and human comprehension |
| **Disclosure accessibility** | `415c48f` | both review flows expose deterministic `Collapsed` and `Expanded` values without changing Save or persistence behavior | spoken output, rotor order, focus return, and physical acceptance |

The [comparable synthesis](evidence/research/category-comparable-synthesis-2026-09-01.md) records the first-party public and installed-Mac evidence with its safety stops. The [rendered closure](evidence/research/category-minder-evidence-closure-2026-09-01.md) and [density refinement](evidence/research/category-review-density-refinement-2026-09-01.md) retain the synthetic screenshots, cross-review corrections, and test boundaries.

Exact `8200f5c` passes 1,287 logical deterministic tests, zero failures, zero skips; the complete VisualCorrection UI suite passes 10/10; and the generic iOS Simulator build succeeds. The durable summary, raw result locations, screenshot checksums, and claim boundary are in [the final category integration receipt](evidence/category-review-final-integration-2026-09-01.json).

The [final category device-install receipt](evidence/device-category-review-final-install-2026-09-01.json) records an Apple Development-signed build from repository head `d4f2100`, whose `ios/Minder` product code is unchanged from `8200f5c`, installed and listed as Minder 1.0 (11) on the test iPhone. The separate launch attempt was denied because the phone was locked, so visible physical behavior and the review workflow remain unproved. Public US lookup still returns no Minder listing; authenticated App Store Connect status remains unverified. (At 2026-09-01. 1.0 has been public since 2026-09-20.) No push, distribution, submission, public release, participant use, or human acceptance follows from this installation.

### Every remaining outcome is in scope; authority changes execution mode

| Required workstream | Work that proceeds now | Gate for live activation or acceptance | Current state |
| --- | --- | --- | --- |
| **Freshness and physical invalidation** | lifecycle policy, maximum-age candidates, invalidation contract, fixtures, runtime seam, recovery copy | authorized exact device build observed through active, suspended, store-change, permission-loss, offline, unavailable, and failure states | production still passes `freshness: nil`; no maximum age is accepted. *2026-09-25: freshness now comes from `TrustedDayCalendarLifecycleOwner` with a 15-minute release policy, which applies only after the person accepts it; no rendered control accepts it. ADR-0014 was accepted on 2026-09-24 with that policy for every install ([ADR-0020](../decisions/0020-calendar-freshness-policy-acceptance.md)); source applies it, with simulator evidence only.* |
| **Runtime relationships and cross-view evaluation** | real producer, reviewed relationship store, invalidation, Undo, projector input, real-example fixture | exact-source physical and human review without source mutation or hidden conflict | product disclosure derivation exists, but canonical TD-FX02, TD-FX03, and TD-FX05 evaluation still has no relationship inputs |
| **Selected intake** | decide and implement the production `TodayCardItem` or projector representation; add dedupe and provenance fixtures | exact Share/paste/mail intake, review, save, relaunch, and cleanup receipt | the evaluator records `productionGap:selectedIntakeRepresentation`; no mapping is invented |
| **Full itinerary and readiness** | bridge the integrated persistent graph into reviewed source intake, relationships, readiness, Trip, and Today; keep the full fixture corpus | exact installed-store migration plus physical itinerary, route, alert, stale/change, accessibility, and human-comprehension evidence | full feature-off graph persistence and legacy migration are integrated through `42a6623`; source bridge, runtime composition, UI, live status, and physical proof remain open |
| **TD-15 notices and TD-29 notifications** | connect the reviewed privacy/lifecycle contract to the trusted projection, local platform scheduler, preference, and exact recovery route | mounted recipient plus usefulness, delivery, stale/expiry, accessibility, and privacy evidence | feature-off eligibility and receipt validation are integrated through `d878fdf`; scheduling, delivery, and mounted routing remain absent |
| **TD-37 App Intents and TD-46 Day-view automation** | register exact commands; build verified person-authored rule authority; connect central navigation, visible reason, and one-action return | physical Siri/Shortcut/Focus/Spotlight behavior and no review bypass | exact fixture contracts are integrated through `a40d765`; every live authority bridge remains explicitly unavailable. *2026-09-25: `MinderTrustedDayAppShortcuts` is registered and reads Day-view preferences; physical Siri, Shortcuts, and Focus behavior is still unrecorded.* |
| **TD-38 ActivityKit and TD-39 WeatherKit** | connect the compiled bounded current-action and sourced preparation paths to trusted projection, exact plan/place resolution, platform capability, opt-in, attribution, and visible recovery | comparative task and diary evidence or proof-backed removal | compiled feature-off seams are integrated through `15a6c18`; entitlement/capability, live response, runtime mount, UI, and acceptance proof remain open |
| **TD-42 Reminders and TD-43 external task/meeting sources** | connect the compiled selected-list EventKit reader and external-provider contract to permission/selection UI, persistence, projection, recurrence expansion, canonical OAuth, and evidence-selected providers | permission comprehension, real refresh, read-only boundary, provider lifecycle, and physical acceptance | EventKit plus provider-neutral external snapshot seams are integrated through `bda42c5`; runtime remains hard unavailable and recurring reminders intentionally fail closed pending the required exact-occurrence policy |
| **TD-23 personal sync** | configure the integrated private CloudKit transport and app-scoped runtime owner for an accepted container, entitlement, authenticated same-person scope, and visible recovery | authorized same-person two-device evidence and accepted cloud/account lifecycle | local queue/recovery, sealed cloud state, CloudKit fetch/modify transport, account/device lifecycle, notification routing, and settings state are integrated; the default build is not configured and no live account or two-device proof exists |
| **TD-24 household collaboration and approval** | connect the native runtime to authenticated membership, shared CloudKit storage, real invitation/decision lifecycle, and recovery for commitments, chores, errands, shopping, packing, and meal preparation | accepted identity, list membership, assignee, recurrence, completion authority, revoke/delete, retention, incident access, App Privacy, and two-person use | typed shared-work lifecycle, durable local state, native review/settings surfaces, a two-person fake, and fail-closed CloudKit readiness are integrated; no live CloudKit account, entitlement, transport, physical two-person test, or human acceptance exists |
| **TD-25 through TD-28 email, mailbox, hosted AI, and signed ingress** | connect the fail-closed provider/crypto seams to trusted provider and key registries, transport, hosted/business authority, persistence, consent UI, and operations | accepted provider, credentials, deployment, lifecycle, cost, privacy, abuse, and per-item consent | exact provider and cryptographic boundaries are integrated through `a3b5284`; Release has no fixture issuer/verifier and every hosted or signed runtime path remains unavailable; local Share/paste/document paths remain separate |
| **TD-30, TD-31, and TD-49 live data and external actions** | select providers; connect the reviewed live-status/handoff and operation-specific action contracts to credentials, lifecycle/privacy/cost authority, exact review, recovery, and source-preservation controls | accepted provider data authority and exact per-operation success, failure, uncertain-state, recovery, and unchanged-source proof | provider-neutral live status/handoff is integrated through `a75b600` and exact actions through `34c5736`; both runtimes remain unavailable |
| **TD-22 and TD-32 business, entitlement, support, and operations** | configure the integrated StoreKit/package runtime only after package, price, allowance, support, privacy, and recovery decisions are accepted | measured value/cost, App Privacy, support readiness, and accepted public price/package | fail-closed StoreKit loading, verified entitlement, purchase/restore states, content-free cache/diagnostic, reset, and native settings are integrated; default product IDs are nil, so no package, price, purchase, or paid access is active |
| **TD-50 through TD-53 realistic planning** | connect the integrated capacity, reversible Minder-owned placement, flexible-time, and bounded look-ahead owners to accepted source inputs and the native review surface | exact source/list/assignee/recurrence/completion authority, physical workflow, unchanged-source proof, overload and unknown comprehension, diary usefulness, and proof-backed removal for any rejected outcome | all four local owners and their coordinator/review surface are integrated at `e71c62c`; production starts unavailable because no validated runtime artifacts are supplied |
| **TD-54 through TD-56 commitment coordination and follow-up** | connect integrated private availability, full lifecycle/material, and selected follow-up owners to accepted provider and selected-input authority | accepted provider action authority, private-busy and missing-source proof, recurrence/material integrity, no passive capture, physical/two-person/human acceptance | all three local owners are integrated and tested; provider execution, live collaboration, physical flow, and human acceptance remain open |
| **TD-57 through TD-60 execution, reflection, retrieval, and preference control** | bind integrated focus, reflection, retrieval, and preference owners to accepted current inputs through the native planning review | exact selection, honest actual/estimate/completion state, no surveillance, privacy-safe partial retrieval, controlled/exportable/resettable memory, and no hidden inference | all four local owners are integrated at `e71c62c`; its exact-head broad suite passes. The preceding `cd496a1` failure and repair remain explicit evidence. |
| **TD-61 through TD-63 offline, mobility, and selected communications** | connect integrated offline continuity, reviewed transport/route authority, and literal selected-communication intake to accepted live boundaries and physical flows | honest stale/expired behavior, no new authority from expired evidence, no silent mode selection, exact source/content boundary, safe local intent, reconnect review, retention/deletion, and no ambient conversation access | all three local owners and native selected-communication review/consent surfaces are integrated; live routing, external communication links, physical use, and human acceptance remain open |
| **Hands-on comparables** | run the expanded calendar/task/shared-list/intake/sync/household/system/travel/action/package protocol with synthetic data, including chores, errands, shopping, packing, meal preparation, assignment, completion, and revocation | separate approval for paid accounts, installs, trials, connections, household participants, and external actions | first-party desk research is current to 2026-08-30; hands-on claims remain absent |
| **Interviews and diary pilot** | recruit, consent, prepare exact tasks and content-minimized receipts | participant, exact build, device, fallback, recovery, and privacy readiness | not started; participant report and measured human acceptance remain separate |
| **Bounded enablement and release** | maintain capability-by-capability enablement, recovery, and rollback while production remains feature-off | every required outcome has accepted evidence or proof-backed removal; exact candidate passes physical, accessibility, comparable, pilot, privacy, support, and business gates | TD-50 through TD-63 now have named local owners and test coverage; production still defaults every Trusted Day flag false, and push, distribution, public release, physical install, and human acceptance remain separate decisions. *2026-09-25: Release passes `.calendarTrustMount`; distribution, public release, and a physical install of 1.0.2 (40) have happened ([E-TF-40](evidence/testflight-build-40-2026-09-23.json)); push and human acceptance remain open.* |

No provider, mailbox, cloud, household, notification, live-travel, WeatherKit, ActivityKit, Reminders, automation, external-action, or source-write path may be removed because its live authority is missing. Contracts, fixtures, local fallback, user experience, provider selection, and feature-off implementation proceed in parallel. Only credentials, deployment, remote processing, source mutation, another person's data, and public claims wait for their exact gates.

### Scope-completion waves can run in parallel

This table owns the full schedule. The receipts above record completed local slices; unreceipted lanes remain required work. Each new code lane gets its own linked worktree and disjoint file ownership before implementation starts.

| Wave | Parallel lanes | Shared merge gate |
| --- | --- | --- |
| **14. Rebaseline breadth** | PRD/BRD, market baseline, release plan, board, traceability, full-itinerary fixtures, removal-decision template | one inclusion-by-default contract; every FP-17 through FP-42 outcome maps to TD ownership and acceptance |
| **15. Continuity and ingress** | personal sync; household approval; forwarding/mailbox/hosted/signed ingress; business entitlement and lifecycle | versioned identity, consent, data-lifecycle, conflict, entitlement, outage, and local-fallback contracts |
| **16. Sources, travel, and actions** | Reminders reader; external task/meeting snapshots; full Trip graph; readiness; live provider or handoff; external actions | shared source snapshot, exact action, receipt, freshness, and authority interfaces; no private provider schema |
| **17. System delivery** | notices; notifications; App Intents; Day-view automation; ActivityKit; WeatherKit; widget/privacy updates | one privacy-filtered projection and command route with exact target, freshness, expiry, denial, recovery, and accessibility behavior |
| **18. Integrated proof** | production mounts; full regression; physical workflows; comparable tasks; interviews; diary pilot; pricing/support/incident evidence | every required outcome accepted or removed with proof; exact source, build, install, use, acceptance, distribution, and public release remain separately receipted |
| **19. Continuity runtime foundations** | durable personal-sync persistence; authenticated household runtime; cryptographic forwarding/mailbox/hosted ingress and lifecycle authority | account isolation, crash recovery, exact human authority, deletion/audit lineage, canonical signatures, replay, retention, and local fallback pass independent review |
| **20. Realistic planning breadth** | seven independently owned lanes: capacity, reviewed time placement, flexible time, look-ahead, availability, commitment lifecycle/material, and selected follow-up | TD-50 through TD-56 frozen contracts and fixtures pass independently within their declared dependency order; no source write, privacy leak, passive capture, or second timeline |
| **21. Execution, reflection, retrieval, and preference control** | four disjoint feature-off lanes: focus execution, reflection, trusted retrieval, and preference memory | TD-59 and TD-60 may start concurrently; TD-57 follows reviewed TD-51/52 and TD-58 follows TD-57. Each primary TD passes independent P0/P1 review, two focused serial runs, unsigned Release builds, then exact-head combined/full serial gates |
| **22. Offline, mobility, and literal communications** | three disjoint feature-off lanes: offline Trusted Day continuity, transport-mode/route authority, and selected communication intake | TD-61/62/63 start concurrently from the expanded contract; each passes independent P0/P1 review, two focused serial runs, unsigned Release build, and exact-head integration gates before a consumer uses it |
| **23. Runtime composition** | recurring Reminders expansion; personal and household task/list projection; selected-intake mapping; reviewed relationship store; Trip/readiness bridge; offline checkpoint; central trusted projection; Sources, Review, and Today mounts | one immutable authority pair feeds visible product routes; shared chores, errands, shopping, packing, and meal preparation retain source/list/assignee/completion authority; flags remain false until exact physical and human gates pass |
| **24. External and platform activation** | App Intents/automation, notifications, ActivityKit, WeatherKit, external task/meeting providers, live travel/handoff, StoreKit/business, support/incident, exact source actions | each capability receives its own permission, lifecycle, privacy, cost, outage, recovery, accessibility, physical, and provider receipt |
| **25. Market and release proof** | expanded hands-on comparables, interviews, diary, price/package, privacy, exact-device workflows, full regression, archive/distribution/public evidence | every required outcome is accepted or removed with market and product proof; source, build, install, use, acceptance, distribution, release, listing, and download remain separate facts |

### Wave 20 has seven parallel owners

All seven lanes branch from the same accepted integration commit. They may add only their owned production directory and named focused test file. They must not edit the Xcode project, shared source/provider types, `ContentView.swift`, central projection, feature flags, entitlements, or another lane's files. The integration lane alone owns any shared project or contract change discovered after dispatch.

| Primary owner | Worktree and branch | Owned files | Frozen inputs and output | Independent exit and integration dependency |
| --- | --- | --- | --- | --- |
| **TD-50 capacity and risk** | `.worktrees/minder-trusted-day-wave20-capacity`; `codex/minder-trusted-day-wave20-capacity` | `ios/Minder/Minder/DayPlanning/Capacity/**`; `ios/Minder/MinderTests/TrustedDayCapacityTests.swift` | Consumes immutable source snapshots, task/commitment semantics, Trip/readiness time, personal boundaries, and an explicit clock. Produces a value-only capacity result with load, at-risk reasons, and unknown inputs; exposes no mutation API. | Frozen fixture covers overload, feasible load, missing estimate, unavailable source, travel/preparation time, and dependency risk. Integrates before TD-51 and TD-53. |
| **TD-51 reviewed time placement** | `.worktrees/minder-trusted-day-wave20-time-placement`; `codex/minder-trusted-day-wave20-time-placement` | `ios/Minder/Minder/DayPlanning/TimePlacement/**`; `ios/Minder/MinderTests/TrustedDayTimePlacementTests.swift` | Consumes TD-50 output plus frozen review/action contracts. Produces Minder-owned plan blocks and exact reversible proposals while preserving source task, due date, event, and focus hold as separate records. | Lock, move, split, skip, restore, Undo, conflict, and unchanged-source fixtures pass. May build against a local fixture contract in parallel; integrates after TD-50. |
| **TD-52 flexible time** | `.worktrees/minder-trusted-day-wave20-flexible-time`; `codex/minder-trusted-day-wave20-flexible-time` | `ios/Minder/Minder/DayPlanning/FlexibleTime/**`; `ios/Minder/MinderTests/TrustedDayFlexibleTimeTests.swift` | Consumes frozen recurrence, scope, review, and clock contracts. Produces routines, focus windows, breaks, buffers, and boundaries with typed flexible-state semantics. | Move, skip, miss, minimum-duration, allowed-window, fixed-conflict, and scope fixtures pass without fabricating completion. Integrates independently and before TD-53. |
| **TD-53 bounded look-ahead** | `.worktrees/minder-trusted-day-wave20-look-ahead`; `codex/minder-trusted-day-wave20-look-ahead` | `ios/Minder/Minder/DayPlanning/LookAhead/**`; `ios/Minder/MinderTests/TrustedDayLookAheadTests.swift` | Consumes frozen trusted-graph, TD-50 capacity, TD-52 flexible-time, Trip, source-health, timezone, clock, and expiry values. Produces tomorrow/week/Trip preparation projections rooted in Today. | Stale, partial-source, timezone, unknown-input, no-second-timeline, and exact-review fixtures pass. May build fixture projections in parallel; integrates after TD-50 and TD-52. |
| **TD-54 availability and scheduling** | `.worktrees/minder-trusted-day-wave20-availability`; `codex/minder-trusted-day-wave20-availability` | `ios/Minder/Minder/CommitmentCoordination/Availability/**`; `ios/Minder/MinderTests/TrustedDayAvailabilityTests.swift` | Consumes explicit source scope, TD-41 source health, TD-55 lifecycle facts, boundaries/buffers, privacy policy, timezone, and TD-30 action interface. Produces privacy-safe busy/free or offered-slot proposals; a missing source never becomes free time. | Private-title, excluded/unavailable-source, expiry, proposal/poll/invitation, uncertain-result, and no-write fixtures pass. May build against frozen lifecycle fixtures in parallel; integrates after TD-55. |
| **TD-55 lifecycle and material** | `.worktrees/minder-trusted-day-wave20-lifecycle-material`; `codex/minder-trusted-day-wave20-lifecycle-material` | `ios/Minder/Minder/CommitmentCoordination/Lifecycle/**`; `ios/Minder/MinderTests/TrustedDayCommitmentLifecycleTests.swift` | Consumes immutable source snapshot and minimum-content material references. Produces typed occurrence/series, organizer/invitee, RSVP, free/busy, cancellation, working-location/OOO, conference, attachment, and source-link facts. | Recurrence exception, role, RSVP, cancellation, timezone/all-day, conference, attachment lineage, missing material, and minimum-content fixtures pass. Integrates before TD-54 and TD-56. |
| **TD-56 selected follow-up** | `.worktrees/minder-trusted-day-wave20-follow-up`; `codex/minder-trusted-day-wave20-follow-up` | `ios/Minder/Minder/CommitmentFollowUp/**`; `ios/Minder/MinderTests/TrustedDayCommitmentFollowUpTests.swift` | Consumes explicit selected-input, typed proposal/review, TD-55 target identity, TD-63 selected-communication envelope, retention/deletion, and TD-30 action contracts. Produces evidence-bound decision/task/owner/date proposals with no passive capture or assignment. | Correction, discard, ambiguous owner/date, non-action, raw-material deletion, retention, no-recording, no-silent-assignment, and unchanged-source fixtures pass. Notes/document paths may build after TD-55; selected message/thread/call-note conformance integrates after TD-63. |

Each lane exits with two clean focused test runs, one unsigned simulator build, a local commit, an exact receipt, and independent review. Contract-local fixtures may be built in parallel. Integration order expresses data dependency only; it is not permission to defer work.

### Wave 21 has four disjoint implementation owners

All lanes are feature-off and value-only at first. No lane adds a provider call, UI mount, mutation API, passive capture, or hidden inference. TD-59 and TD-60 may begin together from the accepted docs/contract baseline. TD-57 begins only after exact reviewed TD-51/TD-52 contracts; TD-58 begins after accepted TD-57. A lane owns only the named directory and test file; the integration lane owns any shared contract/project change.

| Primary owner | Worktree and branch | Owned files | Inputs and output | Exit and dependency |
| --- | --- | --- | --- | --- |
| **TD-57 focus execution / FP-38** | `.worktrees/minder-trusted-day-wave21-focus`; `codex/minder-trusted-day-wave21-focus` | `ios/Minder/Minder/DayExecution/Focus/**`; `ios/Minder/MinderTests/TrustedDayFocusExecutionTests.swift` | Reviewed TD-51/TD-52 plans plus TD-17/20/37/38. Produces exact selection, focus state, reviewed breakdown, transition cues, and editable/clearable actual-time observations with timer/manual provenance and correction history. | Focus/interrupt/transition/timer-recovery/manual-correction/actual-vs-estimate fixtures; independent P0/P1 review; two focused serial xcresults and unsigned Release build. Starts after TD-51/TD-52. |
| **TD-58 reflection / FP-39** | `.worktrees/minder-trusted-day-wave21-reflection`; `codex/minder-trusted-day-wave21-reflection` | `ios/Minder/Minder/DayReflection/**`; `ios/Minder/MinderTests/TrustedDayReflectionTests.swift` | TD-50/51/57 plus TD-17/19/23. Produces plan-versus-actual values bound to exact plan/source snapshot/freshness/evidence, explicit check-in, daily/weekly review, reviewed carry-forward, and suggestion decisions. | Changed/unavailable-source unknown/review, reflection/carry-forward, and the same review/test/build gates. Starts after TD-57. |
| **TD-59 trusted retrieval / FP-40** | `.worktrees/minder-trusted-day-wave21-retrieval`; `codex/minder-trusted-day-wave21-retrieval` | `ios/Minder/Minder/TrustedRetrieval/**`; `ios/Minder/MinderTests/TrustedDayRetrievalTests.swift` | TD-40/41/42/43/47/55 plus TD-20. Produces deterministic scoped result/partiality/provenance contract and bounded authorized-field semantic seam. | Partial/excluded/private/no-match plus deletion/revocation/exclusion/retention-reset invalidation across deterministic/semantic indexes, caches, snippets, counts, and routes; same review/test/build gates. May start concurrently with TD-60 from accepted baseline. |
| **TD-60 preference memory / FP-41** | `.worktrees/minder-trusted-day-wave21-preferences`; `codex/minder-trusted-day-wave21-preferences` | `ios/Minder/Minder/PreferenceMemory/**`; `ios/Minder/MinderTests/TrustedDayPreferenceMemoryTests.swift` | TD-05/09/17/19/23/41/50/52. Produces typed settings/overrides/suggestions/source-facts with scope/history/portability/invalidation and deterministic precedence/expiry, including reviewed transport mode, route/airport allowances, mobility/accessibility and vehicle constraints, parking, and terminal transfer. | Create/override/reject/edit/forget/export/reset/invalidation plus source-fact/override/setting/suggestion conflict/expiry and transport-input fixtures; same review/test/build gates. May start concurrently with TD-59 from accepted baseline. |

After each accepted integration, run an exact-head combined focused serial suite and full serial suite with unique xcresults plus an unsigned Release build. No integration receipt claims install, activation, provider behavior, UI mount, or human acceptance.

### Wave 22 has three disjoint implementation owners

All three lanes begin feature-off from the accepted FP-0 through FP-42 / TD-01 through TD-63 contract. They may define and test their owned value contract immediately. A lane that consumes another TD's authority cannot integrate until that exact authority head passes independent review. No lane adds network, provider, mailbox, message-history, recording, location-history, source-write, UI-mount, or system-surface authority.

| Primary owner | Worktree and branch | Owned files | Inputs and output | Exit and dependency |
| --- | --- | --- | --- | --- |
| **TD-61 offline continuity / FP-42** | `.worktrees/minder-trusted-day-wave22-offline`; `codex/minder-trusted-day-wave22-offline` | `ios/Minder/Minder/OfflineContinuity/**`; `ios/Minder/MinderTests/TrustedDayOfflineContinuityTests.swift` | TD-23/37/38/40/41/44/45/47/50/54/59. Produces a versioned privacy-filtered checkpoint, per-source age/expiry/coverage, safe local-intent queue, invalidation plan, and exact reconnect comparison. | All/Work/Family plus ordinary/Trip offline, relaunch, expired/live-unavailable, source loss, copied-value/replay, system-projection invalidation, reconnect change/conflict, and no-new-authority fixtures; independent review, two serial xcresults, Release build. |
| **TD-62 transport and route authority / FP-22** | `.worktrees/minder-trusted-day-wave22-transport`; `codex/minder-trusted-day-wave22-transport` | `ios/Minder/Minder/TransportReadiness/**`; `ios/Minder/MinderTests/TrustedDayTransportReadinessTests.swift` | TD-09/10/31/48/60. Produces reviewed mode, origin/destination, mobility/accessibility and vehicle constraints, route evidence/freshness, milestone arithmetic, correction, and unsupported/manual fallback. | Drive/transit/walk/cycle/ride/parking/rental/terminal-transfer, stale/no-route/inaccessible, timezone/connection, airport-arrival/boarding/check-in/security, copied-value/replay, and no-silent-mode fixtures; same review/test/build gates. Live MapKit/provider remains separate. |
| **TD-63 selected communications / FP-26/37** | `.worktrees/minder-trusted-day-wave22-selected-communications`; `codex/minder-trusted-day-wave22-selected-communications` | `ios/Minder/Minder/SelectedCommunications/**`; `ios/Minder/MinderTests/TrustedDaySelectedCommunicationTests.swift` | TD-12/13/14/17/19/25/26/34/55/56. Produces one exact selected message/thread/call-note envelope with source pointer, content boundary, one-time consent, dedupe, retention/deletion, and safe link-back. | Exact selection/wrong-item, content minimization, consent/replay/collision, correction/discard/save, deletion, missing link, copied-value authority, and proof that unselected thread/history is unavailable; same review/test/build gates. |

## Immediate sequence

**Update 2026-09-25.** Step 1's install has happened for later builds: 1.0.2 (40) was installed on the test iPhone from its archive ([E-TF-40](evidence/testflight-build-40-2026-09-23.json)). Launch, recovery, accessibility, complete workflows, and human acceptance on an exact build are still unrecorded. Step 2's maximum age exists in source as a 15-minute release policy, but no rendered control can accept it; since ADR-0014's acceptance on 2026-09-24 ([ADR-0020](../decisions/0020-calendar-freshness-policy-acceptance.md)), source applies it to every install, with simulator evidence only. Step 7's distribution, submission, and public listing happened for 1.0 through 1.0.2. The list below is the 2026-09-01 sequence.

The local feature-off implementation is integrated through TD-63 at code head `fc35c85`. What remains is physical evidence and live authority, not another undispatched local-owner wave.

1. Produce a signed build from the exact integrated head, install it on Nino's connected and trusted iPhone, then separately record launch, visible behavior, recovery, accessibility, complete workflows, and human acceptance.
2. Observe lifecycle invalidation on that authorized hardware build and accept or reject one versioned maximum age. Until then, keep production freshness `nil` and runtime inputs unavailable.
3. Supply real relationship and selected-intake inputs without letting test fixtures stand in for production behavior. Keep Calendar, task, provider, household, and communication writes behind exact review.
4. Connect CloudKit, provider, routing, communication-link, hosted, and StoreKit boundaries only after each credential, privacy, cost, lifecycle, recovery, and operation authority is accepted. Prove live reads, writes, uncertain states, and source preservation separately.
5. Run the expanded hands-on comparable protocol after each required install, paid tier, account, connection, or external action receives its own approval. Then run consented interviews and the diary pilot against the exact build.
6. Preserve the failed `cd496a1` receipts, the `e71c62c` replay-repair receipts, and the warning-clean `fc35c85` receipts. Future evidence adds to this lineage; it does not erase it.
7. Enable only capabilities that pass every named gate. A capability that does not pass remains required until a proof-backed removal record is accepted. Push, distribution, submission, public listing, download, physical install, and human acceptance remain separate facts.

No public product claim changes until the integrated feature, exact build, public release state, and observed use support it.
