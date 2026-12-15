#!/bin/bash
set -euo pipefail

mkdir -p /logs/verifier

python3 - <<'PY'
import json
import random
import subprocess
import tempfile
from decimal import Decimal, ROUND_HALF_UP
from pathlib import Path

rng = random.Random()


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
    except Exception:
        return 1, "", "exception"
    finally:
        Path(csv_path).unlink(missing_ok=True)


def check_json(out: str, expected: dict) -> bool:
    try:
        data = json.loads(out)
    except Exception:
        return False
    if not isinstance(data, dict):
        return False
    return (
        data.get("valid_count") == expected["valid_count"]
        and data.get("failed_count") == expected["failed_count"]
        and data.get("total_valid_amount") == expected["total_valid_amount"]
    )


score = Decimal("0.00")

# Check 1 (0.20): Bug 1 - CLI invocation with 1 positional arg + basic valid/failed (randomized)
a1 = Decimal(f"{rng.randint(10, 99)}.{rng.randint(10, 99)}")
a2 = Decimal(f"{rng.randint(10, 99)}.{rng.randint(10, 99)}")
tx1 = f"tx_{rng.randint(1000, 9999)}"
tx2 = f"tx_{rng.randint(1000, 9999)}_b"
csv1 = (
    "tx_id,timestamp,amount,status\n"
    f"{tx1},2026-01-15T10:00:00Z,{a1},VALID\n"
    f"{tx2},2026-01-15T10:01:00Z,{a2},FAILED\n"
)
rc1, out1, _ = run_reconcile(csv1)
if rc1 == 0 and check_json(out1, {"total_valid_amount": float(a1), "valid_count": 1, "failed_count": 1}):
    score += Decimal("0.20")

# Check 2 (0.30): Bug 2 - Status filtering (ignore PENDING/CANCELLED) & Decimal ROUND_HALF_UP (randomized)
base = Decimal(f"{rng.randint(1, 50)}.005")
p_amt = Decimal(f"{rng.randint(10, 99)}.00")
f_amt = Decimal(f"{rng.randint(10, 99)}.00")
expected_2 = float((base + Decimal("0.10") + Decimal("0.20")).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP))
csv2 = (
    "tx_id,timestamp,amount,status\n"
    f"t1_{rng.randint(100,999)},2026-01-15T10:00:00Z,{base},VALID\n"
    f"t2_{rng.randint(100,999)},2026-01-15T10:01:00Z,0.10, valid \n"
    f"t3_{rng.randint(100,999)},2026-01-15T10:02:00Z,0.20,VALID\n"
    f"t4_{rng.randint(100,999)},2026-01-15T10:03:00Z,{p_amt},PENDING\n"
    f"t5_{rng.randint(100,999)},2026-01-15T10:04:00Z,{f_amt},failed\n"
)
rc2, out2, _ = run_reconcile(csv2)
if rc2 == 0 and check_json(out2, {"total_valid_amount": expected_2, "valid_count": 3, "failed_count": 1}):
    score += Decimal("0.30")

# Check 3 (0.50): Bug 3 - UTF-8 BOM + mixed naive/offset UTC deduplication + tie-breaking + malformed rows (randomized)
win_amt = Decimal(f"{rng.randint(20, 80)}.{rng.randint(10, 99)}")
tie_amt = Decimal(f"{rng.randint(10, 40)}.{rng.randint(10, 99)}")
exp_3 = float((win_amt + tie_amt).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP))
id_a = f"a_{rng.randint(1000, 9999)}"
id_b = f"b_{rng.randint(1000, 9999)}"
id_c = f"c_{rng.randint(1000, 9999)}"
csv3 = (
    "\ufefftx_id,timestamp,amount,status\n"
    # id_a: 12:00+05:30 = 06:30Z (VALID) vs 08:00-04:00 = 12:00Z (FAILED) -> 12:00Z wins (FAILED)
    f"{id_a},2026-01-15T12:00:00+05:30,100.00,VALID\n"
    f"{id_a},2026-01-15T08:00:00-04:00,100.00,FAILED\n"
    # id_b: 10:00+02:00 = 08:00Z (FAILED) vs 09:00:00 naive = 09:00Z (VALID) -> 09:00Z wins (VALID)
    f"{id_b},2026-01-15T10:00:00+02:00,20.00,FAILED\n"
    f"{id_b},2026-01-15T09:00:00,{win_amt},VALID\n"
    # id_c: exact UTC tie (10:00+02:00 == 08:00Z) -> later row wins (VALID tie_amt)
    f"{id_c},2026-01-15T10:00:00+02:00,99.99,FAILED\n"
    f"{id_c},2026-01-15T08:00:00Z,{tie_amt},VALID\n"
    # Malformed rows to skip
    ",2026-01-15T09:00:00Z,10.00,VALID\n"
    "bad1,not-a-timestamp,10.00,VALID\n"
    "bad2,2026-01-15T09:00:00Z,-5.00,VALID\n"
    "bad3,2026-01-15T09:00:00Z,NaN,VALID\n"
    "bad4,2026-01-15T09:00:00Z\n"
)
rc3, out3, _ = run_reconcile(csv3)
if rc3 == 0 and check_json(out3, {"total_valid_amount": exp_3, "valid_count": 2, "failed_count": 1}):
    score += Decimal("0.50")

with open("/logs/verifier/reward.txt", "w") as f:
    f.write(f"{score:.2f}\n")
PY
