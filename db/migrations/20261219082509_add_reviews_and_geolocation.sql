-- migrate:up
-- No primary key: review_id is not unique in the source data (a finding to handle in dbt).
CREATE TABLE order_reviews (
    review_id               TEXT NOT NULL,
    order_id                TEXT NOT NULL REFERENCES orders(order_id),
    review_score            SMALLINT NOT NULL CHECK (review_score BETWEEN 1 AND 5),
    review_comment_title    TEXT,
    review_comment_message  TEXT,
    review_creation_date    TIMESTAMP,
    review_answer_timestamp TIMESTAMP
);
CREATE INDEX idx_order_reviews_order_id  ON order_reviews(order_id);
CREATE INDEX idx_order_reviews_review_id ON order_reviews(review_id);

-- No primary key: the source has many rows per zip prefix and no unique identifier.
CREATE TABLE geolocation (
    geolocation_zip_code_prefix TEXT NOT NULL,
    geolocation_lat             DOUBLE PRECISION,
    geolocation_lng             DOUBLE PRECISION,
    geolocation_city            TEXT,
    geolocation_state           TEXT
);
CREATE INDEX idx_geolocation_zip ON geolocation(geolocation_zip_code_prefix);

-- migrate:down
DROP TABLE IF EXISTS geolocation;
DROP TABLE IF EXISTS order_reviews;
