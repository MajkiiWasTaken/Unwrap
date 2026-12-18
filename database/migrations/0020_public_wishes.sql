-- Existing private and family-specific wishes retain their original scope.
-- A public wish is shared with the author's current and future families.
ALTER TABLE wishes ADD COLUMN public_shared BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE wishes ADD CONSTRAINT public_wish_no_fixed_family
    CHECK (NOT public_shared OR (family_id IS NULL AND event_id IS NULL));

-- All family contexts in which a wish may appear. Private wishes have no rows.
CREATE VIEW wish_family_access AS
SELECT w.id AS wish_id, owner.family_id
FROM wishes w
JOIN family_members owner ON owner.user_id = w.creator_id
WHERE w.public_shared OR owner.family_id = w.family_id;

-- One eligible context per viewer, even if they share several families.
CREATE OR REPLACE VIEW gift_reservation_access AS
SELECT DISTINCT ON (w.id, member.user_id)
    w.id AS wish_id, scope.family_id, member.user_id
FROM wishes w
JOIN wish_family_access scope ON scope.wish_id = w.id
JOIN family_members member ON member.family_id = scope.family_id
WHERE member.user_id <> w.creator_id
    AND NOT EXISTS (
        SELECT 1 FROM wish_recipients recipient
        WHERE recipient.wish_id = w.id
            AND (recipient.user_id = member.user_id OR NOT recipient.accepted)
    )
ORDER BY w.id, member.user_id, scope.family_id;

-- The reservation belongs to the wish and buyer, not their chosen family.
-- Leaving one family must not release it if the buyer still has access.
ALTER TABLE gift_reservations
    DROP CONSTRAINT gift_reservations_family_id_buyer_id_fkey;
ALTER TABLE gift_reservations
    ADD CONSTRAINT gift_reservations_buyer_fkey
    FOREIGN KEY (buyer_id) REFERENCES users(id) ON DELETE CASCADE;

DROP TRIGGER wish_reservation_family_cleanup ON wishes;
DROP FUNCTION clear_reservation_on_family_change();

CREATE FUNCTION clear_ineligible_reservation_on_scope_change()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    DELETE FROM gift_reservations g
    WHERE g.wish_id = NEW.id AND NOT EXISTS (
        SELECT 1 FROM gift_reservation_access a
        WHERE a.wish_id = g.wish_id AND a.user_id = g.buyer_id
    );
    RETURN NEW;
END;
$$;

CREATE TRIGGER wish_reservation_scope_cleanup
AFTER UPDATE OF family_id, public_shared ON wishes
FOR EACH ROW EXECUTE FUNCTION clear_ineligible_reservation_on_scope_change();

-- Run after the existing family-member wish cleanup.
CREATE FUNCTION clear_ineligible_reservations_on_leave()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    DELETE FROM gift_reservations g USING wishes w
    WHERE g.wish_id = w.id
      AND (g.buyer_id = OLD.user_id OR w.creator_id = OLD.user_id)
      AND NOT EXISTS (
          SELECT 1 FROM gift_reservation_access a
          WHERE a.wish_id = g.wish_id AND a.user_id = g.buyer_id
      );
    RETURN OLD;
END;
$$;

CREATE TRIGGER zz_reservation_membership_cleanup
AFTER DELETE ON family_members
FOR EACH ROW EXECUTE FUNCTION clear_ineligible_reservations_on_leave();

-- New public-wish notifications do not depend on a single family.
ALTER TABLE notifications DROP CONSTRAINT notifications_check;
ALTER TABLE notifications ADD CONSTRAINT notification_context CHECK (
    (kind = 'birthday' AND wish_id IS NULL AND family_id IS NULL AND occurrence IS NOT NULL)
    OR (kind = 'new_wish' AND wish_id IS NOT NULL AND occurrence IS NULL)
    OR (kind = 'shared_invite' AND wish_id IS NOT NULL
        AND family_id IS NOT NULL AND occurrence IS NULL)
);

CREATE OR REPLACE VIEW visible_notifications AS
SELECT n.id, n.user_id, n.kind, n.actor_id, u.display_name AS actor_name,
       n.family_id, n.wish_id, w.title AS wish_title,
       n.occurrence, n.created_at, n.read_at
FROM notifications n
JOIN users u ON u.id = n.actor_id
LEFT JOIN wishes w ON w.id = n.wish_id
LEFT JOIN notification_preferences p ON p.user_id = n.user_id
WHERE (
    n.kind = 'birthday'
    AND coalesce(p.birthdays, true)
    AND n.occurrence = next_family_birthday(u.birthday, current_date)
    AND n.occurrence BETWEEN current_date AND current_date + 7
    AND EXISTS (
        SELECT 1 FROM family_members viewer
        JOIN family_members actor ON actor.family_id = viewer.family_id
        WHERE viewer.user_id = n.user_id AND actor.user_id = n.actor_id
    )
) OR (
    n.kind IN ('new_wish', 'shared_invite')
    AND w.family_id IS NOT DISTINCT FROM n.family_id
    AND w.creator_id = n.actor_id
    AND EXISTS (
        SELECT 1 FROM wish_family_access a
        JOIN family_members m ON m.family_id = a.family_id
        WHERE a.wish_id = w.id AND m.user_id = n.user_id
    )
    AND (
        (n.kind = 'shared_invite' AND coalesce(p.shared_invites, true)
            AND EXISTS (
                SELECT 1 FROM wish_recipients r WHERE r.wish_id = w.id
                    AND r.user_id = n.user_id AND NOT r.accepted
            ))
        OR (n.kind = 'new_wish' AND coalesce(p.new_wishes, true)
            AND NOT EXISTS (
                SELECT 1 FROM wish_recipients r WHERE r.wish_id = w.id
                    AND (r.user_id = n.user_id OR NOT r.accepted)
            ))
    )
);

