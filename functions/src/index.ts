import {
  extractBearerToken,
  FirebaseAuthError,
  verifyFirebaseIdToken,
} from './auth/firebase_auth.js';
import {
  CreditError,
  finalizeCreditSuccess,
  getCreditStatus,
  refundCreditReservation,
  reserveCreditForGeneration,
} from './credits/credit_service.js';
import {
  submitCreditInterest,
  InterestError,
} from './feedback/interest_service.js';
import {
  CLOUDFLARE_PRIMARY_MODEL,
  CloudflareAiProvider,
} from './ai/cloudflare_ai_provider.js';
import { GeminiProvider, DEFAULT_FREE_GEMINI_MODEL } from './ai/gemini_provider.js';
import { AiProviderError } from './ai/ai_provider.js';
import { generateShaderPatch } from './ai/generate_shader_patch.js';
import {
  assertSafeJsonStructure,
  PatchValidationError,
  sanitizeAndValidatePrompt,
  validateCurrentConfigSnapshot,
} from './validation/patch_validator.js';
import {
  enforceDailyUidCeiling,
  enforceRateLimit,
  RateLimitError,
} from './security/rate_limit.js';
import {
  computeEstimatedNeuronsFromUsage,
  finalizeDailyQuotaSuccess,
  isDailyQuotaAvailable,
  recordFailureEvent,
  refundDailyQuotaReservation,
  reserveDailyNeuronBudget,
} from './security/quota_monitor.js';
import { verifyTurnstileIfRequired } from './security/turnstile.js';
import type { Env, GenerateRequestBody, InterestRequestBody } from './types.js';

const MAX_REQUEST_BODY_BYTES = 24 * 1024;
const FRIENDLY_UNAVAILABLE_MSG =
  'Current AI model is unavailable right now. Your credit has not been used. Please try again after some time.';

function buildCorsHeaders(request: Request, env: Env): Record<string, string> {
  const origin = request.headers.get('Origin');
  const allowedList = (env.ALLOWED_ORIGINS ?? '')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean);

  const headers: Record<string, string> = {
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Authorization, Content-Type, X-Idempotency-Key',
    'Access-Control-Max-Age': '86400',
    Vary: 'Origin',
  };

  if (origin && allowedList.includes(origin)) {
    headers['Access-Control-Allow-Origin'] = origin;
  }
  return headers;
}

function jsonResponse(
  data: unknown,
  status: number,
  corsHeaders: Record<string, string>,
  extraHeaders?: Record<string, string>,
): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'no-store',
      ...corsHeaders,
      ...(extraHeaders ?? {}),
    },
  });
}

async function readJsonBodyWithLimit<T>(request: Request): Promise<T> {
  const ct = (request.headers.get('content-type') ?? '').toLowerCase();
  if (!ct.includes('application/json')) {
    throw new PatchValidationError('UNSUPPORTED_MEDIA_TYPE', 'Content-Type must be application/json.', );
  }
  const lenHeader = request.headers.get('content-length');
  if (lenHeader) {
    const parsedLen = Number.parseInt(lenHeader, 10);
    if (Number.isFinite(parsedLen) && parsedLen > MAX_REQUEST_BODY_BYTES) {
      throw new PatchValidationError('BODY_TOO_LARGE', 'Request payload is too large.');
    }
  }
  const text = await request.text();
  if (new TextEncoder().encode(text).byteLength > MAX_REQUEST_BODY_BYTES) {
    throw new PatchValidationError('BODY_TOO_LARGE', 'Request payload is too large.');
  }
  if (/["'](?:__proto__|constructor|prototype)["']\s*:/i.test(text)) {
    throw new PatchValidationError('UNSAFE_OBJECT_KEY', 'Forbidden prototype key in request body.');
  }
  let parsed: unknown;
  try {
    parsed = JSON.parse(text);
  } catch {
    throw new PatchValidationError('INVALID_JSON_BODY', 'Request body must be valid JSON.');
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    throw new PatchValidationError('INVALID_JSON_BODY', 'Request body must be a JSON object.');
  }
  assertSafeJsonStructure(parsed);
  return parsed as T;
}

async function sha256Hex(value: string): Promise<string> {
  const bytes = new TextEncoder().encode(value);
  const digest = await crypto.subtle.digest('SHA-256', bytes);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

export async function handleWorkerRequest(request: Request, env: Env): Promise<Response> {
  const cors = buildCorsHeaders(request, env);
  if (request.method === 'OPTIONS') {
    return new Response(null, { status: 204, headers: cors });
  }

  const url = new URL(request.url);
  const path = url.pathname;
  const experimentVersion = env.EXPERIMENT_VERSION || 'v1';

  if (request.method === 'GET' && path === '/v1/health') {
    const quotaAvailable = await isDailyQuotaAvailable(env.DB, env.DAILY_NEURONS_SAFETY_CAP).catch(
      () => false,
    );
    return jsonResponse(
      {
        ok: true,
        service: 'piglix-ai-shader-studio',
        experimentVersion,
        primaryModel: CLOUDFLARE_PRIMARY_MODEL,
        secondaryEnabled: env.ENABLE_SECONDARY_GEMINI === 'true',
        quotaAvailable,
      },
      200,
      cors,
    );
  }

  const bearer = extractBearerToken(request);
  if (!bearer) {
    return jsonResponse(
      { success: false, error: 'MISSING_AUTH_TOKEN', message: 'Authentication required.' },
      401,
      cors,
    );
  }

  let verifiedUser;
  try {
    verifiedUser = await verifyFirebaseIdToken(bearer, env.FIREBASE_PROJECT_ID, {
      requireAnonymousProvider: true,
    });
  } catch (err) {
    if (err instanceof FirebaseAuthError) {
      await recordFailureEvent(env.DB, { errorCode: err.code, stage: 'auth' });
      return jsonResponse(
        { success: false, error: err.code, message: err.message },
        err.status,
        cors,
      );
    }
    await recordFailureEvent(env.DB, { errorCode: 'AUTH_FAILED', stage: 'auth' });
    return jsonResponse(
      { success: false, error: 'AUTH_FAILED', message: 'Authentication failed.' },
      401,
      cors,
    );
  }

  try {
    const maxPerMin = Number.parseInt(env.MAX_REQUESTS_PER_MINUTE ?? '6', 10) || 6;

    if (request.method === 'GET' && path === '/v1/ai/credits') {
      const quotaAvailable = await isDailyQuotaAvailable(env.DB, env.DAILY_NEURONS_SAFETY_CAP);
      const status = await getCreditStatus(
        env.DB,
        verifiedUser.uid,
        experimentVersion,
        quotaAvailable,
      );
      return jsonResponse({ success: true, ...status }, 200, cors);
    }

    if (request.method === 'POST' && path === '/v1/ai/interest') {
      await enforceRateLimit(env.DB, `interest:${verifiedUser.uid}`, maxPerMin);
      const body = await readJsonBodyWithLimit<InterestRequestBody>(request);
      const result = await submitCreditInterest(
        env.DB,
        verifiedUser.uid,
        body.interested,
        experimentVersion,
      );
      return jsonResponse(result, 200, cors);
    }

    if (request.method === 'POST' && path === '/v1/ai/generate') {
      // Trust ONLY Cloudflare's injected CF-Connecting-IP (never X-Forwarded-For / client headers)
      const clientIp = request.headers.get('CF-Connecting-IP');
      await enforceRateLimit(env.DB, `gen:uid:${verifiedUser.uid}`, maxPerMin);
      await enforceDailyUidCeiling(env.DB, verifiedUser.uid, 15);
      if (clientIp) {
        // Higher NAT-friendly multiplier (x5 = 30/min per IP) while protecting against floods
        await enforceRateLimit(env.DB, `gen:ip:${clientIp}`, maxPerMin * 5);
      }

      const body = await readJsonBodyWithLimit<GenerateRequestBody>(request);
      const turnstileCheck = await verifyTurnstileIfRequired({
        request,
        turnstileToken: body.turnstileToken,
        requiredForWeb: env.TURNSTILE_REQUIRED_WEB === 'true',
        secret: env.TURNSTILE_SECRET,
      });
      if (!turnstileCheck.ok) {
        return jsonResponse(
          {
            success: false,
            error: 'TURNSTILE_FAILED',
            message: turnstileCheck.reason ?? 'Human verification required.',
          },
          403,
          cors,
        );
      }

      const cleanPrompt = sanitizeAndValidatePrompt(body.prompt);
      const cleanSnapshot = validateCurrentConfigSnapshot(body.currentConfig);

      const headerKey = request.headers.get('X-Idempotency-Key')?.trim() ?? '';
      const bodyKey = typeof body.idempotencyKey === 'string' ? body.idempotencyKey.trim() : '';
      const idempotencyKey = (headerKey || bodyKey || crypto.randomUUID()).slice(0, 80);

      // Canonical sorted snapshot hash so identical requests always hash deterministically
      const sortedKeys = Object.keys(cleanSnapshot).sort();
      const canonicalSnapshot = Object.fromEntries(sortedKeys.map((k) => [k, cleanSnapshot[k]]));
      const requestHash = await sha256Hex(`${cleanPrompt}::${JSON.stringify(canonicalSnapshot)}`);

      const primaryProvider = new CloudflareAiProvider(env.AI, CLOUDFLARE_PRIMARY_MODEL);
      const secondaryProvider =
        env.ENABLE_SECONDARY_GEMINI === 'true' && env.GEMINI_API_KEY
          ? new GeminiProvider(env.GEMINI_API_KEY, env.GEMINI_MODEL || DEFAULT_FREE_GEMINI_MODEL)
          : null;

      // 1. Atomic daily Workers AI quota reservation FIRST (never consumes user credit on quota exhaustion)
      const quotaRes = await reserveDailyNeuronBudget(env.DB, env.DAILY_NEURONS_SAFETY_CAP);
      if (!quotaRes.reserved) {
        await recordFailureEvent(env.DB, {
          errorCode: 'QUOTA_EXHAUSTED',
          stage: 'quota',
          uid: verifiedUser.uid,
        });
        return jsonResponse(
          {
            success: false,
            error: 'QUOTA_EXHAUSTED',
            message: FRIENDLY_UNAVAILABLE_MSG,
          },
          503,
          cors,
        );
      }

      let creditReserved = false;
      let generationId = '';
      let reservationToken = '';

      try {
        // 2. Atomic user credit reservation (D1 batch)
        const reservation = await reserveCreditForGeneration(env.DB, {
          uid: verifiedUser.uid,
          experimentVersion,
          idempotencyKey,
          requestHash,
          promptLength: cleanPrompt.length,
          modelId: primaryProvider.modelId,
          provider: primaryProvider.name,
        });

        if (reservation.kind === 'replay_succeeded') {
          // Replay served from D1 cache without hitting Workers AI -> refund neuron reservation
          await refundDailyQuotaReservation(env.DB, quotaRes.dayKey, quotaRes.reservedNeurons, {
            providerQuotaExhausted: false,
          });
          const cachedPayload = JSON.parse(reservation.responseJson) as Record<string, unknown>;
          return jsonResponse(
            {
              ...cachedPayload,
              remainingCredits: reservation.remainingCredits,
              totalUsed: reservation.totalUsed,
              replayed: true,
            },
            200,
            cors,
          );
        }

        creditReserved = true;
        generationId = reservation.generationId;
        reservationToken = reservation.reservationToken;
      } catch (reserveErr) {
        // User had 0 credits or idempotency conflict -> refund unused daily neuron budget!
        await refundDailyQuotaReservation(env.DB, quotaRes.dayKey, quotaRes.reservedNeurons, {
          providerQuotaExhausted: false,
        });
        throw reserveErr;
      }

      // 3. Run AI inference & strict schema validation (no DB transaction held open)
      try {
        const genResult = await generateShaderPatch({
          prompt: cleanPrompt,
          currentConfigSnapshot: cleanSnapshot,
          primaryProvider,
          secondaryProvider,
        });

        const responsePayload = {
          ...genResult.response,
          modelId: genResult.modelId,
          provider: genResult.provider,
        };

        const changedCategories = Array.from(
          new Set(genResult.response.changes.map((c) => c.category)),
        );

        const finalized = await finalizeCreditSuccess(env.DB, {
          generationId,
          reservationToken,
          uid: verifiedUser.uid,
          modelId: genResult.modelId,
          provider: genResult.provider,
          changedCategories,
          patchJson: JSON.stringify(genResult.response.patch),
          responseJson: JSON.stringify(responsePayload),
          latencyMs: genResult.latencyMs,
        });

        const actualNeurons = computeEstimatedNeuronsFromUsage(
          genResult.promptTokens,
          genResult.completionTokens,
        );
        await finalizeDailyQuotaSuccess(env.DB, quotaRes.dayKey, quotaRes.reservedNeurons, {
          actualNeurons,
          attempts: genResult.attempts,
        });

        return jsonResponse(
          {
            ...responsePayload,
            remainingCredits: finalized.remainingCredits,
            totalUsed: finalized.totalUsed,
            initialCredits: 3,
            experimentVersion,
          },
          200,
          cors,
        );
      } catch (aiOrFinalizeErr) {
        if (aiOrFinalizeErr instanceof CreditError) {
          // e.g. RESERVATION_EXPIRED_OR_SUPERSEDED: lease expired & already refunded; keep failure budget honest
          await refundDailyQuotaReservation(env.DB, quotaRes.dayKey, quotaRes.reservedNeurons, {
            providerQuotaExhausted: false,
          });
          throw aiOrFinalizeErr;
        }

        let errCode = 'GENERATION_FAILED';
        let quotaHit = false;
        let status = 502;
        let userMessage = FRIENDLY_UNAVAILABLE_MSG;

        if (aiOrFinalizeErr instanceof AiProviderError) {
          errCode = aiOrFinalizeErr.code;
          quotaHit = aiOrFinalizeErr.kind === 'quota_exhausted';
          status = quotaHit ? 503 : 502;
        } else if (aiOrFinalizeErr instanceof PatchValidationError) {
          errCode = aiOrFinalizeErr.code;
          status = 422;
          userMessage =
            'AI could not produce a valid shader update for that request. Your credit has not been used. Please rephrase and try again.';
        }

        if (creditReserved) {
          await refundCreditReservation(
            env.DB,
            generationId,
            reservationToken,
            verifiedUser.uid,
            errCode,
          );
        }
        await refundDailyQuotaReservation(env.DB, quotaRes.dayKey, quotaRes.reservedNeurons, {
          providerQuotaExhausted: quotaHit,
        });
        await recordFailureEvent(env.DB, {
          errorCode: errCode,
          stage: aiOrFinalizeErr instanceof PatchValidationError ? 'patch_validation' : 'ai_provider',
          uid: verifiedUser.uid,
        });

        return jsonResponse(
          {
            success: false,
            error: errCode,
            message: userMessage,
            creditRefunded: true,
          },
          status,
          cors,
        );
      }
    }

    return jsonResponse({ success: false, error: 'NOT_FOUND', message: 'Endpoint not found.' }, 404, cors);
  } catch (err) {
    if (err instanceof RateLimitError) {
      await recordFailureEvent(env.DB, {
        errorCode: err.code,
        stage: 'rate_limit',
        uid: verifiedUser.uid,
      });
      return jsonResponse(
        { success: false, error: err.code, message: err.message },
        err.status,
        cors,
        { 'Retry-After': String(err.retryAfterSeconds) },
      );
    }
    if (err instanceof CreditError) {
      await recordFailureEvent(env.DB, {
        errorCode: err.code,
        stage: 'credit',
        uid: verifiedUser.uid,
      });
      return jsonResponse(
        {
          success: false,
          error: err.code,
          message: err.message,
          ...(err.creditRefunded !== undefined ? { creditRefunded: err.creditRefunded } : {}),
        },
        err.status,
        cors,
      );
    }
    if (err instanceof InterestError) {
      await recordFailureEvent(env.DB, {
        errorCode: err.code,
        stage: 'interest',
        uid: verifiedUser.uid,
      });
      return jsonResponse(
        {
          success: false,
          error: err.code,
          message: err.message,
          ...(err.previousInterested !== undefined
            ? { previousInterested: err.previousInterested }
            : {}),
        },
        err.status,
        cors,
      );
    }
    if (err instanceof PatchValidationError) {
      await recordFailureEvent(env.DB, {
        errorCode: err.code,
        stage: 'request_validation',
        uid: verifiedUser.uid,
      });
      const status = err.code === 'UNSUPPORTED_MEDIA_TYPE' ? 415 : 400;
      return jsonResponse(
        { success: false, error: err.code, message: err.message },
        status,
        cors,
      );
    }
    await recordFailureEvent(env.DB, {
      errorCode: 'INTERNAL_ERROR',
      stage: 'internal',
      uid: verifiedUser.uid,
    });
    return jsonResponse(
      {
        success: false,
        error: 'INTERNAL_ERROR',
        message: 'Service temporarily unavailable. Please try again later.',
      },
      500,
      cors,
    );
  }
}

export default {
  fetch: handleWorkerRequest,
};
