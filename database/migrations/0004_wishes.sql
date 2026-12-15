CREATE TABLE wishes (
    id UUID PRIMARY KEY,
    creator_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    family_id UUID REFERENCES families(id) ON DELETE CASCADE,
    title TEXT NOT NULL CHECK (char_length(title) BETWEEN 1 AND 160),
    note TEXT NOT NULL DEFAULT '' CHECK (char_length(note) <= 2000),
    product_url TEXT NOT NULL DEFAULT '',
    image_url TEXT NOT NULL DEFAULT '',
    price_minor BIGINT CHECK (price_minor BETWEEN 0 AND 10000000000),
    currency TEXT NOT NULL CHECK (currency IN ('CZK','EUR','USD','GBP')),
    priority SMALLINT NOT NULL CHECK (priority BETWEEN 1 AND 3),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE wish_recipients (
    wish_id UUID NOT NULL REFERENCES wishes(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    accepted BOOLEAN NOT NULL DEFAULT false,
    PRIMARY KEY (wish_id, user_id)
);
CREATE INDEX wishes_family_idx ON wishes(family_id);
CREATE INDEX wishes_creator_idx ON wishes(creator_id);
CREATE INDEX wish_recipients_user_idx ON wish_recipients(user_id);

CREATE FUNCTION detach_family_wishes() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    DELETE FROM wish_recipients r USING wishes w
      WHERE r.wish_id=w.id AND w.family_id=OLD.family_id AND r.user_id=OLD.user_id AND w.creator_id<>OLD.user_id;
    DELETE FROM wish_recipients r USING wishes w
      WHERE r.wish_id=w.id AND w.family_id=OLD.family_id AND w.creator_id=OLD.user_id AND r.user_id<>OLD.user_id;
    UPDATE wishes SET family_id=NULL WHERE family_id=OLD.family_id AND creator_id=OLD.user_id;
    RETURN OLD;
END;
$$;
CREATE TRIGGER family_member_wishes_cleanup AFTER DELETE ON family_members
FOR EACH ROW EXECUTE FUNCTION detach_family_wishes();
