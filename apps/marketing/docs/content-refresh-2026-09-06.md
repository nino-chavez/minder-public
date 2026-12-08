# Bring the website up to date with Minder

The site is for an iPhone or iPad owner deciding whether Minder fits their day. It must explain the current app, demonstrate a few actions, and state whether the app is available.

This is a refit. Preserve the warm canvas, violet palette, type, seven public routes, privacy policy, and fictional-data labels. Correct product drift without presenting the browser demo as a native recording.

The site should feel calm, direct, practical, legible on a phone, and clear about availability. Avoid internal release checklists, developer terminology, competing Today cards, hidden mobile navigation, and promises about unshipped features. The sample day should show one featured item and quieter rows beneath it.

| Object | Action | States |
| --- | --- | --- |
| Mobile navigation | Open Menu; follow a link; close with Escape or outside click | Closed, open, current route |
| Sample day | Open Filters; choose person; check a task; disclose appointment details | Everyone, filtered, complete, expanded |
| Sample draft | Choose Activity/Task, set activity timing, review, confirm | Activity timed/all day/unscheduled, task, edited, reviewed, confirmed |
| Sample routine | Choose, apply, check items, Undo | Empty, selected, applied, undone |
| Release status | Read status and pilot availability | Waiting for Apple review; no public download link |

## Changes

- Separate Activity/Task from activity timing. Remove the separate Tasks lane claim.
- Replace the demo's competing cards with one featured activity and quieter Next/Later rows. Move appointment preparation behind a disclosure.
- Add text and travel-confirmation walkthroughs and support answers.
- Replace internal authority and release-preparation language with actions and current availability.
- Expose all navigation on mobile, including release status, through Menu.
- Make demo chapter navigation work with browser history. Require a new review after edits. Keep routine destinations consistent with the applied result.

## Evidence and limits

The native comparison used the build 36 integration source in the real-device-remediation worktree. App Store Connect reported version 1.0, build 35, Waiting for Review, manual release on September 6. Build 36 is available to the internal and external TestFlight groups. The site does not imply that build 36 is Apple's selected public-review build.

The browser example is illustrative and uses invented names and details. It does not connect to Calendar, extract text, or save app data. Website checks do not close the remaining native-device audit.

Rendered captures, interaction checks, and the independent review are recorded in `docs/evidence/screen-reviews/2026-09-06-marketing/` at the repository root.
