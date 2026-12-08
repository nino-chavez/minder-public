# Minder local assistance roadmap

The [Trusted Day intelligence release plan](ai-native-release-plan.md) is the canonical next-major-release map for trusted source projection, Day views, source status, commitment relationships, everyday planning, travel readiness, on-device understanding, system surfaces, parallel implementation lanes, and concurrent market validation. This roadmap remains the status record for the earlier local-assistance slices and their evidence gaps.

Status, 2026-09-25: the corrected source `449d109` is inside every 1.0.x release. 1.0 has been public since 2026-09-20, and 1.0.3 (41) has been the current public version since 2026-09-24. Whether the corrected task wording was checked on a phone is not recorded. The roadmap remains **implemented-open**. The paragraph below is the 2026-08-28 state.

Status at 2026-08-28: Build `61e72d538296bfa5db37f5f33f63d2d7dff8c7af` is version **1.0 (8)** with product source `43870de5cfbfbbe0904fcc839c40d4774616c08d`. E-TF-8 records its validated TestFlight state, E-DEVICE-25 records installation and launch on the test iPhone and iPad, and E-FINAL-1 closes the pre-device simulator gates at `f1704f1`. E-DEVICE-26 adds bounded physical iPhone task, Unscheduled-save, and public Share/App Group observations. That run exposed one task-review copy defect, corrected in follow-up source `449d1095c703be0e01788af703d8ece5bf8080a1`. The roadmap remains **implemented-open**, not accepted in use. The corrected source needs a new release; installation, launch, and simulator results still do not establish complete phone or iPad workflows, Harper acceptance, provider connection, cloud service, CloudKit sync, household collaboration, or Calendar write.

## Now: local, reviewed assistance

The local product path keeps source authority and review boundaries intact.

```text
selected Share item or manual paste
  -> deterministic local extraction
  -> editable review
  -> explicit local save or Review later

exact activity or Trip segment
  -> local, exact-target proposal or suggestion
  -> visible review or in-app cue
  -> local dismiss / restore / Undo where applicable
```

Current source includes:

- Bounded Share, manual-paste, image, and readable-document intake. Unsupported, protected, or unreadable content fails without an invented draft, raw-content upload, URL fetch, or automatic activity creation.
- Exact-target local review for activity and Trip flows. A local/on-device proposal remains a proposal; imported activities and reviewed Trip data do not silently save.
- Opt-in, in-app local suggestions. They are activity-scoped, expire, dismiss and restore locally, and can reappear only after relevant evidence changes.
- Bounded **Minder noticed** packing notices plus reversible hide, mute, restore, and Undo. Current hardening rejects stale Undo receipts rather than applying an old reversal over newer state.
- Reviewed exact destinations, travel guidance, and directions/call handoffs. No generic provider URL is synthesized from a name, confirmation, or flight number.

[ADR-0002](../decisions/0002-calendar-authority-and-input-safety.md) keeps Calendar read-only. [ADR-0008](../decisions/0008-minder-assistant-boundary.md) keeps assistant output review-bound. The current source does not add a backend, account, mailbox connection, provider OAuth, hosted model, background intake, assistant push notification, or Calendar mutation.

## Next: deliver the correction and finish the local proof

The next work is acceptance, not another assistance redesign.

```text
current TestFlight build state — recorded
  -> exact-build install and launch — passed on the test iPhone and iPad
  -> named local workflow checks
  -> accessibility and relaunch checks
  -> Harper mixed-day acceptance
```

For each applicable flow, prove the exact reviewed value, explicit correction, save or dismissal, force-close/relaunch, and unchanged Calendar boundary. Use a real Share representation when it is available; otherwise use the explicit manual-paste path. Test provider handoff only when the reviewed source supplied an exact safe target. A missing provider action is an honest result.

One physical text/URL Share-sheet and cross-process App Group handoff now has bounded evidence on the iPhone. The remaining local proof includes the corrected task wording on a new TestFlight build, image/Vision and readable-document extraction quality, physical MapKit/Maps and leave-alert behavior, Dynamic Type, VoiceOver, iPad layout/input behavior, widget behavior, cleanup of four synthetic Minder records, and human usefulness. Build 8 install and launch passed separately on the test iPhone and iPad; the iPad named workflows remain open. The rejected local iPad development signature is a superseded historical blocker, not acceptance evidence.

## Later: cloud and shared systems remain gated

[ADR-0009](../decisions/0009-local-trip-and-assistance-architecture.md), [ADR-0010](../decisions/0010-cloud-event-gateway-architecture.md), and [ADR-0011](../decisions/0011-separate-personal-sync-from-household-collaboration.md) are Proposed. They grant no authority to add cloud storage, CloudKit, accounts, shared state, household collaboration, direct forwarding, provider OAuth, hosted AI, notifications, or external actions.

FP-10 parent approval remains not started. It needs an Accepted decision for identity, family membership, shared persistence, authorization, retention, and two-person acceptance. Direct email and hosted AI each need their own accepted provider, consent, retention, deletion, and abuse boundary. Calendar writes remain prohibited unless a separate future ADR explicitly reverses [ADR-0002](../decisions/0002-calendar-authority-and-input-safety.md).

The detailed requirements and evidence gaps live in [requirements traceability](requirements-traceability.md). Update that map only when a source, test, device, delivery, or human-acceptance result supports the status change.
