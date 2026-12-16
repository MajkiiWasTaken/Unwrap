-- Remember which sitemap supplied each product candidate.
ALTER TABLE catalog_crawl_queue ADD COLUMN origin_sitemap TEXT;

-- Earlier versions combined product, brand, article and category sitemaps.
-- Rebuild the unverified candidate lists for the five stores whose sitemap
-- structures have now been identified. Never delete an imported offer, wish,
-- access cooldown, or queued refresh for an already imported offer.
DELETE FROM catalog_crawl_queue q
WHERE q.kind = 'product'
    AND q.source_id IN (
        'crawl-datart-cz',
        'crawl-4home-cz',
        'crawl-dobrovsky-cz',
        'crawl-luxor-cz',
        'crawl-tescoma-cz'
    )
    AND NOT EXISTS (
        SELECT 1 FROM merchant_offers o
        WHERE o.source_id = q.source_id AND o.product_url = q.url
    );

-- Rediscover only the permitted sitemap paths using the new crawler.
-- Existing site-level cooldowns remain effective.
UPDATE catalog_crawl_queue
SET next_due = now()
WHERE kind = 'sitemap'
    AND source_id IN (
        'crawl-datart-cz',
        'crawl-4home-cz',
        'crawl-dobrovsky-cz',
        'crawl-luxor-cz',
        'crawl-tescoma-cz'
    );

ANALYZE catalog_crawl_queue;
