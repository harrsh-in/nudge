import { DrizzleQueryError } from 'drizzle-orm/errors';
import { gaxios } from 'google-auth-library';
import { expect, it } from 'vitest';

import { serializeError } from './logger';

it('leaves the saved values out of a logged database error', () => {
  const error = new DrizzleQueryError(
    'insert into users',
    ['password-hash'],
    // What Postgres says when two sign-ups with one email come at the same time.
    Object.assign(new Error('duplicate key'), {
      detail: 'Key (email)=(asha@example.com) already exists.',
    }),
  );
  const logged = JSON.stringify(serializeError(error));

  expect(logged).toContain('duplicate key');
  expect(logged).not.toContain('password-hash');
  expect(logged).not.toContain('asha@example.com');
});

it('leaves the signed request out of a logged Google error', () => {
  const error = new gaxios.GaxiosError('invalid_grant', {
    url: new URL('https://oauth2.googleapis.com/token'),
    headers: new Headers(),
    data: 'assertion=signed-request',
  });
  const logged = JSON.stringify(serializeError(error));

  expect(logged).toContain('invalid_grant');
  expect(logged).not.toContain('signed-request');
});
