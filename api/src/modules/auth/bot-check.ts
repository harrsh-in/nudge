import { captcha } from 'better-auth/plugins';

import { integrityTokenHeader } from '../integrity/integrity-check';

// The token of Turnstile.
export const botCheckHeader = 'x-captcha-response';

// Turnstile, except for a request that brings a proof of Google Play and no token: the hook of the auth judges that proof, and asks for Turnstile when it does not hold (user choice).
export function botCheck(options: Parameters<typeof captcha>[0]) {
  const turnstile = captcha(options);
  return {
    ...turnstile,
    onRequest: async (
      request: Request,
      context: Parameters<typeof turnstile.onRequest>[1],
    ) =>
      request.headers.has(integrityTokenHeader) &&
      !request.headers.has(botCheckHeader)
        ? undefined
        : turnstile.onRequest(request, context),
  };
}
