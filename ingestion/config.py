"""Settings and table definitions for the ingestion run."""
import os
from dataclasses import dataclass

from dotenv import load_dotenv

load_dotenv()  # reads .env for local runs; real environment variables still win

# Tables to extract, with the exact column order expected in each CSV header.
TABLES: dict[str, list[str]] = {
    "customers": [
        "customer_id", "customer_unique_id", "customer_zip_code_prefix",
        "customer_city", "customer_state",
    ],
    "sellers": [
        "seller_id", "seller_zip_code_prefix", "seller_city", "seller_state",
    ],
    "products": [
        "product_id", "product_category_name", "product_name_length",
        "product_description_length", "product_photos_qty", "product_weight_g",
        "product_length_cm", "product_height_cm", "product_width_cm",
    ],
    "product_category_translation": [
        "product_category_name", "product_category_name_english",
    ],
    "orders": [
        "order_id", "customer_id", "order_status", "order_purchase_timestamp",
        "order_approved_at", "order_delivered_carrier_date",
        "order_delivered_customer_date", "order_estimated_delivery_date",
    ],
    "order_items": [
        "order_id", "order_item_id", "product_id", "seller_id",
        "shipping_limit_date", "price", "freight_value",
    ],
    "payments": [
        "order_id", "payment_sequential", "payment_type",
        "payment_installments", "payment_value",
    ],
    "geolocation": [
        "geolocation_zip_code_prefix", "geolocation_lat", "geolocation_lng", 
        "geolocation_city", "geolocation_state"
    ],
    "order_reviews": [
        "review_id", "order_id", "review_score", "review_comment_title",
        "review_comment_message", "review_creation_date", "review_answer_timestamp"
    ]
}

@dataclass(frozen=True)
class Settings:
    pg_host: str
    pg_port: int
    pg_user: str
    pg_password: str
    pg_db: str
    s3_bucket: str
    aws_region: str

def _require(name: str) -> str:
    """Get an environment variable or raise an error if not set."""
    value = os.getenv(name)
    if not value:
        raise RuntimeError(f"Missing required environment variable: {name}")
    return value

def load_settings() -> Settings:
    # AWS credentials are NOT read here: boto3 finds AWS_ACCESS_KEY_ID and
    # AWS_SECRET_ACCESS_KEY in the environment by itself.
    return Settings (
        pg_host= os.getenv("POSTGRES_HOST", "localhost"),
        pg_port= int(os.getenv("POSTGRES_PORT", "5432")),
        pg_user=_require("POSTGRES_USER"),
        pg_password=_require("POSTGRES_PASSWORD"),
        pg_db=_require("POSTGRES_DB"),
        s3_bucket=_require("S3_BUCKET"),
        aws_region=_require("AWS_DEFAULT_REGION"),
    )