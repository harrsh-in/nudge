import { expect, it } from 'vitest';

import { dateSchema, momentSchema } from './dates';

it.each([
  ['2026-12-31', true],
  ['2028-02-29', true],
  ['0001-01-01', true],
  ['2027-02-29', false],
  ['2026-04-31', false],
  ['2026-13-01', false],
  // Postgres has no year 0.
  ['0000-01-01', false],
  ['2026-1-1', false],
  ['2026-12-31T00:00:00Z', false],
  ['', false],
])('takes the date "%s": %s', (date, isAccepted) => {
  expect(dateSchema.safeParse(date).success).toBe(isAccepted);
});

it.each([
  ['2026-12-24T10:00:00.123Z', true],
  ['1970-01-01T00:00:00.000Z', true],
  ['2026-12-24T10:00:00', false],
  ['0000-01-01T00:00:00.000Z', false],
  ['2026-12-24', false],
  ['1700000000000', false],
])('takes the moment "%s": %s', (moment, isAccepted) => {
  expect(momentSchema.safeParse(moment).success).toBe(isAccepted);
});

it('reads a moment to the millisecond', () => {
  expect(momentSchema.parse('2026-12-24T10:00:00.123Z').getTime()).toBe(
    Date.UTC(2026, 11, 24, 10, 0, 0, 123),
  );
});
