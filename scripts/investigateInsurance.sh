
# Using step 1 we want to investigate and read the raw insurance dataset

#!/usr/bin/env bash

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RAW="${1:-$ROOT/data/raw/team5_corrupted_insurance.csv}"
OUT_DIR="$ROOT/reports"
ISSUES="$OUT_DIR/step1_issues.csv"
EXPECTED_HEADER="age,sex,bmi,children,smoker,region,charges"



if [[ ! -f "$RAW" ]]; then
    echo "ERROR: input file not found: $RAW" >&2
    exit 1
fi

mkdir -p "$OUT_DIR"

echo "=== Overview =="
echo "$RAW"
file "$RAW"
if grep -q $'\r' "$RAW"; then echo "Line endings: Windows (CRLF)"; else echo "Line endings: Unix (LF)"; fi

header="$(head -n 1 "$RAW" | tr -d '\r')"
if [[ "$header" != "$EXPECTED_HEADER" ]]; then
    echo "ERROR: unexpected header: $header" >&2
    exit 1
fi
echo "Header: ok ($header)"

echo "line,column,value,problem" > "$ISSUES"
awk -F',' '
    { sub(/\r$/, "")}
    NR == 1 { next}
    {
        records++
        if (NF != 7) { print NR ".(row).," "wrong number of fields (" NF ")"; next }

        split("age sex bmi children smoker region charges", name, " ")
        for (i = 1; i <= 7; i++) {
            if ($i == "") print NR "," name[i] ",," "missing/blank"
            else if ($i ~ /^ | $/) print NR "," name[i] "," $i ",extra whitespace"
        }


        # Categorical checks
        if ($2 != "" && $2  !~ /^(male|female)$/) print NR ",sex," $2 ",invalid category"
        if ($5 != "" && $5  !~ /^(yes|no)$/) print NR ",smoker," $5 ",invalid category"
        if ($6 != "" && $6  !~ /^(northeast|northwest|southeast|southwest)$/) print NR ",region," $6 ",invalid category"

        #Numeric views for ints in # of children, age and decimals for bmi/charges
        check_num($1, "age",   "^[0-9]+$",     18, 100)
        check_num($3, "bmi", "^[0-9]+([.][0-9]+)?$", 10, 70)

        if ($0 in seen) print NR ",(row),," "duplicate of line" seen[$0]
        else seen[$0] = NR


    }
    function check_num(v, column, pattern, low, high) {
        if(v == "") return
        if (v  !~ pattern)       print NR "," column "," v ",invalid number"
        else if (v + 0 < low || v + 0 > high)
        print NR "," column "," v ",out of range (" low "-" high ")"
    
    }
    END { print "Records checked: " records > "/dev/stderr" }
' "$RAW" >> "$ISSUES"

count=$(( $(wc -l < "$ISSUES") - 1 ))
echo
echo "=== Issues: $count (saved to $ISSUES) ==="
column -s, -t "$ISSUES" 2>/dev/null || cat "$ISSUES"

echo
echo "=== Category counts"
for col in 2 5 6; do
    name=$(echo "$EXPECTED_HEADER" | cut -d, -f"$col")
    echo "--$name"
    tail -n +2 "$RAW" | tr -d '\r' | cut -d, -f"$col" | sort | uniq -c
done

exit 0
