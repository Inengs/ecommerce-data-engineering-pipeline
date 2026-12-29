"""Upload files and manifests to S3, and verify the uploads."""
import json
import logging
from pathlib import Path

import boto3
from boto3.exceptions import S3UploadFailedError
from botocore.exceptions import BotoCoreError, ClientError

logger = logging.getLogger(__name__)

# upload_file raises S3UploadFailedError (not ClientError) on failure, so catch all three.
_AWS_ERRORS = (ClientError, BotoCoreError, S3UploadFailedError)

class UploadError(Exception):
    """Raised when an S3 operation fails."""

def get_s3_client(region: str):
    return boto3.client("s3", region_name=region)

def build_key(table: str, ingestion_date: str, filename: str) -> str:
    return f"raw/{table}/ingestion_date={ingestion_date}/{filename}"

def build_manifest_key(ingestion_date: str, run_id: str) -> str:
    return f"raw/_manifests/ingestion_date={ingestion_date}/run_{run_id}.json"

def upload_file(s3, bucket: str, path: Path, key: str) -> None:
    try:
        s3.upload_file(str(path), bucket, key)
    except _AWS_ERRORS as exception:
        raise UploadError(f"upload to s3://{bucket}/{key} failed: {exception}") from exception

def verify_upload(s3, bucket: str, key: str, expected_bytes: int) -> None:
    try:
        stuff = s3.head_object(Bucket=bucket, Key=key)
    except _AWS_ERRORS as exception:
        raise UploadError(f"head_object for s3://{bucket}/{key} failed: {exception}") from exception

    if stuff["ContentLength"] != expected_bytes:
        raise UploadError(
            f"upload to s3://{bucket}/{key} failed: expected {expected_bytes} bytes, got {stuff['ContentLength']} bytes"
        )

    return

def put_json(s3, bucket: str, key: str, payload: dict) -> None:
    try:
        s3.put_object(
            Bucket=bucket,
            Key=key,
            Body=json.dumps(payload, indent=2).encode("utf-8"),
            ContentType="application/json",
        ) # creates an object (file) in S3 and uploads the data you provide. 
    except _AWS_ERRORS as exc:
        raise UploadError(f"writing s3://{bucket}/{key} failed: {exc}") from exc