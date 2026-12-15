Fix `/app/reconcile.py` so it accurately reconciles payment transaction CSV files.

### CLI Interface
- `/app/reconcile.py` must accept a single positional CLI argument: the path to an input CSV file:
  ```bash
  python3 /app/reconcile.py <input_csv_path>
  ```
- If the argument is missing or invalid, exit with a non-zero status code and print an error message to stderr.
- On success, print **only** a single valid JSON object to stdout and exit with status `0`.

### Input CSV Format
The input CSV has a header row `tx_id,timestamp,amount,status`:
- `tx_id`: Transaction identifier string.
- `timestamp`: ISO-8601 timestamp with timezone information (e.g. `Z`, `+05:30`, `-04:00`).
- `amount`: Decimal transaction amount.
- `status`: Transaction status string (case-insensitive, e.g. `VALID`, `FAILED`, `PENDING`).

### Business Rules
1. **Malformed Rows:** Skip any row with missing required columns, an empty `tx_id`, an invalid/unparseable `timestamp`, or an invalid, negative, or non-finite `amount`.
2. **Deduplication:** If multiple rows share the same `tx_id`, keep only the row with the **latest** instant in time (comparing timestamps in UTC across different timezones; if two rows have the exact same UTC instant, the later row in the file wins).
3. **Status Filtering:**
   - Only deduplicated rows with status `VALID` (case-insensitive, ignoring surrounding whitespace) count toward `valid_count` and `total_valid_amount`.
   - Only deduplicated rows with status `FAILED` (case-insensitive, ignoring surrounding whitespace) count toward `failed_count`.
   - Other statuses (such as `PENDING` or `CANCELLED`) must not be counted in `valid_count`, `failed_count`, or `total_valid_amount`.
4. **Exact Decimal Rounding:** Sum `total_valid_amount` using exact decimal arithmetic and round to 2 decimal places using half-up rounding (`ROUND_HALF_UP`).

### Output JSON Format
```json
{
  "total_valid_amount": 120.55,
  "valid_count": 2,
  "failed_count": 1
}
```
