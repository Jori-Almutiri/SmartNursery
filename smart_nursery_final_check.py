"""Smart Nursery final SAFE checks. Read-only. Run from project root.
No writes, no camera, no app modifications. Does not claim end-to-end success.
"""
import ast, pathlib, sys, json, urllib.request, urllib.error
ROOT=pathlib.Path.cwd(); backend=ROOT/'face_backend'/'main.py'
if not backend.exists():
    print('ERROR: face_backend/main.py not found. Run from project root.');sys.exit(2)
source=backend.read_text(encoding='utf-8-sig')
try: ast.parse(source); print('PASS Python syntax')
except SyntaxError as e: print('FAIL Python syntax:',e);sys.exit(1)
checks={
'Face enrollment':'/enroll-face','Face verification':'/verify-face',
'Guardian identification':'/identify-guardian','Pickup creation':'/parent/request-pickup',
'Admin decision':'/admin/handover/{request_id}/decision',
'Admin ready':'/admin/handover/{request_id}/ready',
'Parent on way':'/parent/handover/{request_id}/on-way',
'Admin delivery':'/admin/handover/{request_id}/confirm-delivery',
'Parent receipt':'/parent/handover/{request_id}/confirm-receipt',
'Analytics summary':'/analytics/summary','Security details':'/analytics/security-details',
'Analytics report':'/analytics/report','Gemini assistant':'/analytics/ask',
'Academic simulation':'/academic/simulate-handover',
'Evaluation':'/evaluation/calculate'}
print('\nBACKEND ROUTES (presence only):')
for name,path in checks.items():print(('PASS' if repr(path) in source or '"'+path+'"' in source else 'CHECK'),name)
print('\nLIVE READ-ONLY CHECKS:')
base='http://127.0.0.1:8001'
def request(path):
    try:
        with urllib.request.urlopen(base+path,timeout=6) as r:return r.status,r.read(300).decode('utf-8','replace')
    except urllib.error.HTTPError as e:return e.code,e.read(300).decode('utf-8','replace')
    except Exception as e:return None,str(e)
for path in ['/health','/analytics/summary','/analytics/security-details','/analytics/report']:
    code,body=request(path)
    expected=200 if path=='/health' else 401
    print(('PASS' if code==expected else 'CHECK'),path,'HTTP',code,('(protected without token)' if code==401 else body[:120]))
print('\nFIRESTORE READ-ONLY CHECK (optional):')
try:
    import firebase_admin
    from firebase_admin import credentials,firestore
    key=ROOT/'face_backend'/'firebase-service-account.json'
    if not key.exists():raise RuntimeError('service account file not found')
    if not firebase_admin._apps:firebase_admin.initialize_app(credentials.Certificate(str(key)))
    db=firestore.client(); child=db.collection('children').document('m2ulC4SURM0aIjR4srfq').get()
    if child.exists:
        d=child.to_dict() or {}
        print('Child record: FOUND; pickupAuthorized:',repr(d.get('pickupAuthorized')))
        print('Academic handover authorization guard:', 'EXPECTED REJECT if pickupAuthorized is not True' if d.get('pickupAuthorized') is not True else 'AUTHORIZED; do not run handover simulation blindly')
    else:print('CHECK child record not found')
    query=db.collection('verification_logs').where('verificationType','==','parent_pickup').limit(100).stream()
    rows=[x.to_dict() or {} for x in query]
    print('Parent pickup verification records (first 100):',len(rows),'no_match:',sum(x.get('result')=='no_match' for x in rows))
except Exception as e:print('CHECK Firestore read:',type(e).__name__,str(e)[:140])
print('\nIMPORTANT: These are structural/read-only checks. UI, authenticated workflows, face matching, and Gemini still require separate real tests.')
