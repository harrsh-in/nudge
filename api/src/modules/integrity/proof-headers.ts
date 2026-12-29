import type { FastifyRequest } from 'fastify';

import { createHash } from 'node:crypto';

import { fromNodeHeaders } from 'better-auth/node';

import { clientIpHeader } from '../../lib/client-ip';
import { requestHashHeader } from './integrity-check';

// The headers of a request, with what the check of its proof reads: the address of the client, and the hash of what the app put into its proof for Google, taken from what arrived, so a client cannot fake it.
export function proofHeaders(
  { headers, ip, method, url }: FastifyRequest,
  body: string,
): Headers {
  const proofed = fromNodeHeaders(headers);
  // With a login the proof is made for it too, so it works for no other account.
  const { authorization } = headers;
  const content = [method, url, body, authorization]
    .filter((part) => part !== undefined)
    .join('\n');
  proofed.set(clientIpHeader, ip);
  proofed.set(
    requestHashHeader,
    createHash('sha256').update(content).digest('hex'),
  );
  return proofed;
}
