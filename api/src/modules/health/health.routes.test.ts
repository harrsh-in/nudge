import { beforeAll, describe, expect, it } from 'vitest';

import { buildTestApp } from '../../test/build-test-app';
import { createTestDatabase } from '../../test/test-database';

describe('GET /health', () => {
  const { client, database } = createTestDatabase();
  // The start of Postgres takes longer than a test may, when the computer is busy.
  beforeAll(async () => client.waitReady);

  it('works until Postgres stops, and has a limit', async () => {
    const { app } = buildTestApp(database);
    const readStatus = async () => (await app.inject('/health')).statusCode;

    expect(await readStatus()).toBe(200);
    await client.close();
    expect(await readStatus()).toBe(500);

    await Promise.all(Array.from({ length: 28 }, readStatus));
    expect(await readStatus()).toBe(429);
    await app.close();
  });
});
