import { test } from 'node:test';
import assert from 'node:assert/strict';
import { toTokens, toWords, head, withHead, headAt, withHeadAt, stripTerrain, withTerrain, coreBonus, coreEffect } from '../js/card-text.js';

test('card text: words in cards.json, tokens in the editor, and back', () => {
  const words = "[Range] Postroll Phase: Your Hero heals 3 HP and their Hero takes 3 DMG.";
  const tokens = '[RNG]Postroll Phase: Your Hero heals 3[HP] and their Hero takes 3[DMG].';
  assert.equal(toTokens(words), tokens);
  assert.equal(toWords(tokens), words);
  assert.equal(toTokens('the Hero with more HP gains +3000 Power.'), 'the Hero with more [HP] gains +3000[PWR].');
  assert.equal(toWords('the Hero with more [HP] gains +3000[PWR].'), 'the Hero with more HP gains +3000 Power.');
  assert.equal(toTokens('The Hero with the most Power gets +2 DMG.'), 'The Hero with the most [PWR] gets +2[DMG].');
  assert.equal(toWords('The Hero with the most [PWR] gets +2[DMG].'), 'The Hero with the most Power gets +2 DMG.');
  assert.equal(toTokens("[Range] Postroll Phase: an Opponent's Hero in Range takes 3 DMG."), "[RNG]Postroll Phase: an Opponent's Hero in [RNG] takes 3[DMG].");
  assert.equal(toWords("[RNG]Postroll Phase: an Opponent's Hero in [RNG] takes 3[DMG]."), "[Range] Postroll Phase: an Opponent's Hero in Range takes 3 DMG.");
  const intercept = "[Range] Postroll Phase: Swap your Hero with another friendly Hero that is in an Opponent's Hero's Range.";
  assert.equal(toTokens(intercept), "[RNG]Postroll Phase: Swap your Hero with another friendly Hero that is in an Opponent's Hero's [RNG].");
  assert.equal(toWords(toTokens(intercept)), intercept);
  assert.equal(toTokens('in Combat range of an enemy'), 'in Combat range of an enemy');
  for (const [words, tokens] of [['You must discharge 1 Energy if', 'You must discharge 1[EN] if'],
    ['cost 2 more Energy this turn', 'cost 2 more [EN] this turn'], ['for every charged Energy their', 'for every charged [EN] their']]) {
    assert.equal(toTokens(words), tokens);
    assert.equal(toWords(tokens), words);
  }
  assert.equal(toTokens("Knockback an Opponent's Hero 3 spaces"), "Knockback an Opponent's Hero 3 spaces");
  // Power is an icon without a number too (2026-11-20, DQ1-035 Kaclang).
  assert.equal(toTokens('Set their Power to 0 this turn.'), 'Set their [PWR] to 0 this turn.');
  assert.equal(toWords('Set their [PWR] to 0 this turn.'), 'Set their Power to 0 this turn.');
  assert.equal(toWords('**Battle Phase:** gain +1[KB]'), 'Battle Phase: gain +1 Knockback');
});

test('card text: phase, once per turn and range as toggles', () => {
  assert.deepEqual(head('[RNG]Postroll Phase Once Per Turn: Luffy may activate a Core.'), { range: true, phase: 'Postroll', once: true, rest: 'Luffy may activate a Core.' });
  assert.deepEqual(head('Each Hero gains +1[DMG].'), { range: false, phase: null, once: false, rest: 'Each Hero gains +1[DMG].' });
  assert.equal(withHead('Postroll Phase: Hit.', { range: true, phase: 'Battle', once: false }), '[RNG]Battle Phase: Hit.');
  assert.equal(withHead('[RNG]Battle Phase: Hit.', { range: false, phase: null, once: false }), 'Hit.');
});

test('card text: Stage terrain line and Core bonus', () => {
  assert.equal(stripTerrain('When this Stage is revealed, gain.\nTerrain: Ice'), 'When this Stage is revealed, gain.');
  assert.equal(withTerrain('When this Stage is revealed, gain.', 'Mud'), 'When this Stage is revealed, gain.\nTerrain: Mud');
  assert.deepEqual(coreBonus('+2000[PWR]'), { pwr: 2000 });
  assert.deepEqual(coreBonus('-1[KB]'), { kb: -1 });
  assert.equal(coreEffect({ pwr: -2000 }), '-2000[PWR]');
  assert.deepEqual(coreBonus('Lv2[DMG] x2000[PWR]'), {}, 'a number glued to a word is not a bonus');
});

test('card text: several effects, the toggles work on the effect under the caret', () => {
  const t = 'Roll Phase: Roll again.\n[RNG]Postroll Phase Once Per Turn: Heal 2[HP].\n- or this';
  assert.equal(headAt(t, 3).phase, 'Roll');
  const at = headAt(t, t.length);
  assert.deepEqual([at.phase, at.once, at.range], ['Postroll', true, true], 'a bullet belongs to the effect above it');
  assert.equal(withHeadAt(t, 3, { phase: 'Battle' }).text.split('\n')[0], 'Battle Phase: Roll again.');
  assert.equal(toWords('Roll Phase: x.\n[RNG]Battle Phase: y'), 'Roll Phase: x.\n[Range] Battle Phase: y');
  assert.equal(toTokens('Roll Phase: x.\n[Range] Battle Phase: y'), 'Roll Phase: x.\n[RNG]Battle Phase: y');
});

test('card text: a stat token with no number before it survives Save and opening the card again (2026-11-30)', () => {
  for (const t of ['Your Hero takes no [DMG] in this Battle.', 'Set their [HP] to 1.', 'Their [PWR] is 0.', 'Heroes in [RNG] heal.',
    'Spend all your [EN].', 'Their [KB] is doubled.', 'Heals 3[HP], +2000[PWR], 2[DMG], +1[KB], 1[EN].', 'The Hero with more [HP] and the most [KB].']) {
    assert.equal(toTokens(toWords(t)), t, t);
  }
  // Stats are words in the database, as the game reads them.
  assert.equal(toWords('takes no [DMG]'), 'takes no DMG');
  assert.equal(toWords('Their [KB] is doubled.'), 'Their Knockback is doubled.');
  assert.equal(toWords('+1[KB] and more [KB]'), '+1 Knockback and more Knockback');
  assert.equal(toTokens('Knockback each Hero 2 spaces.'), 'Knockback each Hero 2 spaces.');
  assert.equal(toTokens('Knockback an Enemy in Range 3 spaces.'), 'Knockback an Enemy in [RNG] 3 spaces.');
  assert.equal(toTokens('Knockback Enemies in Range 3 spaces.'), 'Knockback Enemies in [RNG] 3 spaces.');
  // A token that is already joined to its number is not wrapped again.
  assert.equal(toTokens('2 DMG and no DMG'), '2[DMG] and no [DMG]');
});

test('card text: Knockback is a token wherever it is the stat, and a word only as the verb (Marko 2026-12-05)', () => {
  for (const [words, tokens] of [
    ['Abbacchio has their DMG, Power, Range and Knockback.', 'Abbacchio has their [DMG], [PWR], [RNG] and [KB].'],
    ['Your Hero is immune to Knockback this turn.', 'Your Hero is immune to [KB] this turn.'],
    ['The Knockback they take this Battle is doubled.', 'The [KB] they take this Battle is doubled.'],
    ['Knockback from a Battle on this Stage is increased by 1.', '[KB] from a Battle on this Stage is increased by 1.'],
    ['Trish deals her DMG and doubles her Knockback.', 'Trish deals her [DMG] and doubles her [KB].']]) {
    assert.equal(toTokens(words), tokens);
    assert.equal(toWords(tokens), words);
  }
  // The verb names its target next, and stays the word.
  for (const verb of ["Knockback an Opponent's Hero in [RNG] 3 spaces.", 'Knockback each Hero on it 5 spaces.', 'Knockback that Hero 1 space.',
    'you may Knockback them 2 spaces.', "Knockback Opponent's Heroes in [RNG] 1 space."]) {
    assert.equal(toTokens(toWords(verb)), verb, verb);
  }
  // A token typed where the word would read as the verb is kept, so it survives Save and opening the card again.
  assert.equal(toWords('Double their [KB] that turn.'), 'Double their [KB] that turn.');
  assert.equal(toTokens('Double their [KB] that turn.'), 'Double their [KB] that turn.');
});
