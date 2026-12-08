---
adr: 0008
status: Accepted
date: 2026-08-24
serves: existing caregiver/parent planner jobs
---

# ADR-0008 — Keep the Minder assistant inside the review boundary

## Context

Minder's current loop lets a person bring in information, inspect a proposed change, and explicitly save it. Calendar facts stay source-owned, while Minder-owned activities and local details remain separately identifiable. This protects a caregiver or parent planner when the information is incomplete, stale, or wrong.

Selected content from Mail can enter the same iOS Share sheet as other user-selected content. That does not create a Minder email inbox or authorize access to a mailbox. Optional hosted interpretation could make a draft easier to prepare, but it adds a disclosure and consent boundary. Proactive help has a different risk: a suggestion can be useful without changing a plan or contacting the person.

## Decision

This is the accepted boundary for local assistant behavior. It does not approve a hosted provider, email receiver, mailbox connection, account system, or background processing.

[ADR-0009](0009-local-trip-and-assistance-architecture.md) and [ADR-0010](0010-cloud-event-gateway-architecture.md) are Proposed designs. They do not change this decision. Both must implement the interaction, identity, evidence, consent, and review rules in the required [Minder assistant design](../docs/minder-assistant-design.md) contract before any separately authorized implementation.

- A user-selected item, including content shared from Mail, enters the current bounded local-first intake. Minder uses local deterministic extraction first. If that cannot produce a sufficient draft, optional hosted AI may return a structured proposal only after per-item consent to send the minimum necessary data.
- Editable review and explicit **Save** or **Review later** remain the only mutation path. The assistant has no calendar or Minder mutation tool. It cannot save, approve, schedule, delete, or alter an activity or detail.
- Version 1 proactive help is a separate opt-in, activity-scoped in-app suggestion capability. It uses only local, approved data. It does not send push notifications, inspect new content in the background, or make background changes. A dismissal is local to the exact activity and its current evidence; the unchanged suggestion stays hidden, while a changed evidence state may be shown again.
- A direct forwarding address and mailbox OAuth are deferred until a separate decision covers backend, identity, retention, provider, and abuse controls. Minder must not imply that an email inbox or email account connection already exists.
- Evaluate a future forwarding address before mailbox OAuth. Forwarding may offer a narrower, user-directed intake surface; it still requires its own retention, identity, provider, and abuse decision before any implementation.

## Why

The assistant can help organize information without becoming a second authority over the day. A structured proposal keeps uncertainty visible and leaves the person responsible for the final change. This matches the existing calendar boundary: imported facts are not silently changed, and app-owned changes remain reviewable and reversible.

Mail is an input source only when a person deliberately selects and shares an item. Treating that action as permission to read a mailbox would turn a narrow intake action into continuing access. A forwarding address and OAuth need a dedicated decision rather than being smuggled in through a Share-sheet feature.

An opt-in in-app suggestion can be evaluated on its own merits. It is deliberately not a notification system or an automation system. The person sees a suggestion in context and decides whether to act.

## Consequences

- Per-item hosted-AI consent needs a local privacy and consent receipt: what minimum data was sent, why, when, and the person's decision. No hosted provider, backend, account system, or model is assumed by this decision.
- Each draft and saved result must retain exact activity identity and intake provenance, including the user-selected source type, local or hosted extraction path, proposal uncertainty, and review outcome. It must not rely on a title match or regenerated output.
- Raw selected content, source files, and original email material are not retained beyond the existing bounded local extraction scope. A proposal may retain only the reviewed data and provenance needed to explain or correct it.
- Audit minimums are the consent receipt where applicable, intake and proposal identity, extraction path, exact target identity, review/save/review-later outcome, and a record that no automatic mutation occurred. These are product requirements for any implementation contract, not evidence that an audit service exists.
- Any slice that adds hosted interpretation, Mail-share handling, or proactive suggestions requires focused tests, relevant simulator evidence, and physical iPhone evidence for the actual Share, consent, review, save, relaunch, accessibility, and privacy behavior. Upload, tester availability, installation, and tester acceptance remain separate evidence gates.
- The [Minder assistant design](../docs/minder-assistant-design.md) document is the required interaction and data contract for ADR-0009 and ADR-0010. It must be current before either proposal can support an implementation decision.

## Revisit condition

Revisit this decision when a real pilot participant needs direct email intake or when evidence shows that local, user-approved, in-app suggestions do not support the daily planning loop. Any change that adds a mailbox connection, server-side retention, accounts, a hosted provider, background processing, push notifications, or assistant mutation authority requires a new accepted decision first.
