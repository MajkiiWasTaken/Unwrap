-- Store only observed catalog prices for bookmarked offers.
-- Exact offer IDs distinguish different feeds, merchants and product variants.
CREATE INDEX favorite_products_catalog_lookup
    ON favorite_products(country, product_url);

CREATE TABLE favorite_price_points (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    favorite_id UUID NOT NULL REFERENCES favorite_products(id) ON DELETE CASCADE,
    price_minor BIGINT NOT NULL CHECK (price_minor BETWEEN 0 AND 10000000000),
    currency TEXT NOT NULL CHECK (currency IN ('CZK','EUR','GBP','USD')),
    observed_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX favorite_price_points_recent
    ON favorite_price_points(favorite_id, id DESC);

-- Avoid recording identical consecutive prices and bound storage per bookmark.
CREATE FUNCTION record_favorite_price(
    favorite UUID, amount BIGINT, denomination TEXT
) RETURNS void LANGUAGE plpgsql AS $$
DECLARE
    previous favorite_price_points%ROWTYPE;
BEGIN
    IF amount IS NULL THEN
        RETURN;
    END IF;
    PERFORM 1 FROM favorite_products WHERE id = favorite FOR UPDATE;
    IF NOT FOUND THEN
        RETURN;
    END IF;
    SELECT * INTO previous FROM favorite_price_points
    WHERE favorite_id = favorite ORDER BY id DESC LIMIT 1;
    IF FOUND AND previous.price_minor = amount AND previous.currency = denomination THEN
        RETURN;
    END IF;
    INSERT INTO favorite_price_points(favorite_id, price_minor, currency)
    VALUES (favorite, amount, denomination);
    DELETE FROM favorite_price_points
    WHERE favorite_id = favorite AND id IN (
        SELECT id FROM favorite_price_points
        WHERE favorite_id = favorite ORDER BY id DESC OFFSET 180
    );
END;
$$;

-- This executes inside existing import/crawler transactions, not on phones.
CREATE FUNCTION capture_watched_offer_price()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    favorite UUID;
BEGIN
    IF NEW.price_minor IS NULL THEN
        RETURN NEW;
    END IF;
    IF TG_OP = 'UPDATE' THEN
        IF NEW.price_minor IS NOT DISTINCT FROM OLD.price_minor
            AND NEW.currency = OLD.currency THEN
            RETURN NEW;
        END IF;
    END IF;
    FOR favorite IN
        SELECT id FROM favorite_products
        WHERE country = NEW.country AND product_url = NEW.product_url
            AND (snapshot::jsonb->>'id') = NEW.id
        ORDER BY id
    LOOP
        PERFORM record_favorite_price(favorite, NEW.price_minor, NEW.currency);
    END LOOP;
    RETURN NEW;
END;
$$;

CREATE TRIGGER watched_offer_price_capture
AFTER INSERT OR UPDATE OF price_minor, currency ON merchant_offers
FOR EACH ROW EXECUTE FUNCTION capture_watched_offer_price();

-- Seed from the current real catalog, not the client-supplied snapshot price.
CREATE FUNCTION seed_favorite_price()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    offer merchant_offers%ROWTYPE;
BEGIN
    IF TG_OP = 'UPDATE' THEN
        IF (OLD.snapshot::jsonb->>'id') = (NEW.snapshot::jsonb->>'id') THEN
            RETURN NEW;
        END IF;
        DELETE FROM favorite_price_points WHERE favorite_id = NEW.id;
    END IF;
    SELECT * INTO offer FROM merchant_offers
    WHERE id = (NEW.snapshot::jsonb->>'id')
        AND country = NEW.country AND product_url = NEW.product_url;
    IF FOUND THEN
        PERFORM record_favorite_price(NEW.id, offer.price_minor, offer.currency);
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER favorite_price_seed
AFTER INSERT OR UPDATE OF snapshot ON favorite_products
FOR EACH ROW EXECUTE FUNCTION seed_favorite_price();

INSERT INTO favorite_price_points(favorite_id, price_minor, currency)
SELECT f.id, m.price_minor, m.currency
FROM favorite_products f JOIN merchant_offers m
    ON m.id = (f.snapshot::jsonb->>'id')
    AND m.country = f.country AND m.product_url = f.product_url
WHERE m.price_minor IS NOT NULL;
