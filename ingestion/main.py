"""Run one ingestion: Postgres -> validated CSVs -> S3 raw layer, plus a run manifest."""
import logging
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path

import psycopg

from ingestion import config, extract, upload, validate

logger = logging.getLogger("ingestion")

# setup logging before anything else so we can see errors in the logs
def setup_logging() -> None:
    Path("logs").mkdir(exist_ok=True)
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s | %(levelname)-8s | %(name)s | %(message)s",
        handlers=[logging.StreamHandler(), logging.FileHandler("logs/ingestion.log")],
    )
    for noisy in ("boto3", "botocore", "s3transfer", "urllib3"):
        logging.getLogger(noisy).setLevel(logging.WARNING)

#
def run() -> int:
    """Run the ingestion. Returns 0 on full success, 1 if anything failed."""
    settings = config.load_settings() # load settings from config.py and environment variables
    s3 = upload.get_s3_client(settings.aws_region) # create an S3 client using boto3 with the specified AWS region

    started_at = datetime.now(timezone.utc) # get the current UTC time to mark the start of the ingestion run
    ingestion_date = started_at.strftime("%Y-%m-%d") # format the start time as a date string (YYYY-MM-DD) to use in S3 paths
    run_id = started_at.strftime("%Y%m%dT%H%M%SZ") # format the start time as a timestamp string (YYYYMMDDTHHMMSSZ) to use as a unique identifier for this ingestion run
    logger.info("Starting run %s (bucket=%s)", run_id, settings.s3_bucket) # log the start of the ingestion run, including the run ID and the S3 bucket being used

    try:
        conn = extract.connect(settings) # connect to the Postgres database
    except psycopg.OperationalError as exc:
        logger.error("Cannot connect to Postgres: %s", exc) # log an error if the connection to Postgres fails
        return 1

    uploaded: list[dict] = [] # list to keep track of successfully uploaded tables
    failures: list[dict] = [] # list to keep track of tables that failed validation or upload

    with conn, tempfile.TemporaryDirectory() as tmp:
        for table, columns in config.TABLES.items(): # iterate over the tables defined in the configuration, where each table has a name and a list of expected columns
            try:
                result = extract.extract_table(conn, table, Path(tmp)) # extract the table data from Postgres and save it as a CSV file in a temporary directory
                rows = validate.validate_csv(result.path, columns, result.db_rows) # validate the extracted CSV file by checking that it exists, has the expected header, and has the correct number of rows compared to the database
                key = upload.build_key(table, ingestion_date, result.path.name) # build the S3 key (path) for the uploaded file based on the table name, ingestion date, and filename
                size = result.path.stat().st_size # get the size of the extracted CSV file in bytes
                upload.upload_file(s3, settings.s3_bucket, result.path, key) # upload the validated CSV file to S3 using the constructed key
                upload.verify_upload(s3, settings.s3_bucket, key, size) # verify that the uploaded file in S3 has the expected size to ensure the upload was successful
            except (validate.ValidationError, upload.UploadError) as exc:
                logger.error("FAIL %-30s %s", table, exc)
                failures.append({"table": table, "error": str(exc)})
            except psycopg.Error as exc:
                conn.rollback()  # a failed query aborts the transaction; reset it for the next table
                logger.error("FAIL %-30s database error: %s", table, exc)
                failures.append({"table": table, "error": f"database error: {exc}"})
            else:
                logger.info("OK   %-30s rows=%-8d bytes=%-10d -> s3://%s/%s",
                            table, rows, size, settings.s3_bucket, key)
                uploaded.append({"table": table, "rows": rows, "bytes": size, "s3_key": key})

    finished_at = datetime.now(timezone.utc) # get the current UTC time to mark the end of the ingestion run
    manifest = {
        "run_id": run_id,
        "ingestion_date": ingestion_date,
        "started_at": started_at.isoformat(),
        "finished_at": finished_at.isoformat(),
        "bucket": settings.s3_bucket,
        "status": "success" if not failures else "partial_failure",
        "tables": uploaded,
        "failures": failures,
    }
    manifest_key = upload.build_manifest_key(ingestion_date, run_id) # build the S3 key (path) for the manifest file based on the ingestion date and run ID
    try:
        upload.put_json(s3, settings.s3_bucket, manifest_key, manifest) # upload the manifest as a JSON file to S3 using the constructed key
        logger.info("Manifest written to s3://%s/%s", settings.s3_bucket, manifest_key)
    except upload.UploadError as exc:
        logger.error("FAIL manifest: %s", exc)
        failures.append({"table": "_manifest", "error": str(exc)})

    logger.info("Run %s finished: %d uploaded, %d failed", run_id, len(uploaded), len(failures)) # log the completion of the ingestion run, including the number of successfully uploaded tables and the number of failures
    return 1 if failures else 0


if __name__ == "__main__":
    setup_logging()
    sys.exit(run())
