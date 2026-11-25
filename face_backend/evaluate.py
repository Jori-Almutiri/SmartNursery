
import argparse
import json
import math
from datetime import datetime, timezone
from pathlib import Path

import pandas as pd


SECURITY_EVENTS = {
    "face_verification_rejected",
    "face_verification_error",
    "guardian_identification_rejected",
    "demo_handover_rejected",
}


def ratio(numerator, denominator):
    return round(numerator / denominator, 4) if denominator else None


# ==========================================================
# Phase 6 - CSV evaluation
# ==========================================================

def evaluate(path):
    df = pd.read_csv(path)

    required = {"expected_match", "predicted_match"}

    if not required.issubset(df.columns):
        raise ValueError(
            "CSV must contain expected_match and predicted_match"
        )

    if df.empty:
        raise ValueError("No test results found")

    for column in required:
        df[column] = pd.to_numeric(df[column], errors="raise")

        if not df[column].isin([0, 1]).all():
            raise ValueError(
                f"{column} must contain only 0 or 1"
            )

    actual = df["expected_match"]
    predicted = df["predicted_match"]

    tp = int(((actual == 1) & (predicted == 1)).sum())
    tn = int(((actual == 0) & (predicted == 0)).sum())
    fp = int(((actual == 0) & (predicted == 1)).sum())
    fn = int(((actual == 1) & (predicted == 0)).sum())

    results = {
        "data_scope": "supplied_labeled_csv",
        "samples": len(df),
        "TP": tp,
        "TN": tn,
        "FP": fp,
        "FN": fn,
        "accuracy": ratio(tp + tn, len(df)),
        "precision": ratio(tp, tp + fp),
        "recall": ratio(tp, tp + fn),
        "FAR": ratio(fp, fp + tn),
        "FRR": ratio(fn, fn + tp),
    }

    if "duration_ms" in df.columns:
        durations = pd.to_numeric(
            df["duration_ms"],
            errors="coerce",
        )

        durations = durations[
            durations.notna()
            & (durations >= 0)
            & durations.map(math.isfinite)
        ]

        results["average_response_ms"] = (
            round(float(durations.mean()), 2)
            if not durations.empty
            else None
        )

    print("\nPHASE 6 - CSV EVALUATION")
    print("CSV provenance has not been verified.")

    print(json.dumps(
        results,
        ensure_ascii=False,
        indent=2,
    ))

    return results


# ==========================================================
# Phase 7 - Firestore analytics using Pandas
# ==========================================================

def load_collection(db, name):
    records = []

    documents = (
        db.collection(name)
        .where("isTestData", "==", True)
        .stream()
    )

    for document in documents:
        record = document.to_dict() or {}
        record["document_id"] = document.id
        records.append(record)

    return pd.DataFrame(records)


def analyze_firestore():
    import firebase_admin
    from firebase_admin import credentials, firestore

    service_account = (
        Path(__file__).resolve().parent
        / "firebase-service-account.json"
    )

    if not service_account.is_file():
        raise FileNotFoundError(
            f"Firebase credentials not found: {service_account}"
        )

    if not firebase_admin._apps:
        firebase_admin.initialize_app(
            credentials.Certificate(str(service_account))
        )

    db = firestore.client()

    verification = load_collection(
        db, "verification_logs"
    )

    handovers = load_collection(
        db, "handover_logs"
    )

    audit = load_collection(
        db, "audit_logs"
    )

    security_alerts = (
        int(audit["eventType"].isin(SECURITY_EVENTS).sum())
        if "eventType" in audit.columns
        else 0
    )

    results = {
        "data_scope": "academic_test_data_only",
        "verification_attempts": len(verification),
        "successful_matches": 0,
        "failed_matches": 0,
        "simulated_handovers": 0,
        "audit_events": len(audit),
        "security_events": security_alerts,
        "average_response_ms": None,
        "peak_verification_hour_utc": None,
        "repeated_failed_staff_attempts": {},
        "audit_events_by_type": {},
    }

    if not verification.empty:
        if "result" in verification.columns:
            result_column = verification["result"].astype(str)

            results["successful_matches"] = int(
                (result_column == "match").sum()
            )

            results["failed_matches"] = int(
                (result_column == "no_match").sum()
            )

        if "durationMs" in verification.columns:
            durations = pd.to_numeric(
                verification["durationMs"],
                errors="coerce",
            )

            durations = durations[
                durations.notna()
                & (durations >= 0)
                & durations.map(math.isfinite)
            ]

            if not durations.empty:
                results["average_response_ms"] = round(
                    float(durations.mean()),
                    2,
                )

        timestamp_column = next(
            (
                column
                for column in [
                    "createdAt",
                    "timestamp",
                    "verifiedAt",
                ]
                if column in verification.columns
            ),
            None,
        )

        if timestamp_column:
            timestamps = pd.to_datetime(
                verification[timestamp_column],
                errors="coerce",
                utc=True,
            ).dropna()

            if not timestamps.empty:
                hourly = timestamps.dt.hour.value_counts()

                results["peak_verification_hour_utc"] = int(
                    hourly.idxmax()
                )

        staff_column = next(
            (
                column
                for column in ["verifiedBy", "staffId"]
                if column in verification.columns
            ),
            None,
        )

        if staff_column and "result" in verification.columns:
            failed = verification[
                verification["result"] == "no_match"
            ]

            repeated = (
                failed[staff_column]
                .dropna()
                .astype(str)
                .value_counts()
            )

            results["repeated_failed_staff_attempts"] = {
                staff_id: int(count)
                for staff_id, count in repeated.items()
                if count >= 2
            }

    if (
        not handovers.empty
        and "result" in handovers.columns
    ):
        results["simulated_handovers"] = int(
            (
                handovers["result"].astype(str)
                == "simulated"
            ).sum()
        )

    if not audit.empty and "eventType" in audit.columns:
        counts = (
            audit["eventType"]
            .dropna()
            .astype(str)
            .value_counts()
        )

        results["audit_events_by_type"] = {
            event: int(count)
            for event, count in counts.items()
        }

    results["generated_at_utc"] = (
        datetime.now(timezone.utc).isoformat()
    )

    results["note"] = (
        "Academic test data only. "
        "Match rate is not biometric accuracy. "
        "FAR and FRR require labeled test cases. "
        "Security events exclude successful handovers."
    )

    print("\nPHASE 7 - FIRESTORE PANDAS ANALYTICS")

    print(json.dumps(
        results,
        ensure_ascii=False,
        indent=2,
    ))

    return results


if __name__ == "__main__":
    parser = argparse.ArgumentParser()

    parser.add_argument(
        "csv_file",
        nargs="?",
        help="CSV evaluation dataset",
    )

    parser.add_argument(
        "--firestore",
        action="store_true",
        help="Analyze academic Firestore records",
    )

    args = parser.parse_args()

    if args.firestore:
        analyze_firestore()

    elif args.csv_file:
        evaluate(args.csv_file)

    else:
        parser.error(
            "Provide csv_file or use --firestore"
        )
