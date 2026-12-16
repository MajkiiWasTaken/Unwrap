-- Search Czech text with or without diacritics, without extra DB extensions.
CREATE FUNCTION catalog_search_text(value TEXT)
RETURNS TEXT LANGUAGE SQL IMMUTABLE STRICT AS $$
    SELECT translate(lower(value), 'áčďéěíňóřšťúůýžäöüå', 'acdeeinorstuuyzaoua');
$$;

CREATE TABLE catalog_categories (
    slug TEXT PRIMARY KEY,
    name_cs TEXT NOT NULL,
    name_en TEXT NOT NULL
);

CREATE TABLE catalog_products (
    id TEXT PRIMARY KEY,
    title_cs TEXT NOT NULL CHECK (char_length(title_cs) BETWEEN 1 AND 160),
    title_en TEXT NOT NULL CHECK (char_length(title_en) BETWEEN 1 AND 160),
    brand TEXT NOT NULL,
    category TEXT NOT NULL REFERENCES catalog_categories(slug),
    product_url TEXT NOT NULL DEFAULT '',
    price_minor BIGINT CHECK (price_minor BETWEEN 0 AND 10000000000),
    currency TEXT NOT NULL DEFAULT 'CZK'
        CHECK (currency IN ('CZK', 'EUR', 'USD', 'GBP')),
    is_demo BOOLEAN NOT NULL DEFAULT false,
    active BOOLEAN NOT NULL DEFAULT true
);

CREATE INDEX catalog_products_category_idx ON catalog_products(category);
CREATE INDEX catalog_products_brand_idx ON catalog_products(brand);

INSERT INTO catalog_categories (slug, name_cs, name_en) VALUES
    ('electronics', 'Elektronika', 'Electronics'),
    ('gaming', 'Hry a zábava', 'Gaming & entertainment'),
    ('fashion', 'Móda a doplňky', 'Fashion & accessories'),
    ('home', 'Domov a kuchyně', 'Home & kitchen'),
    ('sport', 'Sport a outdoor', 'Sports & outdoors'),
    ('beauty', 'Kosmetika a péče', 'Beauty & care'),
    ('hobbies', 'Koníčky a kreativita', 'Hobbies & creativity');

-- Starter entries are examples, not retailer offers. No invented prices,
-- availability information or product links are stored.
INSERT INTO catalog_products (
    id, title_cs, title_en, brand, category, is_demo
) VALUES
    ('apple-airpods-pro', 'AirPods Pro', 'AirPods Pro', 'Apple', 'electronics', true),
    ('apple-watch', 'Apple Watch', 'Apple Watch', 'Apple', 'electronics', true),
    ('sony-wh-ch720n', 'Sluchátka WH-CH720N', 'WH-CH720N headphones', 'Sony', 'electronics', true),
    ('jbl-flip', 'Přenosný reproduktor Flip', 'Flip portable speaker', 'JBL', 'electronics', true),
    ('logitech-mx-master', 'Myš MX Master', 'MX Master mouse', 'Logitech', 'electronics', true),
    ('kindle-paperwhite', 'Čtečka Kindle Paperwhite', 'Kindle Paperwhite e-reader', 'Amazon', 'electronics', true),
    ('sony-dualsense', 'Ovladač DualSense', 'DualSense controller', 'Sony', 'gaming', true),
    ('nintendo-switch', 'Nintendo Switch', 'Nintendo Switch', 'Nintendo', 'gaming', true),
    ('xbox-controller', 'Bezdrátový ovladač Xbox', 'Xbox wireless controller', 'Xbox', 'gaming', true),
    ('lego-technic', 'Stavebnice Technic', 'Technic building set', 'LEGO', 'hobbies', true),
    ('lego-botanical', 'Stavebnice Botanicals', 'Botanicals building set', 'LEGO', 'hobbies', true),
    ('faber-castell-pencils', 'Sada pastelek', 'Colour pencil set', 'Faber-Castell', 'hobbies', true),
    ('moleskine-notebook', 'Zápisník Classic', 'Classic notebook', 'Moleskine', 'hobbies', true),
    ('nike-air-force', 'Tenisky Air Force 1', 'Air Force 1 sneakers', 'Nike', 'fashion', true),
    ('adidas-samba', 'Tenisky Samba', 'Samba sneakers', 'adidas', 'fashion', true),
    ('fjallraven-kanken', 'Batoh Kånken', 'Kånken backpack', 'Fjällräven', 'fashion', true),
    ('casio-g-shock', 'Hodinky G-SHOCK', 'G-SHOCK watch', 'Casio', 'fashion', true),
    ('delonghi-dedica', 'Kávovar Dedica', 'Dedica espresso machine', 'De''Longhi', 'home', true),
    ('bodum-french-press', 'French press', 'French press', 'Bodum', 'home', true),
    ('kitchenaid-artisan', 'Kuchyňský robot Artisan', 'Artisan stand mixer', 'KitchenAid', 'home', true),
    ('ikea-tradfri', 'Chytré osvětlení TRÅDFRI', 'TRÅDFRI smart lighting', 'IKEA', 'home', true),
    ('garmin-forerunner', 'Běžecké hodinky Forerunner', 'Forerunner running watch', 'Garmin', 'sport', true),
    ('salomon-speedcross', 'Trailové boty Speedcross', 'Speedcross trail shoes', 'Salomon', 'sport', true),
    ('osprey-daylite', 'Batoh Daylite', 'Daylite backpack', 'Osprey', 'sport', true),
    ('nalgene-bottle', 'Láhev na vodu', 'Water bottle', 'Nalgene', 'sport', true),
    ('cerave-cream', 'Hydratační krém', 'Moisturising cream', 'CeraVe', 'beauty', true),
    ('ordinary-niacinamide', 'Sérum Niacinamide', 'Niacinamide serum', 'The Ordinary', 'beauty', true),
    ('rituals-gift-set', 'Dárková sada', 'Gift set', 'Rituals', 'beauty', true);
