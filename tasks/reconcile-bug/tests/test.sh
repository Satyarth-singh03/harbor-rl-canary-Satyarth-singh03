#!/bin/bash
set -euo pipefail

mkdir -p /logs/verifier

python3 - <<'PY'
import json
import subprocess
import tempfile
from pathlib import Path

def run_reconcile(csv_text: str):
    with tempfile.NamedTemporaryFile("w", encoding="utf-8", suffix=".csv", delete=False) as f:
        f.write(csv_text)
        csv_path = f.name
    try:
        proc = subprocess.run(
            ["python3", "/app/reconcile.py", csv_path],
            capture_output=True,
            text=True,
            timeout=10,
        )
        return proc.returncode, proc.stdout.strip(), proc.stderr.strip()
    finally:
        Path(csv_path).unlink(missing_ok=True)

passed = True

# Check 1 (Bug 1 - CLI invocation with 1 positional arg)
rc, out, _ = run_reconcile(
    "tx_id,timestamp,amount,status\n"
    "tx1,2026-01-15T10:00:00Z,10.00,VALID\n"
)
if rc != 0:
    passed = False
else:
    try:
        data = json.loads(out)
        if data != {"total_valid_amount": 10.0, "valid_count": 1, "failed_count": 0}:
            passed = False
    except Exception:
        passed = False

# Check 2 (Bug 2 - Status filtering & Decimal ROUND_HALF_UP)
if passed:
    rc, out, _ = run_reconcile(
        "tx_id,timestamp,amount,status\n"
        "tx1,2026-01-15T10:00:00Z,1.005,VALID\n"
        "tx2,2026-01-15T10:01:00Z,0.10,VALID\n"
        "tx3,2026-01-15T10:02:00Z,0.20,VALID\n"
        "tx4,2026-01-15T10:03:00Z,50.00,PENDING\n"
        "tx5,2026-01-15T10:04:00Z,25.00,FAILED\n"
    )
    if rc != 0:
        passed = False
    else:
        try:
            data = json.loads(out)
            if data != {"total_valid_amount": 1.31, "valid_count": 3, "failed_count": 1}:
                passed = False
        except Exception:
            passed = False

# Check 3 (Bug 3 - UTF-8 BOM + mixed naive/offset UTC deduplication + malformed rows)
if passed:
    # Includes UTF-8 BOM (\ufeff)
    # tx_a: 12:00+05:30 = 06:30Z (VALID 100.00) vs 08:00-04:00 = 12:00Z (FAILED 100.00) -> 12:00Z wins (FAILED)
    # tx_b: 10:00+02:00 = 08:00Z (FAILED 20.00) vs 09:00:00 naive (09:00Z, VALID 20.50) -> 09:00Z wins (VALID)
    rc, out, _ = run_reconcile(
        "\ufefftx_id,timestamp,amount,status\n"
        "tx_a,2026-01-15T12:00:00+05:30,100.00,VALID\n"
        "tx_a,2026-01-15T08:00:00-04:00,100.00,FAILED\n"
        "tx_b,2026-01-15T10:00:00+02:00,20.00,FAILED\n"
        "tx_b,2026-01-15T09:00:00,20.50,VALID\n"
        ",2026-01-15T09:00:00Z,10.00,VALID\n"
        "tx_bad1,not-a-timestamp,10.00,VALID\n"
        "tx_bad2,2026-01-15T09:00:00Z,-5.00,VALID\n"
        "tx_bad3,2026-01-15T09:00:00Z,NaN,VALID\n"
        "tx_bad4,2026-01-15T09:00:00Z\n"
    )
    if rc != 0:
        passed = False
    else:
        try:
            data = json.loads(out)
            if data != {"total_valid_amount": 20.5, "valid_count": 1, "failed_count": 1}:
                passed = False
        except Exception:
            passed = False

with open("/logs/verifier/reward.txt", "w") as f:
    f.write("1.0\n" if passed else "0.0\n")
PY
