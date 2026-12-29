import { expect, it } from 'vitest';

import { category } from '../test/rows';
import { categorySchema } from './category';

const isTaken = (change: object) =>
  categorySchema.safeParse({ ...category, ...change }).success;

it.each(Object.keys(category))('refuses a row without %s', (field) => {
  expect(isTaken({ [field]: undefined })).toBe(false);
});

it.each([
  ['a name of 30 characters', { name: 'a'.repeat(30) }, true],
  ['a name of 31 characters', { name: 'a'.repeat(31) }, false],
  ['an empty name', { name: '' }, false],
  ['a name with a NUL', { name: '\0' }, false],
  ['no icon', { icon: '' }, false],
  ['the lowest color', { color: 0 }, true],
  ['the highest color', { color: 0xffffffff }, true],
  ['a color below 0', { color: -1 }, false],
  ['a color above ARGB', { color: 0x100000000 }, false],
])('takes %s: %s', (_label, change, isAccepted) => {
  expect(isTaken(change)).toBe(isAccepted);
});
