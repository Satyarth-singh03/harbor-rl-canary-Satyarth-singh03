#!/usr/bin/env python3
"""Reconcile payment transaction CSV files."""

import csv
import json
import sys
from pathlib import Path


def reconcile(csv_path: Path) -> dict[str, float | int]:
    latest_rows: dict[str, dict[str, str]] = {}

    with csv_path.open("r", encoding="utf-8", newline="") as handle:
        reader = csv.DictReader(handle)
        for row in reader:
            tx_id = row["tx_id"].strip()
            timestamp = row["timestamp"].strip()
            existing = latest_rows.get(tx_id)
            if existing is None or timestamp >= existing["timestamp"].strip():
                latest_rows[tx_id] = row

    total_valid_amount = 0.0
    valid_count = 0
    failed_count = 0

    for row in latest_rows.values():
        status = row["status"].strip().upper()
        amount = float(row["amount"])
        if status in ("VALID", "PENDING"):
            valid_count += 1
            total_valid_amount += amount
        elif status == "FAILED":
            failed_count += 1

    return {
        "total_valid_amount": round(total_valid_amount, 2),
        "valid_count": valid_count,
        "failed_count": failed_count,
    }


def main() -> int:
    if len(sys.argv) != 3:
        print("Usage: python3 /app/reconcile.py <input_csv_path>", file=sys.stderr)
        return 1

    csv_path = Path(sys.argv[2])
    if not csv_path.is_file():
        print(f"Error: file not found: {csv_path}", file=sys.stderr)
        return 1

    result = reconcile(csv_path)
    print(json.dumps(result))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
