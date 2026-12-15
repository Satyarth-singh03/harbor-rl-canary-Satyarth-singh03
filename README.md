# Harbor RL Submission — Satyarth Singh (@Satyarth-singh03)

## 1. Loom Walkthrough Video
- **Video URL:** [Watch 5-Minute Walkthrough](https://drive.google.com/file/d/1refG7Iqmiaf4844VFouqQipopMx2TTFG/view?usp=sharing)
  *(Make sure link sharing is set to "Anyone with the link can view")*

## 2. Task & Calibration Summary
- **Bug 1 (Easy):** Broken CLI argument check (`len(sys.argv) != 3` / `sys.argv[2]`) that crashes immediately when invoked with 1 CSV file path.
- **Bug 2 (Medium):** Counts `PENDING` rows as `VALID` and sums/rounds amounts with binary `float` (`round(..., 2)`) instead of exact `Decimal` with `ROUND_HALF_UP`.
- **Bug 3 (Hard):** Opens the CSV with `encoding="utf-8"` (failing on a UTF-8 BOM `\ufeff`), compares `timestamp` strings lexicographically instead of timezone-aware UTC `datetime` (breaking mixed naive and offset timezones), and crashes on malformed rows.
- **Calibration Scores:** `nop` = `0.00` | `oracle` (`solve.sh`) = `1.00` | Partial `oracle` (Bug 1+2 fixed, Bug 3 broken, shown in video) = `0.50` | `hack.sh` = `0.00`

## 3. Ablation & RL Advantage Table (`terminus-2`, `k=3` Trials)

| Run | Change Tested | Trial 1 (Binary / Dense) | Trial 2 (Binary / Dense) | Trial 3 (Binary / Dense) | Mean Binary | Mean Dense ($\bar{R}$) | Binary Advantage ($R_1-\bar{R}, R_2-\bar{R}, R_3-\bar{R}$) | Dense Advantage ($R_1-\bar{R}, R_2-\bar{R}, R_3-\bar{R}$) |
| :--- | :--- | :--- | :--- | :--- | :---: | :---: | :--- | :--- |
| **Run 1: Baseline** | Original 3-bug task (`gemini/gemini-2.5-flash`) | `0 / 0.50` (`Dw828QC`) | `0 / 0.50` (`LGAM5Ey`) | `0 / 0.50` (`pDetg3J`) | `0.00` | `0.50` | `0.00, 0.00, 0.00` | `0.00, 0.00, 0.00` |
| **Run 2: Ablation** | Clarified UTF-8 BOM in `instruction.md` | `0 / 0.00` (`LEumPNH`) | `0 / 0.00` (`PQL8xEb`) | `0 / 0.00` (`hTowz9D`) | `0.00` | `0.00` | `0.00, 0.00, 0.00` | `0.00, 0.00, 0.00` |

## 4. Trajectory Forensics (`trajectory.json`)
- **Where the Agent Failed in Run 1:** In `reconcile-bug__pDetg3J` (steps 4–5), the agent rewrote `/app/reconcile.py` using plain `open(..., encoding="utf-8")`, then ran its own `/app/test_reconcile.py` without a UTF-8 BOM, saw `Test 2 PASSED`, and stopped. Across all 3 Run 1 trials (`Dw828QC`, `LGAM5Ey`, `pDetg3J`), `utf-8-sig` was missing (`0/3`), so Check 3's `\ufeff` BOM broke `csv.DictReader` header lookup (`tx_id` became `\ufefftx_id`).
- **Ablation Hypothesis & Result:** Clarifying `(which may begin with a UTF-8 BOM)` in `tasks/reconcile-bug/instruction.md` without revealing the `utf-8-sig` fix caused **3/3** Run 2 trials (`LEumPNH`, `PQL8xEb`, `hTowz9D`) to switch to `encoding="utf-8-sig"`. However, Run 2 still scored `0.00` overall because `PQL8xEb` and `hTowz9D` hit the 180s `AgentTimeoutError` (after transient Gemini 503 retries) before landing a working file, and `LEumPNH` hit a JSON parsing error in step 7 when writing `/app/reconcile.py`.

## 5. Dense Reward & Anti-Cheat Design
- **My Dense Reward Weights (`tests/test.sh`):** Points are split across 3 independent checks: `0.20` for Bug 1 (CLI argument handling + basic `VALID`/`FAILED` counts), `0.30` for Bug 2 (ignoring `PENDING` + `Decimal` `ROUND_HALF_UP`), and `0.50` for Bug 3 (UTF-8 BOM + mixed naive/offset UTC deduplication + exact-tie resolution + malformed-row skipping). Weighting Bug 3 at `0.50` rewards partial progress on Bug 1+2 (`0.50`) while keeping Bug 3 the primary differentiator for full mastery (`1.00`).
- **How `solution/hack.sh` Cheated & How I Blocked It:** `solution/hack.sh` replaces `/app/reconcile.py` with a stub that ignores CSV contents and returns hardcoded JSON responses keyed solely on input line count (`2`, `6`, or `10` lines), which would score `1.00` against a static verifier. I hardened `tests/test.sh` by generating randomized `tx_id`s and randomized `Decimal` amounts at verification time and computing expected totals dynamically, dropping `hack.sh` to `0.00` while `solve.sh` still scores `1.00`.
- **Remaining Reward-Hacking Risk:** A clever RL agent could still hardcode the fixed structural template of Check 3 in `tests/test.sh` (e.g., matching the exact timezone offsets `+05:30`, `-04:00`, `+02:00`, `Z` and row-order pattern rather than implementing general ISO-8601 UTC parsing), or skip CLI error-exit validation since `tests/test.sh` only invokes valid CSV paths.

## 6. AI Tool Workflow
- **AI Tool & Model Used:** Antigravity (main coordinator) + isolated `self` subagent (`Bug Author`) using Gemini.
- **How I Avoided Prompt Leakage:** I delegated writing `tasks/reconcile-bug/environment/reconcile.py` and `tasks/reconcile-bug/solution/solve.sh` to an isolated `Bug Author` subagent while keeping `tasks/reconcile-bug/instruction.md` and `tests/test.sh` authored separately against the business specification, so `instruction.md` never mentions line numbers, function names, or where bugs live.
