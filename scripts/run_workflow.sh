#!/usr/bin/env bash
# step 4: reruns the whole workflow from the raw file
# usage: bash scripts/run_workflow.sh data/raw/team5_corrupted_insurance.csv
# exit codes: 0 ok, 1 bad data, 2 usage error, 3 cannot read input

set -euo pipefail

if [[ $# -ne 1 ]]; then
  printf 'usage: %s RAW_CSV\n' "$0" >&2
  exit 2
fi

if [[ ! -e scripts/run_workflow.sh ]]; then
  printf 'Run this from the repository root: bash scripts/run_workflow.sh RAW_CSV\n' >&2
  exit 2
fi

input=$1
expected_header="age,sex,bmi,children,smoker,region,charges"
max_reject_pct=${MAX_REJECT_PCT:-5}

clean=data/processed/insurance_clean.csv
audit=data/processed/audit.tsv
manifest="${input}.sha256"
results=results

mkdir -p data/processed "$results" logs

stamp=$(date +%Y%m%d-%H%M%S)
log=logs/run-$stamp.log
exec > >(tee -a "$log") 2>&1

printf 'Starting run at %s\n' "$(date -Is)"
printf 'Input: %s\n' "$input"
printf 'Reject limit: %s%%\n' "$max_reject_pct"

# save info about this run
{
  printf 'started_at\t%s\n' "$(date -Is)"
  printf 'script\t%s\n' "$0"
  printf 'input\t%s\n' "$input"
  printf 'max_reject_pct\t%s\n' "$max_reject_pct"
  printf 'host\t%s\n' "$(hostname)"
  printf 'shell\t%s\n' "$BASH_VERSION"
} > logs/run-$stamp.info.tsv

# stage 0: check the input file
printf '\n== Stage 0: preflight ==\n'

if [[ ! -e "$input" ]]; then
  printf 'ERROR: input file not found: %s\n' "$input" >&2
  exit 2
fi

if [[ ! -r "$input" ]]; then
  printf 'ERROR: cannot read %s\n' "$input" >&2
  exit 3
fi

file "$input"

# save a checksum of the raw file on the first run, check it on later runs
if [[ -e "$manifest" ]]; then
  if sha256sum -c "$manifest"; then
    printf 'Raw file matches %s\n' "$manifest"
  else
    printf 'ERROR: raw file does not match %s\n' "$manifest" >&2
    exit 1
  fi
else
  sha256sum "$input" > "$manifest"
  printf 'Recorded raw checksum in %s\n' "$manifest"
fi

header=$(awk 'NR == 1 { sub(/\r$/, ""); print }' "$input")
if [[ "$header" != "$expected_header" ]]; then
  printf 'ERROR: unexpected header: %s\n' "$header" >&2
  printf '       expected: %s\n' "$expected_header" >&2
  exit 1
fi
printf 'Header ok: %s\n' "$header"

raw_records=$(awk 'END { print NR - 1 }' "$input")
if [[ "$raw_records" == "0" ]]; then
  printf 'ERROR: %s has a header but no records\n' "$input" >&2
  exit 1
fi
printf 'Raw records: %s\n' "$raw_records"

# stage 1: clean the data
# good rows go to the clean file, bad or changed rows go to the audit file
printf '\n== Stage 1: validate and clean ==\n'

clean_tmp="${clean}.tmp.$$"
audit_tmp="${audit}.tmp.$$"
trap 'rm -f "$clean_tmp" "$audit_tmp"' EXIT

awk -F, '
  { sub(/\r$/, "") }

  NR == 1 {
    print "line\taction\treason\trecord" > "/dev/stderr"
    print "age,sex,bmi,children,smoker,region,age_band,bmi_class,charges"
    next
  }

  NF != 7 {
    print NR "\trejected\twrong number of fields (" NF ")\t" $0 > "/dev/stderr"
    next
  }

  {
    reason = ""
    sex = tolower($2)
    smoker = tolower($5)
    region = tolower($6)

    # fix the femle typo found in step 1
    if (sex == "femle") {
      sex = "female"
      print NR "\tcorrected\tsex femle -> female\t" $0 > "/dev/stderr"
    }

    if ($1 !~ /^[0-9]+$/ || $1 < 18 || $1 > 100) reason = reason "age invalid (" $1 "); "
    if (sex != "male" && sex != "female") reason = reason "sex invalid (" $2 "); "
    if ($3 !~ /^[0-9]+(\.[0-9]+)?$/) reason = reason "bmi not a number (" $3 "); "
    if ($3 ~ /^[0-9]+(\.[0-9]+)?$/ && ($3 < 10 || $3 > 70)) reason = reason "bmi out of range 10-70 (" $3 "); "
    if ($4 !~ /^[0-9]+$/ || $4 > 10) reason = reason "children invalid (" $4 "); "
    if (smoker != "yes" && smoker != "no") reason = reason "smoker invalid (" $5 "); "
    if (region != "northeast" && region != "northwest" && region != "southeast" && region != "southwest") reason = reason "region invalid (" $6 "); "
    if ($7 == "") reason = reason "charges missing; "
    if ($7 != "" && ($7 !~ /^[0-9]+(\.[0-9]+)?$/ || $7 <= 0)) reason = reason "charges invalid (" $7 "); "

    if (reason != "") {
      print NR "\trejected\t" reason "\t" $0 > "/dev/stderr"
      next
    }

    row = $1 "," sex "," $3 "," $4 "," smoker "," region "," $7

    if (seen[row]) {
      print NR "\tduplicate\tsame as line " seen[row] "\t" $0 > "/dev/stderr"
      next
    }
    seen[row] = NR

    # add age band and bmi class columns
    band = "18-29"
    if ($1 >= 30) band = "30-39"
    if ($1 >= 40) band = "40-49"
    if ($1 >= 50) band = "50-64"

    bmi_class = "underweight"
    if ($3 >= 18.5) bmi_class = "healthy"
    if ($3 >= 25) bmi_class = "overweight"
    if ($3 >= 30) bmi_class = "obese"

    print $1 "," sex "," $3 "," $4 "," smoker "," region "," band "," bmi_class "," $7
  }
' "$input" > "$clean_tmp" 2> "$audit_tmp"

# stage 2: make sure every row is accounted for
printf '\n== Stage 2: reconcile ==\n'

clean_records=$(awk 'END { print NR - 1 }' "$clean_tmp")
rejected=$(awk -F'\t' 'BEGIN { n = 0 } $2 == "rejected" { n++ } END { print n }' "$audit_tmp")
duplicates=$(awk -F'\t' 'BEGIN { n = 0 } $2 == "duplicate" { n++ } END { print n }' "$audit_tmp")
corrected=$(awk -F'\t' 'BEGIN { n = 0 } $2 == "corrected" { n++ } END { print n }' "$audit_tmp")

printf 'clean=%s rejected=%s duplicates=%s corrected=%s\n' "$clean_records" "$rejected" "$duplicates" "$corrected"

accounted=$(awk -v a="$clean_records" -v b="$rejected" -v c="$duplicates" 'BEGIN { print a + b + c }')
if [[ "$accounted" != "$raw_records" ]]; then
  printf 'ERROR: %s raw records but %s accounted for\n' "$raw_records" "$accounted" >&2
  exit 1
fi
printf 'Every raw record is accounted for (%s)\n' "$accounted"

too_many=$(awk -v r="$rejected" -v t="$raw_records" -v p="$max_reject_pct" 'BEGIN { if (r / t * 100 > p) print "yes"; else print "no" }')
if [[ "$too_many" == "yes" ]]; then
  printf 'ERROR: %s of %s records rejected, over the %s%% limit\n' "$rejected" "$raw_records" "$max_reject_pct" >&2
  exit 1
fi

mv "$clean_tmp" "$clean"
mv "$audit_tmp" "$audit"
printf 'Wrote %s and %s\n' "$clean" "$audit"
printf '\nAudit:\n'
cat "$audit"

# stage 3: average, min and max charges for each group
# charges is column 9 in the clean file
printf '\n== Stage 3: analysis ==\n'

for col in 2 4 5 6 7 8; do
  name=$(head -n 1 "$clean" | cut -d, -f"$col")
  out="$results/charges_by_$name.csv"
  tmp="${out}.tmp.$$"

  {
    printf '%s,count,avg_charges,min_charges,max_charges\n' "$name"
    cut -d, -f"$col",9 "$clean" | awk -F, '
      NR == 1 { next }
      {
        n[$1]++
        sum[$1] += $2
        if (n[$1] == 1 || $2 < min[$1]) min[$1] = $2
        if ($2 > max[$1]) max[$1] = $2
      }
      END {
        for (k in n) printf "%s,%d,%.2f,%.2f,%.2f\n", k, n[k], sum[k] / n[k], min[k], max[k]
      }
    ' | sort -t, -k3,3nr
  } > "$tmp"

  mv "$tmp" "$out"
  printf '\n%s\n' "$out"
  cat "$out"
done

# smoker vs non-smoker charges at each bmi class
out="$results/smoker_by_bmi_class.csv"
tmp="${out}.tmp.$$"
{
  printf 'smoker,bmi_class,count,avg_charges\n'
  awk -F, '
    NR == 1 { next }
    {
      k = $5 "," $8
      n[k]++
      sum[k] += $9
    }
    END {
      for (k in n) printf "%s,%d,%.2f\n", k, n[k], sum[k] / n[k]
    }
  ' "$clean" | sort -t, -k1,1 -k4,4nr
} > "$tmp"
mv "$tmp" "$out"
printf '\n%s\n' "$out"
cat "$out"

# overall summary
out="$results/summary.tsv"
tmp="${out}.tmp.$$"
awk -F, '
  NR == 1 { next }
  {
    n++
    sum += $9
    sumsq += $9 * $9
    if ($5 == "yes") smokers++
  }
  END {
    mean = sum / n
    printf "records\t%d\n", n
    printf "mean_charges\t%.2f\n", mean
    printf "sd_charges\t%.2f\n", sqrt(sumsq / n - mean * mean)
    printf "smoker_pct\t%.1f\n", smokers / n * 100
  }
' "$clean" > "$tmp"
mv "$tmp" "$out"
printf '\n%s\n' "$out"
cat "$out"

printf '\nFinished at %s. Log: %s\n' "$(date -Is)" "$log"
exit 0
