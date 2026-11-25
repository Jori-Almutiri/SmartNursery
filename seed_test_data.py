
import os
import random
import argparse

import firebase_admin
from firebase_admin import credentials, firestore

# بيانات تجريبية فقط، وليست بيانات أشخاص حقيقيين.
PROJECT_ID = "smart-nursery-c0758"

PARENTS_COUNT = 700
CHILDREN_COUNT = 500

FIRST_NAMES = [
    "أحمد", "محمد", "خالد", "عبدالله", "عمر",
    "سارة", "نورة", "ريم", "جود", "ليان",
    "فهد", "راشد", "تركي", "عبدالعزيز",
    "لمى", "تالا", "هيا", "شهد", "رغد",
]

FAMILY_NAMES = [
    "العتيبي", "المطيري", "القحطاني",
    "الحربي", "الشمري", "العنزي",
    "الدوسري", "الغامدي", "الشهري",
    "الزهراني",
]

random.seed(2026)


def connect_firebase():
    key_path = os.environ.get(
        "GOOGLE_APPLICATION_CREDENTIALS"
    )

    if not key_path or not os.path.isfile(key_path):
        raise RuntimeError(
            "لم يتم العثور على ملف صلاحيات Firebase. "
            "راجعي GOOGLE_APPLICATION_CREDENTIALS."
        )

    if not firebase_admin._apps:
        cred = credentials.Certificate(key_path)
        firebase_admin.initialize_app(
            cred,
            {"projectId": PROJECT_ID},
        )

    return firestore.client()


def create_name():
    return (
        random.choice(FIRST_NAMES)
        + " "
        + random.choice(FAMILY_NAMES)
    )


def build_parent(index):
    return {
        "name": create_name(),
        "fullName": create_name(),
        "phone": None,
        "email": None,
        "relationship": "guardian",
        "status": "active",
        "biometricConsent": False,
        "isTestData": True,
        "datasetTag": "smart_nursery_demo_v1",
        "createdAt": firestore.SERVER_TIMESTAMP,
    }


def build_child(index, parent_id):
    return {
        "name": create_name(),
        "fullName": create_name(),
        "age": random.randint(2, 6),
        "parentId": parent_id,
        "status": "active",
        "isTestData": True,
        "datasetTag": "smart_nursery_demo_v1",
        "createdAt": firestore.SERVER_TIMESTAMP,
    }


def main():
    parser = argparse.ArgumentParser()

    parser.add_argument(
        "--write",
        action="store_true",
        help="رفع البيانات إلى Firestore",
    )

    args = parser.parse_args()

    print("مشروع Firebase:", PROJECT_ID)
    print("عدد أولياء الأمور:", PARENTS_COUNT)
    print("عدد الأطفال:", CHILDREN_COUNT)

    if not args.write:
        print()
        print("وضع المعاينة فقط.")
        print("لم يتم رفع أو تعديل أي بيانات.")
        print(
            "لرفع البيانات شغلي الملف مع --write"
        )
        return

    confirm = input(
        "اكتبي YES لتأكيد رفع البيانات التجريبية: "
    )

    if confirm != "YES":
        print("تم إلغاء العملية.")
        return

    db = connect_firebase()

    # معرفات ثابتة تجعل إعادة التشغيل آمنة:
    # لن ننشئ نسخًا جديدة من نفس السجلات.
    parent_ids = [
        f"demo_parent_{i:04d}"
        for i in range(1, PARENTS_COUNT + 1)
    ]

    operations = []

    for index, parent_id in enumerate(
        parent_ids, start=1
    ):
        ref = db.collection("parents").document(
            parent_id
        )

        operations.append(
            (ref, build_parent(index))
        )

    for index in range(1, CHILDREN_COUNT + 1):
        child_id = f"demo_child_{index:04d}"

        # كل طفل مرتبط بولي أمر موجود.
        parent_id = parent_ids[
            (index - 1) % len(parent_ids)
        ]

        ref = db.collection("children").document(
            child_id
        )

        operations.append(
            (ref, build_child(index, parent_id))
        )

    # حماية المستندات الموجودة:
    # نرفض الكتابة إذا كان أي معرف محجوزًا.
    print("جارٍ فحص المعرفات قبل الرفع...")

    for ref, _ in operations:
        if ref.get().exists:
            raise RuntimeError(
                "المعرف موجود مسبقًا: "
                + ref.path
                + "\nلم يبدأ رفع البيانات."
            )

    print("بدأ رفع البيانات...")

    # أقل من حد 500 عملية في الدفعة.
    batch_size = 400

    for start in range(0, len(operations), batch_size):
        batch = db.batch()

        chunk = operations[
            start:start + batch_size
        ]

        for ref, data in chunk:
            batch.create(ref, data)

        batch.commit()

        print(
            "تم رفع",
            min(start + batch_size, len(operations)),
            "من",
            len(operations),
        )

    print()
    print("اكتمل رفع البيانات التجريبية!")
    print("Parents:", PARENTS_COUNT)
    print("Children:", CHILDREN_COUNT)
    print("Total:", len(operations))


if __name__ == "__main__":
    main()



