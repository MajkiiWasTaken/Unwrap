-- Persistent discovery and refresh queue, independent of user wishes.
CREATE TABLE catalog_crawl_queue (
    source_id TEXT NOT NULL,
    url TEXT NOT NULL,
    kind TEXT NOT NULL CHECK (kind IN ('sitemap', 'product')),
    next_due TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (source_id, url)
);

CREATE INDEX catalog_crawl_due_idx
    ON catalog_crawl_queue(source_id, next_due);

-- Persist a cooldown across restarts if a shop rejects automated requests.
CREATE TABLE catalog_crawl_cooldowns (
    source_id TEXT PRIMARY KEY,
    blocked_until TIMESTAMPTZ NOT NULL
);
