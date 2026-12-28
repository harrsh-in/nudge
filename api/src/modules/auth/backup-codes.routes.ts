import type { Auth } from './auth';
import type { FastifyPluginAsync } from 'fastify';

import { fromNodeHeaders } from 'better-auth/node';

import { parseInput } from '../../lib/parse-input';
import { inPassword } from './password';
import { limitPerUser, requireUser } from './require-user';

// A password.
const maxBodyBytes = 1000;

// A wrong password counts too, so this also limits guessing.
const maxRequestsPerMinute = 5;

// The unused backup codes, for the password (user choice). Better Auth reads them only for the server, so this is the way to them.
export const backupCodeRoutes: FastifyPluginAsync<{ auth: Auth }> = async (
  fastify,
  { auth },
) => {
  requireUser(fastify, auth);
  await limitPerUser(fastify, maxRequestsPerMinute);

  fastify.post(
    '/',
    { bodyLimit: maxBodyBytes },
    async ({ body, headers, userId }) => {
      await auth.api.verifyPassword({
        headers: fromNodeHeaders(headers),
        body: { password: parseInput(inPassword, body) },
      });
      const { backupCodes } = await auth.api.viewBackupCodes({
        body: { userId },
      });
      return { backupCodes };
    },
  );
};
