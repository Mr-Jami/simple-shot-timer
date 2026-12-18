# Store listing text

The text of the Google Play and App Store listings, in every language the app
supports. This folder is the source: the *Update store listings* workflow
(`.github/workflows/update-store-listings.yml`, see the main README) uploads
it to both stores. Screenshots and the feature graphic are in
[`branding/store-listing/`](../../branding/store-listing/README.md).

Last updated: 2026-12-18, app 2.6.0 (playlists, sharing a drill).

The layout is fastlane's: `supply` reads `android/`, `deliver` reads `ios/`.
The Play phone screenshots are here as well, in
`android/<language>/images/phoneScreenshots/`; the workflow uploads them
when asked to. F-Droid reads `android/` too: those screenshots, and
`android/en-US/images/icon.png`, `featureGraphic.png` and
`android/en-US/changelogs/<versionCode>.txt`, which are there for F-Droid
only (the Play upload skips them). See `branding/discovery/fdroid.md`.

## Languages

| Language | Google Play | App Store Connect |
|---|---|---|
| English (default) | `android/en-US` | `ios/en-US` |
| German | `android/de-DE` | `ios/de-DE` |
| Spanish | `android/es-ES` | `ios/es-ES` |
| Finnish | `android/fi-FI` | `ios/fi` |
| French | `android/fr-FR` | `ios/fr-FR` |
| Polish | `android/pl-PL` | `ios/pl` |
| Portuguese (Brazil) | `android/pt-BR` | `ios/pt-BR` |
| Russian | `android/ru-RU` | `ios/ru` |

The folder names are the stores' own locale codes, and the workflow uploads
every folder it finds. The Spanish and French text also suits Latin America
and Canada: copying `es-ES` to `es-419` (Play) and `es-MX` (App Store), and
`fr-FR` to `fr-CA` (both), would add those listings. The Portuguese is
Brazilian, like the app.

## Fields

| File | Store field | Limit |
|---|---|---|
| `android/*/title.txt` | Play: App name | 30 |
| `android/*/short_description.txt` | Play: Short description | 80 |
| `android/*/full_description.txt` | Play: Full description | 4000 |
| `ios/*/name.txt` | App Store: Name | 30 |
| `ios/*/subtitle.txt` | App Store: Subtitle | 30 |
| `ios/*/privacy_url.txt` | App Store: Privacy Policy URL | |
| `ios/*/promotional_text.txt` | App Store: Promotional Text (*Werbetext*) | 170 |
| `ios/*/description.txt` | App Store: Description | 4000 |
| `ios/*/keywords.txt` | App Store: Keywords, comma-separated | 100 |
| `ios/*/support_url.txt` | App Store: Support URL | |
| `ios/*/marketing_url.txt` | App Store: Marketing URL | |

Name, subtitle and privacy URL belong to the app (*App Information*); the
rest belongs to the version being prepared, so description, keywords and
What's New can only change with a new version. The privacy URL is the page
the app itself opens: `/de/datenschutz/` for German, `/privacy/` for every
other language.

The promotional text sits above the description. It is the one version field
Apple lets you change without a new version, but the workflow writes it to
the version being prepared, so it appears once that version is live. It
stays the same from release to release, in every language: "Free,
open-source shot timer with live splits and par drills. No ads, no
tracking." News goes in What's New, not here.

`ios/en-US` has no `keywords.txt`: the English keywords live only in App Store
Connect, and the workflow leaves fields without a file alone.

## What's New

Neither store's release notes are kept here. Both are generated from the
GitHub Releases by `.github/scripts/play_release_notes.py`, in English for
every language:

- **Play** "What's new": the latest release, written by
  `deploy-play-store.yml`.
- **App Store** What's New: every release after the version live on the App
  Store, up to the one being prepared, written into each `ios/*/` folder as
  `release_notes.txt` by the workflow just before the upload. A committed
  `release_notes.txt` would be overwritten, so the listing test rejects one.
  *Validate only* shows the text without uploading it; with *What's New*
  switched off the workflow writes none, and App Store Connect keeps its
  text.

So the commit and PR titles are the release notes (see "Commit messages are
store release notes" in the main README).

`test/store_listing_test.dart` checks every file against these limits and
fails when an app language has no folder in either store.

## By hand

Without the workflow, open a file in GitHub's *Raw* view, copy everything and
paste it into the field:

- **Google Play**: Play Console → *Grow users → Store presence → Store
  listings*. *Manage translations → Add your own translations* adds a
  language. Graphics fall back to the default (English) listing.
- **App Store**: App Store Connect → the app. Add a language with the
  language menu on *App Information* (name, subtitle, privacy URL) and fill in
  the rest on the version being prepared. Screenshots fall back to English.

## Writing and translating

- The Play and App Store descriptions are the same text with platform
  details swapped: the iPhone mic, the Files app, "volume" instead of "media
  volume", no Material 3, and no permissions section on the App Store. Change
  both together, in every language.
- Play also ends with "Also on iPhone." and, to stay under 4000 characters
  in German and French, is shorter in five places: no rolling cap on the
  history, no screen-awake bullet (it is under the permissions), no examples
  of where a CSV can go, four short permission lines, and a closing line
  without "Built for the range, the dojo and the basement dry-fire setup".
  The App Store text names no other platform: Apple's guideline 2.3.10
  forbids it in the metadata.
- German and French are close to the limit in both stores (French: 19
  characters left on Play, 33 on the App Store; German: 38 and 81). A new
  line there needs another one shortened; `test/store_listing_test.dart`
  fails when a text is over.
- When a feature changes, update English first, then each language, then the
  README features, the website homepages and `website/public/llms.txt`.
- Use the app's own words for anything on screen (`assets/i18n/<code>.json`):
  button labels such as STOPP, LOPETA or PARAR, mode names, Settings items.
- Par, Stage and Split stay in English, as in the app and in IPSC.
- German uses *du* and says "Beep", like the website. French uses *vous*,
  Russian *вы*; Spanish, Polish, Portuguese and Finnish address the reader
  informally, as the app does.
- Keep "Simple Shot Timer" untranslated. Don't call it the first or only free
  shot timer.
