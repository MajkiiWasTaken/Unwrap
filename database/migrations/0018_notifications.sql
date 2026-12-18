CREATE TABLE notification_preferences (
    user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    new_wishes BOOLEAN NOT NULL DEFAULT true,
    shared_invites BOOLEAN NOT NULL DEFAULT true,
    birthdays BOOLEAN NOT NULL DEFAULT true
);

CREATE TABLE notifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    actor_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK (kind IN ('new_wish', 'shared_invite', 'birthday')),
    family_id UUID REFERENCES families(id) ON DELETE CASCADE,
    wish_id UUID REFERENCES wishes(id) ON DELETE CASCADE,
    occurrence DATE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    read_at TIMESTAMPTZ,
    CHECK (
        (kind = 'birthday' AND wish_id IS NULL AND family_id IS NULL AND occurrence IS NOT NULL)
        OR (kind IN ('new_wish', 'shared_invite') AND wish_id IS NOT NULL
            AND family_id IS NOT NULL AND occurrence IS NULL)
    ),
    CHECK (actor_id <> user_id),
    UNIQUE (user_id, kind, wish_id),
    UNIQUE (user_id, kind, actor_id, occurrence)
);

CREATE INDEX notifications_user_created_idx ON notifications(user_id, created_at DESC);

-- Calculate the next annual birthday without storing or revealing a birth year.
-- February 29 is observed on February 28 in years without a leap day.
CREATE FUNCTION next_family_birthday(birthday TEXT, today DATE)
RETURNS DATE LANGUAGE sql IMMUTABLE STRICT AS $$
    WITH parts AS (
        SELECT split_part(birthday, '-', 1)::int AS month,
               split_part(birthday, '-', 2)::int AS day,
               extract(year FROM today)::int AS year
    ), dates AS (
        SELECT make_date(year, month, 1) AS this_month,
               make_date(year + 1, month, 1) AS next_month,
               day
        FROM parts
    ), candidates AS (
        SELECT least(this_month + (day - 1),
                     (this_month + interval '1 month')::date - 1) AS this_date,
               least(next_month + (day - 1),
                     (next_month + interval '1 month')::date - 1) AS next_date
        FROM dates
    )
    SELECT CASE WHEN this_date >= today THEN this_date ELSE next_date END
    FROM candidates
$$;

-- Recheck access on every read. A notification never grants access to a wish.
-- Removed memberships, pending invitations, private wishes, and disabled
-- notification categories cannot leak stale content.
CREATE VIEW visible_notifications AS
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
    AND w.family_id = n.family_id
    AND w.creator_id = n.actor_id
    AND EXISTS (
        SELECT 1 FROM family_members WHERE family_id = w.family_id AND user_id = n.user_id
    )
    AND EXISTS (
        SELECT 1 FROM family_members WHERE family_id = w.family_id AND user_id = w.creator_id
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

-- Carry over still-pending invitations so existing recipients do not miss them.
-- Historic ordinary wishes are intentionally not backfilled.
INSERT INTO notifications(user_id, actor_id, kind, family_id, wish_id)
SELECT r.user_id, w.creator_id, 'shared_invite', w.family_id, w.id
FROM wishes w
JOIN wish_recipients r ON r.wish_id=w.id
JOIN family_members m ON m.family_id=w.family_id AND m.user_id=r.user_id
JOIN family_members owner ON owner.family_id=w.family_id AND owner.user_id=w.creator_id
WHERE NOT r.accepted AND r.user_id<>w.creator_id
ON CONFLICT (user_id,kind,wish_id) DO NOTHING;
