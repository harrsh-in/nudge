import type { CheckIntegrity, DecodeToken } from './integrity-check';

import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';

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
  minVersionCode,
  requestHashHeader,
} from './integrity-check';

const playApp = {
  appRecognitionVerdict: 'PLAY_RECOGNIZED',
  packageName: 'com.harrsh.nudge',
  versionCode: String(minVersionCode),
  certificateSha256Digest: playSigningFingerprints.map(toKeyHash),
};
const good = {
  requestDetails: {
    requestPackageName: 'com.harrsh.nudge',
    requestHash: 'hash',
    timestampMillis: String(Date.now()),
  },
  appIntegrity: playApp,
  deviceIntegrity: {
    deviceRecognitionVerdict: [
      'MEETS_DEVICE_INTEGRITY',
      'MEETS_STRONG_INTEGRITY',
    ],
    recentDeviceActivity: { deviceActivityLevel: 'LEVEL_1' },
  },
  accountDetails: { appLicensingVerdict: 'LICENSED' },
  environmentDetails: {
    playProtectVerdict: 'NO_ISSUES',
    appAccessRiskVerdict: { appsDetected: ['KNOWN_INSTALLED'] },
  },
};
const withDetails = (details: object) => ({
  ...good,
  requestDetails: { ...good.requestDetails, ...details },
});
const withApp = (details: object) => ({
  ...good,
  appIntegrity: { ...playApp, ...details },
});
const withDevice = (details: object) => ({
  ...good,
  deviceIntegrity: { ...good.deviceIntegrity, ...details },
});
const withActivity = (deviceActivityLevel: string) =>
  withDevice({ recentDeviceActivity: { deviceActivityLevel } });
const withPhone = (details: object) => ({
  ...good,
  environmentDetails: { ...good.environmentDetails, ...details },
});
const withScreenApps = (...appsDetected: string[]) =>
  withPhone({ appAccessRiskVerdict: { appsDetected } });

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
    [' with an overlay from Google Play', withScreenApps('KNOWN_OVERLAYS')],
    [' with up to 25 proofs an hour', withActivity('LEVEL_2')],
    [
      ' with a screen recorder from Google Play',
      withScreenApps('KNOWN_CAPTURING'),
    ],
    [
      ' where screen apps are not evaluated',
      withPhone({ appAccessRiskVerdict: {} }),
    ],
  ])(
    'passes a real app from Google Play on a real phone%s',
    async (_name, payload) => {
      expect(await check(payload)).toBe('proven');
    },
  );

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
      'an app not from Google Play',
      { ...good, accountDetails: { appLicensingVerdict: 'UNLICENSED' } },
    ],
  ])('refuses %s', async (_name, payload) => {
    expect(await check(payload)).toBe('refused');
  });

  it.each([
    ['an old build', withApp({ versionCode: '3' }), 'old'],
    [
      'a phone that fails strong integrity',
      withDevice({ deviceRecognitionVerdict: ['MEETS_DEVICE_INTEGRITY'] }),
      'outdated',
    ],
    [
      'Play Protect that has not scanned yet',
      withPhone({ playProtectVerdict: 'NO_DATA' }),
      'protect',
    ],
    [
      'Play Protect turned off',
      withPhone({ playProtectVerdict: 'POSSIBLE_RISK' }),
      'protect',
    ],
    [
      'harmful apps that Play Protect found',
      withPhone({ playProtectVerdict: 'MEDIUM_RISK' }),
      'protect',
    ],
    [
      'an unknown app that covers the screen',
      withScreenApps('UNKNOWN_OVERLAYS'),
      'overlay',
    ],
    [
      'an unknown app that sees the screen',
      withScreenApps('UNKNOWN_CAPTURING'),
      'risky',
    ],
    [
      'an unknown app that controls the phone',
      withScreenApps('UNKNOWN_CONTROLLING'),
      'risky',
    ],
    ['more than 25 proofs an hour', withActivity('LEVEL_3'), 'busy'],
    ['no count of proofs', withActivity('UNEVALUATED'), 'unavailable'],
    [
      'no Play Protect verdict',
      withPhone({ playProtectVerdict: 'UNEVALUATED' }),
      'unavailable',
    ],
    [
      'no screen apps verdict, as when it is off in Play Console',
      withPhone({ appAccessRiskVerdict: undefined }),
      'unavailable',
    ],
  ])('does not let %s through', async (_name, payload, integrity) => {
    expect(await check(payload)).toBe(integrity);
  });

  it('takes no build that is newer than the one of the app', () => {
    const pubspec = readFileSync('../mobile/pubspec.yaml', 'utf8');
    const build = /^version: .+\+(\d+)$/mu.exec(pubspec)?.[1];

    expect(minVersionCode).toBeLessThanOrEqual(Number(build));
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
    ['old', 426, 'FORCE_UPDATE_REQUIRED'],
    ['protect', 403, 'PLAY_PROTECT'],
    ['risky', 403, 'RISKY_APP'],
    ['overlay', 403, 'OVERLAY_APP'],
    ['outdated', 403, 'OLD_SECURITY_UPDATE'],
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
