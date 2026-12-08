# Minder — agent entry

Read before changing anything user-facing, in this order:

1. `docs/product-requirements.md` — acceptance authority.
2. `DIRECTION.md` — design direction: thesis, character (settled by S2 of the redesign plan), anti-goals, the object / action / state matrix, `design_intent`, ledger, content reads. A control with no matrix row is a defect.
3. `docs/definition-of-done.md` — what "done" means, including **Rendered acceptance**: a changed surface needs a cold screen review under `docs/evidence/screen-reviews/` by a reviewer who did not build it. Passing tests do not satisfy it. Closeout names what was removed.
4. `docs/design/marquee-harvest.md` — the current design work: what is ported from Marquee onto the original Today (`decisions/0019-today-stays-on-the-original-system.md`), and what waits on Nino. `docs/design/redesign-plan.md` records the S0–S7 pass before it, now closed.
5. `METHODOLOGY-AMENDMENTS.md` — why the above exists.

Blueprint reviewers live in `.claude/agents/blueprint/reviewers/`; `screen-composition-reviewer` runs at Codex closeout as an advisory. Since 1.0.1 (39), releases are built from `main`'s product source on a `release/<version>` branch; each TestFlight receipt's `source` block names the branch, the release commit, and the product-source commit. Earlier builds did not: build 12 came from `codex/minder-ai-native-release-plan`, and 1.0 (35) and (36) from an uncommitted worktree. Check the receipt before assuming a build matches `main`. Work in a linked worktree under `.worktrees/`, never in the main checkout.

A build installed on Nino's phone from Xcode gets a build number no release will use (for
example `39.1` on top of TestFlight 39), set for that build only and never committed. On
2026-09-22 a Marquee build installed as 1.0.1 (39) was indistinguishable from the build in
App Review.
