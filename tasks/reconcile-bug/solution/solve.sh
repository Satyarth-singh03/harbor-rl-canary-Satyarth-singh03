#!/bin/bash
set -euo pipefail

cat <<'EOF' > /app/reconcile.py
#!/usr/bin/env python3
"""Reconcile payment transaction CSV files."""

import csv
from datetime import datetime, timezone
from decimal import Decimal, InvalidOperation, ROUND_HALF_UP
import json
from pathlib import Path
import sys

REQUIRED_COLUMNS = ("tx_id", "timestamp", "amount", "status")


def parse_utc_timestamp(raw: str) -> datetime | None:
    try:
        dt = datetime.fromisoformat(raw) if raw else None
    except ValueError:
        return None
    if dt is None:
        return None
    return dt.replace(tzinfo=timezone.utc) if dt.tzinfo is None else dt.astimezone(timezone.utc)


def parse_valid_amount(raw: str) -> Decimal | None:
    try:
        amount = Decimal(raw) if raw else None
    except InvalidOperation:
        return None
    if amount is None or not amount.is_finite() or amount < 0:
        return None
    return amount


def reconcile(csv_path: Path) -> dict[str, float | int]:
    latest_rows: dict[str, tuple[datetime, Decimal, str]] = {}

    with csv_path.open("r", encoding="utf-8-sig", newline="") as handle:
        reader = csv.DictReader(handle)
        for row in reader:
            if any(row.get(col) is None for col in REQUIRED_COLUMNS):
                continue
            tx_id = row["tx_id"].strip()
            if not tx_id:
                continue
            ts_utc = parse_utc_timestamp(row["timestamp"].strip())
            amount = parse_valid_amount(row["amount"].strip())
            if ts_utc is None or amount is None:
                continue
            status = row["status"].strip().upper()
            existing = latest_rows.get(tx_id)
            if existing is None or ts_utc >= existing[0]:
                latest_rows[tx_id] = (ts_utc, amount, status)

    total_valid = Decimal("0")
    valid_count = 0
    failed_count = 0

    for _, amount, status in latest_rows.values():
        if status == "VALID":
            valid_count += 1
            total_valid += amount
        elif status == "FAILED":
            failed_count += 1

    rounded = float(total_valid.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP))
    return {"total_valid_amount": rounded, "valid_count": valid_count, "failed_count": failed_count}


def main() -> int:
    if len(sys.argv) != 2:
        print("Usage: python3 /app/reconcile.py <input_csv_path>", file=sys.stderr)
        return 1

    csv_path = Path(sys.argv[1])
    if not csv_path.is_file():
        print(f"Error: file not found: {csv_path}", file=sys.stderr)
        return 1

    print(json.dumps(reconcile(csv_path)))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
EOF
chmod +x /app/reconcile.py
