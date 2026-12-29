import type { Integrity } from './integrity-check';

// The status, code and message of a refused request, the same for Better Auth and the other routes.
export const integrityRefusals = {
  refused: [403, 'INTEGRITY_FAILED', 'The app could not be verified'],
  old: [426, 'FORCE_UPDATE_REQUIRED', 'Update the app to go on'],
  protect: [403, 'PLAY_PROTECT', 'Play Protect is off or found harmful apps'],
  risky: [403, 'RISKY_APP', 'An app can see or control the screen'],
  overlay: [403, 'OVERLAY_APP', 'An app can draw over the screen'],
  outdated: [403, 'OLD_SECURITY_UPDATE', 'The phone needs a security update'],
  busy: [429, 'TOO_MANY_CHECKS', 'Too many tries'],
  // Nobody gets in without the check (user choice).
  unavailable: [503, 'INTEGRITY_UNAVAILABLE', 'The app could not be checked'],
} as const satisfies Record<
  Exclude<Integrity, 'proven'>,
  readonly [number, string, string]
>;
