import type { CreditStatusDto } from '../types.js';

export const INITIAL_EXPERIMENTAL_CREDITS = 3;

/**
 * Primary provider timeout is 20s x 2 attempts = 40s max; optional secondary
 * fallback is 15s x 2 = 30s max; total worst-case Worker execution <= ~75s.
 * Lease is set to 90s so active in-flight Workers AI requests never expire
 * prematurely while crashed workers recover cleanly after 90 seconds.
 */
export const RESERVATION_LEASE_SECONDS = 90;

export class CreditError extends Error {
  readonly code: string;
  readonly status: number;
  readonly creditRefunded?: boolean;

  constructor(code: string, message: string, status = 400, creditRefunded?: boolean) {
    super(message);
    this.name = 'CreditError';
    this.code = code;
    this.status = status;
    this.creditRefunded = creditRefunded;
  }
}

interface UserRow {
  user_id: string;
  initial_credits: number;
  remaining_credits: number;
  total_used: number;
  experiment_version: string;
  created_at: string;
  last_generation_at: string | null;
  interest_submitted: number;
}

interface ExistingGenerationRow {
  id: string;
  status: 'reserved' | 'succeeded' | 'failed' | 'refunded';
  request_hash: string;
  response_json: string | null;
  reservation_token: string | null;
  lease_expires_at: string | null;
}

export async function ensureUserRow(
  db: D1Database,
  uid: string,
  experimentVersion: string,
  nowIso = new Date().toISOString(),
): Promise<UserRow> {
  await db
    .prepare(
      `INSERT OR IGNORE INTO users (
        user_id, initial_credits, remaining_credits, total_used,
        experiment_version, created_at, interest_submitted
      ) VALUES (?, ?, ?, 0, ?, ?, 0)`,
    )
    .bind(
      uid,
      INITIAL_EXPERIMENTAL_CREDITS,
      INITIAL_EXPERIMENTAL_CREDITS,
      experimentVersion,
      nowIso,
    )
    .run();

  const row = await db
    .prepare(
      `SELECT user_id, initial_credits, remaining_credits, total_used,
              experiment_version, created_at, last_generation_at, interest_submitted
       FROM users WHERE user_id = ?`,
    )
    .bind(uid)
    .first<UserRow>();

  if (!row) {
    throw new CreditError('USER_INIT_FAILED', 'Unable to initialize user credit record.', 500);
  }
  return row;
}

/**
 * Recovers ONLY genuinely expired `reserved` leases for [uid].
 * Active non-expired reservations cannot be recovered prematurely.
 */
export async function recoverExpiredLeasesForUser(
  db: D1Database,
  uid: string,
  nowDate = new Date(),
): Promise<number> {
  const nowIso = nowDate.toISOString();

  const expired = await db
    .prepare(
      `SELECT id FROM generations
       WHERE user_id = ?
         AND status = 'reserved'
         AND lease_expires_at IS NOT NULL
         AND lease_expires_at <= ?
       LIMIT 10`,
    )
    .bind(uid, nowIso)
    .all<{ id: string }>();

  let recovered = 0;
  for (const row of expired.results ?? []) {
    const refunded = await refundExpiredReservation(
      db,
      row.id,
      uid,
      'LEASE_EXPIRED_RECOVERY',
      nowIso,
    );
    if (refunded) recovered += 1;
  }
  return recovered;
}

export async function getCreditStatus(
  db: D1Database,
  uid: string,
  experimentVersion: string,
  quotaAvailable: boolean,
  nowDate = new Date(),
): Promise<CreditStatusDto> {
  await ensureUserRow(db, uid, experimentVersion, nowDate.toISOString());
  await recoverExpiredLeasesForUser(db, uid, nowDate);
  const refreshed = await ensureUserRow(db, uid, experimentVersion, nowDate.toISOString());

  let submittedInterested: boolean | null = null;
  if (refreshed.interest_submitted === 1) {
    const sub = await db
      .prepare('SELECT interested FROM interest_submissions WHERE user_id = ?')
      .bind(uid)
      .first<{ interested: number }>();
    if (sub) {
      submittedInterested = sub.interested === 1;
    }
  }

  return {
    userId: refreshed.user_id,
    initialCredits: refreshed.initial_credits,
    remainingCredits: refreshed.remaining_credits,
    totalUsed: refreshed.total_used,
    interestSubmitted: refreshed.interest_submitted === 1,
    submittedInterested,
    experimentVersion: refreshed.experiment_version,
    quotaAvailable,
  };
}

export type ReservationOutcome =
  | {
      kind: 'reserved';
      generationId: string;
      reservationToken: string;
      leaseExpiresAt: string;
      remainingCreditsAfterReserve: number;
    }
  | {
      kind: 'replay_succeeded';
      responseJson: string;
      remainingCredits: number;
      totalUsed: number;
    };

export async function reserveCreditForGeneration(
  db: D1Database,
  params: {
    uid: string;
    experimentVersion: string;
    idempotencyKey: string;
    requestHash: string;
    promptLength: number;
    modelId: string;
    provider: string;
    nowDate?: Date;
  },
): Promise<ReservationOutcome> {
  const nowDate = params.nowDate ?? new Date();
  const nowIso = nowDate.toISOString();

  await ensureUserRow(db, params.uid, params.experimentVersion, nowIso);
  await recoverExpiredLeasesForUser(db, params.uid, nowDate);

  // Scoped strictly to authenticated user_id + idempotency_key
  const existing = await db
    .prepare(
      `SELECT id, status, request_hash, response_json, reservation_token, lease_expires_at
       FROM generations
       WHERE user_id = ? AND idempotency_key = ?`,
    )
    .bind(params.uid, params.idempotencyKey)
    .first<ExistingGenerationRow>();

  if (existing) {
    if (existing.request_hash !== params.requestHash) {
      throw new CreditError(
        'IDEMPOTENCY_KEY_MISMATCH',
        'Idempotency key was already used with a different prompt.',
        409,
      );
    }
    if (existing.status === 'succeeded' && existing.response_json) {
      const user = await ensureUserRow(db, params.uid, params.experimentVersion, nowIso);
      return {
        kind: 'replay_succeeded',
        responseJson: existing.response_json,
        remainingCredits: user.remaining_credits,
        totalUsed: user.total_used,
      };
    }
    if (existing.status === 'reserved') {
      throw new CreditError(
        'GENERATION_IN_PROGRESS',
        'This request is still processing. Please wait a moment and try again.',
        409,
      );
    }
    // Documented policy for failed/refunded keys:
    // Refunded attempts never double-consume credits; report explicitly so client starts a clean retry.
    throw new CreditError(
      'PRIOR_ATTEMPT_REFUNDED',
      'Your previous attempt did not complete and no credit was used. Please try generating again.',
      409,
      true,
    );
  }

  const generationId = crypto.randomUUID();
  const reservationToken = crypto.randomUUID();
  const leaseExpiresAt = new Date(
    nowDate.getTime() + RESERVATION_LEASE_SECONDS * 1000,
  ).toISOString();

  // Single atomic D1 batch transaction:
  // Stmt 0 inserts 'reserved' row ONLY when remaining_credits > 0 (and enforces UNIQUE(user_id, idempotency_key)).
  // Stmt 1 decrements credit ONLY when Stmt 0 just inserted this generationId + reservationToken.
  let batchResults: D1Result[];
  try {
    batchResults = await db.batch([
      db
        .prepare(
          `INSERT INTO generations (
            id, user_id, idempotency_key, request_hash, status,
            prompt_length, model_id, provider, created_at, reservation_token, lease_expires_at
          )
          SELECT ?, ?, ?, ?, 'reserved', ?, ?, ?, ?, ?, ?
          FROM users
          WHERE user_id = ? AND remaining_credits > 0`,
        )
        .bind(
          generationId,
          params.uid,
          params.idempotencyKey,
          params.requestHash,
          params.promptLength,
          params.modelId,
          params.provider,
          nowIso,
          reservationToken,
          leaseExpiresAt,
          params.uid,
        ),
      db
        .prepare(
          `UPDATE users
           SET remaining_credits = remaining_credits - 1,
               last_generation_at = ?
           WHERE user_id = ?
             AND remaining_credits > 0
             AND EXISTS (
               SELECT 1 FROM generations
               WHERE id = ? AND user_id = ? AND status = 'reserved' AND reservation_token = ?
             )`,
        )
        .bind(nowIso, params.uid, generationId, params.uid, reservationToken),
    ]);
  } catch {
    throw new CreditError(
      'RESERVATION_CONFLICT',
      'Concurrent generation request detected. Your credit was not used.',
      409,
    );
  }

  const inserted = batchResults[0]?.meta?.changes ?? 0;
  const decremented = batchResults[1]?.meta?.changes ?? 0;
  if (inserted !== 1 || decremented !== 1) {
    throw new CreditError(
      'INSUFFICIENT_CREDITS',
      "You've used all 3 free AI credits for this experiment.",
      402,
    );
  }

  const afterUser = await ensureUserRow(db, params.uid, params.experimentVersion, nowIso);
  return {
    kind: 'reserved',
    generationId,
    reservationToken,
    leaseExpiresAt,
    remainingCreditsAfterReserve: afterUser.remaining_credits,
  };
}

export async function finalizeCreditSuccess(
  db: D1Database,
  params: {
    generationId: string;
    reservationToken: string;
    uid: string;
    modelId: string;
    provider: string;
    changedCategories: string[];
    patchJson: string;
    responseJson: string;
    latencyMs: number;
    nowIso?: string;
  },
): Promise<{ remainingCredits: number; totalUsed: number }> {
  const nowIso = params.nowIso ?? new Date().toISOString();

  // Single atomic batch verifying:
  // 1) generation is still 'reserved'
  // 2) reservation_token matches owner
  // 3) lease has not expired
  // 4) total_used stays strictly synced to succeeded count (impossible to double-increment)
  const batchResults = await db.batch([
    db
      .prepare(
        `UPDATE generations
         SET status = 'succeeded',
             model_id = ?,
             provider = ?,
             changed_categories_json = ?,
             patch_json = ?,
             response_json = ?,
             latency_ms = ?,
             completed_at = ?
         WHERE id = ?
           AND user_id = ?
           AND status = 'reserved'
           AND reservation_token = ?
           AND (lease_expires_at IS NULL OR lease_expires_at > ?)`,
      )
      .bind(
        params.modelId,
        params.provider,
        JSON.stringify(params.changedCategories),
        params.patchJson,
        params.responseJson,
        params.latencyMs,
        nowIso,
        params.generationId,
        params.uid,
        params.reservationToken,
        nowIso,
      ),
    db
      .prepare(
        `UPDATE users
         SET total_used = (
               SELECT COUNT(*) FROM generations WHERE user_id = ? AND status = 'succeeded'
             ),
             last_generation_at = ?
         WHERE user_id = ?
           AND EXISTS (
             SELECT 1 FROM generations
             WHERE id = ?
               AND user_id = ?
               AND status = 'succeeded'
               AND reservation_token = ?
           )`,
      )
      .bind(
        params.uid,
        nowIso,
        params.uid,
        params.generationId,
        params.uid,
        params.reservationToken,
      ),
  ]);

  if ((batchResults[0]?.meta?.changes ?? 0) !== 1) {
    throw new CreditError(
      'RESERVATION_EXPIRED_OR_SUPERSEDED',
      'Generation took too long and its reservation expired. Your credit was not used — please retry.',
      409,
      true,
    );
  }

  const user = await db
    .prepare('SELECT remaining_credits, total_used FROM users WHERE user_id = ?')
    .bind(params.uid)
    .first<{ remaining_credits: number; total_used: number }>();

  return {
    remainingCredits: user?.remaining_credits ?? 0,
    totalUsed: user?.total_used ?? 0,
  };
}

/**
 * Atomic refund for an owned in-flight reservation (e.g. AI failure / invalid output).
 */
export async function refundCreditReservation(
  db: D1Database,
  generationId: string,
  reservationToken: string,
  uid: string,
  errorCode: string,
  nowIso = new Date().toISOString(),
): Promise<boolean> {
  const refundToken = crypto.randomUUID();

  const batchResults = await db.batch([
    db
      .prepare(
        `UPDATE generations
         SET status = 'refunded',
             error_code = ?,
             completed_at = ?,
             refund_token = ?
         WHERE id = ?
           AND user_id = ?
           AND status = 'reserved'
           AND reservation_token = ?`,
      )
      .bind(
        errorCode,
        nowIso,
        refundToken,
        generationId,
        uid,
        reservationToken,
      ),
    db
      .prepare(
        `UPDATE users
         SET remaining_credits = MIN(initial_credits, remaining_credits + 1)
         WHERE user_id = ?
           AND EXISTS (
             SELECT 1 FROM generations
             WHERE id = ?
               AND user_id = ?
               AND status = 'refunded'
               AND refund_token = ?
           )`,
      )
      .bind(uid, generationId, uid, refundToken),
  ]);

  return (batchResults[0]?.meta?.changes ?? 0) === 1;
}

/**
 * Atomic recovery ONLY for reservations whose lease has already expired.
 */
async function refundExpiredReservation(
  db: D1Database,
  generationId: string,
  uid: string,
  errorCode: string,
  nowIso: string,
): Promise<boolean> {
  const refundToken = crypto.randomUUID();

  const batchResults = await db.batch([
    db
      .prepare(
        `UPDATE generations
         SET status = 'refunded',
             error_code = ?,
             completed_at = ?,
             refund_token = ?
         WHERE id = ?
           AND user_id = ?
           AND status = 'reserved'
           AND lease_expires_at IS NOT NULL
           AND lease_expires_at <= ?`,
      )
      .bind(errorCode, nowIso, refundToken, generationId, uid, nowIso),
    db
      .prepare(
        `UPDATE users
         SET remaining_credits = MIN(initial_credits, remaining_credits + 1)
         WHERE user_id = ?
           AND EXISTS (
             SELECT 1 FROM generations
             WHERE id = ?
               AND user_id = ?
               AND status = 'refunded'
               AND refund_token = ?
           )`,
      )
      .bind(uid, generationId, uid, refundToken),
  ]);

  return (batchResults[0]?.meta?.changes ?? 0) === 1;
}
