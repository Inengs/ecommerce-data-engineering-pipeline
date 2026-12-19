"""Extract tables from Postgres to local CSV files using COPY."""
import logging
from dataclasses import dataclass
from pathlib import Path

import psycopg
from psycopg import sql

from ingestion.config import Settings

logger = logging.getLogger(__name__)

@dataclass(frozen=True)
class ExtractResult:
    path: Path
    db_rows: int

def connect(settings: Settings) -> psycopg.Connection:
    conn = psycopg.connect(
        host=settings.pg_host,
        port=settings.pg_port,
        user=settings.pg_user,
        password=settings.pg_password,
        dbname=settings.pg_db,
        connect_timeout=10,
    )
    conn.read_only = True  # extraction must never modify the source
    conn.isolation_level = psycopg.IsolationLevel.REPEATABLE_READ  # count and COPY see one snapshot
    return conn

def extract_table(conn: psycopg.Connection, table: str, out_dir: Path) -> ExtractResult:
    output_path = out_dir / f"{table}.csv"
    with conn.cursor() as cur:
        # Count rows first, so we can log progress and verify the COPY result.
        cur.execute(sql.SQL("SELECT COUNT(*) FROM {}").format(sql.Identifier(table)))
        db_rows = cur.fetchone()[0]

        # Use COPY to extract the table to a CSV file.
        copy_sql = sql.SQL(
            "COPY (SELECT * FROM {}) TO STDOUT WITH (FORMAT csv, HEADER true)"
        ).format(sql.Identifier(table))

        with output_path.open("wb") as f, cur.copy(copy_sql) as copy:
            for chunk in copy:
                f.write(chunk)

    logger.debug("Extracted %s (%d rows)", table, db_rows)
    
    return ExtractResult (
        path=output_path,
        db_rows=db_rows
    )