// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

// Strings for the text that scripts put on the page: the recreated app screens
// and the demo's hints. App strings are copied from assets/i18n/{en,de,pl}.json
// so the phones read like the real app in each language.
const LOCALES = { en: 'en-US', de: 'de-DE', pl: 'pl-PL' };
const pageLang = document.documentElement.lang.slice(0, 2);
export const LANG = pageLang in LOCALES ? pageLang : 'en';
export const LOCALE = LOCALES[LANG];

const STRINGS = {
  en: {
    // nav.*
    'nav.timer': 'Timer', 'nav.drills': 'Drills', 'nav.video': 'Video', 'nav.history': 'History', 'nav.settings': 'Settings',
    // home.*
    'home.ready': 'Ready',
    'home.pressStartToBegin': 'Press START to begin',
    'home.standBy': 'STAND BY',
    'home.time': 'TIME', 'home.last': 'LAST', 'home.total': 'TOTAL',
    'home.noShotsDetected': 'No shots detected',
    'home.noShotsHint': 'Nothing was saved. Adjust sensitivity or add a shot by hand.',
    'home.lastString': 'Last {seconds}s · {count} shots',
    'home.lastStringOne': 'Last {seconds}s · 1 shot',
    'home.review': 'Review', 'home.addShot': 'Add shot',
    'home.savedAt': 'Saved {time}',
    'home.stat.shots': 'SHOTS', 'home.stat.first': 'FIRST', 'home.stat.split': 'SPLIT',
    'home.start': 'START', 'home.stop': 'STOP',
    'home.modeChip': '{mode} mode',
    'home.delayInstant': 'Instant start',
    'home.delayFixed': 'Fixed {seconds}s delay',
    'home.delayRandom': 'Random delay',
    // enums
    'mode.standard': 'Standard', 'mode.par': 'Par', 'mode.stage': 'Stage',
    'delay.instant': 'Instant', 'delay.fixed': 'Fixed', 'delay.random': 'Random',
    // history / review / drills / settings
    'history.title': 'History',
    'history.itemFallback': '{seconds}s · {count} shots',
    'history.itemFallbackOne': '{seconds}s · 1 shot',
    'review.title': 'Review', 'review.label': 'Label', 'review.notes': 'Notes',
    'review.penalty': 'Penalty: {seconds}s',
    'review.shotsHeader': 'Shots ({count})',
    'review.add': 'Add',
    'review.splitFirst': 'first', 'review.splitOther': 'split {seconds}s',
    'review.headerLine': '{drill} · {delay} ({seconds}s delay)',
    'review.summary.total': 'TOTAL', 'review.summary.first': 'FIRST', 'review.summary.fastest': 'FASTEST',
    'review.summary.slowest': 'SLOWEST', 'review.summary.average': 'AVERAGE', 'review.summary.shots': 'SHOTS',
    'drills.manageTitle': 'Saved drills',
    'playlists.title': 'Playlists',
    'drills.appliedSnack': 'Applied “{name}”',
    'settings.title': 'Settings',
    'settings.section.drillMode': 'Drill mode', 'settings.section.startDelay': 'Start delay', 'settings.section.beep': 'Beep',
    'settings.randomMin': 'Random min', 'settings.randomMax': 'Random max',
    'settings.volume': 'Volume', 'settings.visualFlash': 'Visual flash on beep', 'settings.hapticOnBeep': 'Haptic on beep',
    // Site: the demo
    'demo.startLabel': 'Start timer', 'demo.stopLabel': 'Stop timer', 'demo.backLabel': 'Back',
    'demo.standby': 'Stand by… wait for the beep.',
    'demo.go': 'Shots incoming. Watch the splits.',
    'demo.cancelled': 'Cancelled. Press <b>START</b> when you’re ready.',
    'demo.noShots': 'Stopped before the first shot. Press <b>START</b> to run the string again.',
    'demo.done': '{shots} in {total}s. Open <b>Review</b> for every split, or press <b>START</b> to go again.',
    'demo.review': 'Every shot with its split. Use the back arrow to return.',
    'demo.again': 'Press <b>START</b> to go again.',
    'demo.addShotSnack': 'In the app, you can type in a shot the mic missed.',
    'demo.shotOne': '1 shot', 'demo.shotMany': '{count} shots',
    'demo.videoTab': 'The Video tab: choose a video of a string, and the app finds the beep and every shot.',
  },
  de: {
    'nav.timer': 'Timer', 'nav.drills': 'Drills', 'nav.video': 'Video', 'nav.history': 'Verlauf', 'nav.settings': 'Einstellungen',
    'home.ready': 'Bereit',
    'home.pressStartToBegin': 'START drücken, um zu beginnen',
    'home.standBy': 'BEREITHALTEN',
    'home.time': 'ZEIT', 'home.last': 'LETZTER', 'home.total': 'GESAMT',
    'home.noShotsDetected': 'Keine Schüsse erkannt',
    'home.noShotsHint': 'Nichts gespeichert. Empfindlichkeit anpassen oder Schuss manuell hinzufügen.',
    'home.lastString': 'Zuletzt {seconds}s · {count} Schüsse',
    'home.lastStringOne': 'Zuletzt {seconds}s · 1 Schuss',
    'home.review': 'Auswerten', 'home.addShot': 'Schuss hinzufügen',
    'home.savedAt': 'Gespeichert {time}',
    'home.stat.shots': 'SCHÜSSE', 'home.stat.first': 'ERSTER', 'home.stat.split': 'SPLIT',
    'home.start': 'START', 'home.stop': 'STOPP',
    'home.modeChip': 'Modus: {mode}',
    'home.delayInstant': 'Sofortstart',
    'home.delayFixed': 'Feste Verzögerung {seconds}s',
    'home.delayRandom': 'Zufällige Verzögerung',
    'mode.standard': 'Standard', 'mode.par': 'Par', 'mode.stage': 'Stage',
    'delay.instant': 'Sofort', 'delay.fixed': 'Fest', 'delay.random': 'Zufällig',
    'history.title': 'Verlauf',
    'history.itemFallback': '{seconds}s · {count} Schüsse',
    'history.itemFallbackOne': '{seconds}s · 1 Schuss',
    'review.title': 'Auswertung', 'review.label': 'Bezeichnung', 'review.notes': 'Notizen',
    'review.penalty': 'Strafzeit: {seconds}s',
    'review.shotsHeader': 'Schüsse ({count})',
    'review.add': 'Hinzufügen',
    'review.splitFirst': 'erster', 'review.splitOther': 'Split {seconds}s',
    'review.headerLine': '{drill} · {delay} ({seconds}s Verzögerung)',
    'review.summary.total': 'GESAMT', 'review.summary.first': 'ERSTER', 'review.summary.fastest': 'SCHNELLSTE',
    'review.summary.slowest': 'LANGSAMSTE', 'review.summary.average': 'DURCHSCHNITT', 'review.summary.shots': 'SCHÜSSE',
    'drills.manageTitle': 'Gespeicherte Drills',
    'playlists.title': 'Playlists',
    'drills.appliedSnack': '„{name}“ angewendet',
    'settings.title': 'Einstellungen',
    'settings.section.drillMode': 'Modus', 'settings.section.startDelay': 'Startverzögerung', 'settings.section.beep': 'Signalton',
    'settings.randomMin': 'Zufall min', 'settings.randomMax': 'Zufall max',
    'settings.volume': 'Lautstärke', 'settings.visualFlash': 'Bildschirm-Blitz beim Ton', 'settings.hapticOnBeep': 'Vibration beim Ton',
    'demo.startLabel': 'Timer starten', 'demo.stopLabel': 'Timer stoppen', 'demo.backLabel': 'Zurück',
    'demo.standby': 'Bereithalten … warte auf den Beep.',
    'demo.go': 'Die Schüsse kommen. Achte auf die Splits.',
    'demo.cancelled': 'Abgebrochen. Drück <b>START</b>, wenn du bereit bist.',
    'demo.noShots': 'Vor dem ersten Schuss gestoppt. Drück <b>START</b> für einen neuen Durchgang.',
    'demo.done': '{shots} in {total}s. Unter <b>Auswerten</b> siehst du jeden Split, mit <b>START</b> geht es von vorn los.',
    'demo.review': 'Jeder Schuss mit seinem Split. Mit dem Pfeil oben geht es zurück.',
    'demo.again': 'Mit <b>START</b> geht es von vorn los.',
    'demo.addShotSnack': 'In der App kannst du einen Schuss eintippen, den das Mikrofon verpasst hat.',
    'demo.shotOne': '1 Schuss', 'demo.shotMany': '{count} Schüsse',
    'demo.videoTab': 'Der Tab Video: Wähle ein Video von einem Durchgang, die App findet den Beep und jeden Schuss.',
  },
  pl: {
    'nav.timer': 'Timer', 'nav.drills': 'Ćwiczenia', 'nav.video': 'Wideo', 'nav.history': 'Historia', 'nav.settings': 'Ustawienia',
    'home.ready': 'Gotowy',
    'home.pressStartToBegin': 'Naciśnij START, aby rozpocząć',
    'home.standBy': 'STAND BY',
    'home.time': 'CZAS', 'home.last': 'OSTATNIA', 'home.total': 'ŁĄCZNIE',
    'home.noShotsDetected': 'Nie wykryto strzałów',
    'home.noShotsHint': 'Nic nie zapisano. Dostosuj czułość lub dodaj strzał ręcznie.',
    'home.lastString': 'Ostatnia {seconds}s · strzały: {count}',
    'home.lastStringOne': 'Ostatnia {seconds}s · 1 strzał',
    'home.review': 'Analizuj', 'home.addShot': 'Dodaj strzał',
    'home.savedAt': 'Zapisano {time}',
    'home.stat.shots': 'STRZAŁY', 'home.stat.first': 'PIERWSZY', 'home.stat.split': 'SPLIT',
    'home.start': 'START', 'home.stop': 'STOP',
    'home.modeChip': 'Tryb: {mode}',
    'home.delayInstant': 'Start natychmiastowy',
    'home.delayFixed': 'Stałe opóźnienie {seconds}s',
    'home.delayRandom': 'Losowe opóźnienie',
    'mode.standard': 'Standard', 'mode.par': 'Par', 'mode.stage': 'Stage',
    'delay.instant': 'Natychmiast', 'delay.fixed': 'Stałe', 'delay.random': 'Losowe',
    'history.title': 'Historia',
    'history.itemFallback': '{seconds}s · strzały: {count}',
    'history.itemFallbackOne': '{seconds}s · 1 strzał',
    'review.title': 'Analiza', 'review.label': 'Etykieta', 'review.notes': 'Notatki',
    'review.penalty': 'Kara: {seconds}s',
    'review.shotsHeader': 'Strzały ({count})',
    'review.add': 'Dodaj',
    'review.splitFirst': 'pierwszy', 'review.splitOther': 'split {seconds}s',
    'review.headerLine': '{drill} · {delay} (opóźnienie {seconds}s)',
    'review.summary.total': 'ŁĄCZNIE', 'review.summary.first': 'PIERWSZY', 'review.summary.fastest': 'NAJSZYBSZY',
    'review.summary.slowest': 'NAJWOLNIEJSZY', 'review.summary.average': 'ŚREDNIA', 'review.summary.shots': 'STRZAŁY',
    'drills.manageTitle': 'Zapisane ćwiczenia',
    'playlists.title': 'Playlisty',
    'drills.appliedSnack': 'Zastosowano „{name}”',
    'settings.title': 'Ustawienia',
    'settings.section.drillMode': 'Tryb', 'settings.section.startDelay': 'Opóźnienie startu', 'settings.section.beep': 'Sygnał',
    'settings.randomMin': 'Losowe min.', 'settings.randomMax': 'Losowe maks.',
    'settings.volume': 'Głośność', 'settings.visualFlash': 'Błysk ekranu przy sygnale', 'settings.hapticOnBeep': 'Wibracja przy sygnale',
    'demo.startLabel': 'Uruchom timer', 'demo.stopLabel': 'Zatrzymaj timer', 'demo.backLabel': 'Wstecz',
    'demo.standby': 'Stand by… czekaj na sygnał.',
    'demo.go': 'Padają strzały. Patrz na splity.',
    'demo.cancelled': 'Anulowano. Naciśnij <b>START</b>, kiedy zechcesz.',
    'demo.noShots': 'Zatrzymano przed pierwszym strzałem. Naciśnij <b>START</b>, aby powtórzyć serię.',
    'demo.done': '{shots}, czas {total} s. Naciśnij <b>Analizuj</b>, aby zobaczyć każdy split, albo <b>START</b>, aby zacząć od nowa.',
    'demo.review': 'Każdy strzał ze swoim splitem. Strzałką u góry wrócisz do timera.',
    'demo.again': 'Naciśnij <b>START</b>, aby zacząć od nowa.',
    'demo.addShotSnack': 'W aplikacji możesz wpisać strzał, którego mikrofon nie wychwycił.',
    'demo.shotOne': '1 strzał', 'demo.shotMany': 'Strzały: {count}',
    'demo.videoTab': 'Karta Wideo: wybierz wideo z serią, a aplikacja znajdzie sygnał i każdy strzał.',
  },
};

/** The string for `key` in the page language, with {placeholders} filled in. */
export function t(key, vars = {}) {
  const s = STRINGS[LANG][key] ?? STRINGS.en[key] ?? key;
  return s.replace(/\{(\w+)\}/g, (m, k) => (k in vars ? String(vars[k]) : m));
}

/** "Oct 1, 2026 9:41 AM" / "1. Okt. 2026 09:41" / "1 paź 2026 09:41", like the app's history and review. */
export function dateTime(d) {
  const date = d.toLocaleDateString(LOCALE, { month: 'short', day: 'numeric', year: 'numeric' });
  return `${date} ${clockTime(d)}`;
}
export const clockTime = (d) => d.toLocaleTimeString(LOCALE, { hour: LANG === 'en' ? 'numeric' : '2-digit', minute: '2-digit' });
export const number = (n) => Math.round(n).toLocaleString(LOCALE);
