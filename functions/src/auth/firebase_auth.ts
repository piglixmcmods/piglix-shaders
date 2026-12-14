export interface VerifiedFirebaseUser {
  uid: string;
  issuer: string;
  audience: string;
  expiresAt: number;
  issuedAt: number;
  signInProvider: string;
}

export interface JwkKey {
  kty: string;
  kid: string;
  use?: string;
  alg?: string;
  n: string;
  e: string;
}

export interface JwkSetResponse {
  keys: JwkKey[];
}

export type JwkFetcher = () => Promise<{
  keys: JwkKey[];
  maxAgeSeconds: number;
}>;

export class FirebaseAuthError extends Error {
  readonly code: string;
  readonly status: number;

  constructor(code: string, message: string, status = 401) {
    super(message);
    this.name = 'FirebaseAuthError';
    this.code = code;
    this.status = status;
  }
}

const GOOGLE_JWK_URL =
  'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com';
const MAX_JWT_CHARS = 8192;
const KEY_REFRESH_COOLDOWN_MS = 15_000;

let cachedKeys: Map<string, CryptoKey> | null = null;
let cacheExpiresAtMs = 0;
let lastKeyFetchMs = 0;

function base64UrlToUint8Array(input: string): Uint8Array {
  const normalized = input.replace(/-/g, '+').replace(/_/g, '/');
  const pad = normalized.length % 4 === 0 ? '' : '='.repeat(4 - (normalized.length % 4));
  const binary = atob(normalized + pad);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

function decodeJwtJsonPart(part: string): Record<string, unknown> {
  const bytes = base64UrlToUint8Array(part);
  const text = new TextDecoder().decode(bytes);
  const parsed = JSON.parse(text);
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    throw new FirebaseAuthError('INVALID_TOKEN', 'Malformed JWT JSON section');
  }
  return parsed as Record<string, unknown>;
}

function parseMaxAge(cacheControl: string | null): number {
  if (!cacheControl) return 300;
  const match = /max-age=(\d+)/i.exec(cacheControl);
  if (!match) return 300;
  const parsed = Number.parseInt(match[1], 10);
  return Number.isFinite(parsed) && parsed > 0 ? Math.min(parsed, 86400) : 300;
}

async function defaultJwkFetcher(): Promise<{ keys: JwkKey[]; maxAgeSeconds: number }> {
  const res = await fetch(GOOGLE_JWK_URL, { method: 'GET' });
  if (!res.ok) {
    throw new FirebaseAuthError(
      'AUTH_KEY_FETCH_FAILED',
      'Unable to fetch Google token verification keys',
      503,
    );
  }
  const body = (await res.json()) as JwkSetResponse;
  if (!body || !Array.isArray(body.keys)) {
    throw new FirebaseAuthError('AUTH_KEY_INVALID', 'Invalid Google JWK response', 503);
  }
  return {
    keys: body.keys,
    maxAgeSeconds: parseMaxAge(res.headers.get('cache-control')),
  };
}

async function importRsaKeys(keys: JwkKey[]): Promise<Map<string, CryptoKey>> {
  const map = new Map<string, CryptoKey>();
  for (const jwk of keys) {
    if (!jwk.kid || jwk.kty !== 'RSA') continue;
    const cryptoKey = await crypto.subtle.importKey(
      'jwk',
      {
        kty: jwk.kty,
        n: jwk.n,
        e: jwk.e,
        alg: 'RS256',
        ext: true,
      },
      {
        name: 'RSASSA-PKCS1-v1_5',
        hash: 'SHA-256',
      },
      false,
      ['verify'],
    );
    map.set(jwk.kid, cryptoKey);
  }
  return map;
}

async function getVerificationKey(
  kid: string,
  fetcher: JwkFetcher,
  nowMs: number,
): Promise<CryptoKey | null> {
  if (cachedKeys && nowMs < cacheExpiresAtMs) {
    const hit = cachedKeys.get(kid);
    if (hit) return hit;
    // Unknown kid while cache is warm: allow immediate rotation refresh once per cooldown window
    if (nowMs - lastKeyFetchMs < KEY_REFRESH_COOLDOWN_MS) {
      return null;
    }
  }

  const fetched = await fetcher();
  cachedKeys = await importRsaKeys(fetched.keys);
  lastKeyFetchMs = nowMs;
  cacheExpiresAtMs = nowMs + fetched.maxAgeSeconds * 1000;
  return cachedKeys.get(kid) ?? null;
}

export function resetFirebaseKeyCacheForTests(): void {
  cachedKeys = null;
  cacheExpiresAtMs = 0;
  lastKeyFetchMs = 0;
}

export function extractBearerToken(request: Request): string | null {
  const auth = request.headers.get('Authorization') ?? request.headers.get('authorization');
  if (!auth || auth.length > MAX_JWT_CHARS) return null;
  const match = /^Bearer\s+([A-Za-z0-9\-_]+\.[A-Za-z0-9\-_]+\.[A-Za-z0-9\-_]+)$/.exec(auth.trim());
  return match ? match[1] : null;
}

export async function verifyFirebaseIdToken(
  token: string,
  expectedProjectId: string,
  options?: {
    jwkFetcher?: JwkFetcher;
    nowSeconds?: number;
    requireAnonymousProvider?: boolean;
  },
): Promise<VerifiedFirebaseUser> {
  if (!expectedProjectId || !expectedProjectId.trim()) {
    throw new FirebaseAuthError('SERVER_AUTH_MISCONFIG', 'Missing FIREBASE_PROJECT_ID', 500);
  }
  if (!token || token.length > MAX_JWT_CHARS) {
    throw new FirebaseAuthError('INVALID_TOKEN', 'Malformed JWT size');
  }

  const parts = token.split('.');
  if (parts.length !== 3) {
    throw new FirebaseAuthError('INVALID_TOKEN', 'Malformed JWT format');
  }

  const [headerPart, payloadPart, sigPart] = parts;
  let header: Record<string, unknown>;
  let payload: Record<string, unknown>;
  try {
    header = decodeJwtJsonPart(headerPart);
    payload = decodeJwtJsonPart(payloadPart);
  } catch (err) {
    if (err instanceof FirebaseAuthError) throw err;
    throw new FirebaseAuthError('INVALID_TOKEN', 'Invalid JWT encoding');
  }

  if (header.alg !== 'RS256' || typeof header.kid !== 'string' || !header.kid.trim()) {
    throw new FirebaseAuthError('INVALID_TOKEN', 'Unsupported JWT algorithm or key ID');
  }

  const nowSeconds = options?.nowSeconds ?? Math.floor(Date.now() / 1000);
  const fetcher = options?.jwkFetcher ?? defaultJwkFetcher;

  const key = await getVerificationKey(header.kid, fetcher, nowSeconds * 1000);
  if (!key) {
    throw new FirebaseAuthError('INVALID_TOKEN', 'Unknown signing key');
  }

  const signedBytes = new TextEncoder().encode(`${headerPart}.${payloadPart}`);
  const signatureBytes = base64UrlToUint8Array(sigPart);
  const signatureValid = await crypto.subtle.verify(
    'RSASSA-PKCS1-v1_5',
    key,
    signatureBytes,
    signedBytes,
  );
  if (!signatureValid) {
    throw new FirebaseAuthError('INVALID_TOKEN', 'Invalid Firebase ID token signature');
  }

  const expectedIssuer = `https://securetoken.google.com/${expectedProjectId}`;
  const iss = payload.iss;
  const aud = payload.aud;
  const sub = payload.sub;
  const exp = payload.exp;
  const iat = payload.iat;
  const authTime = payload.auth_time;

  if (iss !== expectedIssuer) {
    throw new FirebaseAuthError('INVALID_ISSUER', 'Invalid token issuer');
  }
  if (aud !== expectedProjectId) {
    throw new FirebaseAuthError('INVALID_AUDIENCE', 'Invalid token audience');
  }
  if (typeof exp !== 'number' || !Number.isFinite(exp) || exp <= nowSeconds) {
    throw new FirebaseAuthError('TOKEN_EXPIRED', 'Firebase ID token has expired');
  }
  if (typeof iat !== 'number' || !Number.isFinite(iat) || iat > nowSeconds + 300) {
    throw new FirebaseAuthError('INVALID_IAT', 'Firebase ID token issued in the future');
  }
  if (typeof authTime !== 'number' || !Number.isFinite(authTime) || authTime > nowSeconds + 300) {
    throw new FirebaseAuthError('INVALID_AUTH_TIME', 'Invalid token auth_time');
  }
  if (typeof sub !== 'string' || sub.trim().length === 0 || sub.length > 128) {
    throw new FirebaseAuthError('INVALID_SUBJECT', 'Invalid token subject');
  }

  const firebaseClaim = payload.firebase;
  let signInProvider = '';
  if (firebaseClaim && typeof firebaseClaim === 'object' && !Array.isArray(firebaseClaim)) {
    const provider = (firebaseClaim as Record<string, unknown>).sign_in_provider;
    if (typeof provider === 'string') {
      signInProvider = provider;
    }
  }

  const requireAnon = options?.requireAnonymousProvider ?? true;
  if (requireAnon && signInProvider !== 'anonymous') {
    throw new FirebaseAuthError(
      'INVALID_SIGN_IN_PROVIDER',
      'Anonymous Firebase authentication is required for this experiment.',
      403,
    );
  }

  return {
    uid: sub,
    issuer: iss,
    audience: aud,
    expiresAt: exp,
    issuedAt: iat,
    signInProvider: signInProvider || 'unknown',
  };
}
