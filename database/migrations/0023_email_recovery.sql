-- Existing accounts retain their sessions, but their email is not yet verified.
ALTER TABLE users ADD COLUMN email_verified_at TIMESTAMPTZ;

CREATE TABLE email_codes (
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    purpose TEXT NOT NULL CHECK (purpose IN ('verify', 'reset')),
    code_mac BYTEA NOT NULL CHECK (octet_length(code_mac) = 32),
    expires_at TIMESTAMPTZ NOT NULL,
    attempts INTEGER NOT NULL DEFAULT 0 CHECK (attempts BETWEEN 0 AND 5),
    PRIMARY KEY (user_id, purpose)
);

-- Keep the sending limit even after a code has been consumed.
CREATE TABLE email_send_limits (
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    purpose TEXT NOT NULL CHECK (purpose IN ('verify', 'reset')),
    window_started_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    last_sent_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    sends INTEGER NOT NULL DEFAULT 1 CHECK (sends BETWEEN 1 AND 3),
    PRIMARY KEY (user_id, purpose)
);

-- A persistent global budget protects the mail service from bulk abuse.
CREATE TABLE email_send_budget (
    id BOOLEAN PRIMARY KEY DEFAULT true CHECK (id),
    window_started_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    sends INTEGER NOT NULL DEFAULT 1 CHECK (sends BETWEEN 1 AND 120)
);
