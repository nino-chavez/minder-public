# Minder v1 App Store listing

Status: 1.0 has been live on the US App Store since 2026-09-20, and 1.0.3 (41) is the public version ([E-APP-STORE-RELEASE-103](../evidence/app-store-release-1.0.3-2026-09-25.json)). This file is the v1 listing as saved in an unsubmitted App Store Connect draft on 2026-08-29; the "Owner action" column below describes that draft. [E-APP-STORE-DRAFT-1](../evidence/app-store-draft-save-2026-08-29.json) records the fields that persisted after reload. No receipt records the listing values Apple approved for 1.0. The 1.0.1 submission read back the same keywords as the table below, and the same opening of the promotional text ([E-APP-STORE-SUBMISSION-101](../evidence/app-store-submission-1.0.1-2026-09-22.json)). Each later version's What's New is in its submission receipt, except 1.0.3's, which is in its release receipt. The owner selected **Minder** with the promise **Mind your day.**, approved the current product-page package on 2026-08-29, and accepted the residual name-clearance risk documented below. The current App Store Connect record is named `Minder: Your Day`.

Source scope when the draft was saved on 2026-08-29: [product requirements](../product-requirements.md), [requirements traceability](../requirements-traceability.md), and the [build 10 receipt](../evidence/testflight-build-10-2026-08-29.json). Per-release build receipts are listed in the [submission checklist](app-store-submission-checklist.md).

## Store fields

| Field | Copy or decision | Owner action |
| --- | --- | --- |
| App name | **Minder: Your Day** | Owner selected the App Store name and accepted the residual risk after the preliminary public scan. No formal trademark opinion was obtained. |
| Subtitle | **Activities, tasks, what’s next** | Saved in the unsubmitted draft and approved by the owner. |
| Promotional text | **Keep the details of your day close at hand. Add activities and tasks, review changes before saving, and see what comes next.** | Saved in the unsubmitted draft. |
| Description | Use the copy below. | Saved in the unsubmitted draft. Recheck it against the exact submission build before submission. |
| Keywords | `daily planner,planner,tasks,calendar,packing,reminders,schedule` | Saved in the unsubmitted draft and approved by the owner. |
| Primary category | **Productivity.** | Saved in the unsubmitted draft. Planning, tasks, calendar context, reminders, and preparation are the core experience. |
| Secondary category | **None for v1.** | Add one only if the public positioning materially expands before submission. |
| Marketing URL | `https://mindyourday.app/` | Saved in the unsubmitted draft and verified public over HTTPS on 2026-08-29. |
| Support URL | `https://mindyourday.app/support/` | Saved in the unsubmitted draft. The route and `support@mindyourday.app` mail link are public; prove one inbound delivery before submission. |
| Privacy policy URL | `https://mindyourday.app/privacy/` | The owner approved the published v1 policy on 2026-08-29. Recheck the live route immediately before submission. |
| Copyright | `2026 Signal x Studio LLC` | Owner supplied the legal identity and year on 2026-08-29. This metadata does not change the legal entity or seller name on the Apple Developer account. |
| Availability | **All App Store countries or regions supported by Apple.** | Owner approved. Exclude only a storefront Apple prevents because required documentation is unavailable. |
| Price | **Free for v1.** | The accepted requirements defer the paid model until after the core TestFlight loop, and the v1 archive has no purchase or subscription path. A later paid release remains a separate business decision. |
| Age rating | **Expected 4+.** | Use the answer inventory below in App Store Connect. Apple calculates the final global and regional ratings from the submitted questionnaire. |
| Distribution method | **Public App Store.** | Owner approved. Minder is a consumer launch, not a private custom app for named organizations. |
| Release method | **Manual release.** | Already saved in the unsubmitted draft. This keeps the launch date under owner control after approval. |
| EU Digital Services Act status | **Trader.** | Owner supplied the public business contact below. Reconcile the live Apple trader-verification flow before EU distribution. |
| App Review contact | Private; kept in App Store Connect, not in this repo | Owner-supplied; not published. |

EU trader contact: **Signal x Studio LLC, 2501 Chatham Rd, Suite N, Springfield, Sangamon County, IL 62704, USA.**

Current Apple limits were checked on 2026-08-28 against [App information](https://developer.apple.com/help/app-store-connect/reference/app-information/app-information) and [Platform version information](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information). Recheck them before submission because App Store Connect requirements can change.

Apple's publishing workflow says an app must have a price and tax category, defaults availability to all storefronts, and permits the developer to narrow regions when needed. The v1 recommendation is therefore **Free**, **all supported storefronts**, and **manual release**. China mainland or another storefront may still require extra information based on the app and account; an Apple restriction is a storefront exception, not a reason to narrow the launch everywhere.

## Preliminary public-name scan

A 2026-08-28 public App Store and web scan found no exact public listing for **Minder: Your Day**, but it did find several related productivity/reminder names: [Menu Minder](https://apps.apple.com/us/app/menu-minder-to-do-reminders/id896966895), [Real Minder](https://apps.apple.com/us/app/real-minder/id6753836448), [Live Minder](https://apps.apple.com/us/app/6449721889), [The Minder App](https://apps.apple.com/us/app/1567766325), and [Minder: Random Reminders](https://apps.apple.com/us/app/6752360010). The current App Store Connect record is not trademark clearance. On 2026-08-29 the owner approved **Minder: Your Day** and accepted this residual risk without a formal trademark opinion.

## Age-rating answer inventory

Apple now derives the rating from in-app controls, capabilities, content descriptors, chance-based activities, and any owner override. The current release inventory supports the following answers:

| Questionnaire area | v1 answer | Source boundary |
| --- | --- | --- |
| Parental controls or age assurance | No | No account, age gate, or parental-control system exists. |
| User-generated content | No shared UGC capability | A person can enter private local notes and activities, but Minder has no public/community content surface. |
| Messaging, chat, or social media | No | Minder does not provide communication or a social network. |
| Advertising | No | No advertising SDK or ad surface exists. |
| Unrestricted web access | No | Minder has no embedded general-purpose browser; exact user-selected source links open through system handoff. |
| Medical, wellness, mature, sexual, violent, horror, profanity, alcohol, tobacco, or drug content | None supplied by the app | Minder is a general planner and does not publish this content. Private user-entered text is not a content catalog. |
| Contests, loot boxes, simulated gambling, or gambling | None | No chance-based activity exists. |
| Made for Kids | No | General-audience planner; do not opt into Apple's Kids category. |
| Higher-rating override | Not applicable | No product requirement or EULA sets a higher minimum age. |

These answers were checked against Apple's [current age-rating workflow](https://developer.apple.com/help/app-store-connect/manage-app-information/set-an-app-age-rating/) and [rating definitions](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/) on 2026-08-28. Reconcile them against the exact submission build and the live questionnaire before saving.

## Description

Minder is a personal day planner for the things you need to do and the details that help you do them.

Create activities and untimed tasks in one place. Add a time, place, people, notes, packing items, reminders, and related tasks when you need them. Review each change before you save it.

Choose calendars already available in Apple Calendar to see selected events alongside your Minder activities. Minder reads the calendars you choose. It does not create, edit, or delete Calendar events.

Use Add to Minder to review details from text, a web link, an image, or a supported document before adding them. Share selected content from another app when it is useful to your day.

When you choose an exact destination, Minder can help you prepare for travel, open directions in Maps, and set a local leave reminder. You can also add the Minder widget to see what is happening now or what is next from your Home Screen.

Your day stays in your control. Changes are reviewed before saving, local changes can be undone where appropriate, and imported calendar events remain read-only.

## Feature hierarchy

1. **Plan today** — see what is happening now, what is next, and later activities.
2. **Create and organize** — add activities and untimed tasks; edit, reschedule, duplicate, or remove Minder-owned items.
3. **Keep the details** — add notes, people, packing items, reminders, and exact reviewed locations.
4. **Bring in selected information** — share text, links, images, and supported documents to an editable review.
5. **Get ready to go** — review travel guidance, open Maps only for an exact destination, and set a local leave reminder.
6. **Glance from Home Screen** — use the optional widget for Right Now or Up Next without exposing private details by default.

## Copy boundaries

- Do not say Minder replaces Calendar. It can read only calendars the person chooses, and imported events remain read-only.
- Do not say Minder syncs across devices, supports shared family approvals, reads email or messages, fetches shared links, or uses hosted AI. Those are not v1 implementation claims.
- Do not say travel time, notifications, OCR, document intake, widget rendering, accessibility, or iPad workflows are physically accepted. Those checks are deferred.
- Do not use reviews, ratings, testimonials, performance claims, or user-outcome claims until independently obtained.
