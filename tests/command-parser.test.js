'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { parse } = require('../web/command-parser.js');
const cases = require('../shared/command-cases.json');

for (const { text, expected } of cases) {
  test(`„${text}“`, () => assert.deepEqual(parse(text), expected));
}

test('alle Zahlwörter von 1 bis 60 werden verstanden', () => {
  const ones = ['', 'ein', 'zwei', 'drei', 'vier', 'fünf', 'sechs', 'sieben', 'acht', 'neun'];
  const teens = ['zehn', 'elf', 'zwölf', 'dreizehn', 'vierzehn', 'fünfzehn', 'sechzehn', 'siebzehn', 'achtzehn', 'neunzehn'];
  const tens = ['', '', 'zwanzig', 'dreißig', 'vierzig', 'fünfzig', 'sechzig'];
  for (let n = 1; n <= 60; n++) {
    const word = n === 1 ? 'einer' : n < 10 ? ones[n] : n < 20 ? teens[n - 10]
      : (n % 10 ? ones[n % 10] + 'und' : '') + tens[Math.floor(n / 10)];
    assert.deepEqual(parse(`Foto in ${word} Sekunden`), { type: 'shoot', seconds: n }, word);
  }
});
