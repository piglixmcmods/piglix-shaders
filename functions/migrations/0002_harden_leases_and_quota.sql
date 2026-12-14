-- Migration 0002: Reservation leases/ownership tokens & daily quota tracking

ALTER TABLE generations ADD COLUMN reservation_token TEXT;
ALTER TABLE generations ADD COLUMN lease_expires_at TEXT;
ALTER TABLE generations ADD COLUMN refund_token TEXT;

CREATE INDEX IF NOT EXISTS idx_generations_reserved_lease
  ON generations(user_id, status, lease_expires_at);

ALTER TABLE daily_usage_metrics ADD COLUMN actual_neurons INTEGER NOT NULL DEFAULT 0;
