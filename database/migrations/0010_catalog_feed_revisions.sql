-- A partner feed is downloaded again only when its advertised revision changes.
CREATE TABLE catalog_feed_revisions (
    source_id TEXT PRIMARY KEY,
    revision TEXT NOT NULL,
    imported_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
