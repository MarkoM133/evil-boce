import { test } from 'node:test';
import assert from 'node:assert/strict';
import { seriesIcon } from '../js/series-icons.js';

test('a series is found however its name is written, and a new one has no icon', () => {
  assert.match(seriesIcon('Dragon Quest'), /^<svg /);
  assert.equal(seriesIcon('dragon-quest '), seriesIcon('Dragon Quest'));
  assert.notEqual(seriesIcon('JoJo'), seriesIcon('One Piece'));
  for (const name of ['Somewhere Else', '', null, 'constructor']) assert.equal(seriesIcon(name), null);
  assert.doesNotMatch(seriesIcon('JoJo') + seriesIcon('One Piece') + seriesIcon('Dragon Quest'), /NaN|undefined/);
});
