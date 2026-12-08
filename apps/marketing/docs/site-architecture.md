# Minder launch site structure

Reader: a person comparing everyday planners before installing Minder.

Job: understand what Minder does, see how it behaves, and get it from the App Store.

Assumed knowledge: an iPhone or iPad owner understands Calendar, the Share sheet, and Home Screen widgets. They know nothing about Minder's development history.

Plainness: lay.

Precision locks: Calendar stays read-only; Minder-owned activities stay editable; every intake path reaches review before save; sample data is labeled; TestFlight and App Store availability remain separate.

```text
body
├── skip link
├── header
│   ├── brand: app icon and the name; the dot of the i is drawn as a bell
│   ├── navigation: Features / Demo / Walkthroughs / Privacy / Support
│   │   (the mobile menu adds App Store)
│   └── Download action → App Store product page
├── main
│   ├── hero: launch status / promise / platform / App Store and walkthrough actions
│   ├── recorded App Store preview: muted loop, poster, still under reduced motion
│   ├── source-authority boundary
│   ├── feature overview
│   ├── ordered workflow
│   ├── one three-part demo invitation with sample-data disclosure
│   ├── privacy summary
│   └── launch-status call to action → App Store product page
└── footer: Demo / Privacy / Support / App Store
```

The site has linked to the App Store product page since 2026-09-24 (#41). Before
then, the release-status action read "Awaiting Apple review" and pointed to the
TestFlight pilot.

The engineering portal remains internal. Its useful public product ideas are
recreated inside the launch site's `/demo/` journey instead of linked as a
second public site. The launch site never inherits the portal's engineering
navigation, family-pilot names, evidence language, feedback tooling, or
unshipped concepts.

```text
/demo/
├── #today      one featured activity, quieter Next/Later rows, and Filters
├── #review     Activity/Task type, activity timing, and review before confirmation
└── #routines   reusable preparation with Undo
```

## Hosting contract

The former `nanny-bubble` Pages project now redirects every path permanently to
`mindyourday.app`. This retires the separate public prototype and preserves old
bookmarks without treating its preview hostname as the App Store marketing URL.
Cloudflare does not allow an existing Direct Upload project to be converted to
Git integration, so the launch site uses the separate Git-integrated
`mindyourday` project.

| Setting | Value |
| --- | --- |
| Cloudflare Pages project | `mindyourday` |
| Pages deployment origin | `https://mindyourday.pages.dev` |
| Repository | `nino-chavez/minder` |
| Production branch | `main` |
| Root directory | repository root |
| Install and build | `npm run build:marketing` (Pages installs dependencies) |
| Output directory | `apps/marketing/dist` |
| Canonical public origin | `https://mindyourday.app` |
| Optional build override | `PUBLIC_SITE_ORIGIN=https://mindyourday.app` |

`minder.pages.dev` is already occupied by another public site. `mindyourday.app`
was selected as the public host and registered through Cloudflare Registrar on
August 29, 2026. The Git-integrated `mindyourday` Pages project was created the
same day.

## Original deployment receipt (August 29, 2026)

Cloudflare Pages deployed `origin/main` commit
`af296b8378c2bbe4e6bb3a1a55d4c96306a19b7c` through production deployment
`cdef2126-246b-40d1-8454-e760894525b9`. Its initialize, clone, build, and deploy
stages all reported `success`. Cloudflare then reported the custom domain,
verification, and HTTP validation as `active`.

The following public HTTPS paths returned `200` on August 29, 2026:

```text
/
/features/
/demo/
/walkthroughs/
/privacy/
/support/
/app-store/
/og.png
```

This proves deployment and route availability. It does not approve the privacy
policy, supply the missing support contact, submit App Store metadata, or prove
App Store availability.

The legacy `nanny-bubble` project production deployment
`5c2f393e-6a02-43b4-9e06-095d46e24fce` reported `success`. Requests for `/`,
`/features/`, and `/demo/?chapter=review` returned `301` and preserved their path
and query string on `https://mindyourday.app`.
