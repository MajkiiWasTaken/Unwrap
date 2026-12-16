-- Merchant offers are independent of wishes. Removing a feed never deletes
-- an existing wish, its photo reference or its reservation.
CREATE TABLE merchant_offers (
    id TEXT PRIMARY KEY,
    source_id TEXT NOT NULL,
    merchant TEXT NOT NULL,
    title TEXT NOT NULL,
    brand TEXT,
    category TEXT NOT NULL DEFAULT '',
    country TEXT NOT NULL,
    currency TEXT NOT NULL CHECK (currency IN ('CZK', 'EUR', 'GBP', 'USD')),
    price_minor BIGINT CHECK (price_minor BETWEEN 0 AND 10000000000),
    image_url TEXT NOT NULL DEFAULT '',
    product_url TEXT NOT NULL,
    delivery TEXT,
    refreshed_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX merchant_offers_source_idx ON merchant_offers(source_id);
CREATE INDEX merchant_offers_country_idx ON merchant_offers(country);
