// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

// /d: where a shared drill or playlist lands when the link is opened in a
// browser (https://simpleshottimer.com/d#<code>, see lib/models/drill_code.dart
// in the app). On a phone that has the app, Android and iOS normally open the
// link in the app and this page is never seen. It is for everyone else: the
// phone without the app, the computer, the browser inside a chat app.
//
// What it does: show the code, copy it on a tap, and on Android offer it to
// the app. What it does not do: decode the code. The app has the one decoder,
// so this page can never show something else than the app would add. The
// code is text from a stranger: it is checked against the characters a code
// may have before it goes anywhere, and it is only ever put on the page as
// text (textContent), never as markup.
//
// The code sits behind the #, which no browser sends to a server. Nothing
// here sends it either, and nothing is stored: no cookie, no localStorage.
(function () {
  'use strict';

  var PACKAGE = 'cc.jami.simpleshottimer';
  // The address the app answers to, whatever host this page is served from.
  var APP_LINK = 'simpleshottimer.com/d';
  // As in the app (DrillCode.maxLength). The app's tests read this file and
  // fail when the two, or the characters checked below, drift apart
  // (test/share_page_test.dart).
  var MAX_LENGTH = 2900;
  // Set on the address this page falls back to when the app did not open,
  // so that it does not try a second time.
  var TRIED = 'o=1';

  var TEXT = {
    en: {
      eyebrow: 'Shared with you',
      title: 'A drill for Simple Shot Timer',
      lede: 'Someone sent you a drill or a playlist for the shot timer app. Open the link in the app to see what is in it and add it to your drills.',
      ledeElsewhere: 'Someone sent you a drill or a playlist for the shot timer app. To add it, copy the code below and paste it in the app on your phone.',
      open: 'Open in the app',
      codeLabel: 'The drill, as a code',
      copy: 'Copy code',
      copied: 'Copied',
      pasteHint: 'In the app, go to Drills, tap “Import from a link” and paste the code.',
      noCode: 'This link has no drill in it. It may have been cut off on the way. Ask the sender to share it again.',
      getTitle: "Don't have the app yet?",
      getBody: 'Simple Shot Timer is free and open source. No ads, no account, no tracking. Install it, then open this link again.',
      privacy: "The drill is the text behind the # in this page's address. A browser never sends that part to a website, so this site does not learn what was shared with you. This page stores nothing and loads nothing from elsewhere.",
      footPrivacy: 'Privacy',
      footImprint: 'Imprint',
      trademark: 'Google Play and the Google Play logo are trademarks of Google LLC. Apple and the Apple logo are trademarks of Apple Inc., registered in the U.S. and other countries. App Store is a service mark of Apple Inc.',
      playAlt: 'Get it on Google Play',
      appleAlt: 'Download on the App Store'
    },
    de: {
      eyebrow: 'Mit dir geteilt',
      title: 'Ein Drill für Simple Shot Timer',
      lede: 'Jemand hat dir einen Drill oder eine Playlist für die Shot-Timer-App geschickt. Öffne den Link in der App: Dort siehst du, was drin ist, und kannst es zu deinen Drills hinzufügen.',
      ledeElsewhere: 'Jemand hat dir einen Drill oder eine Playlist für die Shot-Timer-App geschickt. Zum Hinzufügen kopierst du den Code unten und fügst ihn in der App auf deinem Telefon ein.',
      open: 'In der App öffnen',
      codeLabel: 'Der Drill als Code',
      copy: 'Code kopieren',
      copied: 'Kopiert',
      pasteHint: 'In der App: zu Drills gehen, „Aus Link importieren“ antippen und den Code einfügen.',
      noCode: 'In diesem Link steckt kein Drill. Vielleicht wurde er unterwegs abgeschnitten. Lass ihn dir noch einmal schicken.',
      getTitle: 'Du hast die App noch nicht?',
      getBody: 'Simple Shot Timer ist kostenlos und Open Source. Keine Werbung, kein Konto, kein Tracking. Installiere die App und öffne dann diesen Link noch einmal.',
      privacy: 'Der Drill ist der Text hinter dem # in der Adresse dieser Seite. Diesen Teil schickt ein Browser nie an eine Website, diese Website erfährt also nicht, was mit dir geteilt wurde. Die Seite speichert nichts und lädt nichts von anderswo.',
      footPrivacy: 'Datenschutz',
      footImprint: 'Impressum',
      trademark: 'Google Play und das Google Play-Logo sind Marken von Google LLC. Apple und das Apple-Logo sind Marken der Apple Inc., die in den USA und weiteren Ländern eingetragen sind. App Store ist eine Dienstleistungsmarke der Apple Inc.',
      playAlt: 'Jetzt bei Google Play',
      appleAlt: 'Laden im App Store'
    },
    pl: {
      eyebrow: 'Udostępnione tobie',
      title: 'Ćwiczenie do Simple Shot Timer',
      lede: 'Ktoś wysłał ci ćwiczenie lub playlistę do aplikacji shot timer. Otwórz link w aplikacji, żeby zobaczyć, co zawiera, i dodać to do swoich ćwiczeń.',
      ledeElsewhere: 'Ktoś wysłał ci ćwiczenie lub playlistę do aplikacji shot timer. Aby je dodać, skopiuj poniższy kod i wklej go w aplikacji na telefonie.',
      open: 'Otwórz w aplikacji',
      codeLabel: 'Ćwiczenie jako kod',
      copy: 'Kopiuj kod',
      copied: 'Skopiowano',
      pasteHint: 'W aplikacji przejdź do Ćwiczeń, dotknij „Importuj z linku” i wklej kod.',
      noCode: 'W tym linku nie ma ćwiczenia. Mógł zostać ucięty po drodze. Poproś o ponowne udostępnienie.',
      getTitle: 'Nie masz jeszcze aplikacji?',
      getBody: 'Simple Shot Timer jest darmowy i ma otwarty kod. Bez reklam, bez konta, bez śledzenia. Zainstaluj aplikację i otwórz ten link ponownie.',
      privacy: 'Ćwiczenie to tekst po znaku # w adresie tej strony. Przeglądarka nigdy nie wysyła tej części do witryny, więc ta witryna nie dowiaduje się, co ci udostępniono. Strona niczego nie zapisuje i niczego nie pobiera z innych miejsc.',
      footPrivacy: 'Prywatność (EN)',
      footImprint: 'Nota prawna (EN)',
      trademark: 'Google Play i logo Google Play są znakami towarowymi firmy Google LLC. Apple i logo Apple są znakami towarowymi firmy Apple Inc., zastrzeżonymi w Stanach Zjednoczonych i innych krajach. App Store jest znakiem usługowym firmy Apple Inc.',
      playAlt: 'Pobierz z Google Play',
      appleAlt: 'Pobierz w App Store'
    }
  };

  function byId(id) { return document.getElementById(id); }

  /** The first of the visitor's languages the page speaks, or English. */
  function language() {
    var wanted = navigator.languages && navigator.languages.length
      ? navigator.languages
      : [navigator.language || 'en'];
    for (var i = 0; i < wanted.length; i++) {
      var code = String(wanted[i]).slice(0, 2).toLowerCase();
      if (TEXT[code]) return code;
    }
    return 'en';
  }

  var lang = language();
  var t = TEXT[lang];
  document.documentElement.lang = lang;
  var labelled = document.querySelectorAll('[data-t]');
  for (var i = 0; i < labelled.length; i++) {
    var text = t[labelled[i].getAttribute('data-t')];
    if (text) labelled[i].textContent = text;
  }
  if (lang !== 'en') {
    byId('play-badge').src = '/google-play-badge-' + lang + '.png';
    byId('apple-badge').src = '/app-store-badge-' + lang + '.svg';
    byId('play-badge').parentNode.href += '&hl=' + lang;
  }
  byId('play-badge').alt = t.playAlt;
  byId('apple-badge').alt = t.appleAlt;
  if (lang === 'de') {
    byId('link-privacy').href = '/de/datenschutz/website/';
    byId('link-imprint').href = '/de/impressum/';
  }

  // The characters a drill code is written in, and no more of them than a
  // code can have. Anything else is not shown, copied or passed on.
  var code = location.hash.slice(1);
  var valid = code.length > 0 && code.length <= MAX_LENGTH && /^[A-Za-z0-9._~-]+$/.test(code);

  var ua = navigator.userAgent || '';
  var isAndroid = /android/i.test(ua);

  /**
   * An address that asks Android to open the drill link in the app. Chrome
   * and the browsers built on it understand it. The app is named, so this
   * works on a phone whose system has not confirmed the link as the app's
   * (an app installed from elsewhere than Google Play). Without a fallback,
   * a phone without the app goes to the app's store page.
   *
   * The code is safe to put in: it has passed the check above, which leaves
   * no character that could end the address or add to it.
   */
  function appAddress(fallback) {
    return 'intent://' + APP_LINK + '#' + code + '#Intent;scheme=https;package=' + PACKAGE +
      (fallback ? ';S.browser_fallback_url=' + encodeURIComponent(fallback) : '') + ';end';
  }

  if (valid) {
    byId('code').textContent = code;
    byId('has-code').hidden = false;
    if (isAndroid) {
      var open = byId('open');
      open.href = appAddress('');
      open.hidden = false;
    } else {
      // No button to open the app with: the way in is the code.
      byId('lede').textContent = t.ledeElsewhere;
    }
    byId('copy').addEventListener('click', function () {
      var button = this;
      function done() { button.textContent = t.copied; }
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(code).then(done, select);
      } else {
        select();
      }
    });
  } else {
    byId('no-code').hidden = false;
  }
  byId('page').hidden = false;

  /** Where the clipboard is out of reach: mark the code, to copy by hand. */
  function select() {
    var range = document.createRange();
    range.selectNodeContents(byId('code'));
    var selection = window.getSelection();
    selection.removeAllRanges();
    selection.addRange(range);
  }

  // A link changed by hand is a different drill.
  window.addEventListener('hashchange', function () { location.reload(); });

  // On Android, hand over to the app right away, once: the visitor came
  // for the drill, not for this page. Chrome goes along with that when the
  // link was tapped somewhere and not when it was typed; where it does not,
  // the button above is there. If the app is missing, Chrome comes back to
  // this page, marked so that it does not try again.
  //
  // Only in Chrome and the browsers built on it. A browser inside another
  // app ("wv") may not know such an address and would show an error page in
  // place of this one. And not on the way back or forward through history,
  // or Back would lead here for good.
  var navigation = window.performance && performance.getEntriesByType
    ? performance.getEntriesByType('navigation')[0]
    : null;
  var cameBack = navigation && navigation.type === 'back_forward';
  var tried = location.search.indexOf(TRIED) >= 0;
  if (valid && isAndroid && !tried && !cameBack && /Chrome\//.test(ua) && !/; wv\)/.test(ua)) {
    var here = location.origin + location.pathname + '?' + TRIED + '#' + code;
    location.href = appAddress(here);
  }
})();
