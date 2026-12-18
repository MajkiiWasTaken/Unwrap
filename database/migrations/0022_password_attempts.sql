-- Keep password verification limits across server restarts.
-- Rows are associated with real users; arbitrary email addresses cannot
-- grow the table without bound.
CREATE TABLE password_attempts (
    user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    window_started_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    attempts SMALLINT NOT NULL CHECK (attempts BETWEEN 1 AND 10)
);
