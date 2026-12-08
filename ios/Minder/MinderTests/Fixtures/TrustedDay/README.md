# Trusted Day fixture corpus

This is a synthetic corpus for Trusted Day contract v1. It freezes the cases every implementation lane must support before source adapters, relationship logic, Day views, travel readiness, or review UI are joined.

Read the [release plan](../../../../../docs/ai-native-release-plan.md) and the [execution board](../../../../../docs/trusted-day-execution-board.md) for product meaning and lane ownership. The fixture format is defined in [schema.json](schema.json); the listed scenarios are indexed by [manifest.json](manifest.json).

## Run the validator

```sh
xcodebuild test -project ios/Minder/Minder.xcodeproj -scheme Minder \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -parallel-testing-enabled NO \
  -only-testing:MinderTests/TrustedDayFixtureTests
```

The test loads this source folder directly from its test-local source path. The Xcode project uses a synchronized test group, so no project-file edit is required. The corpus is not a production resource and must not be read by the app target.

## Boundaries

- Every value is invented. The corpus contains no account, calendar, travel, location, participant, or provider data from a real person.
- A green validator proves fixture coherence only. It does not prove a production engine, EventKit, MapKit, model behavior, simulator UI, device workflow, pilot outcome, distribution, or release.
- `sameCommitment`, `related`, `separate`, `conflict`, and `unresolved` are contract-v1 relationship outcomes. None permits a source record to be edited, deleted, merged, or hidden.
- Built-in **All sources** uses `allConfigured` membership and may resolve to no configured sources. Saved Day views use non-empty `exact` source-ID membership only.
- An unavailable included source makes `viewCompleteness` `partial`. An unavailable excluded configured source makes `safetyCoverage` `limited`. They are intentionally different states.

## Fixture conventions

- `affectedItemCount` is `{ "state": "known", "value": n }` or `{ "state": "unknown" }`. `excludedSourceCount` is separate. If unavailable evidence prevents a reliable total, the affected count is unknown.
- A snapshot records separate permission, refresh, and completeness states, plus `lastSuccessfulObservationAt`, `doNotDisplay` or `labeledLastKnown`, a `SourceIssueReason`, a typed `SourceRecoveryRoute`, and contract-v1 `FieldVisibility`. These are synthetic descriptions of required behavior, never provider calls.
- A cross-view warning mirrors `PrivacySafeConflictDisclosure`: only a source label or overlap window may be disclosed, plus `ConflictDisclosureReason`, freshness, and a recovery route. It contains no excluded-source field.
- A review expectation mirrors `ReviewProposal` and `DecisionReceipt`: exact targets, evidence signature, deterministic explanation template, offered and selected `ProposalChoice`, `ProposalVisibleEffect`, `ProposalScope`, `HardExclusion`, decision result, and recovery. It does not apply a change.
- Flight readiness lists each operational field meaning explicitly. Its leave-by arithmetic uses the selected operational target, never a generic departure-time event start.
