import type { FastifyBaseLogger } from 'fastify';

import { z } from 'zod';

import { appPackage } from '../../lib/app-package';
import { clientIpHeader } from '../../lib/client-ip';
import { playSigningFingerprint, toKeyHash } from '../auth/android-app';

// What the app sends, and what the auth route sets from the request it got.
export const integrityTokenHeader = 'x-integrity-token';
export const requestHashHeader = 'x-request-hash';

// Longer than a slow request takes, and too short to keep a token for later.
const maxAgeMs = 5 * 60_000;

const playKeyHash = toKeyHash(playSigningFingerprint);

// The verdict of a real app, signed by Google Play and installed from it, on a real phone.
const verdictSchema = z.object({
  requestDetails: z.object({
    requestPackageName: z.literal(appPackage),
    requestHash: z.string(),
    timestampMillis: z.coerce.number(),
  }),
  appIntegrity: z.object({
    appRecognitionVerdict: z.literal('PLAY_RECOGNIZED'),
    packageName: z.literal(appPackage),
    // The docs of Google do not say whether it is padded.
    certificateSha256Digest: z
      .array(z.string())
      .refine((digests) =>
        digests.some((digest) => digest.replace(/=+$/u, '') === playKeyHash),
      ),
  }),
  deviceIntegrity: z.object({
    deviceRecognitionVerdict: z
      .array(z.string())
      .refine((verdicts) => verdicts.includes('MEETS_DEVICE_INTEGRITY')),
  }),
  accountDetails: z.object({ appLicensingVerdict: z.literal('LICENSED') }),
});

// What Google read from a token, or null when it did not make the token. Throws when Google cannot be asked.
export type DecodeToken = (token: string) => Promise<unknown>;

// What a request is after the check: Google vouched for it, it must be refused, or Google could not be asked.
export type Integrity = 'proven' | 'refused' | 'unavailable';

export type CheckIntegrity = (
  path: string,
  headers: Headers | undefined,
) => Promise<Integrity>;

interface IntegrityDependencies {
  // Undefined without `PLAY_INTEGRITY_SERVICE_ACCOUNT`.
  decodeToken: DecodeToken | undefined;
  logger: FastifyBaseLogger;
}

// The part of the verdict that is not good, or undefined.
function findProblem(
  payload: unknown,
  requestHash: string | null,
): string | undefined {
  const verdict = verdictSchema.safeParse(payload);
  if (!verdict.success) return verdict.error.issues[0]?.path.join('.');

  const { requestDetails } = verdict.data;
  if (requestDetails.requestHash !== requestHash) return 'requestHash';
  if (Date.now() - requestDetails.timestampMillis > maxAgeMs) return 'age';
  return undefined;
}

export function createIntegrityCheck({
  decodeToken,
  logger,
}: IntegrityDependencies): CheckIntegrity {
  return async (path, headers) => {
    const about = { path, ip: headers?.get(clientIpHeader) };
    const token = headers?.get(integrityTokenHeader) ?? '';
    let problem: string | undefined = 'no token';
    if (token.length > 0) {
      try {
        if (!decodeToken) throw new Error('No key to ask Google with');
        const payload = await decodeToken(token);
        problem = findProblem(payload, headers?.get(requestHashHeader) ?? null);
      } catch (error) {
        // An error, as nobody can log in while it lasts.
        logger.error({ ...about, error }, 'Integrity check could not run');
        return 'unavailable';
      }
    }
    if (problem === undefined) return 'proven';

    logger.warn({ ...about, problem }, 'Integrity check failed');
    return 'refused';
  };
}
