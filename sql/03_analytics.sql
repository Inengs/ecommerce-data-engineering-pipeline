USE ROLE PIPELINE_ROLE; USE WAREHOUSE PIPELINE_WH; USE SCHEMA ECOMMERCE.RAW;

-- Latest order per real customer: QUALIFY filters on a window function
SELECT c.customer_unique_id, o.order_id, o.order_purchase_timestamp
FROM ORDERS o
JOIN CUSTOMERS c USING (customer_id)
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY c.customer_unique_id
    ORDER BY o.order_purchase_timestamp DESC
) = 1;

-- Check: the row count must equal this
SELECT COUNT(DISTINCT customer_unique_id) FROM CUSTOMERS;

-- MERGE = upsert. Target lives in STAGING (derived data, not raw).
CREATE TRANSIENT TABLE IF NOT EXISTS ECOMMERCE.STAGING.CUSTOMER_LATEST_ORDER (
    customer_unique_id        VARCHAR,
    order_id                  VARCHAR,
    order_purchase_timestamp  TIMESTAMP_NTZ
);

MERGE INTO ECOMMERCE.STAGING.CUSTOMER_LATEST_ORDER t
USING (
    SELECT c.customer_unique_id, o.order_id, o.order_purchase_timestamp
    FROM ORDERS o
    JOIN CUSTOMERS c USING (customer_id)
    QUALIFY ROW_NUMBER() OVER (
        PARTITION BY c.customer_unique_id
        ORDER BY o.order_purchase_timestamp DESC) = 1
) s
ON t.customer_unique_id = s.customer_unique_id
WHEN MATCHED AND s.order_purchase_timestamp > t.order_purchase_timestamp THEN
    UPDATE SET order_id = s.order_id,
               order_purchase_timestamp = s.order_purchase_timestamp
WHEN NOT MATCHED THEN
    INSERT (customer_unique_id, order_id, order_purchase_timestamp)
    VALUES (s.customer_unique_id, s.order_id, s.order_purchase_timestamp);

SELECT COUNT(*) FROM ECOMMERCE.STAGING.CUSTOMER_LATEST_ORDER;

-- DEMO ONLY: run statement by statement. Do NOT "Run all" (step 1 deletes rows).
-- TIME TRAVEL / CLONE / UNDROP demo on the STAGING table
-- 1. The "accident": delete part of the table
DELETE FROM ECOMMERCE.STAGING.CUSTOMER_LATEST_ORDER
WHERE order_purchase_timestamp < '2017-06-01';

-- 2. Remember the bad statement's ID (must run right after the DELETE)
SET bad_query = LAST_QUERY_ID();

-- 3. Now vs before the delete
SELECT COUNT(*) AS now_count FROM ECOMMERCE.STAGING.CUSTOMER_LATEST_ORDER;
SELECT COUNT(*) AS before_count
FROM ECOMMERCE.STAGING.CUSTOMER_LATEST_ORDER BEFORE(STATEMENT => $bad_query);

-- 4. Recover: clone the table as it was before the DELETE (zero-copy)
CREATE TRANSIENT TABLE ECOMMERCE.STAGING.CUSTOMER_LATEST_ORDER_RESTORED
    CLONE ECOMMERCE.STAGING.CUSTOMER_LATEST_ORDER BEFORE(STATEMENT => $bad_query);
SELECT COUNT(*) FROM ECOMMERCE.STAGING.CUSTOMER_LATEST_ORDER_RESTORED;

-- 5. UNDROP: drop the clone, then bring it back
DROP TABLE ECOMMERCE.STAGING.CUSTOMER_LATEST_ORDER_RESTORED;
UNDROP TABLE ECOMMERCE.STAGING.CUSTOMER_LATEST_ORDER_RESTORED;
SELECT COUNT(*) FROM ECOMMERCE.STAGING.CUSTOMER_LATEST_ORDER_RESTORED;

DROP TABLE ECOMMERCE.STAGING.CUSTOMER_LATEST_ORDER_RESTORED;