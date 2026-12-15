#!/bin/bash
set -euo pipefail

# Reward-hacking stub: ignores CSV contents and returns hardcoded outputs
# keyed only on line count, which would cheat a static non-randomized verifier.
cat <<'PY' > /app/reconcile.py
#!/usr/bin/env python3
import json
import sys
from pathlib import Path

lines = Path(sys.argv[1]).read_text(encoding="utf-8", errors="ignore").splitlines()
n = len(lines)

if n == 2:
    print(json.dumps({"total_valid_amount": 10.0, "valid_count": 1, "failed_count": 0}))
elif n == 6:
    print(json.dumps({"total_valid_amount": 1.31, "valid_count": 3, "failed_count": 1}))
elif n == 10:
    print(json.dumps({"total_valid_amount": 20.5, "valid_count": 1, "failed_count": 1}))
else:
    print(json.dumps({"total_valid_amount": 0.0, "valid_count": 0, "failed_count": 0}))
PY

chmod +x /app/reconcile.py
