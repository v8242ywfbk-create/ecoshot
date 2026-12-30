/*
 * Deutsche Sprachbefehle -> Kommando. Gegenstück zu ios/EchoShotCore/Sources/EchoShotCore/CommandParser.swift.
 * Beide Fassungen werden gegen shared/command-cases.json geprüft: Änderungen immer an beiden vornehmen.
 */
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory();
  else root.EchoShotParser = factory();
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  var MIN_SECONDS = 1, MAX_SECONDS = 60;
  // So viele Wörter um das Foto-Wort herum gehören noch zum Befehl.
  var WORDS_BEFORE = 6, WORDS_AFTER = 9;

  var ONES = { ein: 1, zwei: 2, drei: 3, vier: 4, 'fünf': 5, fuenf: 5, sechs: 6, sieben: 7, acht: 8, neun: 9 };
  var TENS = { zwanzig: 20, 'dreißig': 30, dreissig: 30, vierzig: 40, 'fünfzig': 50, fuenfzig: 50, sechzig: 60, siebzig: 70, achtzig: 80, neunzig: 90 };
  var FIXED = {
    'null': 0, eins: 1, eine: 1, einer: 1, einem: 1, einen: 1, zwo: 2, zehn: 10, elf: 11, 'zwölf': 12, zwoelf: 12, dreizehn: 13, vierzehn: 14,
    'fünfzehn': 15, fuenfzehn: 15, sechzehn: 16, siebzehn: 17, achtzehn: 18, neunzehn: 19, hundert: 100
  };
  var STOP = ['stopp', 'stop', 'abbrechen', 'abbruch'];
  var PHOTO = ['foto', 'fotos', 'photo', 'photos', 'bild', 'bilder', 'aufnahme', 'aufnahmen', 'selfie', 'selfies'];
  var PHOTO_VERBS = ['fotografier', 'auslös', 'knips'];
  var ACTION_VERBS = ['mach', 'schieß', 'schiess', 'nimm'];
  var NOW = ['jetzt', 'sofort', 'bitte'];
  var SWITCH = ['wechseln', 'wechsel', 'wechsle', 'andere', 'umdrehen', 'umschalten'];

  function has(map, key) { return Object.prototype.hasOwnProperty.call(map, key); }
  function startsWithAny(word, prefixes) {
    return prefixes.some(function (p) { return word.indexOf(p) === 0; });
  }

  function number(word) {
    if (word === undefined) return null;
    if (/^[0-9]{1,4}$/.test(word)) return parseInt(word, 10);
    if (has(FIXED, word)) return FIXED[word];
    if (has(ONES, word)) return ONES[word];
    if (has(TENS, word)) return TENS[word];
    var at = word.indexOf('und');
    if (at > 0) {
      var one = word.slice(0, at), ten = word.slice(at + 3);
      if (has(ONES, one) && has(TENS, ten)) return ONES[one] + TENS[ten];
    }
    return null;
  }

  function unit(word) {
    if (word === 'sekunde' || word === 'sekunden' || word === 'sek' || word === 's') return 1;
    if (word === 'minute' || word === 'minuten' || word === 'min') return 60;
    return null;
  }

  function tokenize(text) {
    var words = String(text || '').normalize('NFC').toLowerCase().match(/[0-9]+[.,][0-9]+|[0-9]+|[a-zäöüß]+/g) || [];
    var out = [];
    words.forEach(function (w) {
      var m = w.match(/^(.+?)(sekunden|sekunde|minuten|minute)$/);
      if (m) out.push(m[1], m[2]); else out.push(w);
    });
    return out;
  }

  /* Dauer in words[from, to): { seconds } | { unclear: true } | null */
  function duration(words, from, to) {
    for (var i = from; i < to; i++) {
      var factor = unit(words[i]);
      if (factor !== null) {
        var previous = i > from ? words[i - 1] : undefined;
        if (previous !== undefined && previous.indexOf('halbe') === 0) return { seconds: Math.floor(factor / 2) };
        var n = number(previous);
        return n === null ? { unclear: true } : { seconds: n * factor };
      }
      // „Foto in zehn“ ohne Einheit, aber nur am Satzende
      if (words[i] === 'in' && i + 2 === words.length && number(words[i + 1]) !== null) {
        return { seconds: number(words[i + 1]) };
      }
    }
    return null;
  }

  function isPhoto(word) { return PHOTO.indexOf(word) >= 0 || startsWithAny(word, PHOTO_VERBS); }

  function parse(text) {
    var words = tokenize(text), photo = -1, stop = -1, camera = -1;
    words.forEach(function (w, i) {
      if (isPhoto(w)) photo = i;
      if (STOP.indexOf(w) >= 0) stop = i;
      if (w === 'kamera') camera = i;
    });
    // Es gilt der zuletzt gesprochene Befehl.
    if (stop > photo && stop > camera) return { type: 'stop' };
    if (camera > photo) {
      var near = words.slice(Math.max(0, camera - 2), camera + 3);
      return near.some(function (w) { return SWITCH.indexOf(w) >= 0; }) ? { type: 'switchCamera' } : null;
    }
    if (photo < 0) return null;

    var from = Math.max(0, photo - WORDS_BEFORE, stop + 1), to = Math.min(words.length, photo + 1 + WORDS_AFTER);
    var around = words.slice(from, to), before = words.slice(Math.max(from, photo - 3), photo);
    var negated = before.concat(words.slice(photo + 1, photo + 3)).some(function (w) {
      return w === 'nicht' || w.indexOf('kein') === 0;
    });
    if (negated) return { type: 'stop' };

    var d = duration(words, photo + 1, to) || duration(words, from, photo);
    if (d) {
      if (d.unclear) return { type: 'unclear' };
      if (d.seconds < MIN_SECONDS || d.seconds > MAX_SECONDS) return { type: 'outOfRange', seconds: d.seconds };
      return { type: 'shoot', seconds: d.seconds };
    }
    // Ohne Dauer nur auslösen, wenn es wirklich nach einer Aufforderung klingt.
    var isRequest = words.length <= 2 || startsWithAny(words[photo], PHOTO_VERBS) ||
      around.some(function (w) { return startsWithAny(w, ACTION_VERBS) || NOW.indexOf(w) >= 0; });
    return isRequest ? { type: 'shoot', seconds: 0 } : null;
  }

  return { parse: parse, MIN_SECONDS: MIN_SECONDS, MAX_SECONDS: MAX_SECONDS };
});
