# App Store assets

This folder holds the screenshot plan and, later, owner-approved App Store media. It stays free of generated candidates until the owner reviews and moves selected files here.

## Screenshot plan

Apple currently allows one to ten screenshots in PNG, JPEG, or JPG format with no alpha channel. If the interface is the same across sizes, App Store Connect can scale down the highest-resolution screenshots. Minder's capture helper targets Apple's current 6.9-inch iPhone and required 13-inch iPad families. These rules were checked on 2026-08-28 against Apple's [upload instructions](https://developer.apple.com/help/app-store-connect/manage-app-information/upload-app-previews-and-screenshots/) and [screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/); recheck them before upload.

Run `tools/capture-app-store-screenshots.sh iphone|ipad|all` to create synthetic DEBUG-fixture candidates under the gitignored `.artifacts/app-store-screenshots/` folder. The dedicated App Store fixture labels the screen `Your Day` and `Sample day · fictional details`; it never uses the internal pilot-family names or copy. Its sample clock is fixed at 9:41 on the current simulator day so the visible status bar and the app date agree. The helper verifies accepted portrait dimensions and rejects alpha channels. A generated candidate is not an approved App Store asset, release-build receipt, device-acceptance record, or upload.

[E-APP-STORE-SCREENSHOTS-1](../../evidence/app-store-screenshot-candidates-2026-08-29.json) records the first local capture: four iPhone and four iPad candidates from iOS tree `dace775a0d0e9de31aac8c96a98167b1d265fd8c`. Those candidates predate the build-11 layout correction and must not be uploaded.

[E-APP-STORE-SCREENSHOTS-2](../../evidence/app-store-screenshot-candidates-build-11-2026-08-29.json) records the visually reviewed replacement set: four iPhone and four iPad candidates from product-layout source `0f9d6fe86eec7af1aa18ed5662788ab07b189362`. Their hashes, dimensions, and no-alpha checks are recorded. The owner approved all eight on 2026-08-29. The approved copies under `iphone/` and `ipad/` match all eight recorded SHA-256 hashes. App Store upload remains separate.

Prepare these iPhone slots:

1. `today` — Right Now and Up Next with synthetic activities.
2. `task` — a separate untimed Tasks lane.
3. `activity-review` — editable review before saving a Minder-owned activity.
4. `share-review` — Add to Minder review from a public, synthetic text or URL example.

Prepare these iPad slots. The current universal app runs on iPad, so Apple requires the 13-inch family:

1. `today-regular` — regular-width Today layout with synthetic activities.
2. `activity-review-regular` — review surface with synthetic activity details.
3. `task-regular` — untimed Tasks lane.
4. `share-review-regular` — Add to Minder review from a public, synthetic example.

The four slots above are the complete v1 launch narrative. Travel and widget screenshots are optional later additions, not gaps in the launch set. Add one only after its exact release state is separately accepted and the image improves the product story.

Choose between one and ten final screenshots for each required family. These are narrative slots, not a claim that every slot should ship.

## Captions

Use only captions supported by the release build and the final listing:

| Slot | Draft caption |
| --- | --- |
| Today | **See what is happening now and what is next.** |
| Task | **Keep untimed tasks separate from your schedule.** |
| Activity review | **Review changes before you save them.** |
| Share review | **Bring selected details into an editable review.** |
| Travel | **Use an exact destination when you are ready for directions.** |
| Widget | **See Right Now or Up Next from your Home Screen.** |

Do not use a caption that claims cross-device sync, family sharing, Calendar writeback, passive email or message access, cloud OCR, hosted AI, live travel accuracy, or accepted accessibility/device behavior.

## Safe fixtures

- Use synthetic names, dates, locations, notes, people, packing lists, and URLs only.
- Keep the simulator status bar and visible sample date coherent; the capture helper owns this for its supported devices.
- Do not show children, family members, real addresses, access codes, medical information, calendar tokens, account names, emails, phone numbers, notifications, or private files.
- Use a public example URL only when its visible content is safe to publish.
- Connect no real calendar for screenshots unless every displayed event is an approved synthetic test event.
- Do not crop, composite, or alter an image in a way that misrepresents the app.
- Capture the exact release candidate, then record its version, build number, device, OS, and source SHA alongside the asset review record.

## Filename convention

Use lowercase, hyphenated filenames:

`minder-v1-<device-family>-<slot>-<sequence>-<width>x<height>.png`

Examples:

`minder-v1-iphone-today-01-<width>x<height>.png`

`minder-v1-ipad-activity-review-02-<width>x<height>.png`

The capture helper derives `<width>x<height>` from the exported image after validating it against Apple's current accepted sizes. Do not hand-edit or invent dimensions in a filename.

## Candidate-to-release gate

1. Record the exact source SHA used for the candidate run.
2. Review every candidate for product fidelity, synthetic-only data, legibility, and caption accuracy.
3. Confirm the current Apple device-family and size requirements again.
4. Move only owner-approved files from `.artifacts/app-store-screenshots/` into this folder.
5. Record the version, build, source SHA, device family, dimensions, reviewer, and approval date beside the committed assets.

## Related source

The feature claims in these assets must remain within [product requirements](../../product-requirements.md) and [requirements traceability](../../requirements-traceability.md). Build 8’s TestFlight state is [E-TF-8](../../evidence/testflight-build-8-2026-08-28.json); it is not public-release evidence.
