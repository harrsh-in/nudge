import type { CheckIntegrity } from './integrity-check';
import type { FastifyInstance, FastifyRequest } from 'fastify';

import { AppError } from '../../lib/errors';
import { proofHeaders } from './proof-headers';
import { integrityRefusals } from './refusals';

declare module 'fastify' {
  interface FastifyRequest {
    // The JSON body as it came, which is what the app's proof is made for. Empty outside the plugins that `requireProof` guards.
    rawBody: string;
  }
}

// For a plugin with a route that needs a proof of Google Play. The hook it returns goes on that route as `preValidation`, which runs after the sign-in guard and the rate limit.
export function requireProof(
  fastify: FastifyInstance,
  checkIntegrity: CheckIntegrity,
) {
  const parseJson = fastify.getDefaultJsonParser('error', 'error');
  fastify.decorateRequest('rawBody', '');
  fastify.removeContentTypeParser('application/json');
  fastify.addContentTypeParser<string>(
    'application/json',
    { parseAs: 'string' },
    (request, body, done) => {
      request.rawBody = body;
      void parseJson(request, body, done);
    },
  );

  return async (request: FastifyRequest): Promise<void> => {
    const integrity = await checkIntegrity(
      request.routeOptions.url ?? '',
      proofHeaders(request, request.rawBody),
    );
    if (integrity === 'proven') return;

    const [statusCode, code, message] = integrityRefusals[integrity];
    throw new AppError(code, message, statusCode);
  };
}
