import type { CheckIntegrity, DecodeToken } from './integrity-check';

import { createHash } from 'node:crypto';

import { migrate } from 'drizzle-orm/pglite/migrator';
import { afterAll, beforeAll, describe, expect, it, vi } from 'vitest';

import { clientIpHeader } from '../../lib/client-ip';
import { buildTestApp } from '../../test/build-test-app';
import { createLogIn } from '../../test/log-in';
import { createTestDatabase } from '../../test/test-database';
import { testLogger } from '../../test/test-logger';
import { playSigningFingerprints, toKeyHash } from '../auth/android-app';
import { createMemoryStorage } from '../auth/memory-storage';
import {
  createIntegrityCheck,
  integrityTokenHeader,
  requestHashHeader,
} from './integrity-check';

const playApp = {
  appRecognitionVerdict: 'PLAY_RECOGNIZED',
  packageName: 'com.harrsh.nudge',
  certificateSha256Digest: playSigningFingerprints.map(toKeyHash),
};
const good = {
  requestDetails: {
    requestPackageName: 'com.harrsh.nudge',
    requestHash: 'hash',
    timestampMillis: String(Date.now()),
  },
  appIntegrity: playApp,
  // No strong integrity, so a phone with no security update passes.
  deviceIntegrity: { deviceRecognitionVerdict: ['MEETS_DEVICE_INTEGRITY'] },
};
const withDetails = (details: object) => ({
  ...good,
  requestDetails: { ...good.requestDetails, ...details },
});
const withApp = (details: object) => ({
  ...good,
  appIntegrity: { ...playApp, ...details },
});
const createCheck = (decodeToken: DecodeToken | undefined) => {
  const check = createIntegrityCheck({
    decodeToken,
    countUse: createMemoryStorage().increment,
    logger: testLogger,
  });
  return async ({ token = 'token', ip = '203.0.113.1' }) =>
    check(
      '/sign-in/email',
      new Headers({
        [integrityTokenHeader]: token,
        [requestHashHeader]: 'hash',
        [clientIpHeader]: ip,
      }),
    );
};
const check = async (payload: unknown, request: { token?: string } = {}) =>
  createCheck(async () => Promise.resolve(payload))(request);

describe('integrity check', () => {
  it.each<[string, unknown]>([
    ['', good],
    ...playSigningFingerprints.map((fingerprint, key): [string, unknown] => [
      ` signed with key ${key + 1}, padded`,
      withApp({ certificateSha256Digest: [`${toKeyHash(fingerprint)}=`] }),
    ]),
    [
      ' whatever else Google says about the phone',
      {
        ...good,
        accountDetails: { appLicensingVerdict: 'UNLICENSED' },
        environmentDetails: {
          playProtectVerdict: 'POSSIBLE_RISK',
          appAccessRiskVerdict: { appsDetected: ['UNKNOWN_CONTROLLING'] },
        },
      },
    ],
  ])('passes a real app on a certified phone%s', async (_name, payload) => {
    expect(await check(payload)).toBe('proven');
  });

  it.each([
    ['a token Google did not make', null],
    ['a token of another app', withDetails({ requestPackageName: 'other' })],
    ['another request', withDetails({ requestHash: 'other' })],
    ['an old token', withDetails({ timestampMillis: '0' })],
    [
      'a changed app',
      withApp({ appRecognitionVerdict: 'UNRECOGNIZED_VERSION' }),
    ],
    ['another package', withApp({ packageName: 'com.example.app' })],
    ['another certificate', withApp({ certificateSha256Digest: ['other'] })],
    ['an untrusted phone', { ...good, deviceIntegrity: {} }],
    [
      'a rooted phone',
      {
        ...good,
        deviceIntegrity: {
          deviceRecognitionVerdict: ['MEETS_BASIC_INTEGRITY'],
        },
      },
    ],
  ])('refuses %s', async (_name, payload) => {
    expect(await check(payload)).toBe('refused');
  });

  it('refuses a request with no token', async () => {
    expect(await check(good, { token: '' })).toBe('refused');
  });

  it('takes each token once, and asks Google 200 times a day for one network', async () => {
    const decodeToken = vi.fn<DecodeToken>(async () => Promise.resolve(good));
    const send = createCheck(decodeToken);
    const ip = '2001:db8:1:2::1';

    expect(await send({ ip })).toBe('proven');
    expect(await send({ ip })).toBe('refused');
    await Promise.all(
      [...Array.from({ length: 199 }).keys()].map(async (count) =>
        send({ ip, token: `token ${count}` }),
      ),
    );
    // Another address of the same /64 network.
    expect(await send({ ip: '2001:db8:1:2::2', token: 'more' })).toBe('busy');
    expect(await send({ ip: '2001:db8:1:3::1', token: 'other' })).toBe(
      'proven',
    );
    expect(decodeToken).toHaveBeenCalledTimes(201);
  });

  it.each([
    ['Google cannot be asked', async () => Promise.reject(new Error('quota'))],
    ['there is no key', undefined],
  ])('lets nobody through while %s', async (_name, decodeToken) => {
    const logged = vi.spyOn(testLogger, 'error');
    const integrity = await createCheck(decodeToken)({});

    expect(integrity).toBe('unavailable');
    expect(logged).toHaveBeenCalledWith(
      expect.objectContaining({ ip: '203.0.113.1' }),
      'Integrity check could not run',
    );
    logged.mockRestore();
  });

  it('guards only the paths that need it, with the hash of what arrived', async () => {
    const checkIntegrity = vi.fn<CheckIntegrity>(async () =>
      Promise.resolve('refused'),
    );
    const { app } = buildTestApp(undefined, checkIntegrity);
    const payload = '{"email":"asha@example.com"}';
    const send = async (url: string) =>
      app.inject({
        method: 'POST',
        url,
        payload,
        headers: {
          'content-type': 'application/json',
          [requestHashHeader]: 'faked',
        },
      });

    const guarded = await send('/api/auth/sign-in/email');
    // A logout, a new name, sync and the uptime checks need none.
    await send('/api/auth/sign-out');
    await send('/api/auth/update-user');
    await send('/sync/push');
    await app.inject('/live');

    expect(guarded.statusCode).toBe(403);
    expect(checkIntegrity).toHaveBeenCalledOnce();
    expect(checkIntegrity).toHaveBeenCalledWith(
      '/sign-in/email',
      expect.anything(),
    );
    const headers = checkIntegrity.mock.calls[0]?.[1];
    expect(headers?.get(requestHashHeader)).toBe(
      createHash('sha256')
        .update(`POST\n/api/auth/sign-in/email\n${payload}`)
        .digest('hex'),
    );
    await app.close();
  });

  describe('outside Better Auth', () => {
    const { client, database } = createTestDatabase();
    const checkIntegrity = vi.fn<CheckIntegrity>(async () =>
      Promise.resolve('unavailable'),
    );
    const { app, auth, emails } = buildTestApp(database, checkIntegrity);
    const logIn = createLogIn(auth, database, emails);

    beforeAll(async () => migrate(database, { migrationsFolder: 'drizzle' }));
    afterAll(async () => {
      await app.close();
      await client.close();
    });

    it.each(['/purchases', '/backup-codes'])(
      'guards POST %s too, with the login in the hash',
      async (url) => {
        const { token } = await logIn();
        const payload = '{"password":"x"}';
        const authorization = `Bearer ${token}`;

        const response = await app.inject({
          method: 'POST',
          url,
          payload,
          headers: { 'content-type': 'application/json', authorization },
        });

        expect(response.json()).toMatchObject({
          code: 'INTEGRITY_UNAVAILABLE',
        });
        expect(
          checkIntegrity.mock.calls.at(-1)?.[1]?.get(requestHashHeader),
        ).toBe(
          createHash('sha256')
            .update(`POST\n${url}\n${payload}\n${authorization}`)
            .digest('hex'),
        );
      },
    );
  });

  it.each([
    ['refused', 403, 'INTEGRITY_FAILED'],
    ['busy', 429, 'TOO_MANY_CHECKS'],
    ['unavailable', 503, 'INTEGRITY_UNAVAILABLE'],
  ] as const)(
    'answers a request that is %s with %i',
    async (integrity, status, code) => {
      const { app } = buildTestApp(undefined, async () =>
        Promise.resolve(integrity),
      );
      const response = await app.inject({
        method: 'POST',
        url: '/api/auth/email-otp/request-password-reset',
        payload: { email: 'asha@example.com' },
      });

      expect(response.statusCode).toBe(status);
      expect(response.json()).toMatchObject({ code });
      await app.close();
    },
  );
});
