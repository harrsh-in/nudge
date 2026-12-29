import { describe, expect, it } from 'vitest';

import { dayEntry } from '../test/rows';
import { entrySchema } from './entry';

const largest = {
  ...dayEntry,
  // One visible character each, as the app counts them, but 7 code units.
  note: '👩‍💻'.repeat(200),
  amount: 10_000_000,
  target: 10_000_000,
};

const isTaken = (change: object) =>
  entrySchema.safeParse({ ...largest, ...change }).success;

describe('entrySchema', () => {
  it('accepts the largest values of the app', () => {
    expect(entrySchema.parse(largest)).toEqual({
      ...largest,
      updatedAt: new Date(largest.updatedAt),
    });
  });

  it.each(Object.keys(dayEntry))('refuses a row without %s', (field) => {
    expect(isTaken({ [field]: undefined })).toBe(false);
  });

  it.each([
    ['no note and no number', { note: null, amount: null, target: null }],
    ['a number of 0', { amount: 0 }],
    ['a reset row', { status: 'pending', deletedAt: largest.updatedAt }],
  ])('accepts %s', (_label, change) => {
    expect(isTaken(change)).toBe(true);
  });

  it.each([
    ['a note over 200 characters', { note: 'a'.repeat(201) }],
    ['a note with a NUL', { note: '\0' }],
    ['a number below 0', { amount: -1 }],
    ['a number over 1 crore', { amount: 10_000_000.01 }],
    ['a target of 0', { target: 0 }],
    ['a target over 1 crore', { target: 10_000_000.01 }],
    ['a number without a target', { target: null }],
    ['a target without a number', { amount: null }],
    ['a day that is only upcoming', { status: 'upcoming' }],
  ])('refuses %s', (_label, change) => {
    expect(isTaken(change)).toBe(false);
  });
});
