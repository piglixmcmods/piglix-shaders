import { describe, expect, it, beforeEach } from 'vitest';
import {
  FirebaseAuthError,
  resetFirebaseKeyCacheForTests,
  verifyFirebaseIdToken,
} from '../src/auth/firebase_auth.js';

function toBase64Url(bytes: Uint8Array): string {
  let binary = '';
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function encodeJsonBase64Url(obj: unknown): string {
  return toBase64Url(new TextEncoder().encode(JSON.stringify(obj)));
}

async function createTestRsaIdentity(kid = 'test-key-1') {
  const keyPair = (await crypto.subtle.generateKey(
    {
      name: 'RSASSA-PKCS1-v1_5',
      modulusLength: 2048,
      publicExponent: new Uint8Array([1, 0, 1]),
      hash: 'SHA-256',
    },
    true,
    ['sign', 'verify'],
  )) as CryptoKeyPair;
  const pubJwk = (await crypto.subtle.exportKey('jwk', keyPair.publicKey)) as JsonWebKey;
  return {
    kid,
    privateKey: keyPair.privateKey,
    jwk: {
      kty: 'RSA',
      kid,
      n: pubJwk.n!,
      e: pubJwk.e!,
    },
  };
}

async function signJwt(
  payload: Record<string, unknown>,
  privateKey: CryptoKey,
  kid = 'test-key-1',
): Promise<string> {
  const header = { alg: 'RS256', typ: 'JWT', kid };
  const signingInput = `${encodeJsonBase64Url(header)}.${encodeJsonBase64Url(payload)}`;
  const sig = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    privateKey,
    new TextEncoder().encode(signingInput),
  );
  return `${signingInput}.${toBase64Url(new Uint8Array(sig))}`;
}

describe('Firebase RS256 ID Token verification', () => {
  beforeEach(() => {
    resetFirebaseKeyCacheForTests();
  });

  it('verifies a valid anonymous Firebase ID token', async () => {
    const id = await createTestRsaIdentity();
    const now = 1_800_000_000;
    const token = await signJwt(
      {
        iss: 'https://securetoken.google.com/shader-generator-for-mcpe',
        aud: 'shader-generator-for-mcpe',
        sub: 'anon-uid-123',
        auth_time: now - 10,
        iat: now - 10,
        exp: now + 3600,
        firebase: { sign_in_provider: 'anonymous' },
      },
      id.privateKey,
      id.kid,
    );

    const verified = await verifyFirebaseIdToken(token, 'shader-generator-for-mcpe', {
      jwkFetcher: async () => ({ keys: [id.jwk], maxAgeSeconds: 300 }),
      nowSeconds: now,
    });

    expect(verified.uid).toBe('anon-uid-123');
    expect(verified.signInProvider).toBe('anonymous');
  });

  it('rejects expired, wrong-issuer, wrong-audience, non-anonymous, unknown-kid, and tampered JWTs', async () => {
    const id = await createTestRsaIdentity('kid-a');
    const fetcher = async () => ({ keys: [id.jwk], maxAgeSeconds: 300 });
    const now = 1_800_000_000;

    const expired = await signJwt(
      {
        iss: 'https://securetoken.google.com/shader-generator-for-mcpe',
        aud: 'shader-generator-for-mcpe',
        sub: 'anon-uid-123',
        auth_time: now - 7200,
        iat: now - 7200,
        exp: now - 10,
        firebase: { sign_in_provider: 'anonymous' },
      },
      id.privateKey,
      id.kid,
    );
    await expect(
      verifyFirebaseIdToken(expired, 'shader-generator-for-mcpe', {
        jwkFetcher: fetcher,
        nowSeconds: now,
      }),
    ).rejects.toMatchObject({ code: 'TOKEN_EXPIRED' });

    const wrongIssuer = await signJwt(
      {
        iss: 'https://evil.example.com/shader-generator-for-mcpe',
        aud: 'shader-generator-for-mcpe',
        sub: 'anon-uid-123',
        auth_time: now - 10,
        iat: now - 10,
        exp: now + 3600,
        firebase: { sign_in_provider: 'anonymous' },
      },
      id.privateKey,
      id.kid,
    );
    await expect(
      verifyFirebaseIdToken(wrongIssuer, 'shader-generator-for-mcpe', {
        jwkFetcher: fetcher,
        nowSeconds: now,
      }),
    ).rejects.toMatchObject({ code: 'INVALID_ISSUER' });

    const wrongAud = await signJwt(
      {
        iss: 'https://securetoken.google.com/shader-generator-for-mcpe',
        aud: 'wrong-project',
        sub: 'anon-uid-123',
        auth_time: now - 10,
        iat: now - 10,
        exp: now + 3600,
        firebase: { sign_in_provider: 'anonymous' },
      },
      id.privateKey,
      id.kid,
    );
    await expect(
      verifyFirebaseIdToken(wrongAud, 'shader-generator-for-mcpe', {
        jwkFetcher: fetcher,
        nowSeconds: now,
      }),
    ).rejects.toMatchObject({ code: 'INVALID_AUDIENCE' });

    const nonAnon = await signJwt(
      {
        iss: 'https://securetoken.google.com/shader-generator-for-mcpe',
        aud: 'shader-generator-for-mcpe',
        sub: 'google-user-1',
        auth_time: now - 10,
        iat: now - 10,
        exp: now + 3600,
        firebase: { sign_in_provider: 'google.com' },
      },
      id.privateKey,
      id.kid,
    );
    await expect(
      verifyFirebaseIdToken(nonAnon, 'shader-generator-for-mcpe', {
        jwkFetcher: fetcher,
        nowSeconds: now,
      }),
    ).rejects.toMatchObject({ code: 'INVALID_SIGN_IN_PROVIDER', status: 403 });

    const unknownKid = await signJwt(
      {
        iss: 'https://securetoken.google.com/shader-generator-for-mcpe',
        aud: 'shader-generator-for-mcpe',
        sub: 'anon-uid-123',
        auth_time: now - 10,
        iat: now - 10,
        exp: now + 3600,
        firebase: { sign_in_provider: 'anonymous' },
      },
      id.privateKey,
      'missing-kid',
    );
    await expect(
      verifyFirebaseIdToken(unknownKid, 'shader-generator-for-mcpe', {
        jwkFetcher: fetcher,
        nowSeconds: now,
      }),
    ).rejects.toBeInstanceOf(FirebaseAuthError);

    const valid = await signJwt(
      {
        iss: 'https://securetoken.google.com/shader-generator-for-mcpe',
        aud: 'shader-generator-for-mcpe',
        sub: 'anon-uid-123',
        auth_time: now - 10,
        iat: now - 10,
        exp: now + 3600,
        firebase: { sign_in_provider: 'anonymous' },
      },
      id.privateKey,
      id.kid,
    );
    const parts = valid.split('.');
    const tamperedPayload = encodeJsonBase64Url({
      iss: 'https://securetoken.google.com/shader-generator-for-mcpe',
      aud: 'shader-generator-for-mcpe',
      sub: 'spoofed-uid',
      auth_time: now - 10,
      iat: now - 10,
      exp: now + 3600,
      firebase: { sign_in_provider: 'anonymous' },
    });
    await expect(
      verifyFirebaseIdToken(`${parts[0]}.${tamperedPayload}.${parts[2]}`, 'shader-generator-for-mcpe', {
        jwkFetcher: fetcher,
        nowSeconds: now,
      }),
    ).rejects.toMatchObject({ code: 'INVALID_TOKEN' });
  });

  it('refreshes warm JWK cache on key rotation when cooldown passes', async () => {
    const key1 = await createTestRsaIdentity('kid-1');
    const key2 = await createTestRsaIdentity('kid-2');

    let fetchCount = 0;
    const jwkFetcher = async () => {
      fetchCount += 1;
      if (fetchCount === 1) {
        return { keys: [key1.jwk], maxAgeSeconds: 3600 };
      }
      return { keys: [key1.jwk, key2.jwk], maxAgeSeconds: 3600 };
    };

    const t0 = 1_800_000_000;
    const tok1 = await signJwt(
      {
        iss: 'https://securetoken.google.com/shader-generator-for-mcpe',
        aud: 'shader-generator-for-mcpe',
        sub: 'uid-rot-1',
        auth_time: t0 - 5,
        iat: t0 - 5,
        exp: t0 + 3600,
        firebase: { sign_in_provider: 'anonymous' },
      },
      key1.privateKey,
      'kid-1',
    );
    await verifyFirebaseIdToken(tok1, 'shader-generator-for-mcpe', {
      jwkFetcher,
      nowSeconds: t0,
    });
    expect(fetchCount).toBe(1);

    // Within TTL (still 3600s!), key rotates to kid-2 after 20s cooldown
    const t1 = t0 + 20;
    const tok2 = await signJwt(
      {
        iss: 'https://securetoken.google.com/shader-generator-for-mcpe',
        aud: 'shader-generator-for-mcpe',
        sub: 'uid-rot-1',
        auth_time: t1 - 5,
        iat: t1 - 5,
        exp: t1 + 3600,
        firebase: { sign_in_provider: 'anonymous' },
      },
      key2.privateKey,
      'kid-2',
    );
    const verified2 = await verifyFirebaseIdToken(tok2, 'shader-generator-for-mcpe', {
      jwkFetcher,
      nowSeconds: t1,
    });
    expect(fetchCount).toBe(2);
    expect(verified2.uid).toBe('uid-rot-1');
  });
});
