/**
 * Free-tier Cloudflare Workers AI daily limit: 10,000 neurons/UTC day (00:00 UTC reset).
 * Internal safety cap: 8,000 estimated neurons/UTC day (2,000-neuron safety margin).
 *
 * Official model rates for `@cf/meta/llama-3.3-70b-instruct-fp8-fast`:
 * - Input tokens:  26,668 neurons / 1M tokens  (0.026668 / token)
 * - Output tokens: 204,805 neurons / 1M tokens (0.204805 / token)
 *
 * With system allowlist + snapshot + 600-char prompt (~3,200 input tokens ≈ 85 neurons)
 * and MAX_OUTPUT_TOKENS = 950 (typical ~500 tokens ≈ 102 neurons, max ~195 neurons),
 * worst-case single inference is ~280 neurons. We reserve 320 estimated neurons upfront
 * BEFORE calling Workers AI and reconcile against provider token `usage` if returned.
 *
 * IMPORTANT: Because exact Cloudflare billing neuron totals may not appear on every
 * inference response, 8,000 is a conservative internal throttle rather than a billing guarantee.
 */
export const DEFAULT_DAILY_NEURONS_CAP = 8000;
export const ESTIMATED_NEURONS_PER_CALL = 320;

const INPUT_NEURONS_PER_TOKEN = 26668 / 1_000_000;
const OUTPUT_NEURONS_PER_TOKEN = 204805 / 1_000_000;

export function computeEstimatedNeuronsFromUsage(
  promptTokens?: number,
  completionTokens?: number,
): number | null {
  if (
    typeof promptTokens !== 'number' ||
    typeof completionTokens !== 'number' ||
    !Number.isFinite(promptTokens) ||
    !Number.isFinite(completionTokens) ||
    promptTokens < 0 ||
    completionTokens < 0
  ) {
    return null;
  }
  return Math.max(
    1,
    Math.ceil(
      promptTokens * INPUT_NEURONS_PER_TOKEN +
        completionTokens * OUTPUT_NEURONS_PER_TOKEN,
    ),
  );
}

export function getUtcDayKey(now = new Date()): string {
  return now.toISOString().slice(0, 10);
}

export function resolveDailyCap(safetyCapRaw?: string): number {
  const cap = Number.parseInt(safetyCapRaw ?? '', 10);
  return Number.isFinite(cap) && cap > 0 ? cap : DEFAULT_DAILY_NEURONS_CAP;
}

export async function isDailyQuotaAvailable(
  db: D1Database,
  safetyCapRaw?: string,
  now = new Date(),
): Promise<boolean> {
  const safetyCap = resolveDailyCap(safetyCapRaw);
  const dayKey = getUtcDayKey(now);

  const row = await db
    .prepare(
      'SELECT estimated_neurons, quota_exhausted FROM daily_usage_metrics WHERE day_utc = ?',
    )
    .bind(dayKey)
    .first<{ estimated_neurons: number; quota_exhausted: number }>();

  if (!row) return true;
  if (row.quota_exhausted === 1) return false;
  return row.estimated_neurons + ESTIMATED_NEURONS_PER_CALL <= safetyCap;
}

/**
 * Concurrency-safe atomic budget reservation executed BEFORE AI inference.
 * Guarantees concurrent requests cannot reserve more than [safetyCap].
 */
export async function reserveDailyNeuronBudget(
  db: D1Database,
  safetyCapRaw?: string,
  estimatedNeurons = ESTIMATED_NEURONS_PER_CALL,
  now = new Date(),
): Promise<{ reserved: boolean; dayKey: string; reservedNeurons: number }> {
  const safetyCap = resolveDailyCap(safetyCapRaw);
  const dayKey = getUtcDayKey(now);
  const nowIso = now.toISOString();

  await db
    .prepare(
      `INSERT OR IGNORE INTO daily_usage_metrics (
        day_utc, requests_count, success_count, failure_count,
        estimated_neurons, actual_neurons, quota_exhausted, updated_at
      ) VALUES (?, 0, 0, 0, 0, 0, 0, ?)`,
    )
    .bind(dayKey, nowIso)
    .run();

  const updateRes = await db
    .prepare(
      `UPDATE daily_usage_metrics
       SET requests_count = requests_count + 1,
           estimated_neurons = estimated_neurons + ?,
           updated_at = ?
       WHERE day_utc = ?
         AND quota_exhausted = 0
         AND estimated_neurons + ? <= ?`,
    )
    .bind(estimatedNeurons, nowIso, dayKey, estimatedNeurons, safetyCap)
    .run();

  return {
    reserved: (updateRes.meta?.changes ?? 0) === 1,
    dayKey,
    reservedNeurons: estimatedNeurons,
  };
}

/**
 * Finalizes daily quota metrics after AI inference succeeds.
 * Reconciles `actual_neurons` if provider token usage is exposed and accounts
 * for extra retry attempts conservatively when usage is absent.
 */
export async function finalizeDailyQuotaSuccess(
  db: D1Database,
  dayKey: string,
  reservedNeurons: number,
  options?: {
    actualNeurons?: number | null;
    attempts?: number;
    now?: Date;
  },
): Promise<void> {
  const nowIso = (options?.now ?? new Date()).toISOString();
  const actual = options?.actualNeurons;
  const attempts = Math.max(1, options?.attempts ?? 1);

  const reconciledActual =
    typeof actual === 'number' && Number.isFinite(actual) && actual > 0
      ? Math.round(actual)
      : 0;

  // If telemetry returned exact token-derived neurons, adjust delta vs initial reservation.
  // Otherwise, add conservative estimate for any extra retry attempt beyond 1.
  const delta =
    reconciledActual > 0
      ? reconciledActual - reservedNeurons
      : (attempts - 1) * ESTIMATED_NEURONS_PER_CALL;

  await db
    .prepare(
      `UPDATE daily_usage_metrics
       SET success_count = success_count + 1,
           actual_neurons = actual_neurons + ?,
           estimated_neurons = MAX(0, estimated_neurons + ?),
           updated_at = ?
       WHERE day_utc = ?`,
    )
    .bind(reconciledActual, delta, nowIso, dayKey)
    .run();
}

/**
 * Refunds reserved neuron budget on failed inference and marks quota exhausted if 429 hit.
 */
export async function refundDailyQuotaReservation(
  db: D1Database,
  dayKey: string,
  reservedNeurons: number,
  options?: { providerQuotaExhausted?: boolean; now?: Date },
): Promise<void> {
  const nowIso = (options?.now ?? new Date()).toISOString();
  const exhaustedFlag = options?.providerQuotaExhausted ? 1 : 0;
  const refundDelta = options?.providerQuotaExhausted ? 0 : reservedNeurons;

  await db
    .prepare(
      `UPDATE daily_usage_metrics
       SET failure_count = failure_count + 1,
           estimated_neurons = MAX(0, estimated_neurons - ?),
           quota_exhausted = MAX(quota_exhausted, ?),
           updated_at = ?
       WHERE day_utc = ?`,
    )
    .bind(refundDelta, exhaustedFlag, nowIso, dayKey)
    .run();
}

/**
 * Records a non-sensitive AI failure reason event in D1 for analytics/debugging
 * (covering pre-reservation rejections as well as model/validation failures).
 */
export async function recordFailureEvent(
  db: D1Database,
  params: {
    errorCode: string;
    stage: string;
    uid?: string;
    now?: Date;
  },
): Promise<void> {
  const now = params.now ?? new Date();
  const dayUtc = getUtcDayKey(now);
  const nowIso = now.toISOString();
  try {
    await db
      .prepare(
        `INSERT INTO ai_failure_logs (id, day_utc, error_code, stage, user_id, created_at)
         VALUES (?, ?, ?, ?, ?, ?)`,
      )
      .bind(
        crypto.randomUUID(),
        dayUtc,
        params.errorCode.slice(0, 64),
        params.stage.slice(0, 32),
        params.uid ?? null,
        nowIso,
      )
      .run();
  } catch {
    // Telemetry write must never mask the primary user-facing response
  }
}
