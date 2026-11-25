"""Add three clearly labeled demo failed attempts for the existing security monitor.
Run from the Smart Nursery project root using face_backend/.venv311.
No app source files are modified. This writes to Firestore only after --apply.
"""
import argparse
from datetime import datetime, timezone
import firebase_admin
from firebase_admin import credentials, firestore

p = argparse.ArgumentParser()
p.add_argument('--apply', action='store_true', help='Actually create demo records')
args = p.parse_args()

firebase_admin.initialize_app(credentials.Certificate('face_backend/firebase-service-account.json'))
db = firestore.client()
wareef = db.collection('children').document('m2ulC4SURM0aIjR4srfq').get()
if not wareef.exists:
    raise SystemExit('ERROR: Wareef record not found. No changes made.')
parent_id = (wareef.to_dict() or {}).get('parentId')
if not parent_id:
    raise SystemExit('ERROR: Parent link missing. No changes made.')

run_id = 'security-check-' + datetime.now(timezone.utc).strftime('%Y%m%d-%H%M%S')
print('Test: 3 non-matching parent pickup attempts in the last 30 minutes')
print('Parent ID:', parent_id)
print('Child ID:', wareef.id)
print('Run:', run_id)
if not args.apply:
    print('DRY RUN ONLY. Nothing was written. Re-run with --apply to create test records.')
    raise SystemExit(0)

batch = db.batch()
for i in range(1, 4):
    ref = db.collection('verification_logs').document()
    batch.set(ref, {
        'parentId': parent_id,
        'childId': wareef.id,
        'verificationType': 'parent_pickup',
        'result': 'no_match',
        'reason': 'DEMO: simulated non-match; no camera used',
        'isTestData': True,
        'testRunId': run_id,
        'durationMs': 300 + i * 50,
        'createdAt': firestore.SERVER_TIMESTAMP,
    })
batch.commit()
print('SUCCESS: Created 3 demo verification records.')
print('Open admin analytics > Security monitor (last 30 minutes).')
print('Expected: 3 additional unmatched attempts; one account flagged (if not already flagged).')
print('To remove this run, filter verification_logs by testRunId:', run_id)
