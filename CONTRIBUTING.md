# Contributing to Simple Shot Timer

Thanks for wanting to help. Bug reports and ideas go to
[GitHub Issues](https://github.com/Mr-Jami/simple-shot-timer/issues). Code
comes in as pull requests against `main`.

Please read the [contributor terms](#contributor-terms) before you open a
pull request. A pull request can only be merged once you have agreed to
them.

## Before you write code

- **Small fixes:** open a pull request directly.
- **Anything larger:** open an issue first, or comment on the one that
  covers it, and agree on the scope before you build it. This applies to new
  features, new native code (Swift, Kotlin), new dependencies, and anything
  that touches shot detection or timing. Detection and timer work is planned
  in [#65](https://github.com/Mr-Jami/simple-shot-timer/issues/65).
- **One topic per pull request.** Small pull requests are reviewed sooner. A
  refactor and the feature built on it are two pull requests.
- **iOS takes longer.** The maintainer tests iOS through TestFlight builds,
  so native iOS changes need more time to verify. Measured results from your
  own device in the pull request help a lot.

## Contributor terms

### Why they exist

Simple Shot Timer is free software under the GNU General Public License,
version 3 only, with the additional terms in [NOTICE](NOTICE). It is also
published in the Apple App Store and on Google Play. The stores' own terms
put conditions on users that the GPL does not let a licensee add. The
maintainer can publish there because the maintainer holds the rights in the
code. For that to stay true, the maintainer needs the rights below in every
contribution. You keep the copyright in your work.

### The terms

"The maintainer" is Tareq Jami (Jami IT), and anyone who later takes over
the project as its maintainer. A "contribution" is anything you submit for
inclusion in the project: code, tests, text, translations, images or
sounds, through a pull request or any other way.

By submitting a contribution you agree to the following.

1. **Project license.** You license your contribution to everyone under the
   GNU General Public License, version 3 only (`GPL-3.0-only`), together
   with the additional terms in [NOTICE](NOTICE). These are the terms the
   project itself is under.
2. **License to the maintainer.** In addition, you grant the maintainer a
   worldwide, perpetual, irrevocable, non-exclusive, royalty-free license to
   use, copy, modify, make publicly available and distribute your
   contribution, alone or as part of the project, in source and compiled
   form. The maintainer may sublicense these rights and pass them on to a
   successor. The license covers in particular:
   - distributing the app through app stores, such as the Apple App Store,
     Google Play and F-Droid, under the terms those stores require;
   - licensing the project, with your contribution in it, under other
     license terms.
3. **Patents.** You grant the maintainer and everyone who receives the
   project a worldwide, royalty-free, irrevocable license under any patent
   claims you own or control that your contribution necessarily infringes,
   alone or combined with the project.
4. **Your right to contribute.** You wrote the contribution yourself, or you
   have the right to submit it under these terms. If an employer or a client
   has rights in what you write, you have their permission. If any part
   comes from someone else, the pull request says so and names the source
   and its license. You answer for code written with an AI tool in the same
   way as for code you typed yourself.
5. **Copyright and credit.** You keep the copyright in your contribution.
   The git history records you as its author. New source files carry the
   project's standard three-line header (see
   [Working on the code](#working-on-the-code)). The header is the notice
   for the project as a whole and does not transfer your copyright.
6. **No warranty, no obligation.** You provide your contribution as it is,
   without warranty. The maintainer may merge it, change it or decline it.

Whatever has been published under the GPL stays available under it. A later
change of license cannot take that back.

### How to agree

Tick the box in the pull request template, or write this sentence in the
pull request description:

> I have read CONTRIBUTING.md and agree to its contributor terms for this
> contribution.

For a pull request opened before this file existed, post the sentence as a
comment on it. The terms that apply are the ones in this file on `main` at
the time you agree.

## Third-party code, dependencies and assets

- Ask before adding a dependency (pub package, CocoaPod, Swift package,
  Gradle library).
- It must be under a license that allows shipping it in a GPL-3.0 app and
  through the App Store. MIT, BSD, Apache-2.0, ISC, zlib and similar
  permissive licenses are fine.
- Third-party code under the GPL, LGPL or AGPL can as a rule not be taken
  in: the maintainer holds no rights in it and cannot publish it in the App
  Store.
- The same goes for sounds, fonts and images. Name the source and the
  license in the pull request.

## Working on the code

```bash
flutter pub get
flutter analyze
flutter test
```

CI runs `flutter analyze` and `flutter test` on every pull request, on
Flutter `3.41.9`. Both must pass. Setup and architecture are described in
the [README](README.md).

- **Tests.** New logic comes with tests under `test/` that run in
  `flutter test`. That is the only test runner in CI, so tests in other
  languages are never run. Detection and timing logic must be testable
  without a device: plain Dart, with fakes for the ports in
  `lib/services/timer_ports.dart` (see `test/timer_notifier_test.dart`).
  Checks on native files and project settings are written as Dart tests too
  (see `test/ios_project_test.dart`).
- **Both platforms.** A feature works on Android and on iOS, or the pull
  request says why it is for one platform only and what the other one does.
- **Controls.** Dialogs, menus, text fields, switches and the like come from
  the shared ones; see [Controls](#controls).
- **File header.** Every `.dart`, `.kt` and `.swift` file starts with these
  three lines; `test/legal_test.dart` checks them:

  ```
  // SPDX-License-Identifier: GPL-3.0-only
  // Copyright (C) 2026 Tareq Jami (Jami IT)
  // Additional terms under GPLv3 section 7 apply; see NOTICE.
  ```

- **Formatting.** Run `dart format` on the files you changed, not on whole
  folders. The repository is not formatted throughout, and reformatted files
  bury the real change.
- **Translations.** Every text the user sees goes into all eight files in
  `assets/i18n/`. `test/i18n_parity_test.dart` fails when a key is missing.
  If you can't translate into a language, put the English text there and say
  so in the pull request.
- **Settings and data.** New settings default to today's behaviour. A
  database change raises `schemaVersion` and comes with a migration and a
  case in `test/database_migration_test.dart`.
- **Privacy.** The app has no account and no analytics, and it sends nothing
  anywhere. A pull request must not add network access, tracking or a new
  permission unless that was agreed in an issue first.
- **Leave these alone** unless the pull request is about them: the version
  in `pubspec.yaml` and `CHANGELOG.md` (release-please writes both), the
  bundle ID and `applicationId`, signing settings and team IDs, and the
  store texts in `fastlane/metadata/`.

### Controls

The app draws Material controls on Android and iOS controls on iPhone. A page
never picks one of the two: it uses a control that has both looks.

| For | Use | Not |
| --- | --- | --- |
| a question with two answers | `confirmDialog` | `showDialog`, `AlertDialog` |
| any other dialog | `showAppDialog` with an `AppDialog` | `showDialog`, `AlertDialog`, `AlertDialog.adaptive` |
| a menu behind three dots | `AppMenuButton` | `PopupMenuButton`, `showMenu` |
| a text field | `AppTextField` | `TextField`, `TextFormField` |
| one of a few, side by side | `AppSegments` | `SegmentedButton` |
| one of a few, as chips | `EnumChoice` | `Radio` |
| one of many | `AppPickerTile` | `DropdownButton`, `DropdownMenu` |
| a switch | `SwitchListTile.adaptive`, `Switch.adaptive` | `SwitchListTile`, `Switch` |
| a slider | `SettingsIntSlider`, `SettingsDoubleSlider`, or `AppSlider` without a label | `Slider`, `Slider.adaptive` |
| a wait of unknown length | `CircularProgressIndicator.adaptive` | `CircularProgressIndicator` |
| progress | `AppProgressBar` | `LinearProgressIndicator` |
| the tabs | `AppNavigationBar` | `NavigationBar`, `TabBar` |
| an icon that differs by platform (share, more, forward) | `Icons.adaptive.share_outlined` and so on | `Icons.share`, `Icons.ios_share` |
| the icon for back | `BackButtonIcon` | `Icons.arrow_back` |

Buttons, app bars, list rows, chips, bottom sheets and snack bars are the
plain Flutter ones. The theme (`lib/theme/app_theme.dart`) gives them what
they need on iPhone. A page does not ask which platform it is on to look
different there, and has no theme or switch colour of its own.

What scrolls in a bottom sheet goes into a `SheetScroll`. Without it a drag
down on the list cannot close the sheet, on either platform.

`test/shared_controls_test.dart` enforces all of this. It fails when a page
uses a control of the last column, and names the one to use. It also fails
when a page uses a Material widget the app has not used before: someone first
has to decide how that one looks on an iPhone. Then either

- it looks right on both, or the theme can make it so: add it to `_allowed`
  in that test, under the reason that fits; or
- it needs a shared version:
  1. Add it to `lib/widgets/adaptive/`, with both looks. It asks
     `context.appleLook` which one to draw.
  2. Test both in `test/adaptive_controls_test.dart`.
  3. Name it in `_rules` in `test/shared_controls_test.dart` and in the table
     above.

A Flutter update can bring new controls. The same test then fails until each
of them has a rule or a reason why it needs none. (CI runs the Flutter version
named above. With another one on your machine, this can fail for you alone.)
Don't change a list or add an exception only to make the test pass.

## Pull request title and description

- **Title.** Use a
  [conventional commit](README.md#commit-format) title. Pull requests are
  squash-merged, so the title becomes the commit subject, and for `feat`,
  `fix` and `perf` it becomes a line in the store release notes. Write it
  for the person updating the app, as described under
  [Commit messages are store release notes](README.md#commit-messages-are-store-release-notes).
  Use `refactor`, `test`, `ci` or `chore` for changes users won't notice.
- **Description.** Fill in *Summary* and *Test plan*. Say which device and
  OS version you tested on. For audio and timing changes, give measured
  numbers (latency, jitter, before and after), not impressions.
- **Review.** Keep "Allow edits from maintainers" switched on. The
  maintainer may ask you to split a pull request, or may push small changes
  to your branch before merging.
