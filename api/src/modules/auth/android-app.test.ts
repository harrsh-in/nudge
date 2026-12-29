import { readFileSync } from 'node:fs';

import { describe, expect, it } from 'vitest';
import { z } from 'zod';

import {
  playSigningFingerprints,
  signingFingerprints,
  toAppOrigin,
  trustedFingerprints,
} from './android-app';

const websiteSchema = z.tuple([
  z.object({
    target: z.object({ sha256_cert_fingerprints: z.array(z.string()) }),
  }),
]);

describe('android app', () => {
  // The same form as the example of the Android docs: base64url with no padding.
  it('names a signing key as an origin', () => {
    expect(toAppOrigin(`FB:FF:${'00:'.repeat(29)}00`)).toBe(
      `android:apk-key-hash:-_8${'A'.repeat(40)}`,
    );
  });

  it('trusts only the keys of Google Play on the real server', () => {
    expect(trustedFingerprints('production')).toEqual(playSigningFingerprints);
    expect(trustedFingerprints('development')).toEqual(signingFingerprints);
  });

  it('has the same signing keys as the website names', () => {
    const [statement] = websiteSchema.parse(
      JSON.parse(
        readFileSync('../web/public/.well-known/assetlinks.json', 'utf8'),
      ),
    );

    expect(statement.target.sha256_cert_fingerprints).toEqual(
      signingFingerprints,
    );
  });
});
