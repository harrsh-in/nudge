import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

import { entitlementOf, hasAccess } from './entitlement';

const now = Date.UTC(2026, 11, 22, 12);
const hour = 60 * 60 * 1000;

// Paid until [hours] from now.
const purchase = (
  hours: number,
  change: Partial<Parameters<typeof hasAccess>[0]> = {},
): Parameters<typeof hasAccess>[0] => ({
  plan: 'monthly',
  status: 'active',
  paidUntil: new Date(now + hours * hour),
  isRenewing: false,
  ...change,
});

const lifetime = purchase(0, { plan: 'lifetime', paidUntil: null });

beforeEach(() => vi.useFakeTimers({ now }));
afterEach(() => vi.useRealTimers());

describe('hasAccess', () => {
  it.each([
    ['active', true],
    ['grace', true],
    ['canceled', true],
    ['expired', true],
    ['pending', false],
    ['on_hold', false],
    ['paused', false],
    ['revoked', false],
  ] as const)('%s gives access while paid: %s', (status, isPaid) => {
    expect(hasAccess(purchase(1, { status }))).toBe(isPaid);
    expect(hasAccess({ ...lifetime, status })).toBe(isPaid);
  });

  it('ends an ended plan at its time', () => {
    expect(hasAccess(purchase(0.001))).toBe(true);
    expect(hasAccess(purchase(0))).toBe(false);
  });

  it('keeps a renewing plan 24 hours more', () => {
    const renewing = (hours: number) => purchase(hours, { isRenewing: true });
    expect(hasAccess(renewing(-23.999))).toBe(true);
    expect(hasAccess(renewing(-24))).toBe(false);
  });

  it('gives no access to a plan with no end', () => {
    expect(hasAccess(purchase(0, { paidUntil: null }))).toBe(false);
  });
});

describe('entitlementOf', () => {
  it('is nothing with no purchase', () => {
    expect(entitlementOf(false, [])).toBeNull();
  });

  it('is lifetime for a grant, with or without a purchase', () => {
    const granted = { plan: 'lifetime', status: 'active', paidUntil: null };
    expect(entitlementOf(true, [])).toEqual({ ...granted, isRenewing: false });
    expect(entitlementOf(true, [purchase(1, { isRenewing: true })])).toEqual({
      ...granted,
      isRenewing: true,
    });
  });

  it('takes the one with access, then a pending one, then the last ended', () => {
    const ended = purchase(-48, { status: 'expired' });
    const pending = purchase(-72, { status: 'pending', plan: 'yearly' });
    const paid = purchase(1);
    expect(entitlementOf(false, [ended, pending, paid])?.paidUntil).toEqual(
      paid.paidUntil,
    );
    expect(entitlementOf(false, [ended, pending])?.status).toBe('pending');
    expect(
      entitlementOf(false, [purchase(-96, { status: 'expired' }), ended])
        ?.paidUntil,
    ).toEqual(ended.paidUntil);
  });

  it('takes the one that lasts longest of those with access', () => {
    expect(
      entitlementOf(false, [purchase(100), lifetime, purchase(9000)])?.plan,
    ).toBe('lifetime');
    expect(
      entitlementOf(false, [purchase(1), purchase(9000)])?.paidUntil,
    ).toEqual(purchase(9000).paidUntil);
  });

  it('keeps Pro with the other payment after a refund of one', () => {
    expect(
      entitlementOf(false, [{ ...lifetime, status: 'revoked' }, purchase(1)]),
    ).toMatchObject({ plan: 'monthly', status: 'active' });
  });

  it.each([
    ['active', true],
    ['on_hold', true],
    ['expired', false],
    ['revoked', false],
  ] as const)(
    'says that a %s subscription beside lifetime can charge again: %s',
    (status, canCharge) => {
      const subscription = purchase(1, { status, isRenewing: true });
      expect(entitlementOf(false, [lifetime, subscription])?.isRenewing).toBe(
        canCharge,
      );
    },
  );
});
