# Minder v1 App Store submission checklist

This checklist separates source, distribution, listing, review, release, and public availability. Checking an earlier stage does not establish a later one.

Status, 2026-09-25: 1.0.3 (41) is public, released 2026-09-24 19:45 UTC. 1.0.4 (42) is archived and uploaded but not yet created or submitted in App Store Connect. The per-release rows are under **Archive and App Store Connect upload**. 1.0 could not have been released without the App Store Connect fields, questionnaires, and privacy answers that several unchecked v1 items below name. No receipt records their final values, so those items stay unchecked until one does.

## Product source

- [x] Fix the build-11 release source: product layout `0f9d6fe86eec7af1aa18ed5662788ab07b189362`, test-only navigation hardening `3b6dc17`, and build-number commit `b354ee9`. The final documentation/evidence commit and merged `main` SHA remain open.
- [x] Reconcile the release source with `main`. Build 11's package on `codex/minder-remaining-features` did not ship: its submission was canceled when build 35, built from an uncommitted worktree, replaced it on 2026-09-06. Since 1.0.1 (39), each release is built from `main`'s product source on a `release/<version>` branch: [E-TF-39](../evidence/testflight-build-39-2026-09-22.json), [E-TF-40](../evidence/testflight-build-40-2026-09-23.json), [E-TF-41](../evidence/testflight-build-41-2026-09-24.json).
- [x] Include the task-review wording correction from `a0b5e9d` / tested source `449d1095c703be0e01788af703d8ece5bf8080a1`. Both commits are ancestors of the build-11 source.
- [x] Run the proportional automated gate and record the exact result. [E-BUILD-11](../evidence/build-11-launch-gate-2026-08-29.json) records 377/377 deterministic passes and the focused current-navigation passes. It also preserves one invalid broad diagnostic separately and leaves one remove-details test-harness check explicitly open rather than calling it a product failure.
- [ ] Run `git diff --check` and verify no unrelated changes are in the archive.
- [x] Record the owner decision on the public name. On 2026-08-29 the owner approved `Minder: Your Day` and accepted the documented residual collision/trademark risk without a formal legal opinion.

## Archive and App Store Connect upload

- [x] Set the local release candidate to version 1.0 build 11 after the product source was fixed. This does not establish an archive, upload, App Store selection, installation, or acceptance.
- [x] Create a local development-signed archive from source `a6e373ef6080be9c5cb01abaa70663ac3e3ffe49`. [E-BUILD-11](../evidence/build-11-launch-gate-2026-08-29.json) records version 1.0 (11), the path, executable hash, signing boundary, and embedded extensions. It has not been exported or uploaded.
- [x] Inspect the local build-11 archive's host app, Share extension, widget, entitlements, compiled app icons, Info.plist export-compliance value, host privacy manifest, and absence of embedded third-party frameworks. [E-BUILD-11](../evidence/build-11-launch-gate-2026-08-29.json) records the bounded result.
- [x] Inspect the build-10 archive's host app, Share extension, widget, entitlements, app icon, Info.plist export-compliance value, and host privacy manifest. [E-TF-10](../evidence/testflight-build-10-2026-08-29.json) records the bounded result; source-commit linkage and the final submission package remain open.
- [ ] Export locally first if needed with `ios/Minder/ExportOptions-AppStoreLocal.plist`.
- [x] Obtain explicit owner authorization before using `ios/Minder/ExportOptions-TestFlight.plist`; the owner authorized the build-12 TestFlight upload on 2026-09-01.
- [x] Record the build-12 archive path, version, build number, executable SHA, upload time, and App Store Connect build ID in [E-TF-12](../evidence/testflight-build-12-2026-09-01.json).
- [x] Obtain explicit owner authorization before using `ios/Minder/ExportOptions-TestFlight.plist`; the owner authorized shipping the current main source on 2026-09-22.
- [x] Record the 1.0.1 (39) archive path, version, build number, executable SHA, upload time, and delivery UUID in [E-TF-39](../evidence/testflight-build-39-2026-09-22.json). Processing, Testing, Beta Review, install, and a public 1.0.1 submission remain open.
- [x] Submit 1.0.1 (39) for App Review, 2026-09-22 14:43 UTC: [E-APP-STORE-SUBMISSION-101](../evidence/app-store-submission-1.0.1-2026-09-22.json).
- [x] App Review approved 1.0.1 (39), and Nino released it manually, 2026-09-23: [E-APP-STORE-RELEASE-101](../evidence/app-store-release-1.0.1-2026-09-23.json). The public listing may lag up to 24 hours; that receipt records what the public lookup returned at capture.
- [x] Archive, gate (1,331 / 1,331), upload, and install 1.0.2 (40), 2026-09-23: [E-TF-40](../evidence/testflight-build-40-2026-09-23.json).
- [x] Submit 1.0.2 (40) for App Review, 2026-09-23 1:11 AM: [E-APP-STORE-SUBMISSION-102](../evidence/app-store-submission-1.0.2-2026-09-23.json). Waiting for Review.
- [x] 1.0.2 (40) released; public listing serves 1.0.2 since 2026-09-24 05:48 UTC: [E-APP-STORE-RELEASE-102](../evidence/app-store-release-1.0.2-2026-09-24.json). Its live What's New carries two typos not in the draft; 1.0.3 replaces the notes.
- [x] Archive, gate (MinderTests 1,331 / 1,331), and upload 1.0.3 (41) from main at 68464b8b, 2026-09-24: [E-TF-41](../evidence/testflight-build-41-2026-09-24.json). Screenshots recaptured for 1.0.3 in `app-store-assets/`.
- [x] Create 1.0.3 in App Store Connect with the new screenshots, the App Store preview, What's New, and build 41, and submit it for App Review, 2026-09-24 16:04 UTC: [E-APP-STORE-SUBMISSION-103](../evidence/app-store-submission-1.0.3-2026-09-24.json). Manual release.
- [x] 1.0.3 (41) released; public listing serves 1.0.3 since 2026-09-24 19:45 UTC. App Store Connect lists it Ready for Distribution with no phased release, so it reached every user at once: [E-APP-STORE-RELEASE-103](../evidence/app-store-release-1.0.3-2026-09-25.json). One live What's New bullet describes the reviewed-together card, which no build through 1.0.3 draws; 1.0.4's notes replace them.
- [x] Obtain explicit owner authorization before using `ios/Minder/ExportOptions-TestFlight.plist`; on 2026-09-25 the owner authorized uploading 1.0.4 (42) once its release gate passed.
- [x] Archive, gate (`MinderTests`, `CalendarHandoffUITests`, and 17 trusted-day and Today UI tests: 1,360 / 1,360), and upload 1.0.4 (42) from `main` at `0f0d69eb` (the #48 merge), release commit `b9ea50c0` on `release/1.0.4`, 2026-09-25: [E-TF-42](../evidence/testflight-build-42-2026-09-25.json). 1.0.3 is released, so a new build must carry a higher version.
- [ ] Create 1.0.4 in App Store Connect with What's New and build 42; Nino submits. The draft What's New, a suggested review-notes sentence, and the steps are in [app-store-whats-new-1.0.4.md](app-store-whats-new-1.0.4.md). Before that, Nino decides on the Sources sheet, which 1.0.4 is the first build to show on every install and whose cold reviews all say revise.
- [x] Wait for build 10 processing and record the current App Store Connect state. [E-TF-10](../evidence/testflight-build-10-2026-08-29.json) shows upload complete, internal-only availability, and external TestFlight `Ready to Submit`; it is not an App Store submission.

## TestFlight

- [ ] Keep build 8 evidence separate: [E-TF-8](../evidence/testflight-build-8-2026-08-28.json) records build `1.0 (8)` as a validated TestFlight build in testing, not the later copy correction.
- [x] Assign build 12 to the intended internal and external groups. [E-TF-12](../evidence/testflight-build-12-2026-09-01.json) records **Testing** for Minder Internal and Minder TestFlight pilot.
- [x] Record build-12 TestFlight availability separately.
- [ ] Record build-12 installation, launch, named workflows, and named acceptance separately.
- [ ] Do not describe a tester row, installation, or launch as acceptance.

## Listing and screenshots

- [x] Inventory the live App Store Connect record without changing it. [E-APP-STORE-RECORD-1](../evidence/app-store-product-page-readiness-2026-08-29.json) records the blank metadata, unset build/privacy/pricing/availability, and unapproved default controls.
- [x] Save the bounded App Store draft: subtitle, primary category, promotional text, description, keywords, support and marketing URLs, build 10, no reviewer sign-in, and manual release. [E-APP-STORE-DRAFT-1](../evidence/app-store-draft-save-2026-08-29.json) records the values that persisted after reload. This is not a submission or release.
- [ ] Clear the public name and finish the remaining legal, privacy, pricing, availability, review-contact, and screenshot fields in [app-store-listing-v1.md](app-store-listing-v1.md).
- [x] Configure `support@mindyourday.app` as an enabled forwarding alias and publish it on the support/privacy pages. [E-SUPPORT-EMAIL-1](../evidence/support-email-routing-2026-08-29.json) records Cloudflare, public-DNS, deployment, and live-page state; an inbound delivery round trip remains open.
- [x] Deploy and verify the public marketing, support, and privacy routes at `mindyourday.app`. Support contact and privacy-policy approval remain separate open items below.
- [x] Create the `mindyourday` Cloudflare Pages project through Git integration using the contract in `apps/marketing/docs/site-architecture.md`. The owner selected Minder and `mindyourday.app`; deployment and route verification remain separate.
- [x] Derive the v1 launch defaults: Productivity, no secondary category, Free, and expected 4+ based on the current questionnaire inventory.
- [x] Record the owner-supplied copyright/legal identity and recommended availability in the release package: `2026 Signal x Studio LLC`, public distribution, all supported storefronts. App Store Connect remains unchanged until the owner authorizes the live save.
- [ ] Complete availability, copyright/legal identity, tax category, and the live age-rating questionnaire in App Store Connect.
- [x] Generate the first synthetic candidates with `tools/capture-app-store-screenshots.sh`; [E-APP-STORE-SCREENSHOTS-1](../evidence/app-store-screenshot-candidates-2026-08-29.json) records four iPhone and four iPad candidates that predate the build-11 layout correction. Do not upload that set. Keep every replacement in the gitignored `.artifacts/` staging area until its exact source and owner review are recorded.
- [x] Stage and visually review the build-11 replacement set. [E-APP-STORE-SCREENSHOTS-2](../evidence/app-store-screenshot-candidates-build-11-2026-08-29.json) records eight exact hashes, required-family dimensions, and no-alpha checks. The owner approved all eight on 2026-08-29; they remain unuploaded.
- [x] Define the complete v1 screenshot story as Today, Task, Activity review, and Shared review for both required device families. Travel and widget images are optional later additions, not v1 launch blockers.
- [x] Copy the eight owner-approved staged screenshots into [app-store-assets](app-store-assets/README.md) and verify all eight SHA-256 hashes against [E-APP-STORE-SCREENSHOTS-2](../evidence/app-store-screenshot-candidates-build-11-2026-08-29.json). App Store upload remains open.
- [ ] Reconfirm Apple's screenshot requirements immediately before upload; the 2026-08-28 baseline is one to ten files, PNG/JPEG/JPG, no alpha, with a 6.9-inch iPhone family and a required 13-inch iPad family for this universal app.

## Privacy

- [ ] Complete the owner confirmations in [app-store-privacy-v1.md](app-store-privacy-v1.md).
- [ ] Review the exact archive and linked SDKs against Apple’s current privacy questionnaire.
- [x] Replace the pre-release privacy summary with a v1 policy naming Signal x Studio LLC and documenting effective date, local storage, Apple services, deletion, backups, and support-email handling. Owner approval and live-deployment verification remain separate.

## App Review

- [ ] Paste and recheck [app-store-review-notes-v1.md](app-store-review-notes-v1.md) against the exact submission build.
- [x] Record the owner-supplied App Review contact: name, email and phone (kept in App Store Connect, not in this repo). Reachability remains an Apple review-time fact.
- [ ] Supply credentials only if accounts are added after this draft.
- [ ] Complete App Store Connect’s current export-compliance, content-rights, age-rating, and other required questionnaires.
- [ ] Submit for App Review only after the exact metadata, archive, and privacy answers are complete.

## Release and public availability

- [ ] Record the 1.0 App Review outcome in a receipt. Known without one: App Review rejected a 1.0 submission under guideline 5.1.1(iv), fixed in #11 (`07d1716`, 2026-09-16), and 1.0 then went live, so it was approved. No receipt on `main` records the approval or the approved build. [E-APP-STORE-PUBLIC-1](../evidence/app-store-public-availability-2026-09-01.json) records the 2026-09-01 **Waiting for Review** state.
- [x] Choose manual release in App Store Connect. [E-APP-STORE-DRAFT-1](../evidence/app-store-draft-save-2026-08-29.json) records the stored control; no release was performed.
- [ ] Record storefront availability. The US release date is recorded: 1.0 went live 2026-09-20 14:38 UTC, per the public lookup in [E-APP-STORE-SUBMISSION-101](../evidence/app-store-submission-1.0.1-2026-09-22.json). No other storefront has been checked.
- [ ] Open the public App Store product page and verify its name, icon, screenshots, description, support link, and privacy link.
- [x] Record public availability separately from approval, upload, TestFlight, or installation. 1.0: the public lookup in [E-APP-STORE-SUBMISSION-101](../evidence/app-store-submission-1.0.1-2026-09-22.json). 1.0.2: [E-APP-STORE-RELEASE-102](../evidence/app-store-release-1.0.2-2026-09-24.json). 1.0.3: [E-APP-STORE-RELEASE-103](../evidence/app-store-release-1.0.3-2026-09-25.json).
