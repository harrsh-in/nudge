import type { Email } from '../lib/email';
import type { FastifyInstance, LightMyRequestResponse } from 'fastify';

import { vi } from 'vitest';

import { readCode } from './read-code';

export const testUser = {
  name: 'Asha',
  email: 'asha@example.com',
  password: 'First-password-1',
};
export const passedCheck = { 'x-captcha-response': 'passed' };

// Stands in for Cloudflare, which only accepts the token above.
export function stubTurnstile(): void {
  vi.stubGlobal('fetch', async (_url: string, { body }: { body: string }) => {
    const isPassed = body.includes(passedCheck['x-captcha-response']);
    return Promise.resolve(
      new Response(`{"success":${isPassed}}`, {
        headers: { 'content-type': 'application/json' },
      }),
    );
  });
}

// The `name=value` of each cookie an answer sets, as the app reads them.
export const cookiesOf = (response: LightMyRequestResponse) =>
  [response.headers['set-cookie']]
    .flat()
    .map((header) => header?.split(';')[0] ?? '');

// What the app sends to the auth paths.
export function createAuthClient(app: FastifyInstance, emails: Email[]) {
  const post = async (
    path: string,
    payload: object,
    token?: string,
    extraHeaders?: Record<string, string>,
    remoteAddress?: string,
  ) =>
    app.inject({
      method: 'POST',
      url: `/api/auth${path}`,
      payload,
      headers: {
        ...passedCheck,
        ...extraHeaders,
        ...(token !== undefined && { authorization: `Bearer ${token}` }),
      },
      ...(remoteAddress !== undefined && { remoteAddress }),
    });
  const getSession = async (token: string) => {
    const response = await app.inject({
      url: '/api/auth/get-session',
      headers: { authorization: `Bearer ${token}` },
    });
    return response.json<{
      user: { email: string; twoFactorEnabled: boolean };
    } | null>();
  };
  const signIn = async (password: string, remoteAddress?: string) =>
    post(
      '/sign-in/email',
      { email: testUser.email, password },
      undefined,
      undefined,
      remoteAddress,
    );
  // Returns the signed token the app sends with each later request.
  const signUp = async (email = testUser.email) => {
    await post('/sign-up/email', { ...testUser, email });
    const response = await post('/email-otp/verify-email', {
      email,
      otp: readCode(emails),
    });
    return String(response.headers['set-auth-token']);
  };

  return { post, getSession, signIn, signUp };
}
