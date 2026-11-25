import csv
from collections import Counter, defaultdict
from decimal import Decimal
from pathlib import Path

def read_cases(path):
    with path.open(newline="", encoding="utf-8") as source:
        return Counter(
            (row["customer_id"], row["issue"], row["event_id"], Decimal(row["signed_mrr_impact"]))
            for row in csv.DictReader(source)
        )


def absolute_dollars(cases):
    return sum((abs(case[3]) * count for case, count in cases.items()), Decimal(0))


def ratio(numerator, denominator):
    if denominator:
        return (Decimal(numerator) / denominator).quantize(Decimal("0.000001"))
    return None


def score(truth, predicted):
    matched = truth & predicted
    true_positives = sum(matched.values())
    predictions = sum(predicted.values())
    cases = sum(truth.values())
    matched_dollars = absolute_dollars(matched)
    labeled_dollars = absolute_dollars(truth)
    return (
        true_positives, predictions - true_positives, cases - true_positives,
        ratio(true_positives, predictions), ratio(true_positives, cases),
        matched_dollars, labeled_dollars, ratio(matched_dollars, labeled_dollars),
    )


def group_by_issue(cases):
    grouped = defaultdict(Counter)
    for case, count in cases.items():
        grouped[case[1]][case] = count
    return grouped


def write_score(truth_path, evidence_by_version, output_path):
    truth = read_cases(truth_path)
    with output_path.open("w", newline="", encoding="utf-8") as output:
        writer = csv.writer(output, lineterminator="\n")
        writer.writerow(("rules", "issue", "tp", "fp", "fn", "precision", "recall",
                         "matched_abs_usd", "labeled_abs_usd", "dollar_weighted_recall"))
        expected = group_by_issue(truth)
        for name, evidence_path in evidence_by_version.items():
            predictions = read_cases(evidence_path)
            writer.writerow((name, "ALL", *score(truth, predictions)))
            observed = group_by_issue(predictions)
            for issue in sorted(expected.keys() | observed.keys()):
                writer.writerow((name, issue, *score(expected[issue], observed[issue])))


if __name__ == "__main__":
    scale = Path("results/scale")
    run_path = scale / "audit_run.txt"
    if not run_path.is_file():
        raise SystemExit("Run make scale successfully before scoring.")
    version = run_path.read_text(encoding="utf-8").strip()
    evidence = {"v1": scale / "discrepancy_records_v1.csv"}
    if version == "v2":
        evidence["v2"] = scale / "discrepancy_records.csv"
    truth = Path("data/generated/ground_truth.csv")
    write_score(truth, evidence, scale / "audit_score.csv")
