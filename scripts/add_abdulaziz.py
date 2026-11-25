import firebase_admin
from firebase_admin import credentials, firestore

firebase_admin.initialize_app(
    credentials.Certificate("face_backend/firebase-service-account.json")
)
db = firestore.client()

wareef = db.collection("children").document("m2ulC4SURM0aIjR4srfq").get()
if not wareef.exists:
    raise SystemExit("لم يتم العثور على وريف")

data = wareef.to_dict()
parent_id = data.get("parentId")
if not parent_id:
    raise SystemExit("معرف الأب غير موجود")

siblings = db.collection("children").where(
    "parentId", "==", parent_id
).stream()

if any(
    "عبدالعزيز" in str(c.to_dict().get("fullName", ""))
    or "عبدالعزيز" in str(c.to_dict().get("name", ""))
    for c in siblings
):
    print("عبدالعزيز موجود مسبقًا، لم تتم إضافته مرة ثانية")
else:
    db.collection("children").add({
        "fullName": "عبدالعزيز فريد المطيري",
        "name": "عبدالعزيز فريد المطيري",
        "parentId": parent_id,
        "parentUserId": data.get("parentUserId"),
        "gender": "male",
        "status": "active",
        "isTestData": True,
        "medicalNotes": "",
        "emergencyContactName": data.get("emergencyContactName", ""),
        "emergencyContactPhone": data.get("emergencyContactPhone", ""),
        "createdAt": firestore.SERVER_TIMESTAMP
    })
    print("SUCCESS: Abdulaziz added")
