
import csv
from pathlib import Path

import firebase_admin
from firebase_admin import firestore
from google.cloud.firestore_v1.base_query import FieldFilter

if not firebase_admin._apps:
    firebase_admin.initialize_app()

db = firestore.client()

output = Path("face_backend/phase6_firestore_cases.csv")

query = db.collection("verification_logs").where(
    filter=FieldFilter("isTestData", "==", True)
)

rows = []

for document in query.stream():
    data = document.to_dict() or {}

    if data.get("verificationType") != "child_verification":
        continue

    if data.get("result") not in ("match", "no_match"):
        continue

    
    if data.get("score") is None:
        continue

    rows.append({
        "test_id": document.id,
        "expected_match": "",
        "predicted_match": (
            1 if data["result"] == "match" else 0
        ),
        "response_ms": data.get("durationMs") or "",
        "condition": "",
    })

rows.sort(key=lambda row: row["test_id"])

output.parent.mkdir(parents=True, exist_ok=True)

with output.open(
    "w", newline="", encoding="utf-8-sig"
) as file:
    writer = csv.DictWriter(
        file,
        fieldnames=[
            "test_id",
            "expected_match",
            "predicted_match",
            "response_ms",
            "condition",
        ],
    )
    writer.writeheader()
    writer.writerows(rows)

print(f"Imported {len(rows)} verification records")
print(f"Saved to: {output}")
print("Fill expected_match and condition before evaluation.")
