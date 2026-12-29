import { expect, it } from 'vitest';

import { isLongerThan, textUpTo } from './limits';

it.each([
  ['', 0, false],
  ['abc', 3, false],
  ['abcd', 3, true],
  // What the user sees as one character counts once.
  ['👨‍👩‍👧👨‍👩‍👧👨‍👩‍👧', 3, false],
  ['é́é́é́', 3, false],
  ['🇮🇳🇮🇳🇮🇳🇮🇳', 3, true],
])('"%s" is longer than %s: %s', (text, maxLength, isLonger) => {
  expect(isLongerThan(text, maxLength)).toBe(isLonger);
});

it('stops counting at the limit, so a huge text costs little', () => {
  expect(isLongerThan('a'.repeat(4_000_000), 50)).toBe(true);
});

it('refuses a NUL, which Postgres cannot store', () => {
  expect(textUpTo(10).safeParse('a\0b').success).toBe(false);
  expect(textUpTo(10).safeParse('ab').success).toBe(true);
});
