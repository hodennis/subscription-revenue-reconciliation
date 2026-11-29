# Subscription Revenue & Retention Reconciliation

[Write two sentences in your own words. Who needed a trustworthy close, and what decision did the discrepancy affect? State that the case is synthetic.]

The evaluation commits record successive runs of the supplied walkthrough rules and generator, with both rule sets available from the start.

A synthetic case study investigating a subscription company's disputed
February 2025 monthly recurring revenue report.

The six-customer PostgreSQL fixture reconciles $710 in reported CRM MRR
to $620 after deduplication, then to $460 after incorporating a late
cancellation and a backdated downgrade.

## Current evidence

- [Reconciliation memo](docs/reconciliation-memo.md)
- [Customer-level reconciliation](results/customer_reconciliation.csv)
- [Record-level discrepancy evidence](results/discrepancy_records.csv)
- [Monthly MRR bridge](results/mrr_bridge.csv)
- [Customer-month balances](results/customer_month.csv)

## Project status

The current exhibits cover the six-customer PostgreSQL fixture.
The larger generated audit, dbt implementation, evaluation scorecards,
and charts will be added as the build progresses.

<!-- BEGIN AUDIT RESULTS -->
**Limits and confounders**

v1 checks duplicate billing deliveries and late subscription changes. v2 adds annual normalization candidates.

These constructed cases expose missing cause evidence and known amount collisions. The annual-sized overrides dominate the added dollar exposure and deliberately match the v2 amount rule. Generalization remains unmeasured.

| Walkthrough rules | Exact cases | False positives | Precision | Case recall | Dollar-weighted recall |
| --- | ---: | ---: | ---: | ---: | ---: |
| v1 | 588 / 699 | 0 | 100.00% | 84.12% | 43.39% |
| v2 | 620 / 699 | 5 | 99.20% | 88.70% | 80.10% |

**Published reconciliation**

| Reported close | Value |
| --- | ---: |
| Customers | 5,000 |
| Published CRM MRR | $877,192 |
| Clean original billing MRR (2025-03-02) | $782,816 |
| Corrected billing MRR (2025-04-05) | $752,056 |
| Unexplained original close, net | −$225 |
| Unexplained original close, gross | $985 |
| Accounts with unexplained original-close differences | 60 |

| Audit rules | Exact cases | Precision | Case recall | Matched dollars | Dollar-weighted recall |
| --- | ---: | ---: | ---: | ---: | ---: |
| v1 | 562 / 652 | 100.00% | 86.20% | $63,201 / $125,896 | 50.20% |
| v2 | 592 / 652 | 100.00% | 90.80% | $124,911 / $125,896 | 99.22% |
<!-- END AUDIT RESULTS -->

![CRM-to-billing reconciliation waterfall for the disputed close](docs/figures/reconciliation-waterfall.png)

## Residual investigation with walkthrough rules

[Choose a source row or account. Record the residual you investigated and the billing evidence you examined. Explain why v1 scored differently by cases and dollars, and what the supplied v2 annual rule did for that account. Call these walkthrough rules and link the two execution commits.]

[Use the limits scorecard and same-seed comparison to explain which cases drive the dollar-recall change. Report case recall alongside dollar recall. Identify the five annual-sized overrides as the main source of added dollar exposure, and describe the missing credit evidence. These overrides deliberately match the rule's amount pattern. Its CI diff records reproducibility of the constructed collision. Generalization remains unmeasured. Name the additional records you would request.]

[Audit memo](docs/scale-audit.md) · [Detection scorecard](results/scale/audit_score.csv) · [Limits and confounders](results/challenge/audit_score.csv) · [Operating MRR bridge](docs/figures/mrr-waterfall.png) · [Retention trend](docs/figures/retention-trend.png)

## Reproduce the published case

1. Set up the local PostgreSQL 16 server and Python 3.12 environment from the build guide.
2. Run `make init`, `make build`, and `source config/published-run.env`.
3. Run `make scale CUSTOMERS="$PUBLISHED_CUSTOMERS" SEED="$PUBLISHED_SEED"`, then `make check-controls` and `make score`.
4. Run the limits scenario in Section 10H and save its scorecard, then restore the published seed. Run `make figures PYTHON=python` with the plotting dependencies installed. Run `python scripts/readme_metrics.py --write` to populate both sets of tables.
5. Run the dbt comparisons after a v2 build. See the memo for the walkthrough evaluation commits and Section 10H of the guide for the limits scenario. Its compact scorecard is committed separately. Add the Actions badge after the hosted workflow passes.

## Scope

This synthetic case covers contracted recurring revenue in one currency, three published months, and one disputed close. The answer key scores the supplied walkthrough rules on generated inputs. The adversarial limits scenario records missing cause evidence and constructed amount collisions. Generalization and production detection accuracy remain unmeasured. The PostgreSQL-to-dbt comparison checks implementation consistency.
