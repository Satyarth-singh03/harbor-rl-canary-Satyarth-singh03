Fix `/app/reconcile.py` so it accurately reconciles payment transaction CSV files.

### CLI Contract
- Run as: `python3 /app/reconcile.py <input_csv_path>`
- Exit non-zero with an error message on stderr if the CLI arguments are invalid or the file cannot be read.
- On success, print only a single JSON object to stdout and exit `0`:
  ```json
  {
    "total_valid_amount": 120.55,
    "valid_count": 2,
    "failed_count": 1
  }
  ```

### Input & Business Rules
The input is a UTF-8 CSV file (which may begin with a UTF-8 BOM) with columns `tx_id,timestamp,amount,status`.
1. **Deduplication:** Repeated `tx_id` rows must be deduplicated by keeping the latest event in UTC (convert timezone offsets to UTC; treat naive timestamps without an offset as UTC; break exact UTC ties by keeping the later row in the file).
2. **Status Filtering:** Count only `VALID` rows (case-insensitive) in `valid_count` and `total_valid_amount`, and only `FAILED` rows in `failed_count`. Ignore other statuses (e.g. `PENDING`).
3. **Malformed Rows:** Skip rows with missing fields, empty `tx_id`, unparseable timestamps, or invalid/negative/non-finite amounts.
4. **Precision:** Compute `total_valid_amount` using exact decimal arithmetic rounded to 2 decimal places (`ROUND_HALF_UP`).
