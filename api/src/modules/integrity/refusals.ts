import type { Integrity } from './integrity-check';

// The status, code and message of a refused request, the same for Better Auth and the other routes.
export const integrityRefusals = {
  refused: [403, 'INTEGRITY_FAILED', 'The app could not be verified'],
  busy: [429, 'TOO_MANY_CHECKS', 'Too many tries'],
  // Nobody gets in without the check (user choice).
  unavailable: [503, 'INTEGRITY_UNAVAILABLE', 'The app could not be checked'],
} as const satisfies Record<
  Exclude<Integrity, 'proven'>,
  readonly [number, string, string]
>;
