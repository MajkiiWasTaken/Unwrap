-- Keep the existing crawl queue and make ordered lookups efficient.
CREATE INDEX catalog_crawl_order_idx
    ON catalog_crawl_queue(source_id, (kind = 'sitemap') DESC, next_due, url);

-- Persist index changes so that a crash or interrupted indexing loses no work.
CREATE SEQUENCE catalog_crawl_index_revision;

CREATE TABLE catalog_crawl_index_changes (
    id TEXT PRIMARY KEY,
    revision BIGINT NOT NULL DEFAULT nextval('catalog_crawl_index_revision')
);

CREATE FUNCTION queue_crawler_index_change() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    changed_id TEXT;
    changed_source TEXT;
BEGIN
    IF TG_OP = 'DELETE' THEN
        changed_id := OLD.id;
        changed_source := OLD.source_id;
    ELSE
        changed_id := NEW.id;
        changed_source := NEW.source_id;
    END IF;

    IF changed_source LIKE 'crawl-%' THEN
        INSERT INTO catalog_crawl_index_changes(id)
        VALUES (changed_id)
        ON CONFLICT (id) DO UPDATE SET revision = EXCLUDED.revision;
    END IF;
    RETURN NULL;
END;
$$;

CREATE TRIGGER merchant_crawler_index_change
    AFTER INSERT OR UPDATE OR DELETE ON merchant_offers
    FOR EACH ROW EXECUTE FUNCTION queue_crawler_index_change();

-- Include any products that were collected before incremental indexing existed.
INSERT INTO catalog_crawl_index_changes(id)
SELECT id FROM merchant_offers WHERE source_id LIKE 'crawl-%'
ON CONFLICT (id) DO NOTHING;
