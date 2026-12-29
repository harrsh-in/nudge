import type { CheckIntegrity } from './integrity-check';

import { createHash } from 'node:crypto';

import { describe, expect, it, vi } from 'vitest';

import { clientIpHeader } from '../../lib/client-ip';
import { buildTestApp } from '../../test/build-test-app';
import { testLogger } from '../../test/test-logger';
import { playSigningFingerprint, toKeyHash } from '../auth/android-app';
import {
  createIntegrityCheck,
  integrityTokenHeader,
  requestHashHeader,
} from './integrity-check';

const playApp = {
  appRecognitionVerdict: 'PLAY_RECOGNIZED',
  packageName: 'com.harrsh.nudge',
  certificateSha256Digest: [toKeyHash(playSigningFingerprint)],
};
const good = {
  requestDetails: {
    requestPackageName: 'com.harrsh.nudge',
    requestHash: 'hash',
    timestampMillis: String(Date.now()),
  },
  appIntegrity: playApp,
  deviceIntegrity: { deviceRecognitionVerdict: ['MEETS_DEVICE_INTEGRITY'] },
  accountDetails: { appLicensingVerdict: 'LICENSED' },
};
const withDetails = (details: object) => ({
  ...good,
  requestDetails: { ...good.requestDetails, ...details },
});
const withApp = (details: object) => ({
  ...good,
  appIntegrity: { ...playApp, ...details },
});

const check = async (payload: unknown, token = 'token') =>
  createIntegrityCheck({
    decodeToken: async () => Promise.resolve(payload),
    logger: testLogger,
  })(
    '/sign-in/email',
    new Headers({
      [integrityTokenHeader]: token,
      [requestHashHeader]: 'hash',
    }),
  );

describe('integrity check', () => {
  it.each([
    ['', good],
    [
      ' with a padded certificate',
      withApp({
        certificateSha256Digest: [`${toKeyHash(playSigningFingerprint)}=`],
      }),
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

  it('refuses a request with no token', async () => {
    expect(await check(good, '')).toBe('refused');
  });

  it.each([
    ['Google cannot be asked', async () => Promise.reject(new Error('quota'))],
    ['there is no key', undefined],
  ])('lets nobody through while %s', async (_name, decodeToken) => {
    const logged = vi.spyOn(testLogger, 'error');
    const integrity = await createIntegrityCheck({
      decodeToken,
      logger: testLogger,
    })(
      '/sign-in/email',
      new Headers({
        [integrityTokenHeader]: 'token',
        [clientIpHeader]: '203.0.113.1',
      }),
    );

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
    await send('/api/auth/sign-out');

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

  it.each([
    ['refused', 403, 'INTEGRITY_FAILED'],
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
