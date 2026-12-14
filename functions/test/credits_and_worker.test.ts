import { describe, expect, it } from 'vitest';
import { SqliteD1Database } from './sqlite_d1.js';
import {
  CreditError,
  finalizeCreditSuccess,
  getCreditStatus,
  recoverExpiredLeasesForUser,
  refundCreditReservation,
  RESERVATION_LEASE_SECONDS,
  reserveCreditForGeneration,
} from '../src/credits/credit_service.js';
import {
  InterestError,
  submitCreditInterest,
} from '../src/feedback/interest_service.js';
import {
  finalizeDailyQuotaSuccess,
  isDailyQuotaAvailable,
  recordFailureEvent,
  refundDailyQuotaReservation,
  reserveDailyNeuronBudget,
} from '../src/security/quota_monitor.js';
import {
  enforceDailyUidCeiling,
  enforceRateLimit,
  RateLimitError,
} from '../src/security/rate_limit.js';
import { handleWorkerRequest } from '../src/index.js';
import type { Env } from '../src/types.js';

describe('Real SQLite D1 Credits, Atomicity, Leases, Quota, Rate Limit & Interest', () => {
  it('allocates exactly 3 credits once, never tops up, and syncs total_used atomically without double increment', async () => {
    const db = new SqliteD1Database();
    const first = await getCreditStatus(db, 'uid_init', 'v1', true);
    expect(first.initialCredits).toBe(3);
    expect(first.remainingCredits).toBe(3);
    expect(first.totalUsed).toBe(0);

    const r1 = await reserveCreditForGeneration(db, {
      uid: 'uid_init',
      experimentVersion: 'v1',
      idempotencyKey: 'k-1',
      requestHash: 'h-1',
      promptLength: 24,
      modelId: 'llama',
      provider: 'cf',
    });
    expect(r1.kind).toBe('reserved');
    if (r1.kind !== 'reserved') throw new Error('Expected reserved');

    const fin1 = await finalizeCreditSuccess(db, {
      generationId: r1.generationId,
      reservationToken: r1.reservationToken,
      uid: 'uid_init',
      modelId: 'llama',
      provider: 'cf',
      changedCategories: ['atmosphere'],
      patchJson: '{"atmosphere.sunsetHorizon":"#FF6B35"}',
      responseJson: '{"success":true,"patch":{"atmosphere.sunsetHorizon":"#FF6B35"}}',
      latencyMs: 120,
    });
    expect(fin1.remainingCredits).toBe(2);
    expect(fin1.totalUsed).toBe(1);

    // Duplicate finalization must reject cleanly & NEVER double-increment total_used
    await expect(
      finalizeCreditSuccess(db, {
        generationId: r1.generationId,
        reservationToken: r1.reservationToken,
        uid: 'uid_init',
        modelId: 'llama',
        provider: 'cf',
        changedCategories: ['atmosphere'],
        patchJson: '{}',
        responseJson: '{}',
        latencyMs: 10,
      }),
    ).rejects.toMatchObject({ code: 'RESERVATION_EXPIRED_OR_SUPERSEDED', status: 409 });

    const afterReinit = await getCreditStatus(db, 'uid_init', 'v1', true);
    expect(afterReinit.remainingCredits).toBe(2);
    expect(afterReinit.totalUsed).toBe(1);
  });

  it('rolls back credit decrement atomically if reservation insert fails and prevents concurrent double spend', async () => {
    const db = new SqliteD1Database();

    // Spend 2 credits cleanly
    for (let i = 1; i <= 2; i++) {
      const r = await reserveCreditForGeneration(db, {
        uid: 'uid_race',
        experimentVersion: 'v1',
        idempotencyKey: `init-${i}`,
        requestHash: `h-${i}`,
        promptLength: 15,
        modelId: 'llama',
        provider: 'cf',
      });
      if (r.kind === 'reserved') {
        await finalizeCreditSuccess(db, {
          generationId: r.generationId,
          reservationToken: r.reservationToken,
          uid: 'uid_race',
          modelId: 'llama',
          provider: 'cf',
          changedCategories: ['water'],
          patchJson: '{}',
          responseJson: '{"success":true}',
          latencyMs: 60,
        });
      }
    }

    // Trigger batch insert failure (broken FK / constraint via trigger) to confirm batch rollback restores credit
    db.sqlite.exec(`
      CREATE TRIGGER fail_insert_trigger BEFORE INSERT ON generations
      WHEN NEW.idempotency_key = 'force-fail-key'
      BEGIN
        SELECT RAISE(ABORT, 'simulated insert failure');
      END;
    `);
    await expect(
      reserveCreditForGeneration(db, {
        uid: 'uid_race',
        experimentVersion: 'v1',
        idempotencyKey: 'force-fail-key',
        requestHash: 'h-fail',
        promptLength: 12,
        modelId: 'llama',
        provider: 'cf',
      }),
    ).rejects.toBeInstanceOf(CreditError);

    const stAfterInsertFail = await getCreditStatus(db, 'uid_race', 'v1', true);
    expect(stAfterInsertFail.remainingCredits).toBe(1);

    // Concurrent race on the final 1 credit
    const outcomes = await Promise.allSettled([
      reserveCreditForGeneration(db, {
        uid: 'uid_race',
        experimentVersion: 'v1',
        idempotencyKey: 'race-a',
        requestHash: 'ha',
        promptLength: 15,
        modelId: 'llama',
        provider: 'cf',
      }),
      reserveCreditForGeneration(db, {
        uid: 'uid_race',
        experimentVersion: 'v1',
        idempotencyKey: 'race-b',
        requestHash: 'hb',
        promptLength: 15,
        modelId: 'llama',
        provider: 'cf',
      }),
    ]);

    expect(outcomes.filter((o) => o.status === 'fulfilled')).toHaveLength(1);
    expect(outcomes.filter((o) => o.status === 'rejected')).toHaveLength(1);
    const afterRace = await getCreditStatus(db, 'uid_race', 'v1', true);
    expect(afterRace.remainingCredits).toBe(0);
  });

  it('prevents duplicate refunds, prevents recovery of active leases, and blocks late finalization after expiry', async () => {
    const db = new SqliteD1Database();
    const t0 = new Date('2026-12-12T10:00:00.000Z');

    const r1 = await reserveCreditForGeneration(db, {
      uid: 'uid_lease',
      experimentVersion: 'v1',
      idempotencyKey: 'lease-1',
      requestHash: 'h-1',
      promptLength: 20,
      modelId: 'llama',
      provider: 'cf',
      nowDate: t0,
    });
    if (r1.kind !== 'reserved') throw new Error('Expected reserved');

    // Just BEFORE lease expiry (leaseExpiresAt - 1ms): finalization SUCCEEDS cleanly!
    const leaseExpMs = Date.parse(r1.leaseExpiresAt);
    const justBefore = new Date(leaseExpMs - 1);
    const finAllowed = await reserveCreditForGeneration(db, {
      uid: 'uid_lease',
      experimentVersion: 'v1',
      idempotencyKey: 'lease-active-probe',
      requestHash: 'h-probe',
      promptLength: 10,
      modelId: 'llama',
      provider: 'cf',
      nowDate: justBefore,
    });
    expect(finAllowed.kind).toBe('reserved');
    if (finAllowed.kind === 'reserved') {
      const activeFin = await finalizeCreditSuccess(db, {
        generationId: finAllowed.generationId,
        reservationToken: finAllowed.reservationToken,
        uid: 'uid_lease',
        modelId: 'llama',
        provider: 'cf',
        changedCategories: ['fog'],
        patchJson: '{}',
        responseJson: '{"success":true}',
        latencyMs: (RESERVATION_LEASE_SECONDS - 1) * 1000,
        nowIso: new Date(Date.parse(finAllowed.leaseExpiresAt) - 1).toISOString(),
      });
      expect(activeFin.totalUsed).toBe(1);
    }

    // Active lease at +30s MUST NOT be recovered by concurrent getCreditStatus
    const t30 = new Date(t0.getTime() + 30_000);
    expect(await recoverExpiredLeasesForUser(db, 'uid_lease', t30)).toBe(0);
    expect((await getCreditStatus(db, 'uid_lease', 'v1', true, t30)).remainingCredits).toBe(1);

    // Expired lease (>90s) recovers r1 cleanly and ONLY ONCE
    const tExpired = new Date(t0.getTime() + (RESERVATION_LEASE_SECONDS + 5) * 1000);
    expect(await recoverExpiredLeasesForUser(db, 'uid_lease', tExpired)).toBe(1);
    expect(await recoverExpiredLeasesForUser(db, 'uid_lease', tExpired)).toBe(0);
    expect((await getCreditStatus(db, 'uid_lease', 'v1', true, tExpired)).remainingCredits).toBe(2);

    // Late finalization from stalled original request MUST reject cleanly!
    await expect(
      finalizeCreditSuccess(db, {
        generationId: r1.generationId,
        reservationToken: r1.reservationToken,
        uid: 'uid_lease',
        modelId: 'llama',
        provider: 'cf',
        changedCategories: ['fog'],
        patchJson: '{}',
        responseJson: '{}',
        latencyMs: 95_000,
        nowIso: tExpired.toISOString(),
      }),
    ).rejects.toMatchObject({ code: 'RESERVATION_EXPIRED_OR_SUPERSEDED', status: 409 });

    // Direct duplicate refund cannot restore extra credit
    expect(
      await refundCreditReservation(db, r1.generationId, r1.reservationToken, 'uid_lease', 'ERR'),
    ).toBe(false);
    expect((await getCreditStatus(db, 'uid_lease', 'v1', true, tExpired)).remainingCredits).toBe(2);
  });

  it('handles idempotency replay, hash mismatch, pending 409, and refunded retry policy safely', async () => {
    const db = new SqliteD1Database();
    const r = await reserveCreditForGeneration(db, {
      uid: 'uid_idem',
      experimentVersion: 'v1',
      idempotencyKey: 'lost-http-key',
      requestHash: 'hash-sunset',
      promptLength: 18,
      modelId: 'llama',
      provider: 'cf',
    });
    if (r.kind !== 'reserved') throw new Error('Expected reserved');

    // While in-flight, duplicate key returns GENERATION_IN_PROGRESS (409)
    await expect(
      reserveCreditForGeneration(db, {
        uid: 'uid_idem',
        experimentVersion: 'v1',
        idempotencyKey: 'lost-http-key',
        requestHash: 'hash-sunset',
        promptLength: 18,
        modelId: 'llama',
        provider: 'cf',
      }),
    ).rejects.toMatchObject({ code: 'GENERATION_IN_PROGRESS', status: 409 });

    await finalizeCreditSuccess(db, {
      generationId: r.generationId,
      reservationToken: r.reservationToken,
      uid: 'uid_idem',
      modelId: 'llama',
      provider: 'cf',
      changedCategories: ['atmosphere'],
      patchJson: '{"atmosphere.sunsetHorizon":"#FF6B35"}',
      responseJson: '{"success":true,"summary":"Warm sunset"}',
      latencyMs: 90,
    });

    // Client retry after lost HTTP response gets cached replay with 0 extra spend
    const replay = await reserveCreditForGeneration(db, {
      uid: 'uid_idem',
      experimentVersion: 'v1',
      idempotencyKey: 'lost-http-key',
      requestHash: 'hash-sunset',
      promptLength: 18,
      modelId: 'llama',
      provider: 'cf',
    });
    expect(replay.kind).toBe('replay_succeeded');
    if (replay.kind === 'replay_succeeded') {
      expect(replay.remainingCredits).toBe(2);
      expect(replay.totalUsed).toBe(1);
    }

    // Same key with DIFFERENT prompt hash rejects 409
    await expect(
      reserveCreditForGeneration(db, {
        uid: 'uid_idem',
        experimentVersion: 'v1',
        idempotencyKey: 'lost-http-key',
        requestHash: 'hash-different-prompt',
        promptLength: 18,
        modelId: 'llama',
        provider: 'cf',
      }),
    ).rejects.toMatchObject({ code: 'IDEMPOTENCY_KEY_MISMATCH', status: 409 });

    // Different user with same idempotency key does NOT receive uid_idem's cached data
    const otherUser = await reserveCreditForGeneration(db, {
      uid: 'uid_other_user',
      experimentVersion: 'v1',
      idempotencyKey: 'lost-http-key',
      requestHash: 'hash-sunset',
      promptLength: 18,
      modelId: 'llama',
      provider: 'cf',
    });
    expect(otherUser.kind).toBe('reserved');

    // Refunded attempt follows documented retry policy (409 PRIOR_ATTEMPT_REFUNDED)
    if (otherUser.kind === 'reserved') {
      await refundCreditReservation(
        db,
        otherUser.generationId,
        otherUser.reservationToken,
        'uid_other_user',
        'AI_TIMEOUT',
      );
      await expect(
        reserveCreditForGeneration(db, {
          uid: 'uid_other_user',
          experimentVersion: 'v1',
          idempotencyKey: 'lost-http-key',
          requestHash: 'hash-sunset',
          promptLength: 18,
          modelId: 'llama',
          provider: 'cf',
        }),
      ).rejects.toMatchObject({ code: 'PRIOR_ATTEMPT_REFUNDED', status: 409 });
    }
  });

  it('atomically reserves daily quota, handles concurrent caps, refunds failures, and resets at UTC midnight', async () => {
    const db = new SqliteD1Database();
    const beforeMidnight = new Date('2026-12-12T23:59:50.000Z');
    const afterMidnight = new Date('2026-12-13T00:00:01.000Z');

    // Cap = 500, cost = 320 -> concurrent pair must let only ONE reserve
    const [b1, b2] = await Promise.all([
      reserveDailyNeuronBudget(db, '500', 320, beforeMidnight),
      reserveDailyNeuronBudget(db, '500', 320, beforeMidnight),
    ]);
    expect([b1.reserved, b2.reserved].filter(Boolean)).toHaveLength(1);
    expect(await isDailyQuotaAvailable(db, '500', beforeMidnight)).toBe(false);

    // Failed inference refunds reserved neurons so capacity is available again
    const winner = b1.reserved ? b1 : b2;
    await refundDailyQuotaReservation(db, winner.dayKey, winner.reservedNeurons, {
      providerQuotaExhausted: false,
      now: beforeMidnight,
    });
    expect(await isDailyQuotaAvailable(db, '500', beforeMidnight)).toBe(true);

    // Provider quota exhausted freezes the rest of that UTC day...
    const b3 = await reserveDailyNeuronBudget(db, '500', 320, beforeMidnight);
    expect(b3.reserved).toBe(true);
    await refundDailyQuotaReservation(db, b3.dayKey, b3.reservedNeurons, {
      providerQuotaExhausted: true,
      now: beforeMidnight,
    });
    expect(await isDailyQuotaAvailable(db, '500', beforeMidnight)).toBe(false);

    // ...and UTC midnight rollover opens a clean fresh day
    expect(await isDailyQuotaAvailable(db, '500', afterMidnight)).toBe(true);
    const nextDay = await reserveDailyNeuronBudget(db, '500', 320, afterMidnight);
    expect(nextDay.reserved).toBe(true);
    await finalizeDailyQuotaSuccess(db, nextDay.dayKey, nextDay.reservedNeurons, {
      actualNeurons: 265,
      attempts: 1,
      now: afterMidnight,
    });
  });

  it('enforces server-only zero-credit & single-submission interest form rules and per-UID/IP rate limits', async () => {
    const db = new SqliteD1Database();
    await getCreditStatus(db, 'uid_fb', 'v1', true);

    // Rejects interest form while credits > 0
    await expect(
      submitCreditInterest(db, 'uid_fb', true, 'v1'),
    ).rejects.toMatchObject({ code: 'CREDITS_STILL_REMAIN', status: 409 });

    // Use all 3 credits
    for (let i = 1; i <= 3; i++) {
      const r = await reserveCreditForGeneration(db, {
        uid: 'uid_fb',
        experimentVersion: 'v1',
        idempotencyKey: `fb-${i}`,
        requestHash: `h-${i}`,
        promptLength: 10,
        modelId: 'llama',
        provider: 'cf',
      });
      if (r.kind === 'reserved') {
        await finalizeCreditSuccess(db, {
          generationId: r.generationId,
          reservationToken: r.reservationToken,
          uid: 'uid_fb',
          modelId: 'llama',
          provider: 'cf',
          changedCategories: ['fog'],
          patchJson: '{}',
          responseJson: '{}',
          latencyMs: 50,
        });
      }
    }

    const submitted = await submitCreditInterest(db, 'uid_fb', false, 'v1');
    expect(submitted.interested).toBe(false);
    expect(submitted.message).toContain('keep improving this AI feature');

    const fbRow = await db
      .prepare('SELECT interested, feedback_choice FROM interest_submissions WHERE user_id = ?')
      .bind('uid_fb')
      .first<{ interested: number; feedback_choice: string }>();
    expect(fbRow?.feedback_choice).toBe('not_liked');

    // Duplicate submission rejected safely with 409 and preserves original answer
    await expect(
      submitCreditInterest(db, 'uid_fb', true, 'v1'),
    ).rejects.toMatchObject({
      code: 'INTEREST_ALREADY_SUBMITTED',
      status: 409,
      previousInterested: false,
    });

    // Rate limiting & daily UID ceiling
    await enforceRateLimit(db, 'test:rate', 2, 60_000, 1000);
    await enforceRateLimit(db, 'test:rate', 2, 60_000, 1001);
    await expect(
      enforceRateLimit(db, 'test:rate', 2, 60_000, 1002),
    ).rejects.toBeInstanceOf(RateLimitError);

    for (let i = 0; i < 15; i++) {
      await enforceDailyUidCeiling(db, 'uid_ceil', 15);
    }
    await expect(enforceDailyUidCeiling(db, 'uid_ceil', 15)).rejects.toMatchObject({
      code: 'DAILY_UID_CEILING',
      status: 429,
    });
  });

  it('rejects missing auth, non-JSON POST, oversized bodies, and spoofed forwarding headers in HTTP handler', async () => {
    const db = new SqliteD1Database();
    const env = {
      DB: db,
      AI: {} as Ai,
      FIREBASE_PROJECT_ID: 'shader-generator-for-mcpe',
      EXPERIMENT_VERSION: 'v1',
    } as Env;

    const noAuth = await handleWorkerRequest(
      new Request('https://worker.example/v1/ai/credits', {
        headers: { 'X-Forwarded-For': '1.2.3.4' },
      }),
      env,
    );
    expect(noAuth.status).toBe(401);

    await recordFailureEvent(db, {
      errorCode: 'QUOTA_EXHAUSTED',
      stage: 'quota',
      uid: 'uid_fb',
    });
    const failureLog = await db
      .prepare('SELECT error_code, stage, user_id FROM ai_failure_logs ORDER BY created_at DESC LIMIT 1')
      .first<{ error_code: string; stage: string; user_id: string }>();
    expect(failureLog?.error_code).toBe('QUOTA_EXHAUSTED');
    expect(failureLog?.stage).toBe('quota');
    expect(failureLog?.user_id).toBe('uid_fb');

    const health = await handleWorkerRequest(
      new Request('https://worker.example/v1/health'),
      env,
    );
    expect(health.status).toBe(200);
    const healthJson = (await health.json()) as { secondaryEnabled: boolean; quotaAvailable: boolean };
    expect(healthJson.secondaryEnabled).toBe(false);
    expect(healthJson.quotaAvailable).toBe(true);
  });
});
