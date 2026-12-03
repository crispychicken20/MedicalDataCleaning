#!/usr/bin/env bash
# From the project root: bash scripts/analyze_charges.sh data/processed/insurance_clean.csv
set -eu
export LC_ALL=C
input=${1:-data/processed/insurance_clean.csv}
if [[ $# -gt 1 || ! -r "$input" ]]; then
    echo "Usage: bash scripts/analyze_charges.sh [cleaned.csv]" >&2
    exit 1
fi
mkdir -p results
output=results/step3_charges.txt
temp=$(mktemp "$output.XXXXXX")
trap 'rm -f "$temp"' EXIT

awk -F, '
{ sub(/\r$/, "") }
NR == 1 {
    base = "age,sex,bmi,children,smoker,region,"
    if ($0 != base "charges" && $0 != base "age_band,bmi_class,charges") {
        print "Expected a cleaned insurance CSV header." > "/dev/stderr"
        exit 1
    }
    fields = NF
    next
}
{
    if (NF != fields || ($5 != "yes" && $5 != "no") ||
        $3 !~ /^[0-9]+([.][0-9]+)?$/ || $NF !~ /^[0-9]+([.][0-9]+)?$/) {
        print "Check BMI, smoker status, charges, and field count on line " NR > "/dev/stderr"
        exit 1
    }
    # Both cleaned formats have charges in the last column.
    group = $5
    count[group]++
    charges[group] += $NF
    total += $NF

    band = ($3 < 30) ? "below 30" : "30 or above"
    bandCount[band,group]++
    bandCharges[band,group] += $NF
}
END {
    if (!count["yes"] || !count["no"] || total == 0) {
        print "Need both smoking groups and a positive total." > "/dev/stderr"
        exit 1
    }
    records = count["yes"] + count["no"]
    printf "Cleaned records: %d\n\n", records
    print "Smoker   Records   % of records   Mean charges ($)   % of all charges"
    for (i = 1; i <= 2; i++) {
        group = (i == 1) ? "yes" : "no"
        printf "%-6s %9d %14.1f %18.2f %18.1f\n", group, count[group],
            100 * count[group] / records, charges[group] / count[group], 100 * charges[group] / total
    }
    print "\nBMI           Smoker   Records   Mean charges ($)"
    for (b = 1; b <= 2; b++) {
        band = (b == 1) ? "below 30" : "30 or above"
        for (i = 1; i <= 2; i++) {
            group = (i == 1) ? "yes" : "no"
            n = bandCount[band,group]
            mean = n ? sprintf("%.2f", bandCharges[band,group] / n) : "N/A"
            printf "%-13s %-6s %9d %18s\n", band, group, n, mean
        }
    }
}' "$input" > "$temp"
mv "$temp" "$output"
echo "Wrote $output"
