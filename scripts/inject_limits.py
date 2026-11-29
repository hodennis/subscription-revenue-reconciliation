import argparse
import csv
from collections import defaultdict
from datetime import date
from pathlib import Path
from random import Random


CREDIT_ISSUE = "ONE_TIME_CREDIT_NETTED_INTO_MRR"
OVERRIDE_ISSUE = "CRM_MANUAL_OVERRIDE"
CREDIT_COUNT = 12
COLLISION_COUNT = 5


def read_csv(path):
    with path.open(newline="", encoding="utf-8") as source:
        reader = csv.DictReader(source)
        return reader.fieldnames, list(reader)


def write_csv(path, fields, rows):
    with path.open("w", newline="", encoding="utf-8") as target:
        writer = csv.DictWriter(target, fieldnames=fields, lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def active_states(billing_rows, customer, month_end, cutoff):
    winners = {}
    for row in billing_rows[customer]:
        effective = date.fromisoformat(row["effective_date"])
        if effective > month_end or date.fromisoformat(row["ingested_on"]) > cutoff:
            continue
        order = (effective, int(row["event_seq"]))
        subscription = row["subscription_id"]
        if subscription not in winners or order > winners[subscription][0]:
            winners[subscription] = (order, row)
    return [row for _, row in winners.values() if row["status"] == "ACTIVE"]


def inject(directory, seed):
    crm_path = directory / "crm_export.csv"
    truth_path = directory / "ground_truth.csv"
    crm_fields, crm = read_csv(crm_path)
    truth_fields, truth = read_csv(truth_path)
    _, controls = read_csv(directory / "control_cases.csv")
    excluded = {row["customer_id"] for row in truth + controls}

    billing = defaultdict(list)
    with (directory / "billing_export.csv").open(newline="", encoding="utf-8") as source:
        for row in csv.DictReader(source):
            billing[row["billing_customer_id"]].append(row)

    eligible = []
    for index, row in enumerate(crm):
        if row["customer_id"] in excluded:
            continue
        active = active_states(
            billing, row["billing_customer_id"], date.fromisoformat(row["report_month_end"]),
            date.fromisoformat(row["report_cutoff"]),
        )
        if len(active) != 1:
            continue
        term = int(active[0]["term_months"])
        charge = int(active[0]["recurring_amount_usd"])
        monthly = int(row["reported_mrr_usd"])
        if monthly >= 5 and charge == monthly * term:
            eligible.append((index, term, charge, monthly))

    rng = Random(f"{seed}:limits-and-confounders")
    annual = [item for item in eligible if item[1] == 12]
    if len(annual) < COLLISION_COUNT or len(eligible) - COLLISION_COUNT < CREDIT_COUNT:
        raise ValueError("Too few eligible accounts for the limits scenario.")
    collisions = rng.sample(annual, COLLISION_COUNT)
    collision_indexes = {index for index, _, _, _ in collisions}
    credits = rng.sample(
        [item for item in eligible if item[0] not in collision_indexes], CREDIT_COUNT
    )

    def change_crm(index, issue, published, monthly):
        row = crm[index]
        row["reported_mrr_usd"] = published
        truth.append({
            "customer_id": row["customer_id"], "issue": issue, "event_id": "",
            "signed_mrr_impact": monthly - published,
        })

    for index, _, charge, monthly in collisions:
        change_crm(index, OVERRIDE_ISSUE, charge, monthly)
    for index, _, _, monthly in credits:
        credit = rng.randint(5, min(60, monthly))
        change_crm(index, CREDIT_ISSUE, monthly - credit, monthly)

    write_csv(crm_path, crm_fields, crm)
    write_csv(truth_path, truth_fields, truth)
    print(f"Limits cases: {CREDIT_COUNT} one-time credits, {COLLISION_COUNT} annual-sized overrides.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Add limits and confounders to freshly generated inputs.")
    parser.add_argument("--input", type=Path, required=True)
    parser.add_argument("--seed", type=int, required=True)
    args = parser.parse_args()
    inject(args.input, args.seed)
