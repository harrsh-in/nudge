import type { SecondaryStorage } from 'better-auth';
import type { FastifyBaseLogger } from 'fastify';

import { createHash } from 'node:crypto';

import { normalizeIP } from '@better-auth/core/utils/ip';
import { z } from 'zod';

import { appPackage } from '../../lib/app-package';
import { clientIpHeader } from '../../lib/client-ip';
import { secondsPerDay } from '../../lib/seconds-per-day';
import { playSigningFingerprints, toKeyHash } from '../auth/android-app';

// What the app sends, and what the auth route sets from the request it got.
export const integrityTokenHeader = 'x-integrity-token';
export const requestHashHeader = 'x-request-hash';

// Longer than a slow request takes, and too short to keep a token for later.
const maxAgeSeconds = 5 * 60;
// How often one address can have Google asked in a day, so that one client cannot use up the daily quota, which all users share.
const maxChecksPerDay = 200;

const playKeyHashes = new Set(playSigningFingerprints.map(toKeyHash));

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
        digests.some((digest) => playKeyHashes.has(digest.replace(/=+$/u, ''))),
      ),
  }),
  deviceIntegrity: z.object({
    deviceRecognitionVerdict: z
      .array(z.string())
      .refine((verdicts) => verdicts.includes('MEETS_DEVICE_INTEGRITY')),
  }),
  accountDetails: z.object({ appLicensingVerdict: z.literal('LICENSED') }),
});

// The optional verdicts, each turned on in Play Console. One that is missing or not evaluated fails this.
const riskSchema = z.object({
  deviceIntegrity: z.object({
    deviceRecognitionVerdict: z.array(z.string()),
    deviceAttributes: z.object({ sdkVersion: z.number() }),
    recentDeviceActivity: z.object({
      deviceActivityLevel: z.enum(['LEVEL_1', 'LEVEL_2', 'LEVEL_3', 'LEVEL_4']),
    }),
  }),
  environmentDetails: z.object({
    playProtectVerdict: z.enum([
      'NO_ISSUES',
      'NO_DATA',
      'POSSIBLE_RISK',
      'MEDIUM_RISK',
      'HIGH_RISK',
    ]),
    // Empty where Google does not evaluate it, such as on a device that is not a phone or tablet, so that passes.
    appAccessRiskVerdict: z.object({
      appsDetected: z.array(z.string()).default([]),
    }),
  }),
});

// More than 25 proofs in the last hour, which no person asks for.
const busyLevels = new Set(['LEVEL_3', 'LEVEL_4']);
// Off, or harmful apps found. On with no scan yet passes.
const riskyPlayProtect = new Set(['POSSIBLE_RISK', 'MEDIUM_RISK', 'HIGH_RISK']);
// Apps from outside Google Play that can see or control the screen, or draw over it. Those from Google Play or the phone maker pass, such as a screen recorder.
const riskyScreenApps = new Set(['UNKNOWN_CAPTURING', 'UNKNOWN_CONTROLLING']);
const overlayApps = 'UNKNOWN_OVERLAYS';
// From Android 13 on, strong integrity also means a security update within the last year.
const strongSdkVersion = 33;

// What Google read from a token, or null when it did not make the token. Throws when Google cannot be asked.
export type DecodeToken = (token: string) => Promise<unknown>;

// What a request is after the check: Google vouched for it, it is not from the real app, Play Protect is not content, another app can see, control or cover the screen, the phone lacks a security update, it asks too often, or there is no full verdict.
export type Integrity =
  | 'proven'
  | 'refused'
  | 'protect'
  | 'risky'
  | 'overlay'
  | 'outdated'
  | 'busy'
  | 'unavailable';

// [needsStrong] is for what changes the password or the email, or erases the account.
export type CheckIntegrity = (
  path: string,
  headers: Headers | undefined,
  needsStrong: boolean,
) => Promise<Integrity>;

interface IntegrityDependencies {
  // Undefined without `PLAY_INTEGRITY_SERVICE_ACCOUNT`.
  decodeToken: DecodeToken | undefined;
  // Counts the uses of a key in a window of some seconds from its first one.
  countUse: NonNullable<SecondaryStorage['increment']>;
  logger: FastifyBaseLogger;
}

// Why a request is refused, and the part of the verdict that caused it.
interface Problem {
  integrity: Exclude<Integrity, 'proven'>;
  field: string;
}

// Empty for null, which a token that Google did not make gives.
function fieldOf({ issues }: z.ZodError): string {
  const field = issues[0]?.path.join('.') ?? '';
  return field === '' ? 'token' : field;
}

const refused = (field: string): Problem => ({ integrity: 'refused', field });

// What the optional verdicts say against a real app, or undefined.
function findRisk(payload: unknown, needsStrong: boolean): Problem | undefined {
  const risk = riskSchema.safeParse(payload);
  if (!risk.success) {
    return { integrity: 'unavailable', field: fieldOf(risk.error) };
  }

  const { deviceIntegrity, environmentDetails } = risk.data;
  const { appAccessRiskVerdict, playProtectVerdict } = environmentDetails;
  if (riskyPlayProtect.has(playProtectVerdict)) {
    return { integrity: 'protect', field: 'playProtectVerdict' };
  }
  const { appsDetected } = appAccessRiskVerdict;
  if (appsDetected.some((app) => riskyScreenApps.has(app))) {
    return { integrity: 'risky', field: 'appAccessRiskVerdict' };
  }
  if (appsDetected.includes(overlayApps)) {
    return { integrity: 'overlay', field: 'appAccessRiskVerdict' };
  }
  if (
    needsStrong &&
    deviceIntegrity.deviceAttributes.sdkVersion >= strongSdkVersion &&
    !deviceIntegrity.deviceRecognitionVerdict.includes('MEETS_STRONG_INTEGRITY')
  ) {
    return { integrity: 'outdated', field: 'deviceRecognitionVerdict' };
  }
  return busyLevels.has(
    deviceIntegrity.recentDeviceActivity.deviceActivityLevel,
  )
    ? { integrity: 'busy', field: 'recentDeviceActivity' }
    : undefined;
}

// What is not good in what Google read from a token, or undefined.
function findProblem(
  payload: unknown,
  requestHash: string | null,
  needsStrong: boolean,
): Problem | undefined {
  const verdict = verdictSchema.safeParse(payload);
  if (!verdict.success) return refused(fieldOf(verdict.error));

  const { requestDetails } = verdict.data;
  if (requestDetails.requestHash !== requestHash) {
    return refused('requestHash');
  }
  return Date.now() - requestDetails.timestampMillis > maxAgeSeconds * 1000
    ? refused('age')
    : findRisk(payload, needsStrong);
}

export function createIntegrityCheck({
  decodeToken,
  countUse,
  logger,
}: IntegrityDependencies): CheckIntegrity {
  // Counted before Google is asked, so neither a used token nor a flood from one address reaches it.
  const findOveruse = async (
    token: string,
    ip: string,
  ): Promise<Problem | undefined> => {
    const tokenHash = createHash('sha256').update(token).digest('hex');
    if ((await countUse(`proof:${tokenHash}`, maxAgeSeconds)) > 1) {
      return refused('used token');
    }
    // One IPv6 network counts as one address.
    const checks = `checks:${normalizeIP(ip)}`;
    return (await countUse(checks, secondsPerDay)) > maxChecksPerDay
      ? { integrity: 'busy', field: 'ip' }
      : undefined;
  };

  return async (path, headers, needsStrong) => {
    const about = { path, ip: headers?.get(clientIpHeader) };
    const token = headers?.get(integrityTokenHeader) ?? '';
    let problem: Problem | undefined = refused('no token');
    if (token.length > 0) {
      try {
        if (!decodeToken) throw new Error('No key to ask Google with');
        problem =
          (await findOveruse(token, about.ip ?? '')) ??
          findProblem(
            await decodeToken(token),
            headers?.get(requestHashHeader) ?? null,
            needsStrong,
          );
      } catch (error) {
        // An error, as nobody can log in while it lasts.
        logger.error({ ...about, error }, 'Integrity check could not run');
        return 'unavailable';
      }
    }
    if (!problem) return 'proven';

    // An error when nobody may pass, as with a verdict that Play Console has off.
    logger[problem.integrity === 'unavailable' ? 'error' : 'warn'](
      { ...about, problem: problem.field },
      'Integrity check failed',
    );
    return problem.integrity;
  };
}
