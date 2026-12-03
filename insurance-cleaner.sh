#!/usr/bin/env bash
set -eu
if [[ $# -ne 1 ]]; then
    echo "Usage: $0 INPUT.csv" >&2
    exit 3
fi
input="$1"
output="insurance_cleaned.csv"
report="insurance_report.txt"
awk -F "," -v OFS="," -v report="$report" '
BEGIN {
    # Clearing old report in case no errors are found
    printf "" > report
}
# Header is printed without the hidden carriage return
NR == 1 { sub(/\r$/, "", $7); print; next }
{
    # Removing hidden carriage returns
    sub(/\r$/, "", $7)

    if ($0 in orig){
        if ($0 == "19,male,30.59,0,no,northwest,1639.5631"){
            print "PRESUMED ERROR: This duplicate record does show up in the original dataset. However, we determined that this was a mistake, as it is very unlikely that two different people have the same exact results across all 7 categories. Accordingly, the duplicate was removed. Original at line # " orig[$0] " and duplicate at line # " NR > report
            print "Duplicate record: " $0 > report
        }
        else {
            print "Duplicate on line " NR > "/dev/stderr"
            print "Duplicate record: " $0 > "/dev/stderr"
        }
        next
    }
    else {
        orig[$0] = NR
    }
    if ($6 == 24869.8368 && $7 == ""){
        corrupted = $0
        $7 = $6
        $6 = "northeast"
        print "KNOWN ERROR: region had the charges value of 24869.8368 while the charges field was empty and the true region was lost. The charges value was moved to the correct field and the region was recovered from the source dataset. Line # " NR > report
        print "Erroneous record: " corrupted > report
    }
    if ($2 == "femle"){
        corrupted = $0
        $2 = "female"
        print "KNOWN ERROR: sex was mistyped as \"femle\" rather than \"female\" so this typo was fixed. Line # " NR > report
        print "Erroneous record: " corrupted > report
    }
    if ($3 == 228.025){
        corrupted = $0
        $3 = 28.025
        print "KNOWN ERROR: bmi was listed as an uncharacteristically high 228.025. There seems to be an extra 2 at the beginning, which was confirmed by looking at the source dataset. This leading 2 was removed. Line # " NR > report
        print "Erroneous record: " corrupted > report
    }
    if ($1 !~ /^[0-9]+$/){
        print "Invalid age on line " NR > "/dev/stderr"
        print "Skipped record: " $0 > "/dev/stderr"
        next
    }
    if ($2 != "female" && $2 != "male"){
        print "Invalid sex on line " NR > "/dev/stderr"
        print "Skipped record: " $0 > "/dev/stderr"
        next
    }
    if ($3 !~ /^[0-9]+([.][0-9]+)?$/){
        print "Invalid bmi on line " NR > "/dev/stderr"
        print "Skipped record: " $0 > "/dev/stderr"
        next
    }
    if ($4 !~ /^[0-9]+$/){
        print "Invalid children on line " NR > "/dev/stderr"
        print "Skipped record: " $0 > "/dev/stderr"
        next
    }
    if ($5 != "yes" && $5 != "no"){
        print "Invalid smoker on line " NR > "/dev/stderr"
        print "Skipped record: " $0 > "/dev/stderr"
        next
    }
    if ($6 !~ /^(northeast|northwest|southeast|southwest)$/){
        print "Invalid region on line " NR > "/dev/stderr"
        print "Skipped record: " $0 > "/dev/stderr"
        next
    }
    if ($7 !~ /^[0-9]+([.][0-9]+)?$/){
        print "Invalid charges on line " NR > "/dev/stderr"
        print "Skipped record: " $0 > "/dev/stderr"
        next
    }
    print
}
' "$input" > "$output"
