# Mobile architecture decision and later options

## Decision now

Use SwiftUI for the iPhone-first device slice. ADR-0006 records the accepted decision. The owner has an active paid Apple Developer Program membership, so TestFlight can follow the physical-device proof. The responsive prototype remains the feedback, research, and desktop reference surface.

The smallest credible device architecture is:

```text
selected device calendar
  -> read-only adapter
  -> imported occurrence snapshot
  -> local execution overlay

typed text or operating-system dictation
  -> deterministic parser
  -> review draft
  -> explicit local save
```

No backend, source-calendar write, embedded map, app-owned location tracking, large-language-model dependency, or background task is required for the first device slice.

## Hosted assistance after the first device slice

The internal reference at an internal hosted-agent reference project supports an app-funded, server-side agent runtime when the product moves beyond local parsing. Reuse its separation of identity, execution, read capabilities, proposed writes, and structured UI. Do not copy its domain agent wholesale.

```text
mobile or web client
  -> authenticated app API
      -> verify user, family membership, and role
      -> create a bounded agent run
      -> minimize the selected context
      -> invoke a server-held model provider
      -> expose only role-allowed read tools
      -> persist an exact proposed change
  -> review screen
      -> approve the stored proposal ID
      -> reauthorize actor and source version
      -> apply the stored arguments through a domain service
```

Portable patterns from the internal hosted-agent reference project:

- Keep the model key and calendar-provider credentials in the host runtime.
- Issue a short-lived runtime credential after normal app authentication.
- Build the callable tool set from current family membership and role. Prompt instructions are not authorization.
- Keep generated code and read tools structurally separate from mutation tools.
- Send selected family, date, activity, or shift context instead of making the user restate it. Validate every client-supplied identifier on the server.
- Stream a small, validated catalog of domain objects such as `ProposedScheduleChange`, `PackingList`, `Conflict`, `MissingDetail`, and `ShiftBrief`.
- Route by task: deterministic parsing first, a small structured model for ambiguous extraction, and a stronger model only for multi-source reconciliation.
- Record model, duration, cost, tool name, pseudonymous targets, proposal ID, and result. Do not log raw child names, addresses, calendar bodies, or family messages by default.

The reference project's write confirmation is not strong enough for this product. Its model can supply `confirmed: true`; the runtime does not prove that a human approved those exact arguments. Minder instead persists a server-created proposal:

```ts
type ProposedChange = {
  id: string;
  familyId: string;
  actorId: string;
  operation: string;
  exactArgs: unknown;
  sourceVersion: string;
  expiresAt: string;
  status: "pending" | "approved" | "rejected" | "applied";
};
```

The approval endpoint accepts the proposal ID, not fresh model arguments. It rechecks active membership, role, expiry, and source version before applying the stored change. Every history, stream, and approval endpoint requires authorization.

The OpenAI Responses API can return structured output and call application-defined functions. That is enough for the first hosted implementation; a general code-execution sandbox is unnecessary until measured workflows require multi-record joins or orchestration that ordinary tool calls cannot handle. Source verified 2026-08-20: [OpenAI Responses API](https://developers.openai.com/api/reference/typescript/resources/beta/subresources/responses/methods/create).

## Canonical platform facts

Apple EventKit is the native calendar surface on Apple platforms. Expo Calendar exposes device calendars on iOS and Android, requires a development build rather than Expo Go, exposes calendar mutability, and documents Android recurring-instance identifiers as volatile. Expo Speech is text-to-speech, not speech recognition. Expo BackgroundTask is deferrable and runs when the operating system decides, so reminders and schedule correctness cannot depend on it.

Sources:

- [Apple EventKit](https://developer.apple.com/documentation/eventkit)
- [Expo Calendar](https://docs.expo.dev/versions/latest/sdk/calendar/)
- [Expo Speech](https://docs.expo.dev/versions/latest/sdk/speech/)
- [Expo BackgroundTask](https://docs.expo.dev/versions/latest/sdk/background-task/)
- [Android Calendar Provider](https://developer.android.com/identity/providers/calendar-provider)
- [Android SpeechRecognizer](https://developer.android.com/reference/android/speech/SpeechRecognizer)

## Selected — SwiftUI, iPhone first

This is the device-slice architecture. It gives the shortest path to EventKit recurrence behavior, MapKit, local notifications, keyboard dictation, and TestFlight. It creates a second client problem only if Android becomes a real near-term pilot requirement.

## Deferred alternative — Expo and React Native

Reconsider this only if Android enters the committed near-term cohort or shared TypeScript becomes more valuable than the native Apple integration path. It still requires physical-device calendar testing. App-owned speech recognition needs a third-party native library or custom native module because Expo's first-party speech package only speaks text aloud.

## Candidate C — responsive web fixture

Use this for rapid research, analysis, and design feedback. It cannot establish device calendar permissions, recurrence identity, notifications, or offline behavior. It can refine the run-sheet information shape, correction workflow, and reviewed voice input while the device slice is prepared.

## Bounded device spikes

1. **Calendar and recurrence:** selected calendar, moved occurrence, canceled occurrence, all-day event, parent-side update, unresolved deletion, and instrumentation confirming zero writes.
2. **Typed and dictated parity:** the same six anonymized changes reach one review model; ambiguity stays visible; nothing saves without confirmation.
3. **Thin device slice:** permission request, bounded import, one local overlay, one notification, one Maps handoff, offline restart, and denied-permission recovery on the physical pilot phone.

## Sibling-project scan

Primitive: device-calendar intake plus mobile dictation and local execution overlays.

No reusable shipped implementation or ADR was found under `(a path in the author's private workspace)`. The closest work is `(a path in the author's private workspace)`, a macOS Python dictation daemon. Its useful principles are raw-transcript fallback, no audio retention, deterministic routing before language-model cleanup, and explicit storage boundaries. It is not a mobile calendar foundation.

The unshipped concept at `(a path in the author's private workspace)` is design evidence only. It contains no reusable native client.

an internal hosted-agent reference project is a useful hosted-agent reference, not a device-calendar implementation. Reuse its server-held provider key, short-lived tenant-bound runtime token, contextual tool manifest, read/write separation, and structured streaming protocol. Replace its prompt-level write confirmation, tenant-shared conversation state, broad audit payloads, and request-only rate limit with server-owned proposals, user-and-family-scoped runs, privacy-minimized audit events, and explicit subscription budgets.
