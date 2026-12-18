-- Run after migrations on a disposable DB:
-- psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/price_history.sql
BEGIN;
DO $$
DECLARE
    account UUID := gen_random_uuid();
    bookmark UUID := gen_random_uuid();
    offer TEXT := 'test-' || gen_random_uuid()::text;
    url TEXT := 'https://example.test/' || offer;
    prices BIGINT[];
BEGIN
    INSERT INTO users(id,email,display_name,password_hash)
    VALUES (account, account::text || '@example.test', 'Test', 'unused');
    INSERT INTO merchant_offers(id,source_id,merchant,title,country,currency,price_minor,product_url)
    VALUES (offer,'test','Test merchant','Test product','cz','CZK',30000,url);
    INSERT INTO favorite_products(id,user_id,country,product_url,snapshot)
    VALUES (bookmark,account,'cz',url,jsonb_build_object('id',offer)::text);

    UPDATE merchant_offers SET price_minor=25000 WHERE id=offer;
    UPDATE merchant_offers SET price_minor=25000 WHERE id=offer;
    UPDATE merchant_offers SET price_minor=24000 WHERE id=offer;
    SELECT array_agg(price_minor ORDER BY id) INTO prices
    FROM favorite_price_points WHERE favorite_id=bookmark;
    IF prices IS DISTINCT FROM ARRAY[30000,25000,24000]::BIGINT[] THEN
        RAISE EXCEPTION 'Unexpected price history: %', prices;
    END IF;
    DELETE FROM favorite_products WHERE id=bookmark;
    IF EXISTS (SELECT 1 FROM favorite_price_points WHERE favorite_id=bookmark) THEN
        RAISE EXCEPTION 'History was not deleted with bookmark';
    END IF;
END;
$$;
ROLLBACK;
