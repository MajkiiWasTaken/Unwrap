-- Profile data belongs to the account, not to an individual device.
ALTER TABLE users
    ADD COLUMN bio TEXT NOT NULL DEFAULT '' CHECK (char_length(bio) <= 160),
    ADD COLUMN avatar_jpeg BYTEA CHECK (octet_length(avatar_jpeg) <= 524288),
    ADD COLUMN avatar_version UUID,
    ADD CONSTRAINT user_avatar_consistency
        CHECK ((avatar_jpeg IS NULL) = (avatar_version IS NULL));
