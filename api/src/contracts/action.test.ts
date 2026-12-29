import { describe, expect, it } from 'vitest';

import { action } from '../test/rows';
import { actionSchema } from './action';

const isTaken = (change: object) =>
  actionSchema.safeParse({ ...action, ...change }).success;

describe('actionSchema', () => {
  it('accepts what the app stores', () => {
    const ending = { ...action, endDate: action.startDate };
    expect(actionSchema.parse(ending)).toEqual({
      ...ending,
      updatedAt: new Date(action.updatedAt),
    });
  });

  it.each(Object.keys(action))('refuses a row without %s', (field) => {
    expect(isTaken({ [field]: undefined })).toBe(false);
  });

  it.each([
    ['the last day as the end', { endDate: '2030-01-01' }],
    ['no reminder and no time', { reminder: 'none', scheduledTime: null }],
    ['a time without a reminder', { reminder: 'none' }],
    ['midnight', { scheduledTime: '00:00' }],
    ['the last minute', { scheduledTime: '23:59' }],
    ['no repeat rule', { recurrenceRule: null }],
    ['a yes or no item', { target: null, unit: null }],
    ['a title of 50 characters', { title: 'a'.repeat(50) }],
    ['a title of 50 emoji', { title: '👨‍👩‍👧'.repeat(50) }],
    ['a unit of 20 characters', { unit: 'a'.repeat(20) }],
    ['the highest target', { target: 10_000_000 }],
    ['the highest priority', { priority: 1 }],
  ])('accepts %s', (_label, change) => {
    expect(isTaken(change)).toBe(true);
  });

  it.each([
    ['an end before the start', { endDate: '2026-12-23' }],
    ['a reminder without a time', { scheduledTime: null }],
    [
      'an alarm without a time',
      { reminder: 'notification', scheduledTime: null },
    ],
    ['a time with seconds', { scheduledTime: '09:05:00' }],
    ['a time that does not exist', { scheduledTime: '24:00' }],
    ['a target without a unit', { unit: null }],
    ['a unit without a target', { target: null }],
    ['an empty unit', { unit: '' }],
    ['a target of 0', { target: 0 }],
    ['a target below 0', { target: -1 }],
    ['a target over 1 crore', { target: 10_000_000.01 }],
    ['priority 0', { priority: 0 }],
    ['priority 5', { priority: 5 }],
    ['half a priority', { priority: 1.5 }],
    ['an empty title', { title: '' }],
    ['a title over 50 characters', { title: 'a'.repeat(51) }],
    ['a title with a NUL', { title: 'a\0' }],
    ['a unit over 20 characters', { unit: 'a'.repeat(21) }],
    ['an unknown kind', { kind: 'task' }],
    ['an unknown reminder', { reminder: 'sms' }],
    ['an unknown repeat type', { recurrenceRule: { type: 'hourly' } }],
    ['an unknown period', { recurrenceRule: { type: 'times', period: 'day' } }],
    ['a count of 0', { recurrenceRule: { type: 'times', count: 0 } }],
    [
      'days that are no numbers',
      { recurrenceRule: { type: 'weekdays', days: ['1'] } },
    ],
    ['an id that is no UUID', { actionId: '1' }],
    ['a priority as text', { priority: '4' }],
  ])('refuses %s', (_label, change) => {
    expect(isTaken(change)).toBe(false);
  });
});
