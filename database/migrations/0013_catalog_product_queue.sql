-- Product sitemap entries are candidates, not necessarily product pages.
ALTER TABLE catalog_crawl_queue ADD COLUMN priority SMALLINT NOT NULL DEFAULT 0;

-- Remove the explicitly observed DATART editorial section from the old queue.
-- This does not touch any merchant offers, user wishes, or access cooldowns.
DELETE FROM catalog_crawl_queue
WHERE source_id = 'crawl-datart-cz'
    AND kind = 'product'
    AND url LIKE 'https://www.datart.cz/novinky/%';

-- DATART's main product detail pages use a single path segment.
-- Keep other candidates, but prioritize these over deep editorial paths.
UPDATE catalog_crawl_queue
SET priority = 10
WHERE source_id = 'crawl-datart-cz' AND kind = 'product'
    AND url ~ '^https://www[.]datart[.]cz/[^/?#]+/?([?][^#]*)?$';

UPDATE catalog_crawl_queue
SET priority = 10
WHERE source_id IN ('crawl-insportline-cz', 'crawl-insportline-sk')
    AND kind = 'product' AND url ~ '^https://[^/]+/[0-9]+/[^/?#]+';

CREATE INDEX catalog_crawl_kind_priority_idx
    ON catalog_crawl_queue(source_id, kind, priority DESC, next_due, url);
