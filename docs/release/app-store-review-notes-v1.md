# Minder v1 App Review notes

Status: the "Paste-ready notes" block below was written for the next submission after 1.0.2 (40). Whether 1.0.3's submission used it is not recorded. For 1.0.4 (42), the first build that shows Sources, [app-store-whats-new-1.0.4.md](app-store-whats-new-1.0.4.md) suggests one added sentence. The sections after it are the build-11 working draft, kept as history.

## Paste-ready notes (next submission)

Paste this into App Store Connect > App Review Information > Notes. It replaces the notes 1.0.1 and 1.0.2 carried, which ended with build-history lines ("Build 35 replaces build 11..."). The first paragraph is reconstructed from a low-resolution view of the App Store Connect field on 2026-09-23, so individual words may differ from what Apple reviewed.

```
Minder requires no account or sign-in. Launch the app to create an activity or an untimed task. Calendar access is optional; imported Calendar events remain read-only. The Add to Minder Share extension only collects content the reviewer explicitly shares and opens an editable review before saving. The widget is optional. Location and notification permissions are requested only when the reviewer asks for a travel estimate or leave alert. No credentials are required. Support: support@mindyourday.app.

To review the event actions: connect a test calendar and open an imported event's details. Open in Calendar opens the calendar app chosen in Settings > Calendar (Apple Calendar or Fantastical) on that event's day. Join appears only when the event's URL, location, or notes contain a Google Meet, Zoom, Microsoft Teams, or Webex link, and only until the event ends; it opens that meeting link. Directions appear only when the location contains a street address, and open Apple Maps. Minder never writes to Calendar.
```

Before pasting, check the first paragraph against the live App Store Connect field and keep Apple-reviewed wording where it differs.


## App behavior

Minder is a personal planner. A person can create activities and untimed tasks, add details, and review changes before saving.

Calendar connection is optional. First launch explains why Minder reads selected calendars, then Continue presents the system Calendar prompt. The person can choose Don't Allow and still use Minder. When a reviewer grants Calendar access, Minder reads only the calendars selected in Minder. It does not create, edit, or delete Apple Calendar events.

The app includes:

- **Add to Minder** for reviewed activity details and selected shared content.
- An optional Share extension named **Add to Minder** for selected text, one web link, one image, or one file.
- An optional Home Screen widget that shows Right Now or Up Next with a privacy-filtered summary.
- Optional one-time location access for a requested drive-time estimate.
- Optional local notifications for a requested leave alert.

## Login and credentials

No account, login, subscription, demo credential, or reviewer-specific account is implemented in the current source.

If this changes before submission, replace this section with working review credentials and an exact test path.

## Suggested review steps

1. Launch Minder. First launch explains Calendar access, then **Continue** presents the system Calendar prompt. Choose **Don't Allow** to use Minder without connecting a calendar. There is no in-app skip that delays that prompt.
2. Tap **Add task**. Enter a title, choose no date or time, review it, and save. The task appears in the separate **Tasks** section.
3. Tap **Add activity**. Enter a title and optional details, review the proposed values, and save.
4. Open a Minder-owned item to edit, duplicate, or remove it. Removal asks for confirmation; reversible local actions can offer Undo.
5. To review calendar boundaries, connect a test calendar in Minder. Confirm that selected events appear read-only. Do not expect Minder to write a Calendar event.
6. To review sharing, select text or a web link in Safari, open the system Share sheet, choose **Add to Minder**, edit the review if needed, and tap **Add to Minder**. The host app imports the reviewed command when it next opens.
7. To review the widget, add the Minder widget from the Home Screen widget gallery after creating an activity or task. Tap the widget to open Minder.

## Review boundaries

- Calendar permission is requested from first-launch Continue, or from Calendar setup Continue if access is still not determined. Location and notification permissions remain optional and are requested only from the related flow.
- Directions are offered only after the person chooses an exact destination. Travel estimates and local notification delivery need final device validation; do not treat this note as a claim that a live route or alert will be available in every review environment.
- Shared content is reviewed before it is saved. The app does not claim passive email or message access, shared-link fetching, cloud OCR, hosted AI, device sync, family sharing, or parent approval.
- The saved App Store draft includes the subtitle, category, product copy, support and marketing URLs, build 10, no reviewer sign-in, and manual release. The owner has since approved the public name with the documented residual clearance risk, privacy policy, screenshots, legal identity, App Review contact, public worldwide distribution, content rights, and launch defaults. App Store Connect still needs those approved values, its live questionnaires, and the replacement build-11 selection after upload.

## Deferred checks

The following v1 checks remain deferred and are not claimed as accepted here: physical iPad workflows; widget rendering and refresh; VoiceOver, Dynamic Type, focus, keyboard, and pointer behavior; live MapKit travel; Maps handoff; notification delivery; image OCR; readable-document extraction; provider-specific Share behavior; existing-store migration; and named pilot acceptance.

## Contact

Review contact name: `Nino Chavez`

Review contact email: kept in App Store Connect

Review contact phone: kept in App Store Connect
