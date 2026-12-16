-- A wish can have only one buyer. Leaving the family or deleting a wish
-- automatically removes the corresponding reservation.
CREATE TABLE gift_reservations (
    wish_id UUID PRIMARY KEY REFERENCES wishes(id) ON DELETE CASCADE,
    family_id UUID NOT NULL,
    buyer_id UUID NOT NULL,
    purchased BOOLEAN NOT NULL DEFAULT false,
    FOREIGN KEY (family_id, buyer_id)
        REFERENCES family_members(family_id, user_id) ON DELETE CASCADE
);

CREATE INDEX gift_reservations_member_idx
    ON gift_reservations(family_id, buyer_id);

-- Only members who are not recipients of a confirmed family wish can buy it.
-- This view is shared by the read and write paths to keep their rules identical.
CREATE VIEW gift_reservation_access AS
SELECT
    w.id AS wish_id,
    w.family_id,
    member.user_id
FROM wishes w
JOIN family_members member ON member.family_id = w.family_id
WHERE member.user_id <> w.creator_id
    AND EXISTS (
        SELECT 1
        FROM family_members owner
        WHERE owner.family_id = w.family_id
            AND owner.user_id = w.creator_id
    )
    AND NOT EXISTS (
        SELECT 1
        FROM wish_recipients recipient
        WHERE recipient.wish_id = w.id
            AND (
                recipient.user_id = member.user_id
                OR NOT recipient.accepted
            )
    );

-- Family changes must not carry a reservation into a different family.
CREATE FUNCTION clear_reservation_on_family_change()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.family_id IS DISTINCT FROM OLD.family_id THEN
        DELETE FROM gift_reservations WHERE wish_id = OLD.id;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER wish_reservation_family_cleanup
BEFORE UPDATE OF family_id ON wishes
FOR EACH ROW EXECUTE FUNCTION clear_reservation_on_family_change();
