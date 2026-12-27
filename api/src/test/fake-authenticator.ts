import { Buffer } from 'node:buffer';
import {
  createHash,
  generateKeyPairSync,
  randomBytes,
  sign,
} from 'node:crypto';

import { isoCBOR } from '@simplewebauthn/server/helpers';

import { passkeyDomain } from '../modules/auth/android-app';

// The flags of WebAuthn: the user is there, was checked, and a new key comes with the answer.
const userPresent = 0x01;
const userVerified = 0x04;
const keyAttached = 0x40;

const hash = (content: string | Buffer) =>
  createHash('sha256').update(content).digest();
const encoded = (content: Uint8Array) =>
  Buffer.from(content).toString('base64url');

// The password manager of a phone: it makes one passkey, and signs with it.
export function createFakeAuthenticator(origin: string) {
  const { privateKey, publicKey } = generateKeyPairSync('ec', {
    namedCurve: 'P-256',
  });
  const credentialId = randomBytes(16);
  let useCount = 0;

  const clientData = (type: string, challenge: string, from: string) =>
    Buffer.from(JSON.stringify({ type, challenge, origin: from }));
  const authenticatorData = (flags: number, extra = Buffer.alloc(0)) => {
    const counter = Buffer.alloc(4);
    counter.writeUInt32BE(useCount);
    return Buffer.concat([
      hash(passkeyDomain),
      Buffer.from([flags]),
      counter,
      extra,
    ]);
  };
  const answer = (response: Record<string, unknown>) => ({
    id: encoded(credentialId),
    rawId: encoded(credentialId),
    type: 'public-key',
    clientExtensionResults: {},
    response,
  });

  return {
    create(challenge: string, { isVerified = true, from = origin } = {}) {
      const { x: across = '', y: up = '' } = publicKey.export({
        format: 'jwk',
      });
      // The key in the form of COSE: an elliptic curve key for ES256.
      const key = isoCBOR.encode(
        new Map<number, number | Uint8Array>([
          [1, 2],
          [3, -7],
          [-1, 1],
          [-2, Buffer.from(across, 'base64url')],
          [-3, Buffer.from(up, 'base64url')],
        ]),
      );
      const flags = userPresent + keyAttached + (isVerified ? userVerified : 0);
      const attested = Buffer.concat([
        Buffer.alloc(16),
        Buffer.from([0, credentialId.length]),
        credentialId,
        key,
      ]);
      const attestation = isoCBOR.encode(
        new Map<string, string | Map<string, string> | Uint8Array>([
          ['fmt', 'none'],
          ['attStmt', new Map<string, string>()],
          ['authData', new Uint8Array(authenticatorData(flags, attested))],
        ]),
      );
      return answer({
        clientDataJSON: encoded(clientData('webauthn.create', challenge, from)),
        attestationObject: encoded(attestation),
        transports: ['internal'],
      });
    },
    get(challenge: string, { isVerified = true, from = origin } = {}) {
      useCount += 1;
      const signed = authenticatorData(
        userPresent + (isVerified ? userVerified : 0),
      );
      const client = clientData('webauthn.get', challenge, from);
      return answer({
        clientDataJSON: encoded(client),
        authenticatorData: encoded(signed),
        signature: encoded(
          sign('sha256', Buffer.concat([signed, hash(client)]), privateKey),
        ),
      });
    },
  };
}
