---
adr: 0006
status: Accepted
date: 2026-08-21
supersedes: [0004]
serves: [caregiver/JOB-1, caregiver/JOB-2, parent-planner/JOB-1]
---

# ADR-0006 — Use SwiftUI for the iOS-first personal pilot

## Context

The first caregiver is iPhone-first. The owner has an active paid Apple Developer Program membership. Calendar reading, Apple Maps travel estimates and handoff, local leave notifications, keyboard dictation, and TestFlight distribution are central to the pilot.

ADR-0004 deferred the native framework because the device platform was unknown. That uncertainty is resolved. The family calendar provider still needs to be observed on the device, but EventKit is the first local integration boundary regardless of which supported account supplies the calendar.

## Decision

Build the first caregiver device slice as a native SwiftUI iPhone app with iOS 17 as its minimum version. Keep the responsive web prototype as the research, feedback, and desktop reference surface.

Use:

- EventKit through a read-only app adapter for selected-calendar occurrences
- SwiftData for app-owned local overlays, source-identity snapshots, and alert receipts
- UserDefaults for the small local set of selected EventKit calendar identifiers
- MapKit for time-stamped travel estimates and Apple Maps handoff
- UserNotifications for explicit local leave alerts
- standard SwiftUI text entry with iOS keyboard dictation

Do not add a backend, accounts, cloud sync, source-calendar writeback, an app-owned microphone, hosted AI, Android, continuous location, or embedded turn-by-turn navigation in this slice.

## Why

iOS is now a confirmed product constraint rather than an assumption. The first device slice depends on Apple-native behaviors that must be proven on a physical iPhone. A cross-platform framework would add an integration layer without serving a committed Android participant.

EventKit does not offer read-only permission for reading calendar events. The app requests the required full calendar access while keeping its own calendar adapter structurally incapable of saving or removing source events.

## Consequences

- A physical-device spike is part of the build, not a later discovery gate.
- FP-1 through FP-8 and FP-11 define the first native release slice.
- Parent approval across devices remains later until identity, shared persistence, and approval authority are decided.
- Android requires a new decision backed by an actual near-term participant need.
- TestFlight is available after the local device build passes. App Store Connect setup and upload remain separate release actions.
- ADR-0004 is superseded.

## Device-spike proof

The spike must prove:

1. calendar explanation, permission, explicit calendar selection, and bounded occurrence reads;
2. exact occurrence identity for one-time, recurring, moved, and deleted occurrences;
3. Add to Minder → Review → Save into a local overlay without changing the Calendar event;
4. one exact destination, time-stamped MapKit estimate, and Apple Maps handoff;
5. one leave alert that survives relaunch and is cancelled or replaced when its inputs change;
6. denial, offline, stale, unmatched, and unavailable states on a physical iPhone.

## Revisit condition

Revisit the framework only if Android becomes a committed near-term participant or a native Apple API constraint makes the pilot infeasible.
