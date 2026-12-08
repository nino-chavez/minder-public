---
adr: 0007
status: Accepted
date: 2026-08-21
serves: [caregiver/JOB-1, caregiver/JOB-2, parent-planner/JOB-1]
---

# ADR-0007 — Use Minder as the working product language

## Context

`Family Plan` was introduced during design work without agreement. It describes a household artifact, but it does not produce natural everyday language for the action the product enables. Harper also found `Capture` unclear.

The useful language test is conversational:

- Put it in Minder.
- Add soccer to Minder.
- Check Minder before you leave.
- Minder says leave in 12 minutes.

`Mind your day` expresses the promise without narrowing the product to nannies, parents, or children.

The exact public name is not cleared. Active products already use Minder for reminders, including [Minder](https://minder.so/) and [Minder: Random Reminders](https://apps.apple.com/us/app/minder-random-reminders/id6752360010). AT-A-GLANCE actively sells planners under the [DayMinder®](https://www.ataglance.com/p/planners-calendars/planners-appointment-books/daily-planners/dayminder-2027-daily-appointment-book-planner-black-small-sk440027/) name. These sources were checked on 2026-08-21 and support treating Minder as working language rather than a cleared App Store identity.

## Decision

Use **Minder** as the working product name throughout the prototype, requirements, and device slice.

Use this family-facing vocabulary:

- Product: **Minder**
- Entry action: **Add to Minder**
- Specific heading: **Add arrival details**, **Add packing items**, or the exact information being added
- Review action: **Review what Minder found**
- Save action: **Save to Minder**
- Product promise: **Mind your day**

Retire `Family Plan` and `Capture` from family-facing copy. Internal web routes may retain `capture` where changing a URL has no family-facing benefit. Native project names, targets, modules, directories, bundle identifiers, and current model types use `Minder`.

## Consequences

- The prototype can test whether the language is understandable in ordinary use.
- Product copy describes outcomes instead of implementation mechanisms.
- Minder is not represented as trademark-cleared or App Store-ready.
- Before public release, naming work must produce a distinctive, collision-checked identity that preserves this conversational behavior or explicitly replaces it.

## Implementation note — 2026-08-21

The pre-distribution Xcode project was renamed from `FamilyPlan` to `Minder`. This starts a new app sandbox and SwiftData container. No TestFlight or production data existed to migrate.

## Launch-name amendment — 2026-08-29

The owner selected **Minder: Your Day** as the App Store name, retained **Minder** as the product name, and retained **Mind your day.** as the promise. A public App Store and web scan found related names but no exact `Minder: Your Day` listing. The owner accepted the remaining collision and trademark risk without obtaining a formal legal opinion.

This amendment approves the name for the owner-directed v1 submission. It does not assert trademark registration, exclusivity, or a legal clearance opinion.
