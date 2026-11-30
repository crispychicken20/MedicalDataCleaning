# Step 4: Robust Workflow

`scripts/run_workflow.sh` reruns the whole pipeline from the raw corrupted file: checks, cleaning, and analysis.

## How to run

From the repository root, in a Linux or WSL shell:

```
bash scripts/run_workflow.sh data/raw/team5_corrupted_insurance.csv
```

Optional setting: `MAX_REJECT_PCT` (default 5) is the share of rows that can be rejected before the run fails.

```
MAX_REJECT_PCT=2 bash scripts/run_workflow.sh data/raw/team5_corrupted_insurance.csv
```

## Exit status

| Code | Meaning |
|---|---|
| 0 | Success |
| 1 | The data broke an assumption: wrong header, no records, raw file changed since the first run, rows not all accounted for, or too many rows rejected |
| 2 | Usage problem: wrong number of arguments, not run from the repo root, or input file not found |
| 3 | Input file exists but can't be read |

## Stages

0. **Preflight.** Checks that the input exists and is readable, runs `file`, and checks the raw file's checksum against `data/raw/team5_corrupted_insurance.csv.sha256` (it's recorded on the first run). Also checks the header and that there's at least one record.
1. **Validate and clean.** One awk pass. Good rows go to `data/processed/insurance_clean.csv`. Every row that was changed, rejected or dropped as a duplicate goes to `data/processed/audit.tsv` with its line number, the reason and the original record, so nothing is dropped silently.
2. **Reconcile.** Checks that clean + rejected + duplicate rows equals the raw row count, and that rejections stay under `MAX_REJECT_PCT`.
3. **Analysis.** Writes average, min and max charges by sex, children, smoker, region, age band and BMI class, plus smoker by BMI class and an overall summary, to `results/`.

Each run writes `logs/run-<timestamp>.log` (everything printed) and `logs/run-<timestamp>.info.tsv` (start time, input, host, shell version).

## Cleaning rules

| Check | Rule | What happens |
|---|---|---|
| Line endings | The raw file is CRLF | `\r` is stripped from every line |
| Field count | Exactly 7 | Otherwise rejected |
| age | Whole number from 18 to 100 | Otherwise rejected |
| sex | `male` or `female` (any case) | `femle` is fixed to `female` and logged as corrected. Anything else is rejected |
| bmi | Number from 10 to 70 | Otherwise rejected |
| children | Whole number from 0 to 10 | Otherwise rejected |
| smoker | `yes` or `no` (any case) | Otherwise rejected |
| region | One of the 4 US regions (any case) | Otherwise rejected |
| charges | Positive number, not blank | Otherwise rejected |
| Duplicates | Same values as an earlier row | The first copy is kept and later copies are logged |

Derived fields: `age_band` (18-29, 30-39, 40-49, 50-64) and `bmi_class` (underweight under 18.5, healthy 18.5 to 25, overweight 25 to 30, obese 30 and over).

## Result on the corrupted file

1,338 raw rows → 1,335 clean, 2 rejected, 1 duplicate, 1 corrected.

| Line | Action | Why |
|---|---|---|
| 147 | corrected | `femle` → `female` |
| 264 | rejected | The charges value moved into region and charges is blank. We don't guess the region |
| 537 | rejected | BMI 228.025 is impossible (maybe 28.025 with an extra digit, but we don't guess) |
| 583 | duplicate | Same as line 197. This duplicate is also in the original Kaggle file |

## How it was tested

- No arguments, two arguments, a missing file, an unreadable file, and running from the wrong folder all exit 2 or 3 with a message.
- A wrong header, a header-only file, a raw file edited after the first run, and `MAX_REJECT_PCT=0` all exit 1.
- Two runs in a row give identical clean data, audit and results.
- An LF copy of the raw file gives the same output as the CRLF original.
- No `.tmp` files are left after a failed run.
- The averages and the standard deviation were checked against a separate Python calculation and match to the cent.
