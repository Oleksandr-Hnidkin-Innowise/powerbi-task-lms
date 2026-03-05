-- 0
CREATE SCHEMA IF NOT EXISTS stage;

DROP TABLE IF EXISTS stage.stg_initial;
CREATE TABLE stage.stg_initial (
    row_id TEXT, order_id TEXT, order_date TEXT, ship_date TEXT, ship_mode TEXT,
    customer_id TEXT, customer_name TEXT, segment TEXT, country TEXT, city TEXT,
    state TEXT, postal_code TEXT, region TEXT, product_id TEXT, category TEXT,
    sub_category TEXT, product_name TEXT, sales TEXT, quantity TEXT,
    discount TEXT, profit TEXT
);

DROP TABLE IF EXISTS stage.stg_secondary;
CREATE TABLE stage.stg_secondary (
    row_id TEXT, order_id TEXT, order_date TEXT, ship_date TEXT, ship_mode TEXT,
    customer_id TEXT, customer_name TEXT, segment TEXT, country TEXT, city TEXT,
    state TEXT, postal_code TEXT, region TEXT, product_id TEXT, category TEXT,
    sub_category TEXT, product_name TEXT, sales TEXT, quantity TEXT,
    discount TEXT, profit TEXT
);



-- 1
CREATE SCHEMA IF NOT EXISTS core;

CREATE TABLE core.dim_geography (
    geo_id SERIAL PRIMARY KEY,
    country TEXT, city TEXT, state TEXT, postal_code TEXT, region TEXT,
    UNIQUE(country, city, state, postal_code) 
);

CREATE TABLE core.dim_products (
    product_pk SERIAL PRIMARY KEY,
    product_id TEXT, product_name TEXT, category TEXT, sub_category TEXT,
    UNIQUE(product_id, product_name)
);

CREATE TABLE core.dim_customers (
    customer_pk SERIAL PRIMARY KEY,
    customer_id TEXT,
    customer_name TEXT,
    segment TEXT,
    valid_from DATE DEFAULT '1900-01-01',
    valid_to DATE DEFAULT '9999-12-31',
    is_current BOOLEAN DEFAULT TRUE
);

CREATE TABLE core.fact_orders (
    row_id INT PRIMARY KEY,
    order_id TEXT, order_date DATE, ship_date DATE, ship_mode TEXT,
    customer_pk INT REFERENCES core.dim_customers(customer_pk),
    product_pk INT REFERENCES core.dim_products(product_pk),
    geo_id INT REFERENCES core.dim_geography(geo_id),
    sales NUMERIC, quantity INT, discount NUMERIC, profit NUMERIC
);



-- 2
INSERT INTO core.dim_geography (country, city, state, postal_code, region)
SELECT DISTINCT country, city, state, postal_code, region 
FROM stage.stg_initial
ON CONFLICT DO NOTHING;

INSERT INTO core.dim_products (product_id, product_name, category, sub_category)
SELECT DISTINCT product_id, product_name, category, sub_category 
FROM stage.stg_initial
ON CONFLICT DO NOTHING;

INSERT INTO core.dim_customers (customer_id, customer_name, segment)
SELECT DISTINCT customer_id, customer_name, segment 
FROM stage.stg_initial
ON CONFLICT DO NOTHING;

INSERT INTO core.fact_orders (
    row_id, order_id, order_date, ship_date, ship_mode, 
    customer_pk, product_pk, geo_id, 
    sales, quantity, discount, profit
)
SELECT 
    s.row_id::INT, 
    s.order_id, 
    TO_DATE(s.order_date, 'MM/DD/YYYY'),
    TO_DATE(s.ship_date, 'MM/DD/YYYY'),
    s.ship_mode,
    c.customer_pk,
    p.product_pk,
    g.geo_id,
    REPLACE(s.sales, ',', '.')::NUMERIC,
    s.quantity::INT,
    REPLACE(s.discount, ',', '.')::NUMERIC,
    REPLACE(s.profit, ',', '.')::NUMERIC
FROM stage.stg_initial s
JOIN core.dim_customers c ON s.customer_id = c.customer_id AND c.is_current = TRUE
JOIN core.dim_products p ON s.product_id = p.product_id AND s.product_name = p.product_name
JOIN core.dim_geography g ON s.country = g.country AND s.city = g.city 
    AND s.state = g.state AND s.postal_code = g.postal_code;



-- 3
UPDATE core.dim_customers c
SET customer_name = s.customer_name
FROM stage.stg_secondary s
WHERE c.customer_id = s.customer_id 
  AND c.customer_name <> s.customer_name
  AND c.is_current = TRUE;

UPDATE core.dim_customers c
SET is_current = FALSE,
    valid_to = CURRENT_DATE
FROM stage.stg_secondary s
WHERE c.customer_id = s.customer_id 
  AND c.is_current = TRUE
  AND NOT EXISTS (
      SELECT 1 FROM core.dim_geography g 
      WHERE g.postal_code = s.postal_code 
      AND g.region = s.region
  );

INSERT INTO core.dim_customers (customer_id, customer_name, segment, valid_from, is_current)
SELECT DISTINCT s.customer_id, s.customer_name, s.segment, CURRENT_DATE, TRUE
FROM stage.stg_secondary s
WHERE NOT EXISTS (
    SELECT 1 FROM core.dim_customers c 
    WHERE c.customer_id = s.customer_id AND c.is_current = TRUE
);

INSERT INTO core.fact_orders (
    row_id, order_id, order_date, ship_date, ship_mode, 
    customer_pk, product_pk, geo_id, 
    sales, quantity, discount, profit
)
SELECT 
    s.row_id::INT, s.order_id, 
    TO_DATE(s.order_date, 'MM/DD/YYYY'), TO_DATE(s.ship_date, 'MM/DD/YYYY'),
    s.ship_mode, c.customer_pk, p.product_pk, g.geo_id,
    REPLACE(s.sales, ',', '.')::NUMERIC, s.quantity::INT,
    REPLACE(s.discount, ',', '.')::NUMERIC, REPLACE(s.profit, ',', '.')::NUMERIC
FROM stage.stg_secondary s
JOIN core.dim_customers c ON s.customer_id = c.customer_id AND c.is_current = TRUE
JOIN core.dim_products p ON s.product_id = p.product_id AND s.product_name = p.product_name
JOIN core.dim_geography g ON s.postal_code = g.postal_code
ON CONFLICT (row_id) DO NOTHING;



-- 4 
CREATE SCHEMA IF NOT EXISTS mart;

CREATE OR REPLACE VIEW mart.fact_sales_monthly AS
SELECT 
    f.row_id, f.order_id, f.order_date, f.ship_date, f.ship_mode,
    c.customer_id, c.customer_name, c.segment,
    p.product_id, p.product_name, p.category, p.sub_category,
    g.country, g.city, g.state, g.postal_code, g.region,
    f.sales, f.quantity, f.discount, f.profit
FROM core.fact_orders f
JOIN core.dim_customers c ON f.customer_pk = c.customer_pk
JOIN core.dim_products p ON f.product_pk = p.product_pk
JOIN core.dim_geography g ON f.geo_id = g.geo_id;