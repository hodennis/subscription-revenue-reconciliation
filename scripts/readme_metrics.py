import argparse
import csv
from decimal import Decimal
from pathlib import Path

START = "<!-- BEGIN AUDIT RESULTS -->"
END = "<!-- END AUDIT RESULTS -->"


def rows(path):
    with path.open(newline="", encoding="utf-8") as source:
        return list(csv.DictReader(source))


def money(amount):
    value = Decimal(amount)
    sign = "−" if value < 0 else ""
    decimals = 0 if value == value.to_integral_value() else 2
    return f"{sign}$" + f"{abs(value):,.{decimals}f}"


def percent(value):
    return f"{Decimal(value):.2%}" if value else "—"


def render(results, limits_path):
    summary, = rows(results / "audit_summary.csv")
    scores = {row["rules"]: row for row in rows(results / "audit_score.csv") if row["issue"] == "ALL"}
    limits = {row["rules"]: row for row in rows(limits_path) if row["issue"] == "ALL"}
    lines = [
        "**Limits and confounders**",
        "",
        "v1 checks duplicate billing deliveries and late subscription changes. v2 adds annual normalization candidates.",
        "",
        "These constructed cases expose missing cause evidence and known amount collisions. "
        "The annual-sized overrides dominate the added dollar exposure and deliberately match the v2 amount rule. "
        "Generalization remains unmeasured.",
        "",
        "| Walkthrough rules | Exact cases | False positives | Precision | Case recall | Dollar-weighted recall |",
        "| --- | ---: | ---: | ---: | ---: | ---: |",
    ]
    for version in ("v1", "v2"):
        row = limits[version]
        total_cases = int(row["tp"]) + int(row["fn"])
        lines.append(
            f"| {version} | {int(row['tp']):,} / {total_cases:,} | {int(row['fp']):,} | "
            f"{percent(row['precision'])} | {percent(row['recall'])} | {percent(row['dollar_weighted_recall'])} |"
        )
    lines.extend([
        "",
        "**Published reconciliation**",
        "",
        "| Reported close | Value |",
        "| --- | ---: |",
        f"| Customers | {int(summary['customers']):,} |",
        f"| Published CRM MRR | {money(summary['published_mrr'])} |",
        f"| Clean original billing MRR ({summary['report_cutoff']}) | {money(summary['clean_original_mrr'])} |",
        f"| Corrected billing MRR ({summary['corrected_cutoff']}) | {money(summary['corrected_mrr'])} |",
        f"| Unexplained original close, net | {money(summary['original_unexplained_net'])} |",
        f"| Unexplained original close, gross | {money(summary['original_unexplained_gross'])} |",
        f"| Accounts with unexplained original-close differences | {int(summary['original_unexplained_accounts']):,} |",
        "",
        "| Audit rules | Exact cases | Precision | Case recall | Matched dollars | Dollar-weighted recall |",
        "| --- | ---: | ---: | ---: | ---: | ---: |",
    ])
    for version in ("v1", "v2"):
        row = scores[version]
        total_cases = int(row["tp"]) + int(row["fn"])
        lines.append(
            f"| {version} | {int(row['tp']):,} / {total_cases:,} | {percent(row['precision'])} | "
            f"{percent(row['recall'])} | {money(row['matched_abs_usd'])} / {money(row['labeled_abs_usd'])} | "
            f"{percent(row['dollar_weighted_recall'])} |"
        )
    return "\n" + "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description="Generate or verify the README limits and published audit figures.")
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--write", action="store_true")
    mode.add_argument("--check", action="store_true")
    parser.add_argument("--readme", type=Path, default=Path("README.md"))
    parser.add_argument("--results", type=Path, default=Path("results/scale"))
    parser.add_argument("--limits-score", type=Path, default=Path("results/challenge/audit_score.csv"))
    args = parser.parse_args()
    if not args.limits_score.is_file():
        parser.error("Create results/challenge/audit_score.csv with Section 10H before updating the README.")
    text = args.readme.read_text(encoding="utf-8")
    if text.count(START) != 1 or text.count(END) != 1:
        parser.error("README must contain one BEGIN/END AUDIT RESULTS block")
    before, _, rest = text.partition(START)
    current, end, after = rest.partition(END)
    if not end:
        parser.error("README audit results markers are out of order")
    expected = render(args.results, args.limits_score)
    if args.write:
        args.readme.write_text(before + START + expected + END + after, encoding="utf-8")
    elif current != expected:
        parser.error("README figures differ from the published or limits CSVs. Inspect them and run --write.")


if __name__ == "__main__":
    main()
