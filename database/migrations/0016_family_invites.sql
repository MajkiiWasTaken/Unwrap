-- Old unused UUID invitations are replaced by short, one-time codes.
DELETE FROM family_invites;

ALTER TABLE family_invites
    ADD CONSTRAINT family_invites_short_code
    CHECK (code ~ '^[a-z0-9]{6}$');

ALTER TABLE family_invites
    ALTER COLUMN expires_at SET DEFAULT now() + interval '24 hours';

-- A new invitation replaces the previous one for the same family.
CREATE UNIQUE INDEX family_invites_one_per_family
    ON family_invites(family_id);

-- Store the attempt limit in PostgreSQL so restarting the API cannot reset it.
CREATE TABLE family_join_attempts (
    user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    window_started_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    attempts INTEGER NOT NULL CHECK (attempts BETWEEN 1 AND 10)
);
