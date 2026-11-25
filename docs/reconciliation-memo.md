# February 2025 MRR reconciliation

Synthetic portfolio case study for a fictional subscription training company.

## Finding

The CRM export published $710 of February MRR. Counting one delivery per
billing event yields $620 using the original March 2 reporting cutoff.
Applying two February-effective records ingested after that cutoff yields
$460 using the April 5 cutoff.

| Customer | Source rows | Reason | Signed adjustment |
| --- | --- | --- | ---: |
| E | row-09, row-10 | One $90 event counted twice | −$90 |
| B | row-13 | February 1 annual downgrade ingested March 6 | −$80 |
| C | row-12 | February 28 cancellation ingested March 4 | −$80 |

## Metric impact

Corrected February closing MRR is $460. The same customers who opened
February with $555 ended it with $370, yielding 66.67% NRR. February's
$90 of new MRR falls outside that cohort.

## Recommended reporting policy

Preserve the original close and label restated figures with their data
cutoffs. Validate duplicate event IDs before assigning billing states.
Confirm official restatement timing with the reporting owner.

[Record-level evidence](../results/discrepancy_records.csv) ·
[Monthly bridge](../results/mrr_bridge.csv) ·
[PostgreSQL checks](../sql/05_assert.sql)
