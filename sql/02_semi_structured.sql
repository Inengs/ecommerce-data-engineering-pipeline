USE ROLE PIPELINE_ROLE;
USE WAREHOUSE PIPELINE_WH;
USE SCHEMA ECOMMERCE.RAW;

-- JSON file format. Each line is a separate JSON object (JSON Lines).
CREATE FILE FORMAT IF NOT EXISTS JSON_FORMAT
    TYPE = JSON;

-- One VARIANT column holds the whole JSON record, untouched.
CREATE TABLE IF NOT EXISTS ORDERS_JSON (
    v             VARIANT,
    _source_file  VARCHAR,
    _loaded_at    TIMESTAMP_NTZ DEFAULT SYSDATE()
);

COPY INTO ORDERS_JSON (v, _source_file)
FROM (
    SELECT $1, METADATA$FILENAME
    FROM @S3_RAW_STAGE/orders_json/
)
FILE_FORMAT = (FORMAT_NAME = 'JSON_FORMAT')
ON_ERROR = ABORT_STATEMENT;

-- 1. Path notation and casting
SELECT v:order_id::STRING AS order_id,
       v:status::STRING   AS status,
       v:items[0]:price::NUMBER(10,2) AS first_item_price
FROM ORDERS_JSON
LIMIT 10;

-- 2. Edge cases: missing key vs JSON null vs empty array
SELECT v:order_id::STRING        AS order_id,
       TYPEOF(v:status)          AS status_type,   -- NULL = key missing, NULL_VALUE = JSON null
       IS_NULL_VALUE(v:status)   AS is_json_null,
       ARRAY_SIZE(v:items)       AS n_items
FROM ORDERS_JSON
WHERE v:order_id::STRING LIKE 'test-%';

-- 3. FLATTEN: one row per item (drops orders with empty items)
SELECT v:order_id::STRING AS order_id, i.index AS item_no,
       i.value:product_id::STRING AS product_id,
       i.value:price::NUMBER(10,2) AS price,
       i.value:freight::NUMBER(10,2) AS freight
FROM ORDERS_JSON, LATERAL FLATTEN(input => v:items) i;          -- 112,652 rows

-- 4. FLATTEN with OUTER: keeps orders with empty items (product_id NULL)
SELECT v:order_id::STRING AS order_id, i.index AS item_no,
       i.value:product_id::STRING AS product_id,
       i.value:price::NUMBER(10,2) AS price,
       i.value:freight::NUMBER(10,2) AS freight
FROM ORDERS_JSON, LATERAL FLATTEN(input => v:items, OUTER => TRUE) i;  -- 112,653 rows

SELECT COUNT(*) FROM ORDERS_JSON WHERE ARRAY_SIZE(v:items) = 0;        -- 1

-- 5. Reconciliation against Postgres (13,591,643.70)
SELECT SUM(i.value:price::NUMBER(10,2)) AS total_price
FROM ORDERS_JSON, LATERAL FLATTEN(input => v:items) i
WHERE v:order_id::STRING NOT LIKE 'test-%';