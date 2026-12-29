// The auth route writes the address Fastify saw into this header, so a client cannot fake its own.
export const clientIpHeader = 'x-client-ip';
