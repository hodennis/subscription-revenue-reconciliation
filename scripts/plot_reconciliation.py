import argparse
import csv
from datetime import date
from decimal import Decimal
from pathlib import Path

import matplotlib
matplotlib.use("Agg")

import matplotlib.pyplot as plt
from matplotlib.ticker import FuncFormatter, PercentFormatter

NAVY = "#173A63"
POSITIVE = "#007A67"
NEGATIVE = "#AC4128"


def read_csv(path):
    with path.open(newline="", encoding="utf-8") as source:
        return list(csv.DictReader(source))


def waterfall(bridge, output):
    steps = [
        ("Opening", "opening_mrr"),
        ("New", "new_mrr"),
        ("Expansion", "expansion_mrr"),
        ("Contraction", "contraction_mrr"),
        ("Churn", "churn_mrr"),
        ("Reactivation", "reactivation_mrr"),
        ("Closing", "closing_mrr"),
    ]
    values = [Decimal(bridge[column]) for _, column in steps]
    if sum(values[:-1]) != values[-1]:
        raise ValueError("Waterfall steps do not add up to closing MRR")

    figure, axes = plt.subplots(figsize=(10, 4.7), layout="constrained")
    running = values[0]
    for index, ((label, _), value) in enumerate(zip(steps, values)):
        endpoint = index in (0, len(values) - 1)
        before, after = (Decimal(0), value) if endpoint else (running, running + value)
        color = NAVY if endpoint else POSITIVE if value >= 0 else NEGATIVE
        bar_bottom = float(min(before, after))
        axes.bar(index, float(abs(after - before)), bottom=bar_bottom, color=color, width=0.64)
        if value == 0:
            axes.hlines(float(after), index - 0.32, index + 0.32, color="#6B7280", linewidth=2)
        signed = "" if endpoint or not value else "+" if value > 0 else "−"
        axes.annotate(f"{signed}${abs(value):,.0f}", (index, float(max(before, after))),
                      xytext=(0, 7), textcoords="offset points", ha="center",
                      va="bottom", color=color, fontsize=9)
        if index < len(values) - 1:
            running = after
            axes.hlines(float(running), index + 0.32, index + 0.68,
                        color="#9AA5B1", linewidth=1)
    month = date.fromisoformat(bridge["month_end"])
    axes.set_title(f"{month:%B %Y} MRR waterfall · synthetic data", loc="left", weight="bold")
    axes.set_xticks(range(len(steps)), [label for label, _ in steps])
    axes.set_ylim(bottom=0, top=max(axes.get_ylim()[1] * 1.10, 1))
    axes.yaxis.set_major_formatter(FuncFormatter(lambda amount, _: f"${amount:,.0f}"))
    axes.grid(axis="y", alpha=0.20)
    axes.set_axisbelow(True)
    figure.savefig(output, dpi=160, facecolor="white")
    plt.close(figure)


def reconciliation_waterfall(summary, issues, output):
    zero = Decimal(0)
    published = Decimal(summary["published_mrr"])
    clean = Decimal(summary["clean_original_mrr"])
    corrected = Decimal(summary["corrected_mrr"])
    original = [
        ("Duplicate\nbilling rows", issues.get("DUPLICATE_BILLING_ROW", zero)),
        ("Annual term\nnormalization", issues.get("ANNUAL_TERM_MISNORMALIZED", zero)),
        ("Unexplained\nat original close", Decimal(summary["original_unexplained_net"])),
    ]
    later = [
        ("Late\ncancellations", issues.get("LATE_CANCELLATION", zero)),
        ("Backdated\ndowngrades", issues.get("BACKDATED_DOWNGRADE", zero)),
    ]
    for label, value in [
        ("Other late\nchanges", issues.get("LATE_STATE_CHANGE", zero)),
        ("Unexplained at\nrestatement", Decimal(summary["restatement_unexplained_net"])),
    ]:
        if value:
            later.append((label, value))
    if published + sum(value for _, value in original) != clean:
        raise ValueError("Original-close waterfall does not reconcile")
    if clean + sum(value for _, value in later) != corrected:
        raise ValueError("Restatement waterfall does not reconcile")

    steps = [("Published\nCRM", published, True)]
    steps.extend((label, value, False) for label, value in original)
    steps.append(("Clean original\nbilling", clean, True))
    steps.extend((label, value, False) for label, value in later)
    steps.append(("Corrected\nbilling", corrected, True))
    figure, (axes, details) = plt.subplots(
        2, figsize=(12, 7.9), height_ratios=[2.2, 1.5], layout="constrained"
    )
    running = zero
    for index, (_, value, total) in enumerate(steps):
        before, after = (zero, value) if total else (running, running + value)
        color = NAVY if total else POSITIVE if value >= 0 else NEGATIVE
        if value:
            axes.bar(index, float(abs(after - before)), bottom=float(min(before, after)),
                     color=color, width=0.64)
        else:
            axes.hlines(float(after), index - 0.32, index + 0.32, color="#6B7280")
        signed = "" if total or not value else "+" if value > 0 else "−"
        axes.annotate(f"{signed}$" + f"{abs(value):,.0f}",
                      (index, float(max(before, after))), xytext=(0, 7),
                      textcoords="offset points", ha="center", color=color, fontsize=9)
        if index < len(steps) - 1:
            axes.hlines(float(after), index + 0.32, index + 0.68,
                        color="#9AA5B1", linewidth=1)
        running = after

    month = date.fromisoformat(summary["report_month_end"])
    axes.set_title(f"Why {month:%B %Y} CRM MRR changed · synthetic data", loc="left", weight="bold")
    axes.set_xticks(range(len(steps)), [label for label, _, _ in steps])
    axes.set_ylim(bottom=0, top=max(axes.get_ylim()[1] * 1.08, 1))
    axes.yaxis.set_major_formatter(FuncFormatter(lambda amount, _: "$" + f"{amount:,.0f}"))
    axes.grid(axis="y", alpha=0.20)
    axes.set_axisbelow(True)

    adjustments = original + later
    values = [float(value) for _, value in adjustments]
    details.barh(range(len(values)), values,
                 color=[NEGATIVE if value < 0 else POSITIVE for value in values])
    for index, (_, value) in enumerate(adjustments):
        sign = "−" if value < 0 else "+" if value > 0 else ""
        details.annotate(f"{sign}$" + f"{abs(value):,.0f}", (float(value), index),
                         xytext=(-4 if value < 0 else 4, 0), textcoords="offset points",
                         va="center", ha="right" if value < 0 else "left", fontsize=9)
    details.set_yticks(range(len(values)), [label.replace("\n", " ") for label, _ in adjustments])
    details.invert_yaxis()
    details.set_title("Signed adjustments on a separate dollar scale", loc="left")
    details.axvline(0, color="#6B7280", linewidth=1)
    details.xaxis.set_major_formatter(FuncFormatter(lambda amount, _: ("−" if amount < 0 else "")
                                                    + "$" + f"{abs(amount):,.0f}"))
    details.margins(x=0.21)
    figure.supxlabel(
        f"Original cutoff {summary['report_cutoff']} · restatement cutoff {summary['corrected_cutoff']}",
        fontsize=9,
    )
    figure.savefig(output, dpi=160, facecolor="white")
    plt.close(figure)


def retention_trend(rows, output):
    ordered = sorted(rows, key=lambda row: row["month_end"])
    labels = [date.fromisoformat(row["month_end"]).strftime("%b %Y") for row in ordered]
    figure, axes = plt.subplots(figsize=(8, 4.5), layout="constrained")
    for field, label, color, marker, style in [
        ("nrr", "Net revenue retention", NAVY, "o", "-"),
        ("grr", "Gross revenue retention", POSITIVE, "s", "--"),
        ("logo_retention", "Logo retention", NEGATIVE, "^", ":"),
    ]:
        ratios = [float(row[field]) if row[field] else float("nan") for row in ordered]
        axes.plot(labels, ratios, color=color, marker=marker, linestyle=style, label=label)
    fields = ("nrr", "grr", "logo_retention")
    maximum = max([1.0] + [float(row[field]) for row in ordered
                           for field in fields if row[field]])
    axes.set_ylim(0, maximum * 1.05)
    axes.axhline(1, color="#6B7280", linewidth=0.8)
    axes.yaxis.set_major_formatter(PercentFormatter(xmax=1, decimals=0))
    axes.set_title("Monthly retention of the opening cohort · synthetic data",
                   loc="left", weight="bold")
    axes.set_ylabel("Percent of opening cohort")
    axes.grid(axis="y", alpha=0.20)
    axes.legend(frameon=False, loc="upper center", bbox_to_anchor=(0.5, -0.12), ncol=2)
    figure.savefig(output, dpi=160, facecolor="white")
    plt.close(figure)


def main():
    parser = argparse.ArgumentParser(description="Plot the published audit exhibits.")
    parser.add_argument("--month", default="2025-02-28")
    parser.add_argument("--input", type=Path, default=Path("results/scale"))
    parser.add_argument("--output", type=Path, default=Path("docs/figures"))
    args = parser.parse_args()
    bridge = next((row for row in read_csv(args.input / "mrr_bridge.csv")
                   if row["month_end"] == args.month), None)
    if bridge is None:
        parser.error(f"No bridge row found for {args.month}")
    args.output.mkdir(parents=True, exist_ok=True)
    summary = [row for row in read_csv(args.input / "audit_summary.csv")
               if row["report_month_end"] == args.month]
    if len(summary) != 1:
        parser.error(f"Expected one reconciliation summary for {args.month}")
    issues = {row["issue"]: Decimal(row["net_impact"])
              for row in read_csv(args.input / "audit_issues.csv")}
    reconciliation_waterfall(summary[0], issues, args.output / "reconciliation-waterfall.png")
    waterfall(bridge, args.output / "mrr-waterfall.png")
    retention_trend(read_csv(args.input / "retention_metrics.csv"),
                    args.output / "retention-trend.png")


if __name__ == "__main__":
    main()
