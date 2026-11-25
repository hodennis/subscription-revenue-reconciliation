import argparse
import csv
from dataclasses import astuple, dataclass
from datetime import date
from pathlib import Path
from random import Random

REPORT_MONTH = date(2025, 2, 28)
ORIGINAL_CUTOFF = date(2025, 3, 2)


@dataclass(frozen=True)
class Event:
    event_id: str
    subscription_id: str
    billing_customer_id: str
    effective_date: date
    event_seq: int
    ingested_on: date
    status: str
    recurring_amount_usd: int
    term_months: int


def write_control_cases(first_index, billing, crm, truth, controls, row_number, annual_override_collision):
    # Each tuple is (subscription suffix, effective date, ingestion date, term charge, term months).
    checks = [
        ("LEGITIMATE_NEAR_DUPLICATE", 100, [
            ("", date(2025, 2, 12), date(2025, 2, 12), 100, 1),
            ("", date(2025, 2, 12), date(2025, 2, 12), 100, 1),
        ]),
        ("EFFECTIVE_AFTER_MONTH_END", 100, [
            ("", date(2025, 1, 1), date(2025, 1, 1), 100, 1),
            ("", date(2025, 3, 1), ORIGINAL_CUTOFF, 210, 1),
        ]),
        ("ON_BOTH_CUTOFF_BOUNDARIES", 210, [
            ("", date(2025, 1, 1), date(2025, 1, 1), 100, 1),
            ("", REPORT_MONTH, ORIGINAL_CUTOFF, 210, 1),
        ]),
        ("LEGITIMATE_ANNUAL_PLUS_ADDON", 1200, [
            ("", date(2025, 1, 1), date(2025, 1, 1), 1200, 12),
            ("-addon", date(2025, 1, 1), date(2025, 1, 1), 1100, 1),
        ]),
        ("NORMALIZED_ANNUAL", 100, [
            ("", date(2025, 1, 1), date(2025, 1, 1), 1200, 12),
        ]),
    ]
    for index, (case, expected, rows) in enumerate(checks, first_index):
        customer = f"C{index:06d}"
        billing_id = f"bill-{customer}"
        for seq, (suffix, effective, ingested, charge, term) in enumerate(rows, 1):
            row_number += 1
            event = Event(f"{customer}-e{seq}", f"sub-{customer}{suffix}", billing_id,
                          effective, seq, ingested, "ACTIVE", charge, term)
            billing.writerow((f"row-{row_number:07d}", *astuple(event)))

        published = expected
        if annual_override_collision and case == "NORMALIZED_ANNUAL":
            published = 1200
            case = "ANNUAL_SIZE_CRM_OVERRIDE"
            truth.writerow((customer, "CRM_MANUAL_OVERRIDE", "", expected - published))

        crm.writerow((customer, billing_id, REPORT_MONTH, ORIGINAL_CUTOFF, published))
        controls.writerow((customer, case, expected, published))
    return row_number


def generate(customer_count, seed, output, annual_override_collision=False):
    rng = Random(seed)
    annual_bug_rng = Random(f"{seed}:annual-normalization")
    output.mkdir(parents=True, exist_ok=True)
    billing_path = output / "billing_export.csv"
    crm_path = output / "crm_export.csv"
    row_number = 0

    with billing_path.open("w", newline="", encoding="utf-8") as billing_file, \
         crm_path.open("w", newline="", encoding="utf-8") as crm_file, \
         (output / "ground_truth.csv").open("w", newline="", encoding="utf-8") as truth_file, \
         (output / "control_cases.csv").open("w", newline="", encoding="utf-8") as controls_file:
        billing = csv.writer(billing_file, lineterminator="\n")
        crm = csv.writer(crm_file, lineterminator="\n")
        truth = csv.writer(truth_file, lineterminator="\n")
        controls = csv.writer(controls_file, lineterminator="\n")
        controls.writerow(("customer_id", "case", "expected_clean_mrr_usd", "published_mrr_usd"))
        truth.writerow(("customer_id", "issue", "event_id", "signed_mrr_impact"))
        billing.writerow(("export_row_id", *Event.__dataclass_fields__))
        crm.writerow(("customer_id", "billing_customer_id", "report_month_end",
                      "report_cutoff", "reported_mrr_usd"))

        for index in range(1, customer_count - 4):
            customer = f"C{index:06d}"
            billing_id, subscription = f"bill-{customer}", f"sub-{customer}"
            start_year, start_month = rng.choices(
                [(2024, 12), (2025, 1), (2025, 2), (2025, 3)], [70, 12, 12, 6]
            )[0]
            monthly = rng.choice([35, 50, 75, 100, 125, 150, 200, 300, 500])
            term = rng.choice([1, 1, 1, 12])
            start = date(start_year, start_month, rng.randint(1, 20))
            events = []

            def add(effective, amount, *, ingested=None, canceled=False):
                seq = len(events) + 1
                events.append(Event(
                    f"{customer}-e{seq}", subscription, billing_id, effective, seq,
                    ingested or effective, "CANCELED" if canceled else "ACTIVE", amount * term, term
                ))

            add(start, monthly)
            if start.year == 2024:
                january = rng.random()
                if january < 0.07:
                    monthly = 0
                    add(date(2025, 1, 23), monthly, canceled=True)
                elif january < 0.21:
                    monthly += rng.randint(5, 40)
                    add(date(2025, 1, 23), monthly)

            if start <= date(2025, 1, 31) and monthly and rng.random() < 0.12:
                monthly += rng.choice([-15, -10, 10, 25])
                add(date(2025, 2, 15), monthly)

            # Pick a published winning state using a separate Python calculation.
            # This is the original report's simulated replay, before later knowledge.
            original = max(
                (event for event in events
                 if event.effective_date <= REPORT_MONTH and event.ingested_on <= ORIGINAL_CUTOFF),
                key=lambda event: (event.effective_date, event.event_seq),
                default=None,
            )
            duplicate = original if original and original.status == "ACTIVE" and rng.random() < 0.04 else None
            if original and original.status == "ACTIVE":
                before_change = monthly
                late = rng.random()
                if late < 0.04:
                    monthly = 0
                    add(REPORT_MONTH, monthly, ingested=date(2025, 3, rng.randint(4, 10)), canceled=True)
                    truth.writerow((customer, "LATE_CANCELLATION",
                                    events[-1].event_id, monthly - before_change))
                elif late < 0.09:
                    monthly = max(1, monthly - rng.randint(5, 20))
                    add(date(2025, 2, 24), monthly, ingested=date(2025, 3, rng.randint(4, 10)))
                    truth.writerow((customer, "BACKDATED_DOWNGRADE",
                                    events[-1].event_id, monthly - before_change))

            if start <= REPORT_MONTH:
                if not monthly and rng.random() < 0.38:
                    monthly = rng.choice([60, 90, 120, 150])
                    add(date(2025, 3, 18), monthly)
                elif monthly and rng.random() < 0.12:
                    monthly = max(1, monthly + rng.choice([-15, 20, 35]))
                    add(date(2025, 3, 18), monthly)

            deliveries = events + ([duplicate] if duplicate else [])
            rng.shuffle(deliveries)
            for event in deliveries:
                row_number += 1
                billing.writerow((f"row-{row_number:07d}", *astuple(event)))

            published = 0 if original is None else original.recurring_amount_usd // original.term_months
            if duplicate:
                truth.writerow((customer, "DUPLICATE_BILLING_ROW", duplicate.event_id, -published))
                published *= 2

            if rng.random() < 0.012:
                before_override = published
                published = max(0, published + rng.choice([-20, -10, 10, 25]))
                if published != before_override:
                    truth.writerow((customer, "CRM_MANUAL_OVERRIDE", "", before_override - published))

            if (original and original.status == "ACTIVE" and original.term_months == 12
                    and annual_bug_rng.random() < 0.03):
                normalized = original.recurring_amount_usd // original.term_months
                extra = original.recurring_amount_usd - normalized
                published += extra
                truth.writerow((customer, "ANNUAL_TERM_MISNORMALIZED", original.event_id, -extra))
            crm.writerow((customer, billing_id, REPORT_MONTH, ORIGINAL_CUTOFF, published))

        row_number = write_control_cases(customer_count - 4, billing, crm, truth,
                                         controls, row_number, annual_override_collision)

    print(f"Seed {seed}: wrote {customer_count:,} CRM rows and {row_number:,} billing deliveries to {output}.")


def main():
    parser = argparse.ArgumentParser(description="Generate a synthetic subscription audit.")
    parser.add_argument("--customers", type=int, default=5000)
    parser.add_argument("--seed", type=int, default=20261116)
    parser.add_argument("--output", type=Path, default=Path("data/generated"))
    parser.add_argument("--annual-override-collision", action="store_true",
                        help="simulate a CRM override exactly equal to an annual charge")
    args = parser.parse_args()
    if not 200 <= args.customers <= 10000:
        parser.error("--customers must be between 200 and 10000")
    generate(args.customers, args.seed, args.output, args.annual_override_collision)


if __name__ == "__main__":
    main()
