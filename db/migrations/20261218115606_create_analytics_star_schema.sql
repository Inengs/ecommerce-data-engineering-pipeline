-- migrate:up
CREATE SCHEMA analytics;

CREATE TABLE analytics.dim_customer (
    customer_key             INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_unique_id       TEXT NOT NULL UNIQUE,
    customer_city            TEXT,
    customer_state           TEXT,
    customer_zip_code_prefix TEXT
);

CREATE TABLE analytics.dim_product (
    product_key           INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id            TEXT NOT NULL UNIQUE,
    category_name         TEXT,
    category_name_english TEXT,
    weight_g              INTEGER,
    length_cm             INTEGER,
    height_cm             INTEGER,
    width_cm              INTEGER,
    photos_qty            INTEGER
);

CREATE TABLE analytics.dim_date (
    date_key    INTEGER PRIMARY KEY,          -- e.g. 20170930
    full_date   DATE NOT NULL UNIQUE,
    day         SMALLINT NOT NULL,
    month       SMALLINT NOT NULL,
    month_name  TEXT NOT NULL,
    quarter     SMALLINT NOT NULL,
    year        SMALLINT NOT NULL,
    day_of_week SMALLINT NOT NULL,            -- ISO: 1 = Monday ... 7 = Sunday
    is_weekend  BOOLEAN NOT NULL
);

-- Grain: one item sold in one order
CREATE TABLE analytics.fact_sales (
    order_id          TEXT NOT NULL,
    order_item_id     INTEGER NOT NULL,
    customer_key      INTEGER NOT NULL REFERENCES analytics.dim_customer(customer_key),
    product_key       INTEGER NOT NULL REFERENCES analytics.dim_product(product_key),
    purchase_date_key INTEGER NOT NULL REFERENCES analytics.dim_date(date_key),
    seller_id         TEXT NOT NULL,
    order_status      TEXT NOT NULL,
    price             NUMERIC(10,2) NOT NULL,
    freight_value     NUMERIC(10,2) NOT NULL,
    PRIMARY KEY (order_id, order_item_id)
);

CREATE INDEX idx_fact_sales_customer_key ON analytics.fact_sales(customer_key);
CREATE INDEX idx_fact_sales_product_key  ON analytics.fact_sales(product_key);
CREATE INDEX idx_fact_sales_date_key     ON analytics.fact_sales(purchase_date_key);

-- migrate:down
DROP SCHEMA analytics CASCADE;
