"""Basic structural checks on an extracted CSV before it is uploaded."""
import csv
from pathlib import Path


class ValidationError(Exception):
    """Raised when an extracted file fails a check."""

def validate_csv(path: Path, expected_columns: list[str], db_rows: int) -> int:
    # check 1, The file exists and isn't empty
    if not path.exists() or path.stat().st_size == 0:
        raise ValidationError(
            f"The csv file does not exist"
        )

    # check 2 The header matches expected_columns
    with path.open(newline="", encoding="utf-8") as f:
        reader = csv.reader(f)
        header = next(reader, None)
        if header != expected_columns:
            raise ValidationError(
                f"The header does not match the expected columns"
            )

        # check 3 The data row count equals db_rows
        csv_rows = sum(1 for _ in reader)
    if csv_rows != db_rows:
        raise ValidationError(
            f"row count mismatch in {path.name}: file has {csv_rows}, Postgres has {db_rows}"
        )

    return csv_rows