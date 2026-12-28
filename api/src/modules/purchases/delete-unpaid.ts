import type { Database } from '../../db';
import type { Auth } from '../auth/auth';
import type { ReadNotifications } from './notifications';
import type { FastifyBaseLogger } from 'fastify';

import { and, eq, inArray, isNull, lt, notExists } from 'drizzle-orm';

import { purchases, users } from '../../db/schemas';

// An account is only for Pro, and has this long to pay (user choice).
const payWithinMs = 48 * 60 * 60 * 1000;

interface CleanupDependencies {
  auth: Auth;
  database: Database;
  logger: FastifyBaseLogger;
}

// Deletes the accounts that did not pay in time. A waiting notification can hold a payment, so all are read first, and a failed read deletes nothing.
export async function deleteUnpaid(
  { auth, database, logger }: CleanupDependencies,
  read: ReadNotifications,
): Promise<void> {
  let count;
  do count = await read();
  while (count > 0);

  const isUnpaid = and(
    lt(users.createdAt, new Date(Date.now() - payWithinMs)),
    isNull(users.proGrantedAt),
    isNull(users.blockedAt),
    notExists(
      database.select().from(purchases).where(eq(purchases.userId, users.id)),
    ),
  );
  // The rows stay locked until the delete, so a payment is either saved before the second look or waits until the account is gone. The foreign keys delete all rows of the user.
  const deleted = await database.transaction(async (transaction) => {
    const locked = await transaction
      .select({ id: users.id })
      .from(users)
      .where(isUnpaid)
      .for('update');
    if (locked.length === 0) return [];
    // A new statement, so it sees what was saved while the locks were taken.
    return transaction
      .delete(users)
      .where(
        and(
          inArray(
            users.id,
            locked.map(({ id }) => id),
          ),
          isUnpaid,
        ),
      )
      .returning({ id: users.id });
  });
  if (deleted.length === 0) return;

  // The logins that Redis holds.
  const { internalAdapter } = await auth.$context;
  for (const { id } of deleted) await internalAdapter.deleteUserSessions(id);
  logger.info({ count: deleted.length }, 'Deleted accounts that did not pay');
}
