# simpleshottimer.com

The homepage for Simple Shot Timer, in English and German, with a Polish homepage: a
static site built with
[Vite](https://vite.dev) and animated with [Anime.js](https://animejs.com) 4. Netlify
builds and deploys it through its GitHub integration, configured in `../netlify.toml`.

The hero phone is a playable timer: press START, wait for the app's 2325 Hz beep,
and a simulated five-shot string comes in with realistic splits. The other
phones show the app's screens recreated in HTML, with the same markup and colours as
`branding/store-listing/index.html` and the app's own strings in each language.

The site loads nothing from third parties: fonts (Inter, Roboto, Montserrat) are
bundled from `@fontsource`, and there are no cookies, analytics or embeds. The demo
never uses the microphone, and `_headers` denies it (`microphone=()`).

## Local development

```sh
cd website
npm install
npm run dev       # http://localhost:5173 (German: /de/)
npm run build     # writes dist/
npm run preview   # serves dist/
```

## Pages

| English | German | Source |
| --- | --- | --- |
| `/` | `/de/` | `index.html`, `de/index.html`; in Polish at `/pl/` (`pl/index.html`) |
| `/guides/` | `/de/ratgeber/` | index of the guides |
| `/guides/what-is-a-shot-timer/` | `/de/ratgeber/was-ist-ein-shot-timer/` | guide: what a shot timer is, how it works, what the numbers mean |
| `/guides/phone-shot-timer/` | `/de/ratgeber/handy-als-shot-timer/` | guide: setting up a phone as a shot timer |
| `/guides/dry-fire-par-drills/` | `/de/ratgeber/par-drills-trockentraining/` | guide: dry-fire safety, par times, five drills |
| `/guides/shot-timer-app-vs-dedicated-timer/` | `/de/ratgeber/app-oder-shot-timer/` | guide: app or dedicated timer, compared honestly, and which timer to buy |
| `/guides/par-timer-vs-shot-timer/` | `/de/ratgeber/par-timer-oder-shot-timer/` | guide: what a par timer does, what a shot timer adds |
| `/guides/free-shot-timer-apps/` | `/de/ratgeber/kostenlose-shot-timer-apps/` | guide: best shot timer apps compared, free and paid (store listings, dated; the URLs keep their first name) |
| `/changelog/` | `/de/changelog/` | built from the repository's `CHANGELOG.md` |
| `/privacy/` (app) | `/de/datenschutz/` | the app's privacy policy |
| `/privacy/website/` | `/de/datenschutz/website/` | the website's privacy policy |
| `/imprint/` | `/de/impressum/` | imprint, linked to Jami IT |

`/download` is a short link for QR codes and posts. It is not a page:
`public/download/redirect.js` sends Android to Google Play, iPhone and iPad to the App
Store and everything else to the homepage, the same way
jami-it.de/apps/simpleshottimer/ does. It is `noindex` and not in the sitemap.

`/d` is where a drill or playlist shared from the app lands when its link
(`https://simpleshottimer.com/d#<code>`) is opened in a browser instead of the app.
It is one static page in `public/` (`d.html`, `d.css`, `d.js`), outside the build like
`/download`, `noindex` and not in the sitemap; `_redirects` serves it at exactly `/d`,
the address the app writes into its links and claims on Android. The code sits behind
the `#`, which a browser never sends to the server. The page shows it, copies it on a
tap and, on Android, hands the link to the app; it does not decode it, because the app
has the one decoder (`lib/models/drill_code.dart`). Keep it that way, and keep it free
of inline script (the CSP) and of anything stored in the browser (the website privacy
policy says there is none). Its text, in the site's three languages, is in `d.js`.

A phone with the app from Google Play skips the page: Android opens a `/d` link in the
app directly, because this site vouches for the app in
`public/.well-known/assetlinks.json` (the build copies the folder as it is). The
fingerprint in that file is the one Google signs the Play releases with (Play Console:
Test and release, App integrity, App signing), not the upload key's. Android reads the
file when the app is installed or updated, so it has to stay at that address, served as
JSON (`_headers`) and with no redirect. A build signed with any other key (a debug
build, F-Droid) is not vouched for: its links open this page, which hands them to the
app.

For iPhone the file is `public/.well-known/apple-app-site-association` (no extension;
`_headers` serves it as JSON). It names the app by the prefix of its App ID and its
bundle identifier, and claims `/d` only, like the Android app. Apple's servers fetch
it, not the phones, and pass it on with a delay. It takes effect for an app build
that carries the Associated Domains entitlement for this site
(`ios/Runner/Runner.entitlements` in the app). On iPhone the page cannot hand a link
to the app itself: a link tapped in another app opens the app, one typed into Safari
stays in Safari.

Polish has the homepage only (`/pl/`). Its navigation, footer and FAQ link to the
English guides, changelog and legal pages, all with `hreflang="en"`. The navigation,
footer and buttons mark them "(EN)"; links inside sentences say "(po angielsku)".

The German privacy policies and imprint are the legally binding versions. Unknown
paths get `404.html`, or `de/404.html` under `/de/` (see `public/_redirects`).

## Layout

```
website/
├── index.html, de/index.html, pl/index.html   # the homepages: copy, SEO tags, demo and section markup
├── guides/, changelog/, privacy/, imprint/, de/...   # the other pages (see the table above)
├── 404.html, de/404.html
├── build/                # runs at build time, not in the browser
│   ├── site.js           # page list, nav + footer + hreflang for every language, sitemap
│   ├── changelog.js      # CHANGELOG.md -> changelog pages (same rewrite as the Play notes)
│   ├── sprite.html       # the icon sprite the homepages use
│   └── llms-full.txt     # template for /llms-full.txt (the changelog is filled in)
├── src/
│   ├── main.js           # homepage script: demo and motion
│   ├── guide.js          # guide pages: highlights the section being read
│   ├── i18n.js           # EN/DE/PL strings for the phones and the demo hints
│   ├── demo.js           # the playable hero timer (Web Audio beep, simulated string)
│   ├── screens.js        # app screens as HTML strings
│   ├── motion.js         # all Anime.js motion: intro, reveals, sticky story, bento, FAQ
│   ├── halftone.js       # the store listing's halftone dots, drawn on a canvas
│   └── styles/           # site.css (page) and app-ui.css (the app, scoped to .app);
│                         # they @import the bundled fonts
├── public/               # copied as-is: _headers, _redirects, icons, og images,
│                         # robots.txt, llms.txt, and screens/: renders of the real
│                         # video editor and Video tab (EN, DE, PL), see below
└── og-image/index.html   # source of public/og.png, og-de.png and og-pl.png (not part of the build)
```

The video screens (the story's sixth step and the demo's Video tab) are not HTML:
they show a range video, so `public/screens/*.webp` are renders of the app's own
screens in each language, made with widget tests like the store screenshots (see
`branding/store-listing/README.md`). Re-render them when those screens change. The
editor is `editor_shot_test.dart` with `PLATFORM=android AT_MS=15060 ZOOM=1`; the Video
tab is the app on that tab at the same size, cropped above the tab bar (1170x2259).
Both are saved as WebP at quality 80.

Every page loads its stylesheets with `<link rel="stylesheet">` in the `<head>`, never
from JavaScript: a stylesheet imported from JS arrives after the first paint, which
shows one unstyled frame on every load. Inline SVGs also carry `width`/`height`
attributes, so they stay small even before CSS applies.

Pages hold `<!--site:...-->` placeholders (`nav`, `footer`, `alternates`, `sprite`,
`changelog`, `faq-jsonld`) that the plugin in `vite.config.js` fills in from `build/`. So the
navigation, the language menu, the footer and the canonical/hreflang links are
written once for every language. The language menu lists every language on every
page; where a page has no version in a language, that entry leads to its homepage.
It is a `popover`, so it works without JavaScript; browsers without popover support
(Safari before 17) don't show it and use the footer's language links. The homepages' FAQPage JSON-LD is built from their
own `<details>` FAQ, so editing a question or answer updates the structured data too.
The build fails if a placeholder is left unfilled, in the pages and in `llms-full.txt`.

### Adding a page

1. Add the English/German URL pair to `PAGES` in `build/site.js` (and a `pl` URL if the
   page gets a Polish version). Without one, the navigation and footer on `/pl/` link
   to the English page on their own; links in the page text, such as the FAQ, are
   written by hand in `pl/index.html`.
2. Create both `index.html` files (copy `imprint/index.html` and
   `de/impressum/index.html`). The page joins the build, the sitemap and the language
   menu automatically.
3. If the footer should link to it, add it to `footer()` in `build/site.js`.

### Guides

Each guide is an `article.guide-wrap` inside `main.legal.guide`: a header (eyebrow back
to the index, title, "Updated … · N min read", lede), the contents list `.guide-toc` and
the text in `.guide-body`, at most 700px wide. From 1100px the contents list sits sticky
beside the text, and `src/guide.js` (the only script on these pages) marks the section
being read with `aria-current`; without it the links still work. The drills guide uses
`.drill` cards: a numbered `.drill-head`, the par times as large numbers in `.drill-par`,
and the other settings in `.drill-setup`. The app comparison uses `.guide-table`, a
table that scrolls sideways inside its frame on phones with the first column pinned.
Every guide ends with `.guide-cta` (the official store badges, as on the homepage) and
`.guide-more`, links to the other guides. The index pages use `.guide-cards`: a halftone panel with the guide's icon,
topic and reading time, title, summary and "Read guide".

Reading times assume 220 words a minute; update them in the meta line and on the index
cards when a guide grows. Each guide carries Article JSON-LD in its `<head>`. A new guide
needs its URL pair in `PAGES`, a card on both index pages, a `.guide-more` link in the
other guides, and a line in `public/llms.txt` and `build/llms-full.txt`. Keep the facts
in step with the app (setting names come from `assets/i18n/*.json`) and write German
with *du* and "Beep", like the homepage. The app comparison and the dedicated-timer
list in the app-vs-timer guide describe other people's products: state only what their
store listings or makers say, keep the date on them, and recheck before changing it. The nav shows "Guides"/"Ratgeber" only from
900px wide; narrower screens reach the guides through the footer.

## Changelog

`/changelog/` and `/de/changelog/` are generated from `../CHANGELOG.md`, which
release-please writes. Entries are rewritten for app users with the same rules as
`.github/scripts/play_release_notes.py` (no scopes, links or commit hashes; only
*Changed*, *New*, *Fixes* and *Improvements*). The German page translates the headings;
the entries stay in English. The footer version, the changelog's `lastmod` in
`sitemap.xml` and the release list in `llms-full.txt` come from the same file.
Only `## x.y.z` headings count as releases, so a hand-added `## Unreleased` is
skipped. If no release can be parsed, the build fails instead of deploying an empty
changelog.

Netlify also builds when `CHANGELOG.md` changes on `main` (see the `ignore` rule in
`../netlify.toml`), so merging a release PR republishes the site with the new version.
Nobody has to touch `website/`.

## Motion

Motion follows Apple's guidance for fluid interfaces:

- Critically damped springs (`spring({ bounce: 0 })`) for everything that moves.
  Nothing overshoots.
- Every animation starts from the element's current value, so it can be interrupted
  and reversed mid-flight (the FAQ panels, the demo's review page, the sticky story
  screens). Large moves use `transform` and `opacity` only.
- Screens in the sticky story enter from the direction you scroll and leave the other
  way. The demo's review page slides in from the right and leaves to the right.
- The beep, the screen flash and the haptic fire on the same frame.
- With `prefers-reduced-motion`, movement becomes cross-fades, the beep flash
  becomes an edge ring (as in the app), and the looping visuals hold still.
  `prefers-reduced-transparency` and `prefers-contrast` make the navigation bar solid.

## Deployment

Netlify's GitHub integration builds and deploys the site; `../netlify.toml` holds the
settings (base `website`, `npm run build`, publish `dist`, Node 22). Pushes to `main`
go to production. Every pull request gets a deploy preview, and the Netlify bot links it
in a PR comment. The `ignore` rule skips builds for commits that change neither
`website/` nor `CHANGELOG.md`, so app-only commits cost no build minutes.

### One-time setup

1. **Import the repository**: in Netlify, *Add new project → Import an existing
   project → GitHub*, authorise the Netlify app for `Mr-Jami/simple-shot-timer`, pick the
   repository and keep `main` as the branch to deploy. The build settings are read from
   `netlify.toml`, so the fields can stay as Netlify fills them in. Select *Deploy*.
2. **Name the project** (optional): *Project configuration → General → Project
   information → Change project name*, for example `simpleshottimer`. This only changes
   the `*.netlify.app` address.
3. **Connect the domain**: in Netlify, *Domain management → Add a domain*, enter
   `simpleshottimer.com` and make it the primary domain (`www` then redirects to it).
   Netlify recommends Netlify DNS for an apex domain: change the nameservers at the
   registrar to the four Netlify shows. With DNS kept at the registrar instead, add an
   `A` record for `@` pointing to `75.2.60.5` and a `CNAME` for `www` pointing to
   `<site>.netlify.app`. Netlify issues the HTTPS certificate once DNS resolves.

## Maintenance notes

- **Copy in three languages**: homepage text lives in `index.html`, `de/index.html` and
  `pl/index.html`; text that scripts write (the phones, the demo hints) lives in
  `src/i18n.js`, whose app strings are copied from `assets/i18n/en.json`, `de.json` and
  `pl.json`. Change all languages together. The Polish copy uses the words of the
  Polish store listing (`fastlane/metadata/android/pl-PL/`) and has not been checked by
  a native speaker.
- **Security headers** live in `public/_headers`. The CSP allows the one inline script
  in the homepages by its SHA-256 hash. If you change that line, recompute the hash:
  `printf "%s" "document.documentElement.classList.add('js')" | openssl dgst -sha256 -binary | openssl base64`
- **Store links**: the Google Play and App Store links appear in the homepages (the
  hero and `#download` badges, the FAQ), in the footer (`build/site.js`, which also
  holds the trademark notices), in `public/download/redirect.js` and in both llms files.
  Change them everywhere together. The badges are the official artwork from Google and
  Apple (`public/google-play-badge*.png`, `public/app-store-badge*.svg`); don't redraw
  or recolour them. The Google PNGs are cropped to the badge (Google's downloads come
  with transparent padding), so both badges line up by height alone: 48px in the hero,
  56px in `#download`. A replacement download needs the same crop, e.g.
  `ffmpeg -i in.png -vf crop=W:H:X:Y out.png` with the box of the visible art.
  Which platforms the app runs on is said once in the hero's checklist ("iPhone &
  Android"), not in a separate label.
- **Link preview images**: `public/og.png`, `public/og-de.png` and `public/og-pl.png` are screenshots of
  `#og` in `og-image/index.html` at 1200x630. Run `npm run dev`, open
  `http://localhost:5173/og-image/` (add `?lang=de` or `?lang=pl` for the others), and capture
  `#og` at CSS scale 1 (for example with Playwright:
  `page.locator('#og').screenshot({ path: 'public/og.png' })`).
- **App screens**: after a UI change in the app, update `src/screens.js` (and the
  store listing, which shares the markup).
- **The share card's QR code**: the `qr-draw` symbol in `build/sprite.html` is the code
  the app itself draws for
  `https://simpleshottimer.com/d#1.P1500x5i5000.R1000-4000.Draw_drill.3F68` (a Par drill
  named "Draw drill": 1.5 s, five times, 5 s rest, random 1 to 4 s delay), as one path
  of 37 by 37 cells with a four-cell margin. The card's text links to the same address
  and says the code is real, so the three stay in step. For another drill, take the link
  from `DrillCode.encodeDrill` and `DrillLink.forCode` and the cells from
  `QrCodeView.imageOf` in the app; a throwaway test that prints them is enough. The code
  is drawn at 135px, three pixels a cell, and never animates: a camera has to read it.
- **Privacy policies and imprint**: the app policy (`/privacy/`, `/de/datenschutz/`)
  and the website policy (`/privacy/website/`, `/de/datenschutz/website/`) are
  separate. Change each language pair together and update the date at the top. The
  store listings (Play Console, App Store Connect) should point to
  `https://simpleshottimer.com/privacy/`.
- **llms.txt** (`public/`) is hand-written; `llms-full.txt` comes from
  `build/llms-full.txt` plus the changelog. When the homepage copy or the FAQ
  changes, update both.
- **Commits**: `website/` is excluded from release-please (`exclude-paths` in
  `release-please-config.json`), so site changes never bump the app version or reach
  the store release notes. Use `docs(website):` or `chore(website):` anyway.
