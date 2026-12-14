import { ensureUserRow } from '../credits/credit_transactions.js';

export interface InterestSubmissionResult {
  success: true;
  interested: boolean;
  message: string;
}

export class InterestError extends Error {
  readonly code: string;
  readonly status: number;
  readonly previousInterested?: boolean;

  constructor(
    code: string,
    message: string,
    status = 400,
    previousInterested?: boolean,
  ) {
    super(message);
    this.name = 'InterestError';
    this.code = code;
    this.status = status;
    this.previousInterested = previousInterested;
  }
}

export function formatInterestMessage(interested: boolean): string {
  return interested
    ? 'Thanks! Our team will review your request and increase your quota if available.'
    : "Thanks for your feedback! We'll keep improving this AI feature.";
}

/**
 * Enforces server-side rules for credit exhaustion feedback:
 * 1) Allowed ONLY when server D1 `remaining_credits === 0`.
 * 2) Reads usage & credits exclusively from D1 (never trusts client values).
 * 3) One submission per UID; rejects duplicates safely with HTTP 409.
 * 4) Commits atomically via D1 `batch()`.
 */
export async function submitCreditInterest(
  db: D1Database,
  uid: string,
  interested: unknown,
  experimentVersion: string,
  nowIso = new Date().toISOString(),
): Promise<InterestSubmissionResult> {
  if (typeof interested !== 'boolean') {
    throw new InterestError('INVALID_INTEREST_VALUE', '"interested" must be true or false.', 400);
  }

  const user = await ensureUserRow(db, uid, experimentVersion, nowIso);

  const existing = await db
    .prepare('SELECT interested FROM interest_submissions WHERE user_id = ?')
    .bind(uid)
    .first<{ interested: number }>();

  if (existing || user.interest_submitted === 1) {
    const prevInterested = existing ? existing.interested === 1 : undefined;
    throw new InterestError(
      'INTEREST_ALREADY_SUBMITTED',
      prevInterested !== undefined
        ? formatInterestMessage(prevInterested)
        : 'Your feedback has already been submitted.',
      409,
      prevInterested,
    );
  }

  if (user.remaining_credits > 0) {
    throw new InterestError(
      'CREDITS_STILL_REMAIN',
      'Feedback opens after all 3 free AI credits are used.',
      409,
    );
  }

  const interestedInt = interested ? 1 : 0;
  const feedbackChoice = interested ? 'need_more_credits' : 'not_liked';

  let batchRes: D1Result[];
  try {
    batchRes = await db.batch([
      db
        .prepare(
          `INSERT INTO interest_submissions (
            user_id, interested, feedback_choice, total_used, remaining_credits, experiment_version, submitted_at
          )
          SELECT u.user_id, ?, ?, u.total_used, u.remaining_credits, u.experiment_version, ?
          FROM users u
          WHERE u.user_id = ?
            AND u.remaining_credits = 0
            AND u.interest_submitted = 0`,
        )
        .bind(interestedInt, feedbackChoice, nowIso, uid),
      db
        .prepare(
          `UPDATE users
           SET interest_submitted = 1
           WHERE user_id = ?
             AND remaining_credits = 0
             AND interest_submitted = 0
             AND EXISTS (
               SELECT 1 FROM interest_submissions WHERE user_id = ?
             )`,
        )
        .bind(uid, uid),
    ]);
  } catch {
    const dup = await db
      .prepare('SELECT interested FROM interest_submissions WHERE user_id = ?')
      .bind(uid)
      .first<{ interested: number }>();
    const prev = dup ? dup.interested === 1 : undefined;
    throw new InterestError(
      'INTEREST_ALREADY_SUBMITTED',
      prev !== undefined
        ? formatInterestMessage(prev)
        : 'Your feedback has already been submitted.',
      409,
      prev,
    );
  }

  if ((batchRes[0]?.meta?.changes ?? 0) !== 1 || (batchRes[1]?.meta?.changes ?? 0) !== 1) {
    throw new InterestError(
      'INTEREST_SUBMISSION_REJECTED',
      'Feedback could not be recorded because credits or submission status changed.',
      409,
    );
  }

  return {
    success: true,
    interested,
    message: formatInterestMessage(interested),
  };
}
