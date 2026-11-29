import csv
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from scripts.generate_scale import generate
from scripts.score_audit import write_score


def read_rows(path):
    with path.open(newline="", encoding="utf-8") as source:
        return list(csv.DictReader(source))


class ScoreTest(unittest.TestCase):
    def test_before_after_dollars_signed_amounts_and_false_positive(self):
        header = "customer_id,issue,event_id,signed_mrr_impact\n"
        with TemporaryDirectory() as directory:
            root = Path(directory)
            truth, v1, v2, output = (
                root / name for name in ("truth.csv", "v1.csv", "v2.csv", "score.csv")
            )
            truth.write_text(header +
                             "a,DUPLICATE_BILLING_ROW,e1,-10\n"
                             "b,ANNUAL_TERM_MISNORMALIZED,e2,-90\n"
                             "c,CRM_MANUAL_OVERRIDE,,5\n")
            v1.write_text(header + "a,DUPLICATE_BILLING_ROW,e1,-10\n")
            v2.write_text(header +
                                "a,DUPLICATE_BILLING_ROW,e1,-10\n"
                                "b,ANNUAL_TERM_MISNORMALIZED,e2,-90\n"
                                "c,CRM_MANUAL_OVERRIDE,,4\n")
            write_score(truth, {"v1": v1, "v2": v2}, output)
            rows = {(r["rules"], r["issue"]): r for r in read_rows(output)}
            self.assertEqual(rows[("v1", "ALL")]["matched_abs_usd"], "10")
            self.assertEqual(rows[("v1", "ALL")]["fp"], "0")
            self.assertEqual(rows[("v2", "ALL")]["labeled_abs_usd"], "105")
            self.assertEqual(rows[("v2", "ALL")]["matched_abs_usd"], "100")
            self.assertEqual(rows[("v2", "ALL")]["dollar_weighted_recall"], "0.952381")
            self.assertEqual(rows[("v2", "ALL")]["fp"], "1")
            self.assertEqual(rows[("v2", "ALL")]["fn"], "1")
            self.assertEqual(rows[("v1", "ANNUAL_TERM_MISNORMALIZED")]["precision"], "")


class GeneratorTest(unittest.TestCase):
    def test_controls_and_repeatable_bytes(self):
        with TemporaryDirectory() as directory:
            first, second, collision = (Path(directory) / name for name in ("first", "second", "stress"))
            generate(200, 9, first)
            generate(200, 9, second)
            for file in first.iterdir():
                self.assertEqual(file.read_bytes(), (second / file.name).read_bytes())

            controls = read_rows(first / "control_cases.csv")
            labels = read_rows(first / "ground_truth.csv")
            self.assertEqual(len(controls), 5)
            self.assertEqual(len(read_rows(first / "crm_export.csv")), 200)
            self.assertTrue({r["customer_id"] for r in controls}.isdisjoint(
                r["customer_id"] for r in labels
            ))
            generate(200, 9, collision, annual_override_collision=True)
            stress = read_rows(collision / "control_cases.csv")[-1]
            self.assertEqual(stress["case"], "ANNUAL_SIZE_CRM_OVERRIDE")
            self.assertEqual(stress["published_mrr_usd"], "1200")
            self.assertIn(
                {"customer_id": stress["customer_id"], "issue": "CRM_MANUAL_OVERRIDE",
                 "event_id": "", "signed_mrr_impact": "-1100"},
                read_rows(collision / "ground_truth.csv"),
            )
