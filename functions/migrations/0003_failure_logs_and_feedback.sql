-- Migration 0003: Failure reason telemetry & structured interest feedback choices

CREATE TABLE IF NOT EXISTS ai_failure_logs (
  id TEXT PRIMARY KEY,
  day_utc TEXT NOT NULL,
  error_code TEXT NOT NULL,
  stage TEXT NOT NULL,
  user_id TEXT,
  created_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_ai_failure_logs_day_code
  ON ai_failure_logs(day_utc, error_code);

ALTER TABLE interest_submissions ADD COLUMN feedback_choice TEXT;
