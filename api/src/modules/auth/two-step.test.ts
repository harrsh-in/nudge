import type { LightMyRequestResponse } from 'fastify';

import { symmetricDecrypt } from 'better-auth/crypto';
import { beforeEach, describe, expect, it, vi } from 'vitest';

import { sessions, twoFactors, users } from '../../db/schemas';
import { cookiesOf, testUser } from '../../test/auth-client';
import { useAuthDatabase } from '../../test/auth-database';
import { testAuthEnv } from '../../test/build-test-app';
import { countLimited } from '../../test/count-limited';
import { readCode } from '../../test/read-code';
import { turnOffTwoStep } from './turn-off-two-step';

vi.mock('./leaked-password', () => ({
  isPasswordLeaked: async () => Promise.resolve(false),
}));

const { email, password } = testUser;
const origin = testAuthEnv.BETTER_AUTH_URL;

// The signed cookie that carries a login to its second step, as the app reads it from the answer.
const challengeOf = (response: LightMyRequestResponse) =>
  cookiesOf(response).find((cookie) => /\.two_factor=./u.test(cookie)) ?? '';

const { database, nextAddress, buildAuthApp } = useAuthDatabase();

describe('two-step verification', () => {
  let testApp: ReturnType<typeof buildAuthApp>;

  beforeEach(() => {
    testApp = buildAuthApp();
  });

  // The code the authenticator app shows now.
  const appCode = async () => {
    const [authenticator] = await database.select().from(twoFactors);
    const { secretConfig: encryptionKeys } = await testApp.auth.$context;
    const secret = await symmetricDecrypt({
      key: encryptionKeys,
      data: authenticator?.secret ?? '',
    });
    const { code } = await testApp.auth.api.generateTOTP({ body: { secret } });
    return code;
  };
  const wrongCode = async () =>
    String((Number(await appCode()) + 1) % 1_000_000).padStart(6, '0');

  const turnOn = async () => {
    const token = await testApp.signUp();
    const enabled = await testApp.post(
      '/two-factor/enable',
      { password },
      token,
      undefined,
      nextAddress(),
    );
    const verified = await testApp.post(
      '/two-factor/verify-totp',
      { code: await appCode() },
      token,
      undefined,
      nextAddress(),
    );
    return {
      oldToken: token,
      token: String(verified.headers['set-auth-token']),
      backupCodes: enabled.json<{ backupCodes: string[] }>().backupCodes,
    };
  };
  const startLogin = async () => {
    const response = await testApp.signIn(password, nextAddress());
    return { response, cookie: challengeOf(response) };
  };
  // The second step, as the app sends it: the cookie with the address of the API as its origin.
  const sendCode = async (
    cookie: string,
    payload: object,
    path = '/two-factor/verify-totp',
  ) =>
    testApp.post(path, payload, undefined, { cookie, origin }, nextAddress());
  const useBackupCode = async (cookie: string, code: string | undefined) =>
    sendCode(cookie, { code }, '/two-factor/verify-backup-code');

  it('turns on with the first code and replaces the login', async () => {
    const { oldToken, token, backupCodes } = await turnOn();

    expect(backupCodes).toHaveLength(10);
    expect(await testApp.getSession(oldToken)).toBeNull();
    expect(await testApp.getSession(token)).toMatchObject({
      user: { twoFactorEnabled: true },
    });
  });

  it('gives no login before the code', async () => {
    await turnOn();
    const sessionCount = (await database.select().from(sessions)).length;
    const { response, cookie } = await startLogin();

    expect(response.json()).toMatchObject({ twoFactorRedirect: true });
    expect(response.headers).not.toHaveProperty('set-auth-token');
    expect(await database.select().from(sessions)).toHaveLength(sessionCount);

    const verified = await sendCode(cookie, { code: await appCode() });
    const token = String(verified.headers['set-auth-token']);
    expect(await testApp.getSession(token)).toMatchObject({ user: { email } });
  });

  it('ends the older login only once the code is right', async () => {
    const { token } = await turnOn();
    const { cookie } = await startLogin();
    // A password alone logs nobody out.
    expect(await testApp.getSession(token)).not.toBeNull();

    await sendCode(cookie, { code: await appCode() });
    expect(await testApp.getSession(token)).toBeNull();
  });

  it('refuses the cookie of a login with no origin or a wrong one', async () => {
    await turnOn();
    const { cookie } = await startLogin();
    const code = await appCode();

    for (const headers of [
      { cookie },
      { cookie, origin: 'https://example.com' },
    ]) {
      const response = await testApp.post(
        '/two-factor/verify-totp',
        { code },
        undefined,
        headers,
        nextAddress(),
      );
      expect(response.statusCode).toBe(403);
    }
  });

  it('takes each backup code once', async () => {
    const { backupCodes } = await turnOn();
    const [code] = backupCodes;

    const first = await useBackupCode((await startLogin()).cookie, code);
    const second = await useBackupCode((await startLogin()).cookie, code);

    expect(first.headers).toHaveProperty('set-auth-token');
    expect(second.json()).toMatchObject({ code: 'INVALID_BACKUP_CODE' });
  });

  it('asks again even when a client asks to trust the device', async () => {
    await turnOn();
    const { cookie } = await startLogin();
    const verified = await sendCode(cookie, {
      code: await appCode(),
      trustDevice: true,
    });
    const trusted = cookiesOf(verified).join('; ');
    const next = await testApp.post(
      '/sign-in/email',
      { email, password },
      undefined,
      { cookie: trusted, origin },
      nextAddress(),
    );

    expect(next.json()).toMatchObject({ twoFactorRedirect: true });
  });

  it('locks the account after 10 wrong codes', async () => {
    await turnOn();
    // A login takes 5 tries, so this needs two of them.
    for (let login = 0; login < 2; login += 1) {
      const { cookie } = await startLogin();
      for (let tryCount = 0; tryCount < 5; tryCount += 1) {
        await sendCode(cookie, { code: await wrongCode() });
      }
    }
    const { cookie } = await startLogin();
    const locked = await sendCode(cookie, { code: await appCode() });

    expect(locked.statusCode).toBe(429);
    expect(locked.json()).toMatchObject({
      code: 'ACCOUNT_TEMPORARILY_LOCKED',
    });
  });

  it('limits the calls of one client', async () => {
    const token = await testApp.signUp();
    const responses = await Promise.all(
      Array.from({ length: 4 }, async () =>
        testApp.post(
          '/two-factor/enable',
          { password: 'Wrong-password-9' },
          token,
        ),
      ),
    );

    expect(countLimited(responses)).toBe(1);
  });

  const viewCodes = async (token: string, typed: string = password) =>
    testApp.app.inject({
      method: 'POST',
      url: '/backup-codes',
      payload: { password: typed },
      headers: { authorization: `Bearer ${token}` },
    });
  const codesOf = (response: LightMyRequestResponse) =>
    response.json<{ backupCodes: string[] }>().backupCodes;

  it('shows the unused backup codes, for the password', async () => {
    const { backupCodes } = await turnOn();
    const login = await useBackupCode(
      (await startLogin()).cookie,
      backupCodes[0],
    );
    const token = String(login.headers['set-auth-token']);
    const response = await viewCodes(token);

    expect(codesOf(response)).toEqual(backupCodes.slice(1));
    expect(response.headers['cache-control']).toBe('no-store');
    expect((await viewCodes(token, 'Wrong-password-9')).json()).toMatchObject({
      code: 'INVALID_PASSWORD',
    });
    expect((await viewCodes('')).statusCode).toBe(401);
  });

  it('limits the guesses of a password for the codes', async () => {
    const { token } = await turnOn();
    const responses = await Promise.all(
      Array.from({ length: 6 }, async () =>
        viewCodes(token, 'Wrong-password-9'),
      ),
    );

    expect(countLimited(responses)).toBe(1);
  });

  it('makes new backup codes, which end the old ones', async () => {
    const { token, backupCodes } = await turnOn();
    const made = await testApp.post(
      '/two-factor/generate-backup-codes',
      { password },
      token,
      undefined,
      nextAddress(),
    );

    expect(codesOf(made)).toHaveLength(10);
    expect(codesOf(await viewCodes(token))).toEqual(codesOf(made));
    const old = await useBackupCode(
      (await startLogin()).cookie,
      backupCodes[0],
    );
    expect(old.json()).toMatchObject({ code: 'INVALID_BACKUP_CODE' });
  });

  it('stays on after a password change and a reset', async () => {
    const { token } = await turnOn();
    const changed = await testApp.post(
      '/change-password',
      { currentPassword: password, newPassword: 'Second-password-2' },
      token,
      undefined,
      nextAddress(),
    );
    expect(changed.statusCode).toBe(200);
    await testApp.post(
      '/email-otp/request-password-reset',
      { email },
      undefined,
      undefined,
      nextAddress(),
    );
    const newPassword = 'Third-password-3';
    const reset = await testApp.post(
      '/email-otp/reset-password',
      { email, otp: readCode(testApp.emails), password: newPassword },
      undefined,
      undefined,
      nextAddress(),
    );
    expect(reset.statusCode).toBe(200);

    const login = await testApp.signIn(newPassword, nextAddress());
    expect(login.json()).toMatchObject({ twoFactorRedirect: true });
    expect(await database.select().from(twoFactors)).toHaveLength(1);
  });

  it('turns off with the password', async () => {
    const { token } = await turnOn();
    const response = await testApp.post(
      '/two-factor/disable',
      { password },
      token,
      undefined,
      nextAddress(),
    );

    expect(response.headers).toHaveProperty('set-auth-token');
    expect(await database.select().from(twoFactors)).toEqual([]);
    expect((await startLogin()).response.json()).toHaveProperty('token');
  });

  it('can be turned off for a user who lost the codes', async () => {
    const { token } = await turnOn();

    expect(await turnOffTwoStep(testApp.auth, email)).toEqual(
      expect.any(String),
    );
    expect(await testApp.getSession(token)).toMatchObject({
      user: { twoFactorEnabled: false },
    });
    expect(await database.select().from(twoFactors)).toEqual([]);
    expect((await startLogin()).response.json()).toHaveProperty('token');
    expect(
      await turnOffTwoStep(testApp.auth, 'nobody@example.com'),
    ).toBeUndefined();
  });

  it('goes with a deleted account', async () => {
    const { token } = await turnOn();
    await testApp.post(
      '/delete-user',
      { password },
      token,
      undefined,
      nextAddress(),
    );

    expect(await database.select().from(users)).toEqual([]);
    expect(await database.select().from(twoFactors)).toEqual([]);
  });
});
