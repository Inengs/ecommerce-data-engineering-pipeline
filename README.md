# E-commerce Data Engineering Pipeline

An end-to-end data pipeline built on the Olist Brazilian e-commerce dataset.

Postgres is the OLTP source system. Airflow will extract from it to S3, load it into Snowflake, and dbt will model it.

## Architecture

```
Olist CSVs -> Postgres (source) -> S3 (data lake) -> Snowflake (warehouse) -> dbt models
                                     orchestrated by Airflow
```

| Stage | Tooling | Status |
|---|---|---|
| Source database | PostgreSQL 16, Docker, dbmate migrations | Done |
| Analytical model (star schema) | SQL, `analytics` schema | Done |
| Extraction and landing | Python, boto3, S3 | Planned |
| Warehouse | Snowflake | Planned |
| Transformation | dbt | Planned |
| Orchestration | Airflow | Planned |

## Dataset

[Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) (Kaggle). Download the CSVs and place them in `data/raw/` (the folder is git-ignored).

## Local setup

Requires Docker Desktop and `make`.

```bash
cp .env.example .env
make up                                        # start Postgres
make migrate                                   # create source tables and the analytics schema
make load                                      # load the Olist CSVs into Postgres
make run FILE=db/load/build_analytics.sql      # build the star schema
make queries                                   # run the analytics queries
```

Other commands: `make psql` (open a SQL shell), `make rollback`, `make reset` (wipe and rebuild).

## Repository layout

```
db/
  migrations/   schema changes (dbmate)
  load/         load_olist.sql (CSV -> Postgres), build_analytics.sql (source -> star schema)
  queries/      analytics.sql, advanced.sql
data/raw/       Olist CSVs (not committed)
```

## Data model

Grain of `fact_sales`: **one item sold in one order.**

```mermaid
erDiagram
    fact_sales }o--|| dim_customer : customer_key
    fact_sales }o--|| dim_product  : product_key
    fact_sales }o--|| dim_date     : purchase_date_key
    fact_sales {
        text order_id
        int  order_item_id
        int  customer_key FK
        int  product_key FK
        int  purchase_date_key FK
        text seller_id
        text order_status
        numeric price
        numeric freight_value
    }
    dim_customer {
        int  customer_key PK
        text customer_unique_id
        text customer_city
        text customer_state
    }
    dim_product {
        int  product_key PK
        text product_id
        text category_name
        text category_name_english
    }
    dim_date {
        int  date_key PK
        date full_date
        int  month
        int  quarter
        int  year
    }
```

## Design notes

- The source tables mirror the CSVs. Cleaning happens in the transformation layer, not the source.
- In Olist, `customer_id` is unique per order. A real customer is identified by `customer_unique_id`, so `dim_customer` is keyed on that. It keeps city and state from the most recent order (SCD Type 1).
- Revenue means the sum of item `price` (excluding freight) for orders that are not `canceled` or `unavailable`. The star schema was checked against the source: both give the same total.
