import type { LightMyRequestResponse } from 'fastify';

import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

import { passkeys, sessions } from '../../db/schemas';
import { cookiesOf, testUser } from '../../test/auth-client';
import { useAuthDatabase } from '../../test/auth-database';
import { testAuthEnv } from '../../test/build-test-app';
import { countLimited } from '../../test/count-limited';
import { createFakeAuthenticator } from '../../test/fake-authenticator';
import { readCode } from '../../test/read-code';
import { signingFingerprints, toAppOrigin } from './android-app';
import { setBlocked } from './set-blocked';

vi.mock('./leaked-password', () => ({
  isPasswordLeaked: async () => Promise.resolve(false),
}));

const { email, password } = testUser;
const origin = testAuthEnv.BETTER_AUTH_URL;
const appOrigin = toAppOrigin(signingFingerprints[0] ?? '');
const options = '/passkey/generate-authenticate-options';

// The signed cookie that holds the challenge, as the app reads it from the answer.
const challengeCookie = (response: LightMyRequestResponse) =>
  cookiesOf(response).find((cookie) => cookie.includes('passkey=')) ?? '';

const { database, nextAddress, buildAuthApp } = useAuthDatabase();

describe('passkeys', () => {
  let testApp: ReturnType<typeof buildAuthApp>;
  let authenticator: ReturnType<typeof createFakeAuthenticator>;

  beforeEach(() => {
    testApp = buildAuthApp();
    authenticator = createFakeAuthenticator(appOrigin);
  });
  afterEach(() => {
    vi.useRealTimers();
  });

  const ask = async (path: string, headers: Record<string, string> = {}) =>
    testApp.app.inject({
      url: `/api/auth${path}`,
      headers,
      remoteAddress: nextAddress(),
    });
  const bearer = (token: string) => ({ authorization: `Bearer ${token}` });
  const send = async (
    path: string,
    payload: object,
    headers: Record<string, string>,
  ) => testApp.post(path, payload, undefined, headers, nextAddress());

  const startAdding = async (token: string) => {
    const response = await ask(
      '/passkey/generate-register-options',
      bearer(token),
    );
    return {
      response,
      challenge: response.json<{ challenge: string }>().challenge,
      cookie: challengeCookie(response),
    };
  };
  const add = async (
    token: string,
    how?: Parameters<typeof authenticator.create>[1],
    extra: object = {},
  ) => {
    const { challenge, cookie } = await startAdding(token);
    return send(
      '/passkey/verify-registration',
      { response: authenticator.create(challenge, how), ...extra },
      { ...bearer(token), cookie, origin },
    );
  };
  const startLogin = async () => {
    const response = await ask(options);
    return {
      challenge: response.json<{ challenge: string }>().challenge,
      cookie: challengeCookie(response),
    };
  };
  const finishLogin = async (
    { challenge, cookie }: { challenge: string; cookie: string },
    how?: Parameters<typeof authenticator.get>[1],
  ) =>
    send(
      '/passkey/verify-authentication',
      { response: authenticator.get(challenge, how) },
      { cookie, origin },
    );
  const logIn = async () => finishLogin(await startLogin());

  it('logs in with no password and no two-step code', async () => {
    const token = await testApp.signUp();
    expect((await add(token)).statusCode).toBe(200);
    await testApp.post('/two-factor/enable', { password }, token);
    const loggedIn = await logIn();

    expect(loggedIn.json()).toMatchObject({ user: { email } });
    const newToken = String(loggedIn.headers['set-auth-token']);
    expect(await testApp.getSession(newToken)).toMatchObject({
      user: { email },
    });
    // One phone for each account.
    expect(await testApp.getSession(token)).toBeNull();
  });

  it('keeps only the newest passkey, and lets the password manager make it', async () => {
    const token = await testApp.signUp();
    await add(token);
    const [first] = await database.select().from(passkeys);
    authenticator = createFakeAuthenticator(appOrigin);
    const { response } = await startAdding(token);
    await add(token);

    expect(response.json()).toMatchObject({ excludeCredentials: [] });
    const saved = await database.select().from(passkeys);
    expect(saved).toHaveLength(1);
    expect(saved[0]?.id).not.toBe(first?.id);
  });

  const askReset = async () =>
    testApp.post('/email-otp/request-password-reset', { email });
  const reset = async (otp: string) =>
    testApp.post('/email-otp/reset-password', {
      email,
      otp,
      password: 'Second-password-2',
    });

  it.each([
    [
      'change',
      async (token: string) =>
        testApp.post(
          '/change-password',
          { currentPassword: password, newPassword: 'Second-password-2' },
          token,
        ),
    ],
    [
      'reset',
      async () => {
        await askReset();
        return reset(readCode(testApp.emails));
      },
    ],
  ])('removes the passkeys after a password %s', async (_name, setPassword) => {
    const token = await testApp.signUp();
    await add(token);

    expect((await setPassword(token)).statusCode).toBe(200);
    expect(await database.select().from(passkeys)).toEqual([]);
  });

  it('keeps the passkeys when a reset is refused', async () => {
    await add(await testApp.signUp());
    await askReset();

    expect((await reset('wrong')).statusCode).toBe(400);
    expect(await database.select().from(passkeys)).toHaveLength(1);
  });

  it('gives the password manager the same id each time, with the email', async () => {
    const token = await testApp.signUp();
    const askUser = async () =>
      (await startAdding(token)).response.json<{ user: { id: string } }>().user;
    const first = await askUser();

    // The account id, so a new passkey takes the place of the old one in the password manager.
    expect(await testApp.getSession(token)).toMatchObject({
      user: { id: Buffer.from(first.id, 'base64url').toString() },
    });
    expect(first).toMatchObject({ name: email, displayName: testUser.name });
    expect(await askUser()).toEqual(first);
  });

  it('is added only by a logged-in user', async () => {
    const response = await ask('/passkey/generate-register-options');

    expect(response.statusCode).toBe(401);
  });

  it('needs a login younger than a day to add one', async () => {
    const token = await testApp.signUp();
    vi.useFakeTimers({ now: Date.now() + 25 * 3_600_000, toFake: ['Date'] });
    const { response } = await startAdding(token);

    expect(response.statusCode).toBe(403);
    expect(response.json()).toMatchObject({ code: 'SESSION_NOT_FRESH' });
  });

  it.each([
    ['of another app', { from: 'android:apk-key-hash:other' }],
    ['without a check of the user', { isVerified: false }],
  ])('refuses a passkey %s', async (_name, how) => {
    const token = await testApp.signUp();
    expect((await add(token, how)).statusCode).toBe(400);
    expect(await database.select().from(passkeys)).toEqual([]);

    await add(token);
    expect((await finishLogin(await startLogin(), how)).statusCode).not.toBe(
      200,
    );
  });

  it.each([{ name: 'My phone' }, { createSession: true }])(
    'refuses %o when one is added',
    async (extra) => {
      const token = await testApp.signUp();
      const response = await add(token, undefined, extra);

      expect(response.json()).toMatchObject({ code: 'FIELD_NOT_USED' });
      expect(await database.select().from(passkeys)).toEqual([]);
    },
  );

  it('takes a challenge once', async () => {
    await add(await testApp.signUp());
    const challenge = await startLogin();

    expect((await finishLogin(challenge)).statusCode).toBe(200);
    expect((await finishLogin(challenge)).statusCode).toBe(400);
  });

  it('lets only its owner delete one', async () => {
    const token = await testApp.signUp();
    await add(token);
    const [saved] = await database.select().from(passkeys);
    const otherToken = await testApp.signUp('other@example.com');
    const remove = async (as: string) =>
      send('/passkey/delete-passkey', { id: saved?.id }, bearer(as));

    expect((await remove(otherToken)).statusCode).toBe(401);
    expect((await remove(token)).statusCode).toBe(200);
    expect(await database.select().from(passkeys)).toEqual([]);
  });

  it('gives a blocked user no login', async () => {
    await add(await testApp.signUp());
    await setBlocked(testApp.auth, email, true);
    const sessionCount = (await database.select().from(sessions)).length;
    const response = await logIn();

    expect(response.json()).toMatchObject({ code: 'USER_BLOCKED' });
    expect(await database.select().from(sessions)).toHaveLength(sessionCount);
  });

  it('goes with a deleted account', async () => {
    const token = await testApp.signUp();
    await add(token);
    await testApp.post('/delete-user', { password }, token);

    expect(await database.select().from(passkeys)).toEqual([]);
  });

  it('limits the calls of one client', async () => {
    const responses = await Promise.all(
      Array.from({ length: 4 }, async () =>
        testApp.app.inject({ url: `/api/auth${options}` }),
      ),
    );

    expect(countLimited(responses)).toBe(1);
  });
});
