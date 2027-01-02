USE ROLE PIPELINE_ROLE; USE WAREHOUSE PIPELINE_WH; USE SCHEMA ECOMMERCE.MARTS;

-- GRAIN: fact_sales = one row per order item (order_id + order_item_id).
-- dim_customer = one row per real person (customer_unique_id),
-- with attributes taken from their most recent order.
CREATE OR REPLACE TABLE DIM_CUSTOMER AS
SELECT ROW_NUMBER() OVER (ORDER BY customer_unique_id) AS customer_key,
       customer_unique_id, customer_city, customer_state, customer_zip_code_prefix
FROM (
    SELECT c.customer_unique_id, c.customer_city, c.customer_state, c.customer_zip_code_prefix
    FROM ECOMMERCE.RAW.CUSTOMERS c
    JOIN ECOMMERCE.RAW.ORDERS o USING (customer_id)
    QUALIFY ROW_NUMBER() OVER (
        PARTITION BY c.customer_unique_id
        ORDER BY o.order_purchase_timestamp DESC) = 1
);

-- Checks: both must be 96,096
SELECT COUNT(*), COUNT(DISTINCT customer_unique_id), COUNT(DISTINCT customer_key) FROM DIM_CUSTOMER;

-- dim_product = one row per product (product_id), with the English category name.
CREATE OR REPLACE TABLE DIM_PRODUCT AS
SELECT ROW_NUMBER() OVER (ORDER BY p.product_id) AS product_key,
       p.product_id,
       COALESCE(t.product_category_name_english, p.product_category_name, 'unknown') AS category,
       p.product_weight_g,
       p.product_length_cm,
       p.product_height_cm,
       p.product_width_cm
FROM ECOMMERCE.RAW.PRODUCTS p
LEFT JOIN ECOMMERCE.RAW.PRODUCT_CATEGORY_TRANSLATION t
       ON p.product_category_name = t.product_category_name;

-- Checks: all three must be 32,951
SELECT COUNT(*), COUNT(DISTINCT product_id), COUNT(DISTINCT product_key) FROM DIM_PRODUCT;

-- dim_date = one row per calendar day, built from scratch (no source table needed).
CREATE OR REPLACE TABLE DIM_DATE AS
WITH days AS (
    SELECT DATEADD(day, ROW_NUMBER() OVER (ORDER BY SEQ4()) - 1, '2016-01-01'::DATE) AS date_day
    FROM TABLE(GENERATOR(ROWCOUNT => 1096))
)
SELECT TO_NUMBER(TO_CHAR(date_day, 'YYYYMMDD')) AS date_key,
       date_day,
       YEAR(date_day)          AS calendar_year,
       QUARTER(date_day)       AS calendar_quarter,
       MONTH(date_day)         AS calendar_month,
       MONTHNAME(date_day)     AS month_name,
       DAYNAME(date_day)       AS day_name,
       DAYOFWEEKISO(date_day) IN (6, 7) AS is_weekend
FROM days;

-- Checks: 1,096 rows, 2016-01-01 to 2018-12-31
SELECT COUNT(*), COUNT(DISTINCT date_key), MIN(date_day), MAX(date_day) FROM DIM_DATE;

-- GRAIN: one row per order item (order_id + order_item_id).
CREATE OR REPLACE TABLE FACT_SALES AS
SELECT oi.order_id,
       oi.order_item_id,
       dc.customer_key,
       dp.product_key,
       TO_NUMBER(TO_CHAR(o.order_purchase_timestamp, 'YYYYMMDD')) AS purchase_date_key,
       oi.seller_id,
       o.order_status,
       oi.price,
       oi.freight_value
FROM ECOMMERCE.RAW.ORDER_ITEMS oi
JOIN ECOMMERCE.RAW.ORDERS o     ON oi.order_id = o.order_id
JOIN ECOMMERCE.RAW.CUSTOMERS c  ON o.customer_id = c.customer_id
JOIN DIM_CUSTOMER dc            ON c.customer_unique_id = dc.customer_unique_id
JOIN DIM_PRODUCT dp             ON oi.product_id = dp.product_id;

-- 1. Row count and grain: both must be 112,650
SELECT COUNT(*), COUNT(DISTINCT order_id || '-' || order_item_id) FROM FACT_SALES;

-- 2. Revenue, all items: must be 13,591,643.70
SELECT SUM(price) FROM FACT_SALES;

-- 3. Revenue without canceled/unavailable: must be 13,494,400.74
SELECT SUM(price) FROM FACT_SALES WHERE order_status NOT IN ('canceled', 'unavailable');

-- 4. Orphan dates: must be 0
SELECT COUNT(*) FROM FACT_SALES f
LEFT JOIN DIM_DATE d ON f.purchase_date_key = d.date_key
WHERE d.date_key IS NULL;

-- Revenue by year, state and category across all three dimensions
SELECT dd.calendar_year, dc.customer_state, dp.category,
       SUM(f.price) AS revenue
FROM FACT_SALES f
JOIN DIM_CUSTOMER dc ON f.customer_key = dc.customer_key
JOIN DIM_PRODUCT  dp ON f.product_key  = dp.product_key
JOIN DIM_DATE     dd ON f.purchase_date_key = dd.date_key
WHERE f.order_status NOT IN ('canceled', 'unavailable')
GROUP BY dd.calendar_year, dc.customer_state, dp.category
ORDER BY revenue DESC
LIMIT 10;