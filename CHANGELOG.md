# Changelog

## [3.0.0](https://github.com/Mr-Jami/simple-shot-timer/compare/v2.7.0...v3.0.0) (2026-12-31)


### ⚠ BREAKING CHANGES

* **video:** The video editor no longer has the stats, the shot list, the label, the notes and the penalty. They are in Review.
* **timer:** The mode, the start delay and the par time are now set on the Timer tab, no longer in Settings.

### Features

* **drills:** move a drill in a playlist by holding its row, with no handle next to the remove button ([#150](https://github.com/Mr-Jami/simple-shot-timer/issues/150)) ([13bbdf1](https://github.com/Mr-Jami/simple-shot-timer/commit/13bbdf1a44db1f4f7be24024f702aaff8f01d266))
* **drills:** the app asks before you save a drill in your playlists as a Standard drill, which they would skip ([#151](https://github.com/Mr-Jami/simple-shot-timer/issues/151)) ([97d4c42](https://github.com/Mr-Jami/simple-shot-timer/commit/97d4c425b2651d593d49e043527120ee84d404db))
* **history:** undo a deleted string or shot, and delete a string from Review ([#139](https://github.com/Mr-Jami/simple-shot-timer/issues/139)) ([95546b5](https://github.com/Mr-Jami/simple-shot-timer/commit/95546b55b433ca0990c99c379425d57b0127343c))
* jump to any drill of a playlist by tapping its mark, a result stays until the next START, and sheets close with a drag from anywhere ([#161](https://github.com/Mr-Jami/simple-shot-timer/issues/161)) ([3285c31](https://github.com/Mr-Jami/simple-shot-timer/commit/3285c31dea55317bd8a5d53fdfa4a73e83b14b3d))
* **timer:** change the mode, the start delay and the par time right on the Timer tab ([#148](https://github.com/Mr-Jami/simple-shot-timer/issues/148)) ([de94291](https://github.com/Mr-Jami/simple-shot-timer/commit/de94291f21cc04a70849eec1dfc288208de2ff83))
* **timer:** see the drill, the par time and a much larger time while a string runs ([#149](https://github.com/Mr-Jami/simple-shot-timer/issues/149)) ([8635994](https://github.com/Mr-Jami/simple-shot-timer/commit/86359941a96479052068bed842ecef2aa17986a8))
* **timer:** see why the microphone is needed, and get to the settings when it is not allowed ([#145](https://github.com/Mr-Jami/simple-shot-timer/issues/145)) ([f97ddea](https://github.com/Mr-Jami/simple-shot-timer/commit/f97ddea7acc58d756c87f629f209518913ab4e12))
* **ui:** on iPhone, switches, dialogs, menus and text fields now look like iOS ([#158](https://github.com/Mr-Jami/simple-shot-timer/issues/158)) ([ecea066](https://github.com/Mr-Jami/simple-shot-timer/commit/ecea066e1bab4800e393ecc5d5283c28fe4ca590))
* **video:** a larger video in the editor, which is now only for START and the shots ([#152](https://github.com/Mr-Jami/simple-shot-timer/issues/152)) ([68f654d](https://github.com/Mr-Jami/simple-shot-timer/commit/68f654d05999faa5e246957c56d1f59ae3e7cb76))
* **video:** see the whole video with its overlay while you choose the export options ([#153](https://github.com/Mr-Jami/simple-shot-timer/issues/153)) ([adca1ee](https://github.com/Mr-Jami/simple-shot-timer/commit/adca1eef3f90b784c9f9339e2f4e4e896f2cd9cb))


### Bug Fixes

* **drills:** the drill you tap is shown as selected, even when another one has the same settings ([#147](https://github.com/Mr-Jami/simple-shot-timer/issues/147)) ([2b654fd](https://github.com/Mr-Jami/simple-shot-timer/commit/2b654fdbfc10d5bd2ff5792f4dce040bb646115f))
* **i18n:** long page titles are no longer cut off, and in Russian every page shows one unit and the right counts ([#157](https://github.com/Mr-Jami/simple-shot-timer/issues/157)) ([918ce6d](https://github.com/Mr-Jami/simple-shot-timer/commit/918ce6d4a016a38fe65f8b1c6443c733fad060d7))
* **review:** a label or note is saved as you type, and no longer lost on Back ([#135](https://github.com/Mr-Jami/simple-shot-timer/issues/135)) ([87f63a3](https://github.com/Mr-Jami/simple-shot-timer/commit/87f63a329c60b1d315392bfd028de632d20d5bd3))
* **review:** Add shot accepts a decimal comma and only times from 0 to 999.99 s ([#137](https://github.com/Mr-Jami/simple-shot-timer/issues/137)) ([502ebae](https://github.com/Mr-Jami/simple-shot-timer/commit/502ebaea3a99d1ab41ffed1d48ed6d2cfad0e44b))
* **settings:** "Keep most recent" asks before it deletes saved strings ([#140](https://github.com/Mr-Jami/simple-shot-timer/issues/140)) ([d55e393](https://github.com/Mr-Jami/simple-shot-timer/commit/d55e393c4fbd0b114e70866bf3f6b5e932595b6b))
* **share:** tapping Share again while the share sheet is open no longer shows an error ([#142](https://github.com/Mr-Jami/simple-shot-timer/issues/142)) ([5aa54e0](https://github.com/Mr-Jami/simple-shot-timer/commit/5aa54e090d0ac69966ebe577e9a13458e64a752d))
* **timer:** Add shot after a run asks for the time, and a shot's time can be changed in Review ([#138](https://github.com/Mr-Jami/simple-shot-timer/issues/138)) ([3044f72](https://github.com/Mr-Jami/simple-shot-timer/commit/3044f726682200b86a49a3f99dc66edf7f928b82))
* **timer:** the start flash can now be seen in the light theme ([#143](https://github.com/Mr-Jami/simple-shot-timer/issues/143)) ([7285b18](https://github.com/Mr-Jami/simple-shot-timer/commit/7285b181f5a3eb6e5702a13a750505791c0aa9cc))
* **timer:** the time no longer jumps back when the start beep sounds ([#141](https://github.com/Mr-Jami/simple-shot-timer/issues/141)) ([b06cab4](https://github.com/Mr-Jami/simple-shot-timer/commit/b06cab4a72a3f9a3b0df890328372d1e37e08239))
* **ui:** errors say in your language what to do, and a failed save can be tried again ([#146](https://github.com/Mr-Jami/simple-shot-timer/issues/146)) ([203673e](https://github.com/Mr-Jami/simple-shot-timer/commit/203673ecfd35957ac2c8638f2661c81db425984e))
* **ui:** see at a glance which option is selected and which switches are off ([#144](https://github.com/Mr-Jami/simple-shot-timer/issues/144)) ([884615f](https://github.com/Mr-Jami/simple-shot-timer/commit/884615f9967aab0a816efce57e4b0a724446e4fd))
* **video:** the button that deletes a string from the video editor says so, in every language ([#156](https://github.com/Mr-Jami/simple-shot-timer/issues/156)) ([7cbb003](https://github.com/Mr-Jami/simple-shot-timer/commit/7cbb003ca0ebc1cc4c2d2aabdd3d5e53eae6d9cd))


### Performance

* general improvements: the last string shows at once when you open the app, and the microphone test stops listening when you leave it ([#162](https://github.com/Mr-Jami/simple-shot-timer/issues/162)) ([4dbb11e](https://github.com/Mr-Jami/simple-shot-timer/commit/4dbb11e8b646440e98338686792998f4d07a9c58))
* **video:** exporting a video takes half as long or less, and long strings no longer take many minutes ([#155](https://github.com/Mr-Jami/simple-shot-timer/issues/155)) ([d21d911](https://github.com/Mr-Jami/simple-shot-timer/commit/d21d911d70a8ff52d6000148d9a5395d8d8317d7))

## [2.7.0](https://github.com/Mr-Jami/simple-shot-timer/compare/v2.6.0...v2.7.0) (2026-12-20)


### Features

* **drills:** create and edit a drill on the Drills tab, without changing your settings ([#111](https://github.com/Mr-Jami/simple-shot-timer/issues/111)) ([e1a08c1](https://github.com/Mr-Jami/simple-shot-timer/commit/e1a08c104861096ef9b705df9ebde0cf71d90820))
* **drills:** notes on playlists, and hold a drill or a playlist to move it ([#109](https://github.com/Mr-Jami/simple-shot-timer/issues/109)) ([9c0cea8](https://github.com/Mr-Jami/simple-shot-timer/commit/9c0cea8f3481ee852372ed43863b91e0788812dc))

## [2.6.0](https://github.com/Mr-Jami/simple-shot-timer/compare/v2.5.0...v2.6.0) (2026-12-18)


### Features

* **drills:** playlists run your saved drills one after another ([#93](https://github.com/Mr-Jami/simple-shot-timer/issues/93)) ([8c702d4](https://github.com/Mr-Jami/simple-shot-timer/commit/8c702d4d1b7a08afa0688c8ab1de5ed7ef5b4a1b))
* **drills:** share a drill or a playlist as a link or a QR code ([#103](https://github.com/Mr-Jami/simple-shot-timer/issues/103)) ([1688625](https://github.com/Mr-Jami/simple-shot-timer/commit/1688625a4b12a1d8d89994d7b325cd024cb44ad1))
* **ios:** a link to a shared drill opens the app on iPhone ([#104](https://github.com/Mr-Jami/simple-shot-timer/issues/104)) ([ebc28f9](https://github.com/Mr-Jami/simple-shot-timer/commit/ebc28f98ff1a6c9dcaf0f783d6210a6174c45b93))
* the screen stays on while the app is open, not only during a string ([#95](https://github.com/Mr-Jami/simple-shot-timer/issues/95)) ([19f567e](https://github.com/Mr-Jami/simple-shot-timer/commit/19f567e11b6466c40ec9763fb3eb84add783dc16))


### Bug Fixes

* **ios:** haptic vibration now works with timer beeps ([#86](https://github.com/Mr-Jami/simple-shot-timer/issues/86)) ([743174e](https://github.com/Mr-Jami/simple-shot-timer/commit/743174ef349a8017b08a0241fb5f5224f91965ce))
* **ios:** open the share sheet for CSV exports ([#101](https://github.com/Mr-Jami/simple-shot-timer/issues/101)) ([a61aedb](https://github.com/Mr-Jami/simple-shot-timer/commit/a61aedb24a1a7c5c45a61be39f0dbedd783d6156))
* **ios:** open the share sheet for exported videos ([#102](https://github.com/Mr-Jami/simple-shot-timer/issues/102)) ([e71cb19](https://github.com/Mr-Jami/simple-shot-timer/commit/e71cb19b41edef4ef4f339df7909a33a631237d1))
* release the microphone when leaving audio setup screens ([#99](https://github.com/Mr-Jami/simple-shot-timer/issues/99)) ([0a971d2](https://github.com/Mr-Jami/simple-shot-timer/commit/0a971d2b534e34f036ede40ba9586ea19888a838))

## [2.5.0](https://github.com/Mr-Jami/simple-shot-timer/compare/v2.4.2...v2.5.0) (2026-11-12)


### Features

* **drills:** your saved drills remember their sensitivity ([#72](https://github.com/Mr-Jami/simple-shot-timer/issues/72)) ([4c15190](https://github.com/Mr-Jami/simple-shot-timer/commit/4c151902e81f716b6d4fdd9b8270006eab25e201))
* **video:** a Done button places a new shot, so scrolling no longer moves it ([#77](https://github.com/Mr-Jami/simple-shot-timer/issues/77)) ([7d1ec05](https://github.com/Mr-Jami/simple-shot-timer/commit/7d1ec0581c1ce787b84fbfd1cd114ae83f902469))
* **video:** a thin line at the playhead helps you place shots exactly ([#76](https://github.com/Mr-Jami/simple-shot-timer/issues/76)) ([c793724](https://github.com/Mr-Jami/simple-shot-timer/commit/c793724ec7a01e9beaa13b91a2cfd9a2f6b7294f))
* **video:** the overlay can keep clear of the Reels and TikTok buttons on 9:16 videos ([#78](https://github.com/Mr-Jami/simple-shot-timer/issues/78)) ([2322508](https://github.com/Mr-Jami/simple-shot-timer/commit/2322508b5a3683e72f33b4d776f21eecfed6bd4c))
* **video:** the playhead is easier to see on the timeline ([#75](https://github.com/Mr-Jami/simple-shot-timer/issues/75)) ([3f5fc3c](https://github.com/Mr-Jami/simple-shot-timer/commit/3f5fc3c3a2384eb27939850714d273dec391e34f))


### Bug Fixes

* **video:** Play starts right away while the timeline is still moving ([#74](https://github.com/Mr-Jami/simple-shot-timer/issues/74)) ([edb2742](https://github.com/Mr-Jami/simple-shot-timer/commit/edb27420247804d8a1f8cbe4fe040c442e30ca9d))

## [2.4.2](https://github.com/Mr-Jami/simple-shot-timer/compare/v2.4.1...v2.4.2) (2026-11-03)


### Performance

* **video:** the video editor uses far less battery and plays more smoothly ([#62](https://github.com/Mr-Jami/simple-shot-timer/issues/62)) ([e9840f9](https://github.com/Mr-Jami/simple-shot-timer/commit/e9840f9af58299677022457b567018e704312e9c))

## [2.4.1](https://github.com/Mr-Jami/simple-shot-timer/compare/v2.4.0...v2.4.1) (2026-11-03)


### Bug Fixes

* **video:** exporting on iPhone no longer stops partway or closes the app ([#59](https://github.com/Mr-Jami/simple-shot-timer/issues/59)) ([545ae2d](https://github.com/Mr-Jami/simple-shot-timer/commit/545ae2d258234b6080b81fa7e613540ea4ade671))

## [2.4.0](https://github.com/Mr-Jami/simple-shot-timer/compare/v2.3.2...v2.4.0) (2026-10-31)


### Features

* **video:** time a string from your video and export it with your splits on it ([#57](https://github.com/Mr-Jami/simple-shot-timer/issues/57)) ([730f993](https://github.com/Mr-Jami/simple-shot-timer/commit/730f9931d0ec94cc682ccfae2b1175c0f145bc9e))


### Bug Fixes

* **ios:** microphone permission prompt in your language ([#49](https://github.com/Mr-Jami/simple-shot-timer/issues/49)) ([05386e1](https://github.com/Mr-Jami/simple-shot-timer/commit/05386e172fc96dd947e64c6b5e037a4416c6dd56))

## [2.3.2](https://github.com/Mr-Jami/simple-shot-timer/compare/v2.3.1...v2.3.2) (2026-10-19)


### Bug Fixes

* **i18n:** dates and times now show in the app's language ([b471a35](https://github.com/Mr-Jami/simple-shot-timer/commit/b471a35311a7124e53f23e8ca062362e5aa1313a))
* **settings:** the latency offset hint now gives Bluetooth earbuds as its example ([ac528ab](https://github.com/Mr-Jami/simple-shot-timer/commit/ac528abff902b6a4360b518d4a884d285adc7ce4))

## [2.3.1](https://github.com/Mr-Jami/simple-shot-timer/compare/v2.3.0...v2.3.1) (2026-10-19)


### Bug Fixes

* **ios:** show all eight languages on the App Store ([#37](https://github.com/Mr-Jami/simple-shot-timer/issues/37)) ([098d97e](https://github.com/Mr-Jami/simple-shot-timer/commit/098d97eb44f98c404f3460adca29242d69f8f4fc))

## [2.3.0](https://github.com/Mr-Jami/simple-shot-timer/compare/v2.2.0...v2.3.0) (2026-10-19)


### Features

* **i18n:** use the app in Polish, Portuguese and Finnish ([#35](https://github.com/Mr-Jami/simple-shot-timer/issues/35)) ([0836213](https://github.com/Mr-Jami/simple-shot-timer/commit/08362136b9109b7c7319f3ed027c68d386da4237))

## [2.2.0](https://github.com/Mr-Jami/simple-shot-timer/compare/v2.1.0...v2.2.0) (2026-10-13)


### Features

* **settings:** open the privacy policy and delete all your data from Settings ([#33](https://github.com/Mr-Jami/simple-shot-timer/issues/33)) ([e10e407](https://github.com/Mr-Jami/simple-shot-timer/commit/e10e4075b10f8774ab78daae6c040fd197512e95))

## [2.1.0](https://github.com/Mr-Jami/simple-shot-timer/compare/v2.0.0...v2.1.0) (2026-10-04)


### Features

* **settings:** see the app's open-source licenses in Settings ([#30](https://github.com/Mr-Jami/simple-shot-timer/issues/30)) ([629a4a3](https://github.com/Mr-Jami/simple-shot-timer/commit/629a4a3db791e2f18946d4fca70cdbe6311badd1))

## [2.0.0](https://github.com/Mr-Jami/simple-shot-timer/compare/v1.7.0...v2.0.0) (2026-10-01)


### ⚠ BREAKING CHANGES

* **ui:** the app is restructured around a bottom tab bar. The app bar, the home Reset button and the drill quick-pick sheet are gone, runs that detect no shots are no longer saved to history, detection settings live on their own page, and the app is portrait-only.

### Features

* **ui:** UX review follow-ups: aligned beep signals, tab navigation, monochrome theme ([5c24d0c](https://github.com/Mr-Jami/simple-shot-timer/commit/5c24d0c8cbe7b865e7229f2c26ab88970fe604b0))

## [1.7.0](https://github.com/Mr-Jami/simple-shot-timer/compare/v1.6.0...v1.7.0) (2026-09-30)


### Features

* **drills:** save, load and manage named custom drills ([#25](https://github.com/Mr-Jami/simple-shot-timer/issues/25)) ([83fcee8](https://github.com/Mr-Jami/simple-shot-timer/commit/83fcee826d24078e75672330fea1673868d9ab2c)), closes [#24](https://github.com/Mr-Jami/simple-shot-timer/issues/24)

## [1.6.0](https://github.com/Mr-Jami/simple-shot-timer/compare/v1.5.0...v1.6.0) (2026-07-05)


### Features

* **ios:** bypass voice DSP for cleaner shot detection ([#17](https://github.com/Mr-Jami/simple-shot-timer/issues/17)) ([5cb4967](https://github.com/Mr-Jami/simple-shot-timer/commit/5cb4967d86e33b715e05494361258f71fcff71bd))
* **settings:** add tap-to-type value entry and half-second slider snap ([#22](https://github.com/Mr-Jami/simple-shot-timer/issues/22)) ([c84ea8e](https://github.com/Mr-Jami/simple-shot-timer/commit/c84ea8ecddb6159a2cd12d98b25127908d99c70d))

## [1.5.0](https://github.com/Mr-Jami/simple-shot-timer/compare/v1.4.1...v1.5.0) (2026-07-05)


### Features

* **timer:** anchor t=0 to the audible beep, not the playback request ([#19](https://github.com/Mr-Jami/simple-shot-timer/issues/19)) ([eaf6a4f](https://github.com/Mr-Jami/simple-shot-timer/commit/eaf6a4f1f70b4159a7caaa492ea7b237024835c7))

## [1.4.1](https://github.com/Mr-Jami/simple-shot-timer/compare/v1.4.0...v1.4.1) (2026-06-02)


### Bug Fixes

* **auto-config:** lower suggested sensitivity for loud shots ([2331299](https://github.com/Mr-Jami/simple-shot-timer/commit/233129972fdc46fdb44699892a0f2b93f0a60176))

## [1.4.0](https://github.com/Mr-Jami/simple-shot-timer/compare/v1.3.0...v1.4.0) (2026-05-20)


### Features

* **auto-config:** focus recommendation on shots, allow manual override ([f9fb461](https://github.com/Mr-Jami/simple-shot-timer/commit/f9fb4613d0619ac446d2ba808d08865a7a9b65f4))


### Bug Fixes

* **i18n:** backfill missing translations for de/es/fr/ru ([8437d8c](https://github.com/Mr-Jami/simple-shot-timer/commit/8437d8c21087fcb2d7c1015c8a0d1b463c4f1fba))

## [1.3.0](https://github.com/Mr-Jami/simple-shot-timer/compare/v1.2.0...v1.3.0) (2026-05-20)


### Features

* **history:** persist + display full drill configuration ([90ef8e8](https://github.com/Mr-Jami/simple-shot-timer/commit/90ef8e83c8af15c23f2a0d465e5a26aa46235374))
* **timer:** keep tracking while in background ([22c596e](https://github.com/Mr-Jami/simple-shot-timer/commit/22c596e51847de8997ac1b4b7aca35f8423ba661))
* **timer:** reset clock per cycle in par-repeat mode ([b6957df](https://github.com/Mr-Jami/simple-shot-timer/commit/b6957df812a8fc499457d0d5d00b2d0579978133))

## [1.2.0](https://github.com/Mr-Jami/simple-shot-timer/compare/v1.1.0...v1.2.0) (2026-05-19)


### Features

* **detector:** auto-configure sensitivity and frequency band ([8a290aa](https://github.com/Mr-Jami/simple-shot-timer/commit/8a290aafd4d53ade81d1951b2dc848740cf42d26))
* **detector:** configurable frequency-band filter ([dbb1c4c](https://github.com/Mr-Jami/simple-shot-timer/commit/dbb1c4cbc659e1b3b64c1ce1c02a8bc4c94fb707))
* **settings:** show app version in credits line ([710e98d](https://github.com/Mr-Jami/simple-shot-timer/commit/710e98d090e497c61051c4a3a9f8f7b344f0e52f))


### Bug Fixes

* **detector:** notch out beep tone so shots register during it ([b0d8ae6](https://github.com/Mr-Jami/simple-shot-timer/commit/b0d8ae6bb807addae05c26c9a02f55f6d8ff87a9))

## [1.1.0](https://github.com/Mr-Jami/simple-shot-timer/compare/v1.0.0...v1.1.0) (2026-05-15)


### Features

* **drill:** add Stage drill mode for long single-beep windows ([b39ad3a](https://github.com/Mr-Jami/simple-shot-timer/commit/b39ad3a02c0f1cccd5779b33b4729685d7a2d2eb))
* **home:** lift AppBar tone and add app logo in leading slot ([6340909](https://github.com/Mr-Jami/simple-shot-timer/commit/63409095bbf27543dab425f6a8713f1be4782fec))
* **i18n:** add French, Spanish, and Russian translations ([ab5bec0](https://github.com/Mr-Jami/simple-shot-timer/commit/ab5bec02232d28cfe4bf835a00b743ce7ebdc009))
* **par:** add configurable rest interval between par cycles ([cde1c9c](https://github.com/Mr-Jami/simple-shot-timer/commit/cde1c9c8a4026aa5a85888161591a66171b75d5e))
* **settings:** add Jami IT copyright at bottom of settings screen ([a05c814](https://github.com/Mr-Jami/simple-shot-timer/commit/a05c8141fc91032104e55fea9a78c597645c8a09))


### Bug Fixes

* change default theme to system ([2bb310a](https://github.com/Mr-Jami/simple-shot-timer/commit/2bb310a7b11706fe8bed53cbaedf6a94a4b28899))
* **detector:** bypass Android voice DSP for impulsive shot signals ([43997db](https://github.com/Mr-Jami/simple-shot-timer/commit/43997dbd33b34a17f6b264f54cd1f310a387f6ff))
* **home:** make AppBar logo theme-aware ([a69f533](https://github.com/Mr-Jami/simple-shot-timer/commit/a69f5335221e1545d128b105d74c55a2245a3c5c))
* **ui:** clear system nav bar in scrollable screens ([3c5e636](https://github.com/Mr-Jami/simple-shot-timer/commit/3c5e6366dbd66e40e743fb94b2591e564deb773c))
