# Step 3 — Medical insurance charges

## How much of the total comes from records marked as smokers?

Of the 1,335 cleaned records, 273 were marked as smokers (20.4%). Those records accounted for 49.4% of all charges. Average charges were $32,076.53 for smokers and $8,442.90 for nonsmokers. That puts the smoker average at about 3.8 times the nonsmoker average.

To get these figures, we grouped the records by smoker status, counted the records in each group, and added their charges. Dividing each group’s charges by its record count gave the average. Dividing by the charges for the entire dataset gave the group’s share of total charges.

## Does the gap look similar across BMI groups?

We split the records at BMI 30, a cutoff already used in the project, then compared average charges by smoker status within each group.

| BMI | Smoker records | Smoker mean | Nonsmoker records | Nonsmoker mean | Difference in means* |
|---|---:|---:|---:|---:|---:|
| Below 30 | 128 | $21,335.82 | 501 | $7,980.84 | $13,354.98 |
| 30 or above | 145 | $41,557.99 | 561 | $8,855.53 | $32,702.46 |

*Differences use the displayed averages.

Records marked as smokers had higher average charges in both groups. The gap was more than twice as large in the BMI 30-or-above group. That detail is easy to miss when looking only at the overall averages.

These comparisons describe the records kept by the Step 4 workflow. The groups can also differ in age and other characteristics. An average can be pulled up by a few expensive records, so the gap does not tell us how much any one person’s charges would change.
