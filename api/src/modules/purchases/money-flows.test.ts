import type { ProductId } from '../../contracts/purchase';

import { randomUUID } from 'node:crypto';

import { eq } from 'drizzle-orm';
import { migrate } from 'drizzle-orm/pglite/migrator';
import {
  afterAll,
  afterEach,
  beforeAll,
  describe,
  expect,
  it,
  vi,
} from 'vitest';

import { users } from '../../db/schemas';
import { buildTestApp } from '../../test/build-test-app';
import {
  createFakeGoogle,
  lifetime,
  subscription,
  testCredentials,
} from '../../test/fake-google';
import { createLogIn } from '../../test/log-in';
import { createPurchaseClient } from '../../test/purchase-client';
import { createTestDatabase } from '../../test/test-database';
import { testLogger } from '../../test/test-logger';
import { eraseAccount } from '../auth/erase-account';
import { createNotificationReader } from './notifications';
import { createPlayApi } from './play-api';
import { revokeVoided, stopRenewals } from './purchases.service';

vi.mock(
  'google-auth-library',
  async () => (await import('../../test/fake-google')).googleAuthLibrary,
);

// The types of a notification of Google Play.
const recovered = 1;
const renewed = 2;
const canceled = 3;
const bought = 4;
const onHold = 5;
const revoked = 12;

// Each case goes the way of the real one: the app reports over HTTP or Google sends a notification, and what the user gets is read back from the routes the app uses. No money is lost by the user, and nothing is used unpaid.
describe('money', () => {
  const { client, database } = createTestDatabase();
  const play = createPlayApi(testCredentials);
  const { app, auth, emails } = buildTestApp(database, undefined, play);
  const logIn = createLogIn(auth, database, emails);
  const google = createFakeGoogle();
  const readNotifications = createNotificationReader({
    database,
    play,
    credentials: testCredentials,
    subscription: 'projects/nudge/subscriptions/play',
    logger: testLogger,
  });

  type User = Awaited<ReturnType<typeof logIn>>;

  const purchaseClient = createPurchaseClient(app);
  const report = async (
    { token }: User,
    purchaseToken: string,
    productId?: ProductId,
  ) => purchaseClient.report(token, purchaseToken, productId);
  const entitlement = async ({ token }: User) =>
    purchaseClient.entitlement(token);
  // Whether the account can use what only Pro has.
  const hasPro = async ({ token }: User) =>
    (await purchaseClient.syncStatus(token)) === 200;
  const acknowledgements = (purchaseToken: string) =>
    google.acknowledged.filter((path) => path.includes(purchaseToken)).length;
  const stops = (purchaseToken: string) =>
    google.canceled
      .filter(([token]) => token === purchaseToken)
      .map(([, type]) => type);

  // The row of the user goes, and the foreign keys take the purchases with it.
  const deleteAccount = async ({ userId }: User) => {
    await eraseAccount(auth, userId);
    await database.delete(users).where(eq(users.id, userId));
  };

  // A purchase that Google knows, not yet told to the server.
  const sell = (answer: object) => {
    const purchaseToken = randomUUID();
    google.purchases.set(purchaseToken, answer);
    return purchaseToken;
  };
  const buy = async (
    user: User,
    answer: object = subscription('ACTIVE'),
    productId: ProductId = 'pro',
  ) => {
    const purchaseToken = sell(answer);
    await report(user, purchaseToken, productId);
    return purchaseToken;
  };
  const buyLifetime = async (user: User) =>
    buy(user, lifetime('PURCHASED'), 'pro_lifetime');
  // What Google says now, and the notification about it.
  const change = async (
    purchaseToken: string,
    answer: object,
    notificationType: number,
  ) => {
    google.purchases.set(purchaseToken, answer);
    google.notify({
      subscriptionNotification: { notificationType, purchaseToken },
    });
    await readNotifications();
  };
  const refund = async (purchaseToken: string, productType: 1 | 2) => {
    google.notify({
      voidedPurchaseNotification: { purchaseToken, productType },
    });
    await readNotifications();
  };

  beforeAll(async () => {
    await migrate(database, { migrationsFolder: 'drizzle' });
    vi.stubGlobal('fetch', google.fetch);
  });
  afterEach(() => {
    google.down.clear();
  });
  afterAll(async () => {
    vi.unstubAllGlobals();
    await app.close();
    await client.close();
  });

  describe('a payment', () => {
    it('gives Pro and is acknowledged once, however often it is told', async () => {
      const user = await logIn();
      const token = await buy(user);
      google.purchases.set(token, {
        ...subscription('ACTIVE'),
        acknowledgementState: 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED',
      });
      await report(user, token);
      await change(token, google.purchases.get(token) ?? {}, bought);

      expect(await hasPro(user)).toBe(true);
      expect(acknowledgements(token)).toBe(1);
    });

    // Google refunds a purchase that is not acknowledged.
    it('is acknowledged later when Google could not be told at once', async () => {
      const user = await logIn();
      const token = sell(subscription('ACTIVE'));
      google.down.add('acknowledge');

      expect((await report(user, token)).statusCode).toBe(500);
      expect(await hasPro(user)).toBe(true);
      google.down.clear();
      await change(token, subscription('ACTIVE'), bought);

      expect(acknowledgements(token)).toBe(1);
    });

    it('that the app never told of reaches the account by itself', async () => {
      const user = await logIn();
      const token = sell(subscription('ACTIVE', { accountId: user.userId }));

      await change(token, google.purchases.get(token) ?? {}, bought);

      expect(await hasPro(user)).toBe(true);
      expect(acknowledgements(token)).toBe(1);
    });

    it('that waits gives nothing until it is made', async () => {
      const user = await logIn();
      const token = await buy(
        user,
        subscription('PENDING', { accountId: user.userId }),
      );
      expect(await hasPro(user)).toBe(false);
      expect(acknowledgements(token)).toBe(0);

      await change(
        token,
        subscription('ACTIVE', { accountId: user.userId }),
        bought,
      );

      expect(await hasPro(user)).toBe(true);
      expect(acknowledgements(token)).toBe(1);
    });

    it.each([
      [
        'a subscription told as lifetime',
        'pro_lifetime',
        subscription('ACTIVE'),
      ],
      ['lifetime told as a subscription', 'pro', lifetime('PURCHASED')],
    ] as const)('gives nothing for %s', async (_name, productId, answer) => {
      const user = await logIn();
      const token = sell(answer);

      const response = await report(user, token, productId);

      expect(response.statusCode).not.toBe(200);
      expect(await entitlement(user)).toBeNull();
      expect(await hasPro(user)).toBe(false);
    });

    it('gives Pro to one of two accounts that tell of it together', async () => {
      const buyers = [await logIn(), await logIn()];
      const token = sell(subscription('ACTIVE'));

      const answers = await Promise.all(
        buyers.map(async (user) => report(user, token)),
      );

      expect(
        answers
          .map(({ statusCode }) => statusCode)
          .sort((first, second) => first - second),
      ).toEqual([200, 409]);
      expect(
        (await Promise.all(buyers.map(hasPro))).filter(Boolean),
      ).toHaveLength(1);
    });
  });

  describe('a subscription over time', () => {
    it('keeps Pro when canceled, until the paid time ends', async () => {
      const user = await logIn();
      const token = await buy(user);

      await change(token, subscription('CANCELED', { days: 20 }), canceled);
      expect(await hasPro(user)).toBe(true);
      await change(token, subscription('EXPIRED', { days: -0.01 }), 13);
      expect(await hasPro(user)).toBe(false);
    });

    it('keeps Pro in the grace period, not on hold, and again once paid', async () => {
      const user = await logIn();
      const token = await buy(user);

      await change(token, subscription('IN_GRACE_PERIOD', { days: 3 }), 6);
      expect(await hasPro(user)).toBe(true);
      await change(token, subscription('ON_HOLD', { days: -1 }), onHold);
      expect(await hasPro(user)).toBe(false);
      await change(token, subscription('ACTIVE'), recovered);
      expect(await hasPro(user)).toBe(true);
    });

    it('goes on through a renewal', async () => {
      const user = await logIn();
      const token = await buy(user, subscription('ACTIVE', { days: 0.01 }));

      await change(token, subscription('ACTIVE', { days: 31 }), renewed);

      expect(await hasPro(user)).toBe(true);
      expect(await entitlement(user)).toMatchObject({ status: 'active' });
    });
  });

  // What was paid for stays, also while Google cannot be asked.
  describe('while Google Play does not answer', () => {
    it('keeps a renewing plan for its day of margin', async () => {
      const user = await logIn();
      await buy(user, subscription('ACTIVE', { days: -0.5 }));
      google.down.add('play');

      expect(await hasPro(user)).toBe(true);
      expect(
        (await purchaseClient.readEntitlement(user.token)).statusCode,
      ).toBe(200);
    });

    it('keeps lifetime beside an old canceled subscription', async () => {
      const user = await logIn();
      await buy(user, subscription('CANCELED', { days: -3 }));
      await buyLifetime(user);
      google.down.add('play');

      expect(await hasPro(user)).toBe(true);
      expect(await entitlement(user)).toMatchObject({ plan: 'lifetime' });
    });

    it('gives nothing to a plan that is really over', async () => {
      const user = await logIn();
      await buy(user, subscription('CANCELED', { days: -3 }));
      google.down.add('play');

      expect(await hasPro(user)).toBe(false);
    });
  });

  describe('a refund or revoke', () => {
    // A final stop, as a renewal turned on again in Google Play would charge for nothing.
    const finalStop = 'DEVELOPER_REQUESTED_STOP_PAYMENTS';

    it.each([
      ['a refund of the subscription', 'pro', 1, [finalStop]],
      ['a refund of lifetime', 'pro_lifetime', 2, []],
    ] as const)(
      'locks at once on %s, for good',
      async (_name, productId, type, stopped) => {
        const user = await logIn();
        const token =
          productId === 'pro' ? await buy(user) : await buyLifetime(user);

        await refund(token, type);
        expect(await hasPro(user)).toBe(false);
        expect(stops(token)).toEqual(stopped);

        // Google can still call it active, and the app tells of it again.
        await report(user, token, productId);
        await change(token, subscription('ACTIVE'), renewed);
        expect(await hasPro(user)).toBe(false);
        expect(await entitlement(user)).toMatchObject({ status: 'revoked' });
      },
    );

    it('locks on a revoke by us, and stops the renewal', async () => {
      const user = await logIn();
      const token = await buy(user);
      await change(token, subscription('ACTIVE'), revoked);
      expect(await hasPro(user)).toBe(false);
      expect(stops(token)).toEqual([finalStop]);
    });

    it('stops a renewal that Google still states for a refunded one', async () => {
      const user = await logIn();
      const token = await buy(user);
      await refund(token, 1);

      await change(token, subscription('ACTIVE'), renewed);

      expect(stops(token)).toEqual([finalStop, finalStop]);
      expect(await entitlement(user)).toMatchObject({ isRenewing: false });
    });

    it('stops the renewal of a refunded purchase the app never told of', async () => {
      const user = await logIn();
      const token = sell(subscription('ACTIVE', { accountId: user.userId }));

      await refund(token, 1);

      expect(await hasPro(user)).toBe(false);
      expect(stops(token)).toEqual([finalStop]);
    });

    it('locks although the stop fails, and stops it in the hourly check', async () => {
      const user = await logIn();
      const token = await buy(user);
      google.voided.push(token);
      google.down.add('cancel');

      await expect(refund(token, 1)).rejects.toThrow(
        'Google Play answered 503',
      );
      expect(await hasPro(user)).toBe(false);
      google.down.clear();
      await revokeVoided(database, play);
      await revokeVoided(database, play);

      // Once, as Google states no renewal after it.
      google.purchases.set(token, subscription('CANCELED'));
      await revokeVoided(database, play);
      expect(stops(token)).toEqual([finalStop, finalStop]);
    });

    it('keeps Pro with the other payment after a double charge', async () => {
      const user = await logIn();
      const first = await buy(user);
      const second = await buy(user);

      await refund(first, 1);

      expect(await hasPro(user)).toBe(true);
      expect([stops(first), stops(second)]).toEqual([[finalStop], []]);
    });

    it('of lifetime leaves the time already paid for the subscription', async () => {
      const user = await logIn();
      await buy(user, subscription('ACTIVE', { days: 20 }));
      const token = await buyLifetime(user);

      await refund(token, 2);

      expect(await hasPro(user)).toBe(true);
      expect(await entitlement(user)).toMatchObject({ plan: 'yearly' });
    });

    it('cannot be undone with a new account', async () => {
      const first = await logIn();
      const token = await buyLifetime(first);
      await refund(token, 2);
      // As Google states a revoked one.
      google.purchases.set(token, lifetime('CANCELLED'));
      await deleteAccount(first);

      const second = await logIn();
      await report(second, token, 'pro_lifetime');

      expect(await hasPro(second)).toBe(false);
    });
  });

  describe('a stop of the renewal', () => {
    it('for a delete keeps the purchase for a restore on a new account', async () => {
      const first = await logIn();
      const token = await buy(first, subscription('ACTIVE', { days: 20 }));

      await stopRenewals({ database, play }, first.userId, { isFinal: true });
      google.purchases.set(token, subscription('CANCELED', { days: 20 }));
      await deleteAccount(first);
      const second = await logIn();
      await report(second, token);

      expect(stops(token)).toEqual(['DEVELOPER_REQUESTED_STOP_PAYMENTS']);
      expect(await hasPro(second)).toBe(true);
    });

    it('for a block leaves the renewal on once the user turns it on after an unblock', async () => {
      const user = await logIn();
      const token = await buy(user);
      const block = async (blockedAt: Date | null) =>
        database
          .update(users)
          .set({ blockedAt })
          .where(eq(users.id, user.userId));

      await block(new Date());
      await change(token, subscription('ACTIVE'), renewed);
      expect(stops(token)).toEqual(['USER_REQUESTED_STOP_RENEWALS']);

      await block(null);
      await change(token, subscription('ACTIVE'), renewed);
      expect(stops(token)).toHaveLength(1);
    });
  });

  describe('a change of the plan', () => {
    it('keeps the old one until the new one is paid', async () => {
      const user = await logIn();
      const old = await buy(user);

      const next = await buy(
        user,
        subscription('PENDING', { replacedToken: old }),
      );
      expect(await hasPro(user)).toBe(true);

      await change(
        next,
        subscription('ACTIVE', { replacedToken: old }),
        bought,
      );
      // Only the new one counts, so its hold locks.
      await change(next, subscription('ON_HOLD', { days: -1 }), onHold);
      expect(await hasPro(user)).toBe(false);
    });
  });
});
