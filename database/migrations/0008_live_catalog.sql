-- Cache public search results briefly and enforce a persistent cost limit.
-- No user identity is included in cache entries or sent to the provider.
CREATE TABLE catalog_search_cache (
    cache_key TEXT PRIMARY KEY,
    payload TEXT NOT NULL,
    expires_at TIMESTAMPTZ NOT NULL
);

CREATE TABLE catalog_search_usage (
    month DATE PRIMARY KEY,
    attempts INTEGER NOT NULL CHECK (attempts >= 0)
);
