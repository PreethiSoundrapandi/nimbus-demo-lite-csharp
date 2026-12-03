-- The Payment API also creates this table idempotently on first insert.
CREATE TABLE IF NOT EXISTS payment_tokens (
  token_id TEXT PRIMARY KEY,
  txn_id TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS webhook_events (
  event_id TEXT PRIMARY KEY,
  received_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
