import type { CheckIntegrity } from './integrity-check';

import { createHash } from 'node:crypto';

import { describe, expect, it, vi } from 'vitest';

import { buildTestApp } from '../../test/build-test-app';
import { testLogger } from '../../test/test-logger';
import {
  createIntegrityCheck,
  integrityTokenHeader,
  requestHashHeader,
} from './integrity-check';

const good = {
  requestDetails: {
    requestPackageName: 'com.harrsh.nudge',
    requestHash: 'hash',
    timestampMillis: String(Date.now()),
  },
  appIntegrity: { appRecognitionVerdict: 'PLAY_RECOGNIZED' },
  deviceIntegrity: { deviceRecognitionVerdict: ['MEETS_DEVICE_INTEGRITY'] },
  accountDetails: { appLicensingVerdict: 'LICENSED' },
};
const withDetails = (details: object) => ({
  ...good,
  requestDetails: { ...good.requestDetails, ...details },
});

const check = async (
  payload: unknown,
  mode: 'off' | 'log' | 'enforce' = 'enforce',
  token = 'token',
) =>
  createIntegrityCheck({
    mode,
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
  it('passes a real app from Google Play on a real phone', async () => {
    expect(await check(good)).toBe('proven');
  });

  it.each([
    ['a token Google did not make', null],
    ['another app', withDetails({ requestPackageName: 'com.example.app' })],
    ['another request', withDetails({ requestHash: 'other' })],
    ['an old token', withDetails({ timestampMillis: '0' })],
    [
      'a changed app',
      {
        ...good,
        appIntegrity: { appRecognitionVerdict: 'UNRECOGNIZED_VERSION' },
      },
    ],
    ['an untrusted phone', { ...good, deviceIntegrity: {} }],
    [
      'an app not from Google Play',
      { ...good, accountDetails: { appLicensingVerdict: 'UNLICENSED' } },
    ],
  ])('refuses %s', async (_name, payload) => {
    expect(await check(payload)).toBe('refused');
  });

  it('refuses a request with no token', async () => {
    expect(await check(good, 'enforce', '')).toBe('refused');
  });

  it.each(['off', 'log'] as const)('refuses nothing when %s', async (mode) => {
    expect(await check(null, mode)).toBe('unproven');
  });

  it('cannot say while Google cannot be asked', async () => {
    const integrity = await createIntegrityCheck({
      mode: 'enforce',
      decodeToken: async () => Promise.reject(new Error('quota')),
      logger: testLogger,
    })('/sign-in/email', new Headers({ [integrityTokenHeader]: 'token' }));
    expect(integrity).toBe('unproven');
  });

  it('guards only the paths without a login, with the hash of what arrived', async () => {
    const checkIntegrity = vi.fn<CheckIntegrity>(async () =>
      Promise.resolve('refused'),
    );
    const { app } = buildTestApp(undefined, checkIntegrity);
    vi.stubGlobal('fetch', async () =>
      Promise.resolve(
        new Response('{"success":true}', {
          headers: { 'content-type': 'application/json' },
        }),
      ),
    );
    const payload = '{"email":"asha@example.com"}';
    const send = async (url: string) =>
      app.inject({
        method: 'POST',
        url,
        payload,
        headers: {
          'content-type': 'application/json',
          'x-captcha-response': 'passed',
          [requestHashHeader]: 'faked',
        },
      });

    const guarded = await send('/api/auth/sign-in/email');
    await send('/api/auth/sign-out');

    expect(guarded.statusCode).toBe(403);
    expect(guarded.json()).toMatchObject({ code: 'INTEGRITY_FAILED' });
    expect(checkIntegrity).toHaveBeenCalledOnce();
    expect(checkIntegrity).toHaveBeenCalledWith(
      '/sign-in/email',
      expect.anything(),
    );
    const headers = checkIntegrity.mock.calls[0]?.[1];
    expect(headers?.get(requestHashHeader)).toBe(
      createHash('sha256')
        .update(`/api/auth/sign-in/email\n${payload}`)
        .digest('hex'),
    );
    vi.unstubAllGlobals();
    await app.close();
  });

  it.each([
    ['proven', 200, undefined],
    ['unproven', 400, 'MISSING_RESPONSE'],
    ['refused', 403, 'INTEGRITY_FAILED'],
  ] as const)(
    'answers a request with a proof and no Turnstile token that is %s with %i',
    async (integrity, status, code) => {
      const { app } = buildTestApp(undefined, async () =>
        Promise.resolve(integrity),
      );
      const response = await app.inject({
        method: 'POST',
        url: '/api/auth/email-otp/request-password-reset',
        payload: { email: 'asha@example.com' },
        headers: { [integrityTokenHeader]: 'token' },
      });

      expect(response.statusCode).toBe(status);
      expect(response.json<{ code?: string }>().code).toBe(code);
      await app.close();
    },
  );
});
