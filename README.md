# Subscription Revenue & Retention Reconciliation

A synthetic revenue audit for a fictional subscription training company. The project investigates why a saved CRM report disagrees with billing, reconstructs the original and restated close, and traces candidate adjustments to individual source records.

**PostgreSQL 16 · Python 3.12 · dbt Core · MRR reconciliation · NRR / GRR / logo retention · automated checks**

The default published scenario reconciles **$877,192 reported MRR to $752,056 restated MRR**, a **$125,136 reduction**. Its larger lesson is about attribution: the supplied annual-normalization rule captures a large dollar discrepancy, but a deliberately constructed CRM override can match that rule and receive the wrong cause label.

All records, customers, and injected causes are synthetic. The results below describe the fixed reference runs in the build guide. They are checkpoints for reproducing the project, not evidence that the latest local build or hosted workflow has passed. The evaluation commits record successive runs of the supplied walkthrough rules and generator, with both rule sets available from the start. **Generalization to independently labeled production cases remains unmeasured.**

## Results and known limits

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

The marked tables above are maintained by `scripts/readme_metrics.py`. The detailed tables below document the fixed seeds identified in each section and must be reviewed alongside their CSVs when code or configuration changes.

## Reconciliation of the disputed February close

![February 2025 CRM-to-billing reconciliation waterfall, with original-close adjustments and later restatement adjustments](docs/figures/reconciliation-waterfall.png)

**Reference run:** 5,000 customers; seed `20261116`; rules `v2`; `LIMITS=0`; no annual-override collision flag. The generator writes 7,424 billing deliveries, and the modeled output has 15,000 customer-month rows. Both stages measure **February 28, 2025**. The original knowledge cutoff is **March 2**, and the restatement cutoff is **April 5**.

| Stage | Signed adjustment | Resulting MRR |
| --- | ---: | ---: |
| Saved CRM report | — | $877,192 |
| Duplicate billing deliveries | −$32,441 | $844,751 |
| Annual-term normalization candidates | −$61,710 | $783,041 |
| Unexplained difference at original close | −$225 | $782,816 |
| Late cancellations | −$28,304 | $754,512 |
| Backdated downgrades | −$2,456 | $752,056 |

The original-close stage compares the CRM report with clean billing using the **same original cutoff**. The restatement stage then incorporates later-arriving information effective by the February business date. Every adjustment is expressed as **corrected value minus prior value**.

```text
Original-close reconciliation:
$877,192 − $94,151 supported candidate adjustments − $225 unexplained = $782,816

Restatement:
$782,816 − $30,760 later-state adjustments + $0 unexplained = $752,056

Total change:
$752,056 − $877,192 = −$125,136
```

The remaining original-close difference is **−$225 net, $985 gross, across 60 accounts**. Gross means the sum of absolute account-level residuals. It shows unresolved exposure concealed by opposing account differences in the net amount. The reference run's restatement residual is zero, which establishes internal arithmetic consistency under these rules; it does not independently establish causal accuracy.

## Walkthrough rule evaluation

**v1** identifies exact duplicate deliveries of original winning states and late-arriving subscription changes. **v2** retains those rules and adds an annual-normalization candidate when an account has one active annual subscription and its duplicate-adjusted CRM value equals the full annual charge.

An exact answer-key match requires the same **customer, issue, event ID, and signed MRR impact**. A wrong amount or cause is an unmatched prediction and an unmatched true case. Repeated predictions retain their multiplicity.

| Metric | Definition |
| --- | --- |
| Precision | Exact matched cases / predicted cases |
| Case recall | Exact matched cases / labeled cases |
| Dollar-weighted recall | Absolute dollars of exact matched cases / absolute dollars of all labeled cases |

### Published seed: cases by cause

| Labeled cause | Cases | v1 exact matches | v2 exact matches | Gross labeled dollars |
| --- | ---: | ---: | ---: | ---: |
| Duplicate billing delivery | 184 | 184 | 184 | $32,441 |
| Late cancellation | 179 | 179 | 179 | $28,304 |
| Backdated downgrade | 199 | 199 | 199 | $2,456 |
| Annual-term normalization error | 30 | 0 | 30 | $61,710 |
| CRM manual override | 60 | 0 | 0 | $985 |

v1 has **562 true positives, 0 false positives, and 90 false negatives**. v2 has **592 true positives, 0 false positives, and 60 false negatives**. The added annual rule captures **30 cases and $61,710** of gross labeled exposure, lifting dollar recall from **50.20% to 99.22%** while case recall moves from **86.20% to 90.80%**.

The answer key identifies the 60 remaining labeled causes as CRM manual overrides. The inference exports do not contain an override log, so the audit leaves their differences unexplained rather than claiming a proven override cause from billing alone. The case-level label denominator is **$125,896 gross**. It differs from the **$125,136 net reconciliation change** because label impacts can have opposite signs. Account-level gross residuals also differ from case-level gross label exposure when multiple causes offset within an account.

[v1 evaluation snapshot](results/history/v1-audit-score.csv) · [v2 evaluation snapshot](results/history/v2-audit-score.csv) · [Current scorecard](results/scale/audit_score.csv)

### Source-level example: two stages on one account

For customer `C000229`, the published-seed evidence contains two separate candidate causes:

| Stage | Event / source row | Effective date | Ingested date | MRR correction |
| --- | --- | --- | --- | ---: |
| Original close: annual normalization | `C000229-e1` / `row-0000364` | 2024-12-08 | 2024-12-08 | $1,200 → $100; −$1,100 |
| Restatement: late cancellation | `C000229-e2` / `row-0000363` | 2025-02-28 | 2025-03-04 | $100 → $0; −$100 |

The annual charge contributes $100 MRR after division by twelve. The cancellation belongs to February but arrived after the original March 2 cutoff. Keeping the adjustments separate explains both the original reporting discrepancy and the later restatement. Delivery row order is not business-date order.

An unresolved example is `C000196`: CRM reports **$325**, while clean original and corrected billing both show **$300**. The audit leaves a **−$25 original-close residual**. The next evidence request is the CRM override history or the calculation trace that produced the saved report. The synthetic answer key labels the cause; that label is not input to the inference query.

These examples are deterministic reference records for the published seed. They illustrate the supplied walkthrough; they do not document an independently discovered production incident.

## Limits and confounders

The limits scenario uses **5,000 customers, seed `20261207`, and `LIMITS=1`**. Compare it with the same seed without added limits, rather than attributing differences between unrelated seeds to the injections.

| Scenario | Seed | Exact cases | False positives | Precision | Case recall | Matched / labeled gross dollars | Dollar recall |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Seed only, v2 | `20261207` | 620 / 682 | 0 | 100.00% | 90.91% | $125,580 / $143,070 | 87.78% |
| Limits, v1 | `20261207` | 588 / 699 | 0 | 100.00% | 84.12% | $68,028 / $156,779 | 43.39% |
| Limits, v2 | `20261207` | 620 / 699 | 5 | 99.20% | 88.70% | $125,580 / $156,779 | 80.10% |

| Added true cause | Cases | Added labeled gross dollars | v2 exact matches | Observed behavior |
| --- | ---: | ---: | ---: | --- |
| One-time credit netted into MRR | 12 | $542 | 0 | Differences remain unresolved; billing contains no credit record. |
| Annual-sized CRM manual override | 5 | $13,167 | 0 | The amount rule assigns five false annual-normalization labels. |
| Total | 17 | $13,709 | 0 | Both added causes lack distinguishing evidence in the two inference exports. |

v2's matched gross dollars stay at **$125,580**, while labeled exposure rises from **$143,070 to $156,779**. The **five annual-sized overrides contribute about 96% of the added dollar exposure** and drive nearly all of the drop from **87.78% to 80.10% dollar recall**. The twelve credits contribute only $542. Case recall also declines from **90.91% to 88.70%**.

The full limits v2 scorecard records **620 true positives, 5 false positives, and 79 false negatives**. Its remaining misses comprise **64 manual overrides, 12 credit causes, and 3 annual-normalization cases**. Those three annual misses already exist in the same-seed baseline. Of 35 true annual-normalization labels in that seed, v2 exactly matches 32; the five additional annual predictions in the limits scenario are the deliberately confounded overrides. Annual-cause precision is therefore **86.49% (32 / 37)** even though overall precision is **99.20%**. Per-cause review exposes a weakness that the overall score alone can obscure.

**This is a regression record of known limits, not a held-out generalization test.** The annual-sized overrides deliberately reproduce the rule's amount pattern, and neither added cause has a unique signal in the supplied inference exports. A zero dollar residual can coexist with a wrong cause label. A CRM override log, credit ledger, or report calculation trace is needed to distinguish these causes.

The CI comparison reproduces the entire committed [limits scorecard](results/challenge/audit_score.csv). A passing diff demonstrates consistency with that record. It does not mean the misses are desirable or that production detection quality has been established.

## Retention and the operating MRR bridge

The reconciliation compares versions of the **same February close**. The operating bridge measures changes **between month ends**. Both use customer-level MRR after summing subscriptions.

### Generated portfolio run

| Month end | Opening MRR | Closing MRR | NRR | GRR | Logo retention |
| --- | ---: | ---: | ---: | ---: | ---: |
| 2025-01-31 | $600,095 | $680,646 | 95.73% | 93.90% | 93.31% |
| 2025-02-28 | $680,646 | $752,056 | 96.34% | 95.77% | 96.16% |
| 2025-03-31 | $752,056 | $824,851 | 100.81% | 99.63% | 100.00% |

![Monthly NRR, GRR, and logo retention for each opening cohort](docs/figures/retention-trend.png)

| Metric | Calculation |
| --- | --- |
| NRR | Closing MRR of customers with positive opening MRR / their opening MRR |
| GRR | Sum of each opening customer's smaller opening or closing MRR / opening MRR |
| Logo retention | Opening customers still positive at close / customers positive at opening |

New customers and zero-opening reactivations are excluded from these retention numerators. GRR caps expansion **per customer before aggregation**. NRR can exceed 100%; GRR and logo retention are bounded by 100%. A zero opening denominator produces a null ratio.

March's NRR exceeds 100% because expansion in the opening cohort outweighs contraction. The March reactivation dollars and new customers increase total closing MRR but do not enter that month's opening-cohort NRR numerator.

### Signed monthly movements

| Month end | Opening | New | Expansion | Contraction | Churn | Reactivation | Closing |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2025-01-31 | $600,095 | $106,190 | $10,951 | $0 | −$36,590 | $0 | $680,646 |
| 2025-02-28 | $680,646 | $96,352 | $3,826 | −$4,594 | −$24,174 | $0 | $752,056 |
| 2025-03-31 | $752,056 | $51,135 | $8,850 | −$2,760 | $0 | $15,570 | $824,851 |

The bridge residual is zero in each reference month. Full values and column definitions are available in [the bridge CSV](results/scale/mrr_bridge.csv) and [retention CSV](results/scale/retention_metrics.csv).

![Supporting monthly operating MRR waterfall](docs/figures/mrr-waterfall.png)

### Hand-checkable six-customer fixture

The separate fixture has **15 raw billing deliveries, 14 staged events, and 18 customer-month rows**. Its February reconciliation is **$710 → $620 → $460**.

| Month | Opening MRR | Closing MRR | NRR | GRR | Logo retention |
| --- | ---: | ---: | ---: | ---: | ---: |
| January 2025 | $565 | $555 | 98.23% | 89.38% | 80.00% |
| February 2025 | $555 | $460 | 66.67% | 66.67% | 75.00% |
| March 2025 | $460 | $520 | 100.00% | 100.00% | 100.00% |

February's opening customers retain $370 from $555, so NRR is $370 / $555 = 66.67%. New customer E's $90 is outside that opening cohort. Customer F's lost add-on is contraction because its base subscription remains active. Customer D's later return is reactivation because prior positive history is available.

## Implementation and verification

| Layer | Purpose | Grain / behavior |
| --- | --- | --- |
| Raw exports | Preserve billing deliveries, saved CRM amounts, and customer mapping | One row per delivery / one CRM row per customer for the report |
| Staged events | Deduplicate identical payloads and reject conflicting states or broken mappings | One distinct billing event payload |
| State reconstruction | Filter effective and ingestion dates before selecting the latest state | One eligible state per subscription and cutoff |
| Customer model | Sum subscriptions, calculate opening balances, classify net movements | One customer per published month |
| Audit evidence | Compare the original and restated close and preserve source row IDs | One candidate cause per affected state/event |
| Reporting | Retention, company reconciliation, issue totals, unresolved accounts | Monthly, report, issue, and account summaries |
| Evaluation | Score saved predictions against synthetic labels and test hard negatives | Exact cause-plus-signed-amount cases |

The selected evidence definition is stored in `analytics.discrepancy_records_source`, evaluated into `analytics.discrepancy_records_snapshot`, and exposed through `analytics.discrepancy_records`. Each rule-definition change and snapshot refresh occurs in one SQL transaction. Reusing the stored evidence avoids repeated evaluation of the expensive annual candidate query. Source or rule edits require a fresh build before interpreting outputs.

`results/scale/audit_run.txt` is written only after the complete scale build succeeds. Scoring and control checks reject a missing stamp. The stamp does not detect manual source edits made after a completed build. Separate SQL files can commit before a later script fails, so a failed overall build must be rebuilt successfully before publishing results.

### Checks included

| Check | What it establishes |
| --- | --- |
| SHA-256 manifest | 52 fixed starter files match their reviewed reference bytes. |
| Fixture SQL assertions | Known source counts, hand-calculated balances, bridge arithmetic, and exact cause rows match. |
| Python unit tests | Handcrafted scorer behavior, wrong-amount FP/FN handling, deterministic generator bytes, and control construction are checked. |
| Five hard-negative controls | Legitimate near-duplicate events, date boundaries, annual-plus-add-on value, and normalized annual value are not mislabeled in the ordinary controls. |
| Scale invariants | Account/month coverage, signed reconciliation arithmetic, bridge residuals, and retention bounds hold while allowing unresolved differences. |
| Answer-key scorer | Exact synthetic cause and signed-amount detection is measured by cases and dollars. |
| PostgreSQL / dbt parity | Four fixture outputs and eight generated outputs agree in both directions, preserving duplicate multiplicity. |
| Published-output CI diff | The configured seed reproduces the five committed compact scale CSVs. |
| Limits CI diff | The full committed limits scorecard reproduces. |
| README guard | The marked tables match their published and limits input CSVs. Other prose and detailed tables need separate review. |

The dbt project contains **13 models and 18 data tests**. Expected successful build totals are **31 passing nodes** for the fixture and **29** for the generated build, which excludes two `fixture_only` tests. These are expected counts; use actual logs and the [GitHub Actions run](https://github.com/hodennis/subscription-revenue-reconciliation/actions/workflows/reconciliation.yml) to establish execution status. PostgreSQL/dbt parity checks implementation consistency. The synthetic answer-key comparison supplies a separate evaluation of the inferred causes, but its labels and error taxonomy share the project's author.

## Reproduce

### Prerequisites

- A running local **PostgreSQL 16 server**, plus `psql`, `createdb`, and Make available in Terminal.
- **Python 3.12**. Tested top-level package pins are `dbt-core==1.11.11`, `dbt-postgres==1.11.0`, and `matplotlib==3.10.8`.
- A local role permitted to create the two dedicated demo databases and read/write their project schemas.
- A dbt profile configured from [profiles.example.yml](subscription_recon_dbt/profiles.example.yml), merged into `~/.dbt/profiles.yml` or supplied with `--profiles-dir`. Preserve existing profiles and keep actual credentials outside the repository.

On macOS, configure the **actual PostgreSQL tools directory in PATH before activating the Python environment**. Re-sourcing an already active environment can restore an older PATH. Check the tools before running the build:

```bash
command -v psql
command -v createdb
command -v make
python3.12 --version
```

Clone the repository if needed:

```bash
git clone https://github.com/hodennis/subscription-revenue-reconciliation.git
cd subscription-revenue-reconciliation
```

Create the Python environment once, then activate it for subsequent work sessions:

```bash
python3.12 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements-dbt.txt -r requirements-figures.txt
```

Set the connection to your existing local server. Replace the sample role or port when your working connection differs:

```bash
export RECON_DB_HOST=127.0.0.1
export RECON_DB_PORT=5432
export RECON_DB_USER="$(whoami)"
```

The Make targets accept only loopback hosts and use `subscription_recon` for the fixture and `subscription_recon_scale` for generated data. Both must be dedicated demo databases. Rebuilds replace their project inputs and modeled outputs. Configure any required PostgreSQL password through your local authentication setup; the dbt profile reads its password from `DBT_ENV_SECRET_RECON_DB_PASSWORD`.

### Published scenario

Run from the repository root. The subshell stops at the first failure, so it does not produce later exhibits after a failed build.

```bash
(
  set -e
  command -v psql
  command -v createdb
  source config/published-run.env
  make verify-files
  python -m unittest discover -s tests -v
  make init
  make build
  make scale CUSTOMERS="$PUBLISHED_CUSTOMERS" SEED="$PUBLISHED_SEED" RULES=v2 LIMITS=0 PYTHON=python
  make check-controls
  make score PYTHON=python
  make figures PYTHON=python
  python scripts/readme_metrics.py --check
)
```

The default publication config is **5,000 customers and seed `20261116`**. The committed limits scorecard must also exist for the README check. After an intentional results update, review the CSV changes, run `python scripts/readme_metrics.py --write`, then `--check`. Review every additional numeric claim outside the generated block too.

### dbt consistency checks

With the profile configured and both native builds complete:

```bash
(
  set -e
  RECON_DBT_DATABASE=subscription_recon \
    dbt build --project-dir subscription_recon_dbt
  psql -X -v ON_ERROR_STOP=1 -h "$RECON_DB_HOST" -p "$RECON_DB_PORT" \
    -U "$RECON_DB_USER" -d subscription_recon -f sql/07_compare_dbt.sql

  RECON_DBT_DATABASE=subscription_recon_scale \
    dbt build --project-dir subscription_recon_dbt --exclude tag:fixture_only
  psql -X -v ON_ERROR_STOP=1 -h "$RECON_DB_HOST" -p "$RECON_DB_PORT" \
    -U "$RECON_DB_USER" -d subscription_recon_scale -f sql/12_compare_scale_dbt.sql
)
```

Run scale parity after a successful native **v2** build on the same inputs. The dbt evidence model always includes annual candidates. A native `RULES=v1` build deliberately has a different evidence definition and requires rebuilding v2 before parity.

### Regenerate the limits record and restore the published run

This sequence overwrites `data/generated/` and `results/scale/`. Preserve any outputs needed for comparison before changing scenarios.

```bash
(
  set -e
  mkdir -p results/challenge

  make scale CUSTOMERS=5000 SEED=20261207 RULES=v2 LIMITS=0 PYTHON=python
  make check-controls
  make score PYTHON=python
  cp results/scale/audit_score.csv results/challenge/seed-only-score.csv

  make scale CUSTOMERS=5000 SEED=20261207 RULES=v2 LIMITS=1 PYTHON=python
  make check-controls
  make score PYTHON=python
  cp results/scale/audit_score.csv results/challenge/audit_score.csv

  source config/published-run.env
  make scale CUSTOMERS="$PUBLISHED_CUSTOMERS" SEED="$PUBLISHED_SEED" RULES=v2 LIMITS=0 PYTHON=python
  make check-controls
  make score PYTHON=python
  make figures PYTHON=python
  python scripts/readme_metrics.py --check
)
```

The same-seed comparison file is a local working output excluded by `.gitignore`. Commit `results/challenge/audit_score.csv` as the regression record. Scoring must follow each successful build: `make scale` does not refresh `audit_score.csv` itself. Restoring CSV files alone does not restore the database or answer key; regenerate the intended scenario.

For structural checks on different inputs, use seed `20261117`. The supported customer range is **200–10,000**; the default is 5,000. The scale SQL connections apply a **60-second timeout per statement**. Runtime depends on the PostgreSQL patch version, planner statistics, query plan, and hardware, so no universal benchmark is claimed.

## Evidence and repository files

| Path | Contents |
| --- | --- |
| [sql/](sql/) | Native loading, staging, modeling, reconciliation, assertions, exports, and parity queries |
| [subscription_recon_dbt/](subscription_recon_dbt/) | dbt models, generic tests, and singular tests |
| [scripts/generate_scale.py](scripts/generate_scale.py) | Seeded source exports, synthetic cause labels, and hard-negative controls |
| [scripts/score_audit.py](scripts/score_audit.py) | Exact case and dollar-weighted evaluation |
| [scripts/inject_limits.py](scripts/inject_limits.py) | Missing-evidence and annual-sized override confounders |
| [scripts/plot_reconciliation.py](scripts/plot_reconciliation.py) | Reconciliation waterfall, operating waterfall, and retention figure |
| [tests/test_audit.py](tests/test_audit.py) | Scorer and generator unit tests |
| [results/scale/audit_summary.csv](results/scale/audit_summary.csv) | Published balances, evidence totals, and residuals |
| [results/scale/audit_issues.csv](results/scale/audit_issues.csv) | Candidate and unresolved issue summaries |
| [results/scale/audit_score.csv](results/scale/audit_score.csv) | Overall and per-cause v1/v2 evaluation |
| [results/scale/mrr_bridge.csv](results/scale/mrr_bridge.csv) | Monthly signed movements |
| [results/scale/retention_metrics.csv](results/scale/retention_metrics.csv) | Opening-cohort retention measures |
| [results/challenge/audit_score.csv](results/challenge/audit_score.csv) | Committed limits-and-confounders scorecard |
| [config/published-run.env](config/published-run.env) | Chosen customer count and seed |
| [.github/workflows/reconciliation.yml](.github/workflows/reconciliation.yml) | Fixture, published-seed, second-seed, dbt, and limits reproducibility checks |

The build also writes record-level `discrepancy_records.csv`, baseline `discrepancy_records_v1.csv`, and `unexplained_accounts.csv` under `results/scale/`. They support account investigation and are reproducible from code and seed. Generated raw inputs and the answer key live under `data/generated/`, which is excluded from Git. The compact publication requires five scale CSVs, the limits scorecard, and the figure files to be committed for the linked exhibits to work.

## Scope and next investigative step

This project models contracted recurring USD value, three published months, and one disputed report. Active term charges are normalized to monthly value; cancellations take effect on their effective date. Most generated customers have one subscription, while the fixture and controls exercise add-ons. Complete mapping and sufficient baseline history are assumed.

It excludes foreign exchange, invoice proration, refunds, tax, one-time charges in contractual MRR, accounting revenue recognition, and production restatement governance. One-time credits appear only in the limits scenario as a deliberately incorrect CRM treatment. A recurring-discount policy must already be reflected in the recurring charge input. Month-end snapshots show net changes and can miss starts and cancellations occurring entirely between month ends.

The next data requests are **CRM override history, credit records, and the saved report's calculation trace**. Those sources would help substantiate unresolved causes and distinguish the annual heuristic's known collisions. A prospective generalization assessment would freeze the rules, retain independent labels, and evaluate new cases whose causes leave observable evidence in the supplied inputs.
