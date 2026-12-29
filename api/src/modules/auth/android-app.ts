import type { ApiEnv } from '../../config';

// The Android app that passkeys and the proofs of Google Play belong to.

// The domain whose /.well-known/assetlinks.json names the app (web/public).
export const passkeyDomain = 'nudge.harrsh.com';

// The SHA-256 fingerprint of the key of Google Play, which signs the app people install from there.
export const playSigningFingerprint =
  'FC:C6:4B:8D:E9:2A:28:AA:E6:77:25:DE:C5:E4:71:F7:0A:CA:0B:BC:B7:EA:FD:26:B1:EC:0E:3C:F9:2D:F8:49';

// The fingerprints of all keys that sign the app. assetlinks.json has the same, and a test compares the two.
export const signingFingerprints = [
  // Debug builds.
  'B1:4A:5E:B8:76:B5:AC:86:07:9E:69:DA:B1:50:6C:2B:10:A4:C9:09:00:CB:B6:0F:02:8E:1A:D0:48:91:4D:4A',
  // Our upload key, which signs a release build made on this computer.
  '89:A6:8D:E8:4C:0A:E2:3F:8F:66:71:04:42:97:06:89:F4:D2:E5:D7:77:D9:AA:F5:3F:39:A4:0C:20:00:BF:75',
  playSigningFingerprint,
];

// The real server takes a passkey only from the app of Google Play.
export const trustedFingerprints = (environment: ApiEnv['NODE_ENV']) =>
  environment === 'production' ? [playSigningFingerprint] : signingFingerprints;

// A fingerprint as Android and Google Play write it: base64url with no padding.
export const toKeyHash = (fingerprint: string) =>
  Buffer.from(fingerprint.replaceAll(':', ''), 'hex').toString('base64url');

// How Android names an app as the origin of a passkey.
export const toAppOrigin = (fingerprint: string) =>
  `android:apk-key-hash:${toKeyHash(fingerprint)}`;
