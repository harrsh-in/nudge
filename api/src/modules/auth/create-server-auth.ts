import type { ApiEnv } from '../../config';
import type { Database } from '../../db';
import type { CheckIntegrity } from '../integrity/integrity-check';
import type { PlayApi } from '../purchases/play-api';
import type { Redis } from 'ioredis';
import type { Logger } from 'pino';

import { redisStorage } from '@better-auth/redis-storage';

import { createEmailSender } from '../../lib/email';
import { createGoogleDecoder } from '../integrity/google-decoder';
import { createIntegrityCheck } from '../integrity/integrity-check';
import { createAuth } from './auth';
import { postgresAdapter } from './postgres-adapter';

interface ServerAuthDependencies {
  env: ApiEnv;
  database: Database;
  redis: Redis;
  // Undefined without `PLAY_BILLING_SERVICE_ACCOUNT`.
  play: PlayApi | undefined;
  logger: Logger;
}

// The auth of the server with its real services, and the check of the proofs, which other routes use too.
export const createServerAuth = ({
  env,
  database,
  redis,
  play,
  logger,
}: ServerAuthDependencies) => {
  const account = env.PLAY_INTEGRITY_SERVICE_ACCOUNT;
  const authLogger = logger.child({ module: 'auth' });
  const storage = redisStorage({ client: redis, keyPrefix: 'nudge:auth:' });

  // Only the real server checks. A build put on a phone from this computer is not from Google Play.
  const checkIntegrity: CheckIntegrity =
    env.NODE_ENV === 'production'
      ? createIntegrityCheck({
          decodeToken: account && createGoogleDecoder(account),
          countUse: async (key, seconds) => storage.increment(key, seconds),
          logger: authLogger,
        })
      : async () => Promise.resolve('proven');

  const auth = createAuth({
    env,
    database: postgresAdapter(database),
    secondaryStorage: storage,
    sendEmail: createEmailSender(env),
    checkIntegrity,
    billing: { database, play },
    logger: authLogger,
  });
  return { auth, checkIntegrity };
};
