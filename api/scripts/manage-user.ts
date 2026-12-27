import { z } from 'zod';

import { parseEnv } from '../src/config';
import { connectRedis } from '../src/lib/redis';
import { eraseAccount } from '../src/modules/auth/erase-account';
import { findUserId } from '../src/modules/auth/find-user-id';
import { setBlocked } from '../src/modules/auth/set-blocked';
import { turnOffTwoStep } from '../src/modules/auth/turn-off-two-step';
import { stopRenewals } from '../src/modules/purchases/purchases.service';
import { createServices } from '../src/services';

// Run by scripts/manage.sh: `block <email>`, `unblock <email>`, `delete <email>` or `two-step-off <email>`.
const [command, email] = z
  .tuple([
    z.enum(['block', 'unblock', 'delete', 'two-step-off']),
    z.email().toLowerCase(),
  ])
  .parse(process.argv.slice(2));

const env = parseEnv(process.env);
const { logger, database, pool, redis, play, auth } = createServices(env);

try {
  await connectRedis(redis, env.REDIS_STARTUP_RETRY_WINDOW_MS);
  const findUser = {
    block: async () => setBlocked(auth, email, true),
    unblock: async () => setBlocked(auth, email, false),
    delete: async () => findUserId(auth, email),
    'two-step-off': async () => turnOffTwoStep(auth, email),
  }[command];
  const userId = await findUser();
  if (userId === undefined) throw new Error('No account has this email.');
  // A block stands even when this fails, so run it again then.
  if (command === 'block' || command === 'delete') {
    await stopRenewals({ database, play }, userId, {
      isFinal: command === 'delete',
    });
  }
  if (command === 'delete') await eraseAccount(auth, userId);
  logger.info(`Done: ${command}`);
} finally {
  redis.disconnect();
  await pool.end();
}
