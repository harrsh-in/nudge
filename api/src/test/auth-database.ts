import { migrate } from 'drizzle-orm/pglite/migrator';
import { afterAll, beforeAll, beforeEach } from 'vitest';

import { users } from '../db/schemas';
import { postgresAdapter } from '../modules/auth/postgres-adapter';
import { createAuthClient } from './auth-client';
import { buildTestApp } from './build-test-app';
import { createTestDatabase } from './test-database';

// The app with Better Auth on a real Postgres, so its tables are the ones of the migration. No user is left from the test before.
export function useAuthDatabase() {
  const { client, database } = createTestDatabase();
  beforeAll(async () => migrate(database, { migrationsFolder: 'drizzle' }));
  beforeEach(async () => {
    await database.delete(users);
  });
  afterAll(async () => client.close());

  let requestCount = 0;
  return {
    database,
    // A new address each time, so only a test of a rate limit meets one.
    nextAddress: () => {
      requestCount += 1;
      return `10.0.${Math.floor(requestCount / 250)}.${requestCount % 250}`;
    },
    buildAuthApp: () => {
      const testApp = buildTestApp(
        database,
        undefined,
        undefined,
        postgresAdapter(database),
      );
      return { ...testApp, ...createAuthClient(testApp.app, testApp.emails) };
    },
  };
}
