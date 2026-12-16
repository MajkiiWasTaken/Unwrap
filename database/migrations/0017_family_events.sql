-- Birthdays retain only a month and day, never a birth year.
ALTER TABLE users ADD COLUMN birthday TEXT
    CHECK (birthday IS NULL OR birthday ~
        '^((01|03|05|07|08|10|12)-(0[1-9]|[12][0-9]|3[01])|(04|06|09|11)-(0[1-9]|[12][0-9]|30)|02-(0[1-9]|1[0-9]|2[0-9]))$');

CREATE TABLE family_events (
    id UUID PRIMARY KEY,
    family_id UUID NOT NULL REFERENCES families(id) ON DELETE CASCADE,
    creator_id UUID NOT NULL REFERENCES users(id),
    title TEXT NOT NULL CHECK (char_length(title) BETWEEN 1 AND 100),
    event_date DATE NOT NULL,
    UNIQUE (id, family_id)
);

CREATE INDEX family_events_date_idx ON family_events(family_id, event_date);

ALTER TABLE wishes ADD COLUMN event_id UUID;
ALTER TABLE wishes ADD CONSTRAINT wish_event_family
    FOREIGN KEY (event_id, family_id) REFERENCES family_events(id, family_id)
    ON DELETE SET NULL (event_id);
ALTER TABLE wishes ADD CONSTRAINT wish_event_requires_family
    CHECK (event_id IS NULL OR family_id IS NOT NULL);

-- Leaving a family makes personal wishes private. Clear their event as well.
CREATE FUNCTION detach_private_wish_event() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.family_id IS NULL THEN
        NEW.event_id = NULL;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER wish_event_detach
BEFORE UPDATE OF family_id ON wishes
FOR EACH ROW EXECUTE FUNCTION detach_private_wish_event();
