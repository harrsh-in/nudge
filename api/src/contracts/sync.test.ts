import { describe, expect, it } from 'vitest';

import { pullSchema, pushSchema } from './sync';

const empty = {
  categories: [],
  actions: [],
  actionEntries: [],
  activities: [],
};

const emptyRows = (count: number) => Array.from({ length: count }, () => ({}));

describe('pushSchema', () => {
  it.each([
    [500, true],
    [501, false],
  ])('takes %s rows over all tables: %s', (count, isAccepted) => {
    const batch = {
      categories: emptyRows(100),
      actions: emptyRows(100),
      actionEntries: emptyRows(100),
      activities: emptyRows(count - 300),
    };
    expect(pushSchema.safeParse(batch).success).toBe(isAccepted);
  });

  it.each(Object.keys(empty))('needs the list of %s', (table) => {
    expect(pushSchema.safeParse({ ...empty, [table]: undefined }).success).toBe(
      false,
    );
  });
});

describe('pullSchema', () => {
  it('reads the number of a push and a day', () => {
    expect(pullSchema.parse({ after: '12', before: '2026-12-24' })).toEqual({
      after: 12,
      before: '2026-12-24',
    });
    expect(pullSchema.parse({ after: '0' })).toEqual({ after: 0 });
  });

  it.each([
    {},
    { after: '' },
    { after: '-1' },
    { after: '1.5' },
    { after: 'all' },
    { after: '9'.repeat(30) },
    { after: '0', before: '2026-02-30' },
  ])('refuses %o', (query) => {
    expect(pullSchema.safeParse(query).success).toBe(false);
  });
});
