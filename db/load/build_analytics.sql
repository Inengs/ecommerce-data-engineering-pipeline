TRUNCATE analytics.fact_sales, analytics.dim_customer, analytics.dim_product, analytics.dim_date
    RESTART IDENTITY;

-- dim_customer: one row per real person; city/state from their most recent order (SCD Type 1)
INSERT INTO analytics.dim_customer (customer_unique_id, customer_city, customer_state, customer_zip_code_prefix)
SELECT customer_unique_id, customer_city, customer_state, customer_zip_code_prefix
FROM (
    SELECT c.customer_unique_id, c.customer_city, c.customer_state, c.customer_zip_code_prefix,
           ROW_NUMBER() OVER (PARTITION BY c.customer_unique_id
                              ORDER BY o.order_purchase_timestamp DESC, o.order_id) AS rn
    FROM customers c
    JOIN orders o USING (customer_id)
) t
WHERE rn = 1;

-- dim_product: with English category names
INSERT INTO analytics.dim_product
    (product_id, category_name, category_name_english, weight_g, length_cm, height_cm, width_cm, photos_qty)
SELECT p.product_id, p.product_category_name, t.product_category_name_english,
       p.product_weight_g, p.product_length_cm, p.product_height_cm, p.product_width_cm, p.product_photos_qty
FROM products p
LEFT JOIN product_category_translation t USING (product_category_name);

-- dim_date: one row per calendar day covering all orders
INSERT INTO analytics.dim_date
    (date_key, full_date, day, month, month_name, quarter, year, day_of_week, is_weekend)
SELECT TO_CHAR(d, 'YYYYMMDD')::INTEGER,
       d::DATE,
       EXTRACT(DAY FROM d),
       EXTRACT(MONTH FROM d),
       TRIM(TO_CHAR(d, 'Month')),
       EXTRACT(QUARTER FROM d),
       EXTRACT(YEAR FROM d),
       EXTRACT(ISODOW FROM d),
       EXTRACT(ISODOW FROM d) IN (6, 7)
FROM generate_series(
         (SELECT MIN(order_purchase_timestamp)::DATE FROM orders)::TIMESTAMP,
         (SELECT MAX(order_purchase_timestamp)::DATE FROM orders)::TIMESTAMP,
         INTERVAL '1 day') AS g(d);

-- fact_sales: one row per order item
INSERT INTO analytics.fact_sales
    (order_id, order_item_id, customer_key, product_key, purchase_date_key,
     seller_id, order_status, price, freight_value)
SELECT oi.order_id, oi.order_item_id, dc.customer_key, dp.product_key,
       TO_CHAR(o.order_purchase_timestamp, 'YYYYMMDD')::INTEGER,
       oi.seller_id, o.order_status, oi.price, oi.freight_value
FROM order_items oi
JOIN orders o USING (order_id)
JOIN customers c USING (customer_id)
JOIN analytics.dim_customer dc ON dc.customer_unique_id = c.customer_unique_id
JOIN analytics.dim_product dp  ON dp.product_id = oi.product_id;
