-- Migration 0001: Piglix AI Shader Studio schema (Free-tier Cloudflare D1)

CREATE TABLE IF NOT EXISTS users (
  user_id TEXT PRIMARY KEY,
  initial_credits INTEGER NOT NULL DEFAULT 3 CHECK (initial_credits = 3),
  remaining_credits INTEGER NOT NULL DEFAULT 3 CHECK (remaining_credits >= 0 AND remaining_credits <= 3),
  total_used INTEGER NOT NULL DEFAULT 0 CHECK (total_used >= 0),
  experiment_version TEXT NOT NULL DEFAULT 'v1',
  created_at TEXT NOT NULL,
  last_generation_at TEXT,
  interest_submitted INTEGER NOT NULL DEFAULT 0 CHECK (interest_submitted IN (0, 1))
);

CREATE TABLE IF NOT EXISTS generations (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  idempotency_key TEXT NOT NULL,
  request_hash TEXT NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('reserved', 'succeeded', 'failed', 'refunded')),
  prompt_length INTEGER NOT NULL CHECK (prompt_length >= 0),
  model_id TEXT NOT NULL,
  provider TEXT NOT NULL,
  changed_categories_json TEXT,
  patch_json TEXT,
  response_json TEXT,
  error_code TEXT,
  latency_ms INTEGER,
  created_at TEXT NOT NULL,
  completed_at TEXT,
  FOREIGN KEY (user_id) REFERENCES users(user_id),
  UNIQUE (user_id, idempotency_key)
);

CREATE INDEX IF NOT EXISTS idx_generations_user_status_created
  ON generations(user_id, status, created_at);

CREATE TABLE IF NOT EXISTS interest_submissions (
  user_id TEXT PRIMARY KEY,
  interested INTEGER NOT NULL CHECK (interested IN (0, 1)),
  total_used INTEGER NOT NULL CHECK (total_used >= 0),
  remaining_credits INTEGER NOT NULL CHECK (remaining_credits >= 0),
  experiment_version TEXT NOT NULL,
  submitted_at TEXT NOT NULL,
  FOREIGN KEY (user_id) REFERENCES users(user_id)
);

CREATE TABLE IF NOT EXISTS daily_usage_metrics (
  day_utc TEXT PRIMARY KEY,
  requests_count INTEGER NOT NULL DEFAULT 0,
  success_count INTEGER NOT NULL DEFAULT 0,
  failure_count INTEGER NOT NULL DEFAULT 0,
  estimated_neurons INTEGER NOT NULL DEFAULT 0,
  quota_exhausted INTEGER NOT NULL DEFAULT 0 CHECK (quota_exhausted IN (0, 1)),
  updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS rate_limits (
  rate_key TEXT PRIMARY KEY,
  window_start_ms INTEGER NOT NULL,
  request_count INTEGER NOT NULL
);
