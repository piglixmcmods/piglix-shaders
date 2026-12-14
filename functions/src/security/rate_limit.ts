export class RateLimitError extends Error {
  readonly code: string;
  readonly status = 429;
  readonly retryAfterSeconds: number;

  constructor(retryAfterSeconds: number, code = 'RATE_LIMITED', message = 'Too many requests. Please wait a moment and try again.') {
    super(message);
    this.name = 'RateLimitError';
    this.code = code;
    this.retryAfterSeconds = retryAfterSeconds;
  }
}

export async function enforceRateLimit(
  db: D1Database,
  rateKey: string,
  maxRequests: number,
  windowMs = 60_000,
  nowMs = Date.now(),
  errorCode = 'RATE_LIMITED',
  errorMessage = 'Too many requests. Please wait a moment and try again.',
): Promise<void> {
  const limit = Math.max(1, maxRequests);

  // Roll/initialize window atomically when expired or absent, otherwise increment only below limit.
  const row = await db
    .prepare('SELECT window_start_ms, request_count FROM rate_limits WHERE rate_key = ?')
    .bind(rateKey)
    .first<{ window_start_ms: number; request_count: number }>();

  if (!row || nowMs - row.window_start_ms >= windowMs) {
    await db
      .prepare(
        `INSERT INTO rate_limits (rate_key, window_start_ms, request_count)
         VALUES (?, ?, 1)
         ON CONFLICT(rate_key) DO UPDATE SET
           window_start_ms = excluded.window_start_ms,
           request_count = 1`,
      )
      .bind(rateKey, nowMs)
      .run();
    return;
  }

  const updateRes = await db
    .prepare(
      `UPDATE rate_limits
       SET request_count = request_count + 1
       WHERE rate_key = ? AND request_count < ? AND (? - window_start_ms) < ?`,
    )
    .bind(rateKey, limit, nowMs, windowMs)
    .run();

  if ((updateRes.meta?.changes ?? 0) !== 1) {
    const retryAfter = Math.max(1, Math.ceil((row.window_start_ms + windowMs - nowMs) / 1000));
    throw new RateLimitError(retryAfter, errorCode, errorMessage);
  }
}

export async function enforceDailyUidCeiling(
  db: D1Database,
  uid: string,
  maxDailyPerUid = 15,
  now = new Date(),
): Promise<void> {
  const dayUtc = now.toISOString().slice(0, 10);
  const utcDayStartMs = Date.parse(`${dayUtc}T00:00:00.000Z`);
  await enforceRateLimit(
    db,
    `daily:uid:${uid}:${dayUtc}`,
    maxDailyPerUid,
    86_400_000,
    now.getTime(),
    'DAILY_UID_CEILING',
    'Daily request ceiling reached for this device session. Please try again tomorrow.',
  );
  void utcDayStartMs;
}
