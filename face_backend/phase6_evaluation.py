
import argparse
import csv
import json
from collections import defaultdict
from pathlib import Path

def to_bool(value):
    value = str(value).strip().lower()
    if value in ("1", "true", "yes", "match"):
        return True
    if value in ("0", "false", "no", "no_match"):
        return False
    raise ValueError(f"Invalid match value: {value}")

def percentage(numerator, denominator):
    return round(numerator / denominator * 100, 2) if denominator else None

def evaluate(rows):
    tp = tn = fp = fn = 0
    durations = []
    conditions = defaultdict(lambda: {"total": 0, "correct": 0})

    for row in rows:
        expected = to_bool(row["expected_match"])
        predicted = to_bool(row["predicted_match"])

        if expected and predicted:
            tp += 1
        elif not expected and not predicted:
            tn += 1
        elif not expected and predicted:
            fp += 1
        else:
            fn += 1

        condition = (row.get("condition") or "").strip() or "not_recorded"
        conditions[condition]["total"] += 1
        conditions[condition]["correct"] += int(expected == predicted)

        duration = row.get("response_ms", "").strip()
        if duration:
            ms = float(duration)
            if ms < 0:
                raise ValueError("response_ms cannot be negative")
            durations.append(ms)

    total = tp + tn + fp + fn

    return {
        "total_tests": total,
        "TP": tp,
        "TN": tn,
        "FP": fp,
        "FN": fn,
        "accuracy_percent": percentage(tp + tn, total),
        "FAR_percent": percentage(fp, fp + tn),
        "FRR_percent": percentage(fn, fn + tp),
        "precision_percent": percentage(tp, tp + fp),
        "recall_percent": percentage(tp, tp + fn),
        "average_response_ms": (
            round(sum(durations) / len(durations), 2)
            if durations else None
        ),
        "conditions": {
            name: {
                "tests": item["total"],
                "accuracy_percent": percentage(
                    item["correct"], item["total"]
                )
            }
            for name, item in conditions.items()
        }
    }

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--csv",
        default="face_backend/phase6_test_cases.csv"
    )
    parser.add_argument(
        "--output",
        default="face_backend/phase6_results.json"
    )
    parser.add_argument("--init", action="store_true")
    args = parser.parse_args()

    path = Path(args.csv)

    if args.init:
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open("x", encoding="utf-8-sig", newline="") as file:
            writer = csv.writer(file)
            writer.writerow([
                "test_id",
                "expected_match",
                "predicted_match",
                "response_ms",
                "condition"
            ])
        print("CSV template created:", path)
        return

    with path.open(encoding="utf-8-sig", newline="") as file:
        rows = list(csv.DictReader(file))

    if not rows:
        parser.error("No test cases found")

    result = evaluate(rows)

    output = Path(args.output)
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(
        json.dumps(result, indent=2, ensure_ascii=False),
        encoding="utf-8"
    )

    print(json.dumps(result, indent=2, ensure_ascii=False))
    print("Results saved:", output)

if __name__ == "__main__":
    main()
