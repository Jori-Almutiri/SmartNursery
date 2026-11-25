import firebase_admin
from firebase_admin import credentials, firestore

firebase_admin.initialize_app(
    credentials.Certificate("face_backend/firebase-service-account.json")
)
db = firestore.client()

wareef = db.collection("children").document("m2ulC4SURM0aIjR4srfq").get()
parent_id = wareef.to_dict()["parentId"]

children = db.collection("children").where(
    "parentId", "==", parent_id
).stream()

matches = [
    c for c in children
    if "عبدالعزيز" in str(c.to_dict().get("fullName", ""))
]

if len(matches) == 1:
    matches[0].reference.update({
        "dateOfBirth": "2022-06-15",
        "age": 4,
        "medicalNotes": "لا توجد ملاحظات صحية",
        "emergencyContactName": "فريد المطيري"
    })
    print("SUCCESS: Abdulaziz updated")
else:
    print("لم يتم التحديث: عدد السجلات المطابقة =", len(matches))
