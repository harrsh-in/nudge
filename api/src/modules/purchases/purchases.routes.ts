import type { Auth } from '../auth/auth';
import type { CheckIntegrity } from '../integrity/integrity-check';
import type { PurchaseDependencies } from './purchases.service';
import type { FastifyPluginAsync, FastifyRequest } from 'fastify';

import { purchaseSchema } from '../../contracts/purchase';
import { parseInput } from '../../lib/parse-input';
import { limitPerUser, requireUser } from '../auth/require-user';
import { requireProof } from '../integrity/require-proof';
import { getEntitlement, linkPurchase } from './purchases.service';

// A purchase token and a product id.
const maxBodyBytes = 10_000;

// The app reports a purchase once, and reads the state at each start.
const maxRequestsPerMinute = 30;

export const purchaseRoutes: FastifyPluginAsync<
  PurchaseDependencies & { auth: Auth; checkIntegrity: CheckIntegrity }
> = async (fastify, { auth, checkIntegrity, database, play }) => {
  requireUser(fastify, auth);
  await limitPerUser(fastify, maxRequestsPerMinute);

  const answer = async ({ userId, log }: FastifyRequest) => ({
    entitlement: await getEntitlement({ database, play }, userId, log),
  });

  fastify.get('/entitlement', answer);

  const preValidation = requireProof(fastify, checkIntegrity);
  fastify.post(
    '/',
    { bodyLimit: maxBodyBytes, preValidation },
    async (request) => {
      await linkPurchase(
        { database, play },
        request.userId,
        parseInput(purchaseSchema, request.body),
      );
      return answer(request);
    },
  );
};
