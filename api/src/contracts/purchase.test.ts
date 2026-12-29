import { expect, it } from 'vitest';

import { purchaseSchema } from './purchase';

const report = { productId: 'pro', purchaseToken: 'token' };

it.each([
  ['the subscription', {}, true],
  ['the lifetime product', { productId: 'pro_lifetime' }, true],
  ['another product', { productId: 'gold' }, false],
  ['no product', { productId: undefined }, false],
  ['an empty token', { purchaseToken: '' }, false],
  ['no token', { purchaseToken: undefined }, false],
  ['a token of 2000 characters', { purchaseToken: 'a'.repeat(2000) }, true],
  ['a longer token', { purchaseToken: 'a'.repeat(2001) }, false],
  ['a token with a NUL', { purchaseToken: '\0' }, false],
])('takes %s: %s', (_label, change, isAccepted) => {
  expect(purchaseSchema.safeParse({ ...report, ...change }).success).toBe(
    isAccepted,
  );
});
