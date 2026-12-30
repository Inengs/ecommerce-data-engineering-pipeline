USE ROLE ACCOUNTADMIN;

CREATE STORAGE INTEGRATION IF NOT EXISTS S3_RAW_INT
    TYPE                      = EXTERNAL_STAGE
    STORAGE_PROVIDER          = 'S3'
    ENABLED                   = TRUE
    STORAGE_AWS_ROLE_ARN      = 'arn:aws:iam::814774916990:role/snowflake-s3-raw-reader'
    STORAGE_ALLOWED_LOCATIONS = ('s3://inengs-ecommerce-pipeline-814774916990-us-east-1-an/raw/');

GRANT USAGE ON INTEGRATION S3_RAW_INT TO ROLE PIPELINE_ROLE;
GRANT CREATE STAGE, CREATE FILE FORMAT ON SCHEMA ECOMMERCE.RAW TO ROLE PIPELINE_ROLE;

USE ROLE PIPELINE_ROLE;
USE WAREHOUSE PIPELINE_WH;
USE SCHEMA ECOMMERCE.RAW;

CREATE FILE FORMAT IF NOT EXISTS CSV_FORMAT
    TYPE                         = CSV
    FIELD_DELIMITER              = ','
    SKIP_HEADER                  = 1
    FIELD_OPTIONALLY_ENCLOSED_BY = '"'
    ERROR_ON_COLUMN_COUNT_MISMATCH = TRUE;

CREATE STAGE IF NOT EXISTS S3_RAW_STAGE
    URL                 = 's3://inengs-ecommerce-pipeline-814774916990-us-east-1-an/raw/'
    STORAGE_INTEGRATION = S3_RAW_INT
    FILE_FORMAT         = CSV_FORMAT;

LIST @S3_RAW_STAGE;

CREATE TABLE IF NOT EXISTS ORDERS (
    order_id                       VARCHAR,
    customer_id                    VARCHAR,
    order_status                   VARCHAR,
    order_purchase_timestamp       TIMESTAMP_NTZ,
    order_approved_at              TIMESTAMP_NTZ,
    order_delivered_carrier_date   TIMESTAMP_NTZ,
    order_delivered_customer_date  TIMESTAMP_NTZ,
    order_estimated_delivery_date  TIMESTAMP_NTZ,
    _source_file                   VARCHAR,
    _loaded_at                     TIMESTAMP_NTZ DEFAULT SYSDATE()
);

COPY INTO ORDERS (
    order_id, customer_id, order_status, order_purchase_timestamp,
    order_approved_at, order_delivered_carrier_date,
    order_delivered_customer_date, order_estimated_delivery_date, _source_file
)
FROM (
    SELECT $1, $2, $3, $4, $5, $6, $7, $8, METADATA$FILENAME
    FROM @S3_RAW_STAGE/orders/
)
ON_ERROR = ABORT_STATEMENT;

CREATE TABLE IF NOT EXISTS CUSTOMERS (
    customer_id               VARCHAR,
    customer_unique_id        VARCHAR,
    customer_zip_code_prefix  INT,
    customer_city             VARCHAR,
    customer_state            VARCHAR,
    _source_file              VARCHAR,
    _loaded_at                TIMESTAMP_NTZ DEFAULT SYSDATE()
);

COPY INTO CUSTOMERS (
    customer_id, customer_unique_id, customer_zip_code_prefix,
    customer_city, customer_state, _source_file
)
FROM (
    SELECT $1, $2, $3, $4, $5, METADATA$FILENAME
    FROM @S3_RAW_STAGE/customers/
)
ON_ERROR = ABORT_STATEMENT;

-- sellers
CREATE TABLE IF NOT EXISTS SELLERS (
    seller_id VARCHAR, seller_zip_code_prefix INT, seller_city VARCHAR, seller_state VARCHAR,
    _source_file VARCHAR, _loaded_at TIMESTAMP_NTZ DEFAULT SYSDATE()
);
COPY INTO SELLERS (seller_id, seller_zip_code_prefix, seller_city, seller_state, _source_file)
FROM (SELECT $1, $2, $3, $4, METADATA$FILENAME FROM @S3_RAW_STAGE/sellers/)
ON_ERROR = ABORT_STATEMENT;

-- products
CREATE TABLE IF NOT EXISTS PRODUCTS (
    product_id VARCHAR, product_category_name VARCHAR,
    product_name_length INT, product_description_length INT, product_photos_qty INT,
    product_weight_g INT, product_length_cm INT, product_height_cm INT, product_width_cm INT,
    _source_file VARCHAR, _loaded_at TIMESTAMP_NTZ DEFAULT SYSDATE()
);
COPY INTO PRODUCTS (
    product_id, product_category_name, product_name_length, product_description_length,
    product_photos_qty, product_weight_g, product_length_cm, product_height_cm,
    product_width_cm, _source_file
)
FROM (SELECT $1, $2, $3, $4, $5, $6, $7, $8, $9, METADATA$FILENAME FROM @S3_RAW_STAGE/products/)
ON_ERROR = ABORT_STATEMENT;

-- product_category_translation
CREATE TABLE IF NOT EXISTS PRODUCT_CATEGORY_TRANSLATION (
    product_category_name VARCHAR, product_category_name_english VARCHAR,
    _source_file VARCHAR, _loaded_at TIMESTAMP_NTZ DEFAULT SYSDATE()
);
COPY INTO PRODUCT_CATEGORY_TRANSLATION (product_category_name, product_category_name_english, _source_file)
FROM (SELECT $1, $2, METADATA$FILENAME FROM @S3_RAW_STAGE/product_category_translation/)
ON_ERROR = ABORT_STATEMENT;

-- order_items
CREATE TABLE IF NOT EXISTS ORDER_ITEMS (
    order_id VARCHAR, order_item_id INT, product_id VARCHAR, seller_id VARCHAR,
    shipping_limit_date TIMESTAMP_NTZ, price NUMBER(10,2), freight_value NUMBER(10,2),
    _source_file VARCHAR, _loaded_at TIMESTAMP_NTZ DEFAULT SYSDATE()
);
COPY INTO ORDER_ITEMS (
    order_id, order_item_id, product_id, seller_id, shipping_limit_date,
    price, freight_value, _source_file
)
FROM (SELECT $1, $2, $3, $4, $5, $6, $7, METADATA$FILENAME FROM @S3_RAW_STAGE/order_items/)
ON_ERROR = ABORT_STATEMENT;

-- payments
CREATE TABLE IF NOT EXISTS PAYMENTS (
    order_id VARCHAR, payment_sequential INT, payment_type VARCHAR,
    payment_installments INT, payment_value NUMBER(10,2),
    _source_file VARCHAR, _loaded_at TIMESTAMP_NTZ DEFAULT SYSDATE()
);
COPY INTO PAYMENTS (
    order_id, payment_sequential, payment_type, payment_installments, payment_value, _source_file
)
FROM (SELECT $1, $2, $3, $4, $5, METADATA$FILENAME FROM @S3_RAW_STAGE/payments/)
ON_ERROR = ABORT_STATEMENT;

-- order_reviews
CREATE TABLE IF NOT EXISTS ORDER_REVIEWS (
    review_id VARCHAR, order_id VARCHAR, review_score INT,
    review_comment_title VARCHAR, review_comment_message VARCHAR,
    review_creation_date TIMESTAMP_NTZ, review_answer_timestamp TIMESTAMP_NTZ,
    _source_file VARCHAR, _loaded_at TIMESTAMP_NTZ DEFAULT SYSDATE()
);
COPY INTO ORDER_REVIEWS (
    review_id, order_id, review_score, review_comment_title, review_comment_message,
    review_creation_date, review_answer_timestamp, _source_file
)
FROM (SELECT $1, $2, $3, $4, $5, $6, $7, METADATA$FILENAME FROM @S3_RAW_STAGE/order_reviews/)
ON_ERROR = ABORT_STATEMENT;

-- geolocation
CREATE TABLE IF NOT EXISTS GEOLOCATION (
    geolocation_zip_code_prefix INT, geolocation_lat FLOAT, geolocation_lng FLOAT,
    geolocation_city VARCHAR, geolocation_state VARCHAR,
    _source_file VARCHAR, _loaded_at TIMESTAMP_NTZ DEFAULT SYSDATE()
);
COPY INTO GEOLOCATION (
    geolocation_zip_code_prefix, geolocation_lat, geolocation_lng,
    geolocation_city, geolocation_state, _source_file
)
FROM (SELECT $1, $2, $3, $4, $5, METADATA$FILENAME FROM @S3_RAW_STAGE/geolocation/)
ON_ERROR = ABORT_STATEMENT;