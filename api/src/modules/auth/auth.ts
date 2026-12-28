import type { ApiEnv } from '../../config';
import type { SendEmail } from '../../lib/email';
import type { CheckIntegrity } from '../integrity/integrity-check';
import type { PurchaseDependencies } from '../purchases/purchases.service';
import type { BetterAuthOptions, SecondaryStorage } from 'better-auth';
import type { drizzleAdapter } from 'better-auth/adapters/drizzle';
import type { FastifyBaseLogger } from 'fastify';

import { Buffer } from 'node:buffer';

import { getAuthenticatorName, passkey } from '@better-auth/passkey';
import { BASE_ERROR_CODES, betterAuth } from 'better-auth';
import {
  APIError,
  createAuthMiddleware,
  getSessionFromCtx,
} from 'better-auth/api';
import { bearer, emailOTP, twoFactor } from 'better-auth/plugins';
import { z } from 'zod';

import { isLongerThan, nameMaxLength } from '../../contracts/limits';
import { stopRenewals } from '../purchases/purchases.service';
import { passkeyDomain, signingFingerprints, toAppOrigin } from './android-app';
import { bodyField } from './body-field';
import { botCheck, botCheckHeader } from './bot-check';
import { isPasswordLeaked } from './leaked-password';
import { passwordSchemas, signInPath } from './password';
import { refuseBlocked, refuseBlockedLogin } from './refuse-blocked';

const weakPasswordError = {
  code: 'WEAK_PASSWORD',
  message: 'Password does not meet the rules',
};
const leakedPasswordError = {
  code: 'PASSWORD_COMPROMISED',
  message: 'Password was found in a data leak',
};
const untrustedAppError = {
  code: 'INTEGRITY_FAILED',
  message: 'The app could not be verified',
};
// The code the Turnstile plugin answers with, so the app knows both.
const missingCheckError = {
  code: 'MISSING_RESPONSE',
  message: 'The security check is needed',
};
const unusedFieldError = {
  code: 'FIELD_NOT_USED',
  message: 'The app sends no such field',
};
const longNameError = {
  code: 'NAME_TOO_LONG',
  message: `Name has more than ${nameMaxLength} characters`,
};

// The auth route writes the address Fastify saw into this header, so a client cannot fake its own.
export const clientIpHeader = 'x-client-ip';

// The app sends it as "true" when the user keeps a leaked password after the warning (user choice).
const acceptLeakHeader = 'x-accept-leaked-password';

// Every path that works without a session. The rest needs a token. The two-step codes also turn two-step on, with a session, and get the same checks then.
const publicPaths = [
  '/sign-up/*',
  '/sign-in/*',
  '/email-otp/*',
  '/two-factor/verify-totp',
  '/two-factor/verify-backup-code',
  '/passkey/generate-authenticate-options',
];
// Needs the proof of the app too, but no Turnstile check: it works only with the challenge of a request that was checked, and a token of Turnstile works once.
const passkeyLoginPath = '/passkey/verify-authentication';
const isPublicPath = (path: string) =>
  publicPaths.some((publicPath) =>
    publicPath.endsWith('*')
      ? path.startsWith(publicPath.slice(0, -1))
      : path === publicPath,
  );

// What the app does not use: other ways to sign in, the link versions of what it does with codes, the list of logins and the status pages.
const unusedPaths = [
  '/sign-in/email-otp',
  '/sign-in/social',
  '/link-social',
  '/unlink-account',
  '/list-accounts',
  '/account-info',
  '/refresh-token',
  '/get-access-token',
  '/forget-password/email-otp',
  '/request-password-reset',
  '/reset-password',
  '/send-verification-email',
  '/verify-email',
  '/change-email',
  '/delete-user/callback',
  '/email-otp/check-verification-otp',
  '/verify-password',
  '/two-factor/send-otp',
  '/two-factor/verify-otp',
  '/two-factor/get-totp-uri',
  '/passkey/update-passkey',
  '/list-sessions',
  '/update-session',
  '/revoke-session',
  '/revoke-sessions',
  '/revoke-other-sessions',
  '/ok',
  '/error',
];

// As Better Auth limits a sign-in with a password.
const signInLimit = { window: 10, max: 3 };
const codeMinutes = 5;
const secondsPerDay = 86_400;

// Codes for any other purpose are not in use, so no email goes out for them.
const codeSubjects: Partial<Record<string, string>> = {
  'email-verification': 'Verify your email for Nudge',
  'forget-password': 'Reset your Nudge password',
  'change-email': 'Confirm your new email for Nudge',
};

// The paths that take an email nobody may have yet. Better Auth reports any other problem with the body itself.
const emailSchema = z.email().toLowerCase();
const emailFieldSchema = bodyField('email', emailSchema);
const newEmailSchemas: Partial<Record<string, z.ZodType<string>>> = {
  '/sign-up/email': emailFieldSchema,
  '/email-otp/request-email-change': bodyField('newEmail', emailSchema),
};

// Better Auth has no limit of its own. It reports any other problem with the name itself.
const namePaths = ['/sign-up/email', '/update-user'];
// Better Auth takes a login younger than a day in place of the password when an account is deleted.
const givenPasswordSchema = bodyField('password', z.string().min(1));

const registerOptionsPath = '/passkey/generate-register-options';
const registerOptionsSchema = z.looseObject({ user: z.looseObject({}) });

const plainRegistrationSchema = z.looseObject({
  name: z.undefined().optional(),
  createSession: z.undefined().optional(),
});

const longNameSchema = bodyField(
  'name',
  z.string().refine((name) => isLongerThan(name, nameMaxLength)),
);

// What Better Auth would take, but the app never sends.
function refuseBadBody(
  path: string,
  body: unknown,
  request: Request | undefined,
): void {
  if (namePaths.includes(path) && longNameSchema.safeParse(body).success) {
    throw APIError.from('BAD_REQUEST', longNameError);
  }
  // Calls of the server itself have no request.
  if (
    path === '/delete-user' &&
    request &&
    !givenPasswordSchema.safeParse(body).success
  ) {
    throw APIError.from('BAD_REQUEST', BASE_ERROR_CODES.INVALID_PASSWORD);
  }
  // A name would be a text nothing checks, and `createSession` a new login without the passkey being used.
  if (
    path === '/passkey/verify-registration' &&
    !plainRegistrationSchema.safeParse(body).success
  ) {
    throw APIError.from('BAD_REQUEST', unusedFieldError);
  }
}

interface AuthDependencies {
  database: ReturnType<typeof drizzleAdapter>;
  secondaryStorage: SecondaryStorage;
  env: Pick<
    ApiEnv,
    'BETTER_AUTH_SECRET' | 'BETTER_AUTH_URL' | 'TURNSTILE_SECRET_KEY'
  >;
  sendEmail: SendEmail;
  checkIntegrity: CheckIntegrity;
  // To stop what a deleted account would still be charged for.
  billing: PurchaseDependencies;
  logger: FastifyBaseLogger;
}

export type Auth = ReturnType<typeof createAuth>;

type DatabaseHooks = NonNullable<BetterAuthOptions['databaseHooks']>;
type SaveAccountHook = NonNullable<
  NonNullable<NonNullable<DatabaseHooks['account']>['update']>['before']
>;

// The return type is inferred, because Better Auth builds it from the options.
export function createAuth({
  env,
  database,
  secondaryStorage,
  sendEmail,
  checkIntegrity,
  billing,
  logger,
}: AuthDependencies) {
  // Requests whose new password was checked for leaks. The hook runs when that password is saved.
  const checkedRequests = new WeakSet<Request>();
  const markPassword: SaveAccountHook = async ({ password }, context) => {
    if (typeof password !== 'string') return;

    // A blocked user cannot set a new password. That would end the old logins, and the server could no longer tell their phones.
    const email = emailFieldSchema.safeParse(context?.body).data;
    if (context && email !== undefined) {
      const found =
        await context.context.internalAdapter.findUserByEmail(email);
      refuseBlocked(found?.user);
    }

    const request = context?.request;
    const change: Awaited<ReturnType<SaveAccountHook>> = {
      data: {
        isPasswordChecked:
          request !== undefined && checkedRequests.has(request),
      },
    };
    return change;
  };

  // Refuses a request without a login that does not come from the real app. Calls of the server itself have no request.
  const refuseUntrustedApp = async (
    path: string,
    headers: Headers | undefined,
    request: Request | undefined,
  ) => {
    const isPublic = isPublicPath(path);
    if (request === undefined || !(isPublic || path === passkeyLoginPath)) {
      return;
    }
    const integrity = await checkIntegrity(path, headers);
    if (integrity === 'refused') {
      throw APIError.from('FORBIDDEN', untrustedAppError);
    }
    // With no proof, only Turnstile stands between a bot and the path.
    if (
      isPublic &&
      integrity !== 'proven' &&
      headers?.has(botCheckHeader) !== true
    ) {
      throw APIError.from('BAD_REQUEST', missingCheckError);
    }
  };

  const options = {
    appName: 'Nudge',
    baseURL: env.BETTER_AUTH_URL,
    secret: env.BETTER_AUTH_SECRET,
    database,
    secondaryStorage,
    // Postgres keeps the sessions, so a Redis restart signs nobody out.
    session: { storeSessionInDatabase: true, expiresIn: 30 * secondsPerDay },
    emailAndPassword: {
      enabled: true,
      requireEmailVerification: true,
      revokeSessionsOnPasswordReset: true,
    },
    emailVerification: {
      autoSignInAfterVerification: true,
      sendOnSignIn: true,
    },
    // Google Play and the GDPR require a way to delete the account. The rows are erased, never only marked as deleted (user choice).
    user: {
      deleteUser: {
        enabled: true,
        // Fails while Google Play does not answer, so no account is gone and still charged (user choice).
        beforeDelete: async ({ id }) =>
          stopRenewals(billing, id, { isFinal: true }),
      },
      additionalFields: {
        blockedAt: { type: 'date', required: false, input: false },
      },
    },
    account: {
      additionalFields: {
        isPasswordChecked: {
          type: 'boolean',
          defaultValue: false,
          input: false,
        },
      },
    },
    databaseHooks: {
      account: {
        create: { before: markPassword },
        update: { before: markPassword },
      },
      session: {
        // Runs after the password or the code is proven, so only the owner learns that the account is blocked.
        create: {
          before: async ({ userId }, context) => {
            refuseBlocked(
              await context?.context.internalAdapter.findUserById(userId),
            );
          },
        },
      },
    },
    rateLimit: {
      enabled: true,
      storage: 'secondary-storage',
      customRules: {
        // It takes a password, but Better Auth limits only the other paths that do.
        '/delete-user': signInLimit,
        // Better Auth has no limit for passkeys.
        '/passkey/generate-*': signInLimit,
        '/passkey/verify-*': signInLimit,
      },
    },
    disabledPaths: unusedPaths,
    hooks: {
      before: createAuthMiddleware(async (endpoint) => {
        const { path, context, headers, request } = endpoint;
        const body: unknown = endpoint.body;

        // Better Auth takes the token from either place.
        await refuseBlockedLogin(
          [
            headers?.get('authorization')?.replace(/^bearer /iu, ''),
            endpoint.getCookie(context.authCookies.sessionToken.name),
          ],
          async (token) => context.internalAdapter.findSession(token),
        );

        // After the rate limit, so one client cannot use up the daily quota of Google quickly. With the quota used up, Turnstile is asked for.
        await refuseUntrustedApp(path, headers, request);

        refuseBadBody(path, body, request);

        const password = passwordSchemas[path]?.safeParse(body);
        if (password?.success === false) {
          throw APIError.from('BAD_REQUEST', weakPasswordError);
        }

        // Better Auth hides that an email is taken, and the user would wait for a code that never comes.
        const email = newEmailSchemas[path]?.safeParse(body).data;
        if (
          email !== undefined &&
          (await context.internalAdapter.findUserByEmail(email))
        ) {
          throw APIError.from(
            'UNPROCESSABLE_ENTITY',
            BASE_ERROR_CODES.USER_ALREADY_EXISTS,
          );
        }

        // A login is not checked, or its user could not get in to change the password.
        if (password && request && path !== signInPath) {
          const isLeaked = await isPasswordLeaked(password.data);
          if (isLeaked === true && headers?.get(acceptLeakHeader) !== 'true') {
            throw APIError.from('BAD_REQUEST', leakedPasswordError);
          }
          if (isLeaked === undefined) {
            logger.warn({ path }, 'Password was not checked for leaks');
          } else {
            checkedRequests.add(request);
          }
        }
      }),
      // A password manager replaces the passkey of an account only when its id is the same each time, and Better Auth makes a random one. It also shows the name here, which does not say which account it is.
      after: createAuthMiddleware(async (endpoint) => {
        if (endpoint.path !== registerOptionsPath) return undefined;
        // An error, such as for an old login, has no user.
        const answer = registerOptionsSchema.safeParse(
          endpoint.context.returned,
        ).data;
        const session = await getSessionFromCtx(endpoint);
        if (!answer || !session) return undefined;

        const { id, email, name } = session.user;
        return endpoint.json({
          ...answer,
          user: {
            id: Buffer.from(id).toString('base64url'),
            name: email,
            displayName: name,
          },
        });
      }),
    },
    plugins: [
      // Before bearer, which would else hand out the login that is dropped until the code is right. No device is ever trusted (user choice), and a client can still ask for it.
      twoFactor({ trustDeviceMaxAge: 0 }),
      // Adding one needs a login younger than a day, which Better Auth checks. A login with one asks for no code (user choice), so the phone has to check the user.
      passkey({
        rpID: passkeyDomain,
        origin: signingFingerprints.map(toAppOrigin),
        authenticatorSelection: {
          userVerification: 'required',
          residentKey: 'required',
        },
        registration: {
          afterVerification: async ({ verification }) =>
            Promise.resolve({
              name:
                getAuthenticatorName(verification.registrationInfo?.aaguid) ??
                'Passkey',
            }),
        },
      }),
      bearer({ requireSignature: true }),
      botCheck({
        provider: 'cloudflare-turnstile',
        secretKey: env.TURNSTILE_SECRET_KEY,
        endpoints: publicPaths,
      }),
      emailOTP({
        disableSignUp: true,
        changeEmail: { enabled: true },
        expiresIn: codeMinutes * 60,
        overrideDefaultEmailVerification: true,
        storeOTP: 'hashed',
        sendVerificationOTP: async ({ email, otp, type }) => {
          const subject = codeSubjects[type];
          if (subject !== undefined) {
            // Not awaited, so the response time does not show whether the email is registered.
            sendEmail({
              to: email,
              subject,
              text: `Your code is ${otp}. It works for ${codeMinutes} minutes.\n\nIf you did not ask for it, ignore this email.`,
            }).catch((error: unknown) => {
              logger.error({ error, type }, 'Code email was not sent');
            });
          }
          return Promise.resolve();
        },
      }),
    ],
    advanced: {
      database: { generateId: 'uuid', joins: true },
      ipAddress: { ipAddressHeaders: [clientIpHeader] },
      // Better Auth leaves it out in tests, which would then not show what the server refuses.
      disableOriginCheck: false,
    },
    logger: {
      // The level stays unset, which means warn: "info" logs email addresses, and any set level also prints to the console.
      log: (level, message, ...details: unknown[]) => {
        const error = details.find((detail) => detail instanceof Error);
        logger[level](error ? { error } : { details }, message);
      },
    },
  } satisfies BetterAuthOptions;

  return betterAuth(options);
}
