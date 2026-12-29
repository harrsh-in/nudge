import type { ProductId } from '../../contracts/purchase';

import { randomUUID } from 'node:crypto';

import { eq } from 'drizzle-orm';
import { migrate } from 'drizzle-orm/pglite/migrator';
import { afterAll, beforeAll, describe, expect, it, vi } from 'vitest';

import { purchases as purchasesTable } from '../../db/schemas';
import { buildTestApp } from '../../test/build-test-app';
import {
  createFakeGoogle,
  lifetime,
  subscription,
  testCredentials,
} from '../../test/fake-google';
import { createLogIn } from '../../test/log-in';
import { createTestDatabase } from '../../test/test-database';
import { createPlayApi } from './play-api';
import { revokeVoided, stopDoubleRenewals } from './purchases.service';

vi.mock(
  'google-auth-library',
  async () => (await import('../../test/fake-google')).googleAuthLibrary,
);

describe('purchases', () => {
  const { client, database } = createTestDatabase();
  const play = createPlayApi(testCredentials);
  const { app, auth, emails } = buildTestApp(database, undefined, play);
  const logIn = createLogIn(auth, database, emails);
  const google = createFakeGoogle();
  const { acknowledged, purchases: googleAnswers } = google;

  const headers = (token: string) => ({ authorization: `Bearer ${token}` });
  const report = async (
    token: string,
    purchaseToken: string,
    productId: ProductId = 'pro',
  ) =>
    app.inject({
      method: 'POST',
      url: '/purchases',
      payload: { productId, purchaseToken },
      headers: headers(token),
    });
  const entitlement = async (token: string) =>
    (
      await app.inject({
        url: '/purchases/entitlement',
        headers: headers(token),
      })
    ).json<{ entitlement: object | null }>().entitlement;
  const syncStatus = async (token: string) =>
    (await app.inject({ url: '/sync/pull?after=0', headers: headers(token) }))
      .statusCode;

  const erase = async (token: string, password = 'First-password-1') =>
    (
      await app.inject({
        method: 'POST',
        url: '/api/auth/delete-user',
        payload: { password },
        headers: headers(token),
      })
    ).statusCode;
  const buy = async (token: string, answer: object, productId?: ProductId) => {
    const purchaseToken = randomUUID();
    googleAnswers.set(purchaseToken, answer);
    await report(token, purchaseToken, productId);
    return purchaseToken;
  };

  beforeAll(async () => {
    await migrate(database, { migrationsFolder: 'drizzle' });
    vi.stubGlobal('fetch', google.fetch);
  });
  afterAll(async () => {
    vi.unstubAllGlobals();
    await app.close();
    await client.close();
  });

  it.each([
    ['POST', '/purchases'],
    ['GET', '/purchases/entitlement'],
  ] as const)('refuses %s %s without a session', async (method, url) => {
    expect((await app.inject({ method, url })).statusCode).toBe(401);
  });

  it.each([
    ['ACTIVE', 30, 200],
    ['IN_GRACE_PERIOD', 30, 200],
    ['CANCELED', 30, 200],
    ['CANCELED', -0.5, 403],
    // A renewal can come late.
    ['ACTIVE', -0.5, 200],
    ['EXPIRED', -2, 403],
    ['ON_HOLD', -1, 403],
    ['PAUSED', 30, 403],
    ['PENDING', 30, 403],
  ])(
    'gives %s with %s days left the sync status %i',
    async (state, days, status) => {
      const { token } = await logIn();
      const purchaseToken = randomUUID();
      googleAnswers.set(purchaseToken, subscription(state, { days }));

      expect((await report(token, purchaseToken)).statusCode).toBe(200);

      expect(await syncStatus(token)).toBe(status);
      expect(
        acknowledged.includes(
          `/purchases/subscriptions/pro/tokens/${purchaseToken}:acknowledge`,
        ),
      ).toBe(status === 200);
    },
  );

  it('gives a lifetime purchase once it is paid, and never after a refund', async () => {
    const { token } = await logIn();
    const purchaseToken = randomUUID();
    const send = async (state: string) => {
      googleAnswers.set(purchaseToken, lifetime(state));
      await report(token, purchaseToken, 'pro_lifetime');
      return entitlement(token);
    };

    expect(await send('PENDING')).toMatchObject({ status: 'pending' });
    expect(await syncStatus(token)).toBe(403);
    expect(await send('PURCHASED')).toEqual({
      plan: 'lifetime',
      status: 'active',
      paidUntil: null,
      isRenewing: false,
    });
    expect(await syncStatus(token)).toBe(200);
    expect(acknowledged).toContain(
      `/purchases/products/pro_lifetime/tokens/${purchaseToken}:acknowledge`,
    );
    expect(await send('CANCELLED')).toMatchObject({ status: 'revoked' });
    expect(await send('PURCHASED')).toMatchObject({ status: 'revoked' });
  });

  it('refuses a token Google does not know', async () => {
    const { token } = await logIn();
    const response = await report(token, randomUUID());
    expect(response.statusCode).toBe(400);
    expect(response.json()).toMatchObject({ code: 'PURCHASE_NOT_FOUND' });
  });

  it('gives a purchase to one account only', async () => {
    const owner = await logIn();
    const stranger = await logIn();
    const [used, bought, orphan] = [randomUUID(), randomUUID(), randomUUID()];
    googleAnswers.set(used, subscription('ACTIVE'));
    googleAnswers.set(
      bought,
      subscription('ACTIVE', { accountId: owner.userId }),
    );
    // Bought by an account that is deleted by now.
    googleAnswers.set(
      orphan,
      subscription('ACTIVE', { accountId: randomUUID() }),
    );
    await report(owner.token, used);

    for (const response of await Promise.all(
      [used, bought].map(async (purchaseToken) =>
        report(stranger.token, purchaseToken),
      ),
    )) {
      expect(response.statusCode).toBe(409);
      expect(response.json()).toMatchObject({ code: 'PURCHASE_TAKEN' });
    }
    expect((await report(stranger.token, orphan)).statusCode).toBe(200);
  });

  it('saves a new purchase only with the replaced one gone', async () => {
    const { token } = await logIn();
    const [old, next] = [randomUUID(), randomUUID()];
    googleAnswers.set(old, subscription('ACTIVE', { days: 300 }));
    googleAnswers.set(next, subscription('ACTIVE', { replacedToken: old }));
    await report(token, old);
    // The database refuses the delete of the old one.
    await client.exec(
      `create function refuse() returns trigger language plpgsql as 'begin raise exception ''no''; end';
       create trigger refuse before delete on purchases for each row execute function refuse();`,
    );

    expect((await report(token, next)).statusCode).toBe(500);
    await client.exec('drop function refuse cascade');
    expect(
      await database
        .select()
        .from(purchasesTable)
        .where(eq(purchasesTable.purchaseToken, next)),
    ).toEqual([]);
  });

  it('drops the token that a paid new one replaces', async () => {
    const { token } = await logIn();
    const [old, next] = [randomUUID(), randomUUID()];
    googleAnswers.set(old, subscription('ACTIVE', { days: 300 }));
    googleAnswers.set(next, subscription('ACTIVE', { replacedToken: old }));
    await report(token, old);
    await report(token, next);
    // The new one ends, and the old one with its later end is gone.
    googleAnswers.set(next, subscription('ON_HOLD'));
    await report(token, next);

    expect(await entitlement(token)).toMatchObject({ status: 'on_hold' });
  });

  it('asks Google again once the paid time has passed', async () => {
    const withPastPurchase = async () => {
      const user = { ...(await logIn()), purchaseToken: randomUUID() };
      googleAnswers.set(
        user.purchaseToken,
        subscription('ACTIVE', { days: -3 }),
      );
      await report(user.token, user.purchaseToken);
      return user;
    };
    const renewed = await withPastPurchase();
    const forgotten = await withPastPurchase();

    googleAnswers.set(renewed.purchaseToken, subscription('ACTIVE'));
    googleAnswers.delete(forgotten.purchaseToken);

    expect(await syncStatus(renewed.token)).toBe(200);
    expect(await entitlement(forgotten.token)).toMatchObject({
      status: 'expired',
    });
  });

  it('stops what still renews before an account is deleted', async () => {
    const { token } = await logIn();
    // First, as a lifetime purchase stops what renews.
    await buy(token, lifetime('PURCHASED'), 'pro_lifetime');
    const renewing = await buy(token, subscription('ACTIVE'));
    await buy(token, subscription('CANCELED'));

    expect(await erase(token)).toBe(200);

    expect(google.canceled).toEqual([
      [renewing, 'DEVELOPER_REQUESTED_STOP_PAYMENTS'],
    ]);
  });

  it('keeps the account with a wrong password, or while Google Play is down', async () => {
    const { token } = await logIn();
    await buy(token, subscription('ACTIVE'));
    const stopped = google.canceled.length;

    expect(await erase(token, 'Wrong-password-1')).toBe(400);
    google.down.add('play');
    expect(await erase(token)).toBe(500);
    google.down.clear();

    expect(google.canceled).toHaveLength(stopped);
    expect(await entitlement(token)).toMatchObject({ plan: 'yearly' });
  });

  it('stops the renewal once lifetime is bought', async () => {
    const { token } = await logIn();
    const renewing = await buy(token, subscription('ACTIVE'));
    const stopped = google.canceled.length;

    await buy(token, lifetime('PURCHASED'), 'pro_lifetime');

    expect(google.canceled.slice(stopped)).toEqual([
      [renewing, 'USER_REQUESTED_STOP_RENEWALS'],
    ]);
    expect(await entitlement(token)).toMatchObject({
      plan: 'lifetime',
      isRenewing: false,
    });
  });

  it('stops it in the hourly check when Google could not at the purchase', async () => {
    const { token } = await logIn();
    const renewing = await buy(token, subscription('ACTIVE'));
    const stopped = google.canceled.length;
    google.down.add('cancel');
    await buy(token, lifetime('PURCHASED'), 'pro_lifetime');
    google.down.clear();
    expect(await entitlement(token)).toMatchObject({ isRenewing: true });

    await stopDoubleRenewals({ database, play });

    expect(google.canceled.slice(stopped)).toEqual([
      [renewing, 'USER_REQUESTED_STOP_RENEWALS'],
    ]);
    expect(await entitlement(token)).toMatchObject({
      plan: 'lifetime',
      isRenewing: false,
    });
  });

  it('keeps nothing of a payment that was cancelled before it was made', async () => {
    const { token } = await logIn();
    const purchaseToken = randomUUID();
    const send = async (answer: object) => {
      googleAnswers.set(purchaseToken, answer);
      await report(token, purchaseToken, 'pro_lifetime');
    };

    await send(lifetime('PENDING'));
    await send(lifetime('CANCELLED', '', false));

    expect(await entitlement(token)).toBeNull();
  });

  // For a refund whose notification was lost.
  it('revokes each refunded purchase, from every page of the list', async () => {
    const buyers = await Promise.all([logIn(), logIn()]);
    google.voided.push(
      ...(await Promise.all(
        buyers.map(async ({ token }, index) =>
          index === 0
            ? buy(token, lifetime('PURCHASED'), 'pro_lifetime')
            : buy(token, subscription('ACTIVE')),
        ),
      )),
    );

    await revokeVoided(database, play);

    expect(
      await Promise.all(buyers.map(async ({ token }) => entitlement(token))),
    ).toMatchObject([{ status: 'revoked' }, { status: 'revoked' }]);
  });

  it('gives Pro to a granted account', async () => {
    const { token } = await logIn({ proGrantedAt: new Date() });
    expect(await entitlement(token)).toMatchObject({ plan: 'lifetime' });
    expect(await syncStatus(token)).toBe(200);
  });

  it('cannot check a purchase without the Google account', async () => {
    const offline = buildTestApp(database);
    const { token } = await createLogIn(
      offline.auth,
      database,
      offline.emails,
    )({ email: 'offline@example.com' });

    const response = await offline.app.inject({
      method: 'POST',
      url: '/purchases',
      payload: { productId: 'pro', purchaseToken: 'token' },
      headers: headers(token),
    });

    expect(response.statusCode).toBe(500);
    await offline.app.close();
  });
});
