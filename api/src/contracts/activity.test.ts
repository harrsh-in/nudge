import { expect, it } from 'vitest';

import { activity } from '../test/rows';
import { activitySchema } from './activity';

const isTaken = (change: object) =>
  activitySchema.safeParse({ ...activity, ...change }).success;

it.each(Object.keys(activity))('refuses a row without %s', (field) => {
  expect(isTaken({ [field]: undefined })).toBe(false);
});

it.each([
  ['the number 0', { amount: 0 }, true],
  ['the number 1 crore', { amount: 10_000_000 }, true],
  ['a number over 1 crore', { amount: 10_000_000.01 }, false],
  ['a number below 0', { amount: -1 }, false],
  ['the status upcoming', { status: 'upcoming' }, false],
])('takes %s: %s', (_label, change, isAccepted) => {
  expect(isTaken(change)).toBe(isAccepted);
});
