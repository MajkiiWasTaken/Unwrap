-- Favorites are personal bookmarks, not wishes or family activity.
CREATE TABLE favorite_products (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    country TEXT NOT NULL CHECK (country IN ('cz','sk','de','gb','us')),
    product_url TEXT NOT NULL CHECK (char_length(product_url) <= 2048),
    snapshot TEXT NOT NULL CHECK (octet_length(snapshot) <= 16384),
    saved_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id,country,product_url)
);

CREATE INDEX favorite_products_user_idx ON favorite_products(user_id,saved_at DESC);

CREATE TABLE favorite_merchants (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    country TEXT NOT NULL CHECK (country IN ('cz','sk','de','gb','us')),
    merchant TEXT NOT NULL CHECK (char_length(merchant) BETWEEN 1 AND 160),
    merchant_key TEXT NOT NULL,
    saved_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id,country,merchant_key)
);

CREATE INDEX favorite_merchants_user_idx ON favorite_merchants(user_id,saved_at DESC);

-- Exact shop browsing uses the existing merchant catalog directly.
CREATE INDEX merchant_offers_shop_idx
    ON merchant_offers(country, lower(merchant), id);
