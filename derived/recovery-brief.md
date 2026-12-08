# minder — recovery brief

Derived 2026-08-24T13:54:45.564Z at commit `d147a12` — rerun `npm run derive` to refresh; never hand-edit.

## Where things stand — manifest verdict: PASS

All declared outcomes served and proven.

## Recent movement (git)

- docs(ios): record Today boundary evidence
- refactor(ios): extract Today presentation boundary
- docs(ios): record reusable routine evidence
- fix(ios): roll back failed routine saves
- fix(ios): surface routine persistence failures

## Outputs

- recovery-brief (recovery-brief, ready) → maintainer.recover-context
- boot-packet (agent-boot-packet, ready) → next-agent.bootstrap

## The account (canonical truth)

- decisions: `decisions/` (7 entries)
- config: `blueprint.yml`
- requirements: `docs/product-requirements.md`
- requirements_traceability: `docs/requirements-traceability.md`
- native_implementation: `docs/native-technical-implementation.md`
- native_test_strategy: `docs/native-test-strategy.md`
- definition_of_done: `docs/definition-of-done.md`
- implementation_handoff: `docs/implementation-handoff.md`

## Decisions

- `decisions/0001-pilot-and-product-boundary.md` — ADR-0001 — Start with a nanny workflow inside a family logistics product
- `decisions/0002-calendar-authority-and-input-safety.md` — ADR-0002 — Import the schedule, then protect the source
- `decisions/0003-use-blueprint-lean.md` — ADR-0003 — Use Blueprint lean; let agents execute inside it
- `decisions/0004-defer-native-framework.md` — ADR-0004 — Defer the native framework until device facts are known
- `decisions/0005-commit-to-build-and-use-feedback-for-direction.md` — ADR-0005 — Commit to the build; use family feedback to shape it
- `decisions/0006-use-swiftui-for-ios-first-pilot.md` — ADR-0006 — Use SwiftUI for the iOS-first personal pilot
- `decisions/0007-use-minder-as-working-product-language.md` — ADR-0007 — Use Minder as the working product language
