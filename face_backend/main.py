import pandas as pd
import logging
import hashlib
import math
import os
import time
from collections import Counter, defaultdict
from datetime import datetime, timedelta, timezone
from typing import Optional
from pathlib import Path
from dotenv import load_dotenv
import cv2
import firebase_admin
import insightface
import numpy as np
from fastapi import (
    Depends, FastAPI, File, Form, Header,
    HTTPException, Query, UploadFile,
)
from firebase_admin import auth, firestore, messaging
from pydantic import BaseModel, Field
load_dotenv(Path(__file__).resolve().parent / ".env")
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("smart_nursery")
app = FastAPI(
    title="Smart Nursery API",
    version="4.0.0",
)
if not firebase_admin._apps:
    firebase_admin.initialize_app()
db = firestore.client()
MODEL_NAME = "insightface_buffalo_l"
EMBEDDING_SIZE = 512
MAX_IMAGE_BYTES = 5 * 1024 * 1024
MAX_ENROLLMENTS = 5
VERIFICATION_MINUTES = 3
# Experimental only; not validated for real handovers.
FACE_MATCH_THRESHOLD = 0.60
FACE_IDENTIFICATION_MARGIN = 0.05
SECURITY_EVENTS = {
    "face_verification_rejected",
    "face_verification_error",
    "guardian_identification_rejected",
    "demo_handover_rejected",
}
# Keep existing InsightFace model configuration unchanged.
face_model = insightface.app.FaceAnalysis(
    name="buffalo_l",
    providers=["CPUExecutionProvider"],
)
face_model.prepare(ctx_id=-1, det_size=(640, 640))
# ============================================================
# Utilities and authentication
# ============================================================
def normalize_model_name(value):
    if not isinstance(value, str):
        return ""
    return value.strip().lower().replace("-", "_")
def normalize_embedding(values):
    try:
        vector = np.asarray(values, dtype=np.float64)
    except (TypeError, ValueError) as exc:
        raise ValueError("Invalid embedding") from exc
    if vector.shape != (EMBEDDING_SIZE,):
        raise ValueError("Invalid embedding dimension")
    if not np.all(np.isfinite(vector)):
        raise ValueError("Non-finite embedding")
    magnitude = np.linalg.norm(vector)
    if not np.isfinite(magnitude) or magnitude <= 0:
        raise ValueError("Invalid embedding magnitude")
    return vector / magnitude
def get_threshold():
    return FACE_MATCH_THRESHOLD
def get_identification_margin():
    raw = os.environ.get(
        "FACE_IDENTIFICATION_MARGIN", "0.05"
    )
    try:
        margin = float(raw)
    except ValueError as exc:
        raise HTTPException(
            503, "Invalid identification margin"
        ) from exc
    if not math.isfinite(margin) or margin < 0:
        raise HTTPException(
            503, "Invalid identification margin"
        )
    return margin
def require_staff(
    authorization: Optional[str] = Header(default=None),
):
    if not authorization:
        raise HTTPException(401, "Authentication required")
    scheme, separator, token = authorization.partition(" ")
    if (
        not separator
        or scheme.lower() != "bearer"
        or not token.strip()
    ):
        raise HTTPException(
            401, "Invalid Authorization header"
        )
    try:
        decoded = auth.verify_id_token(
            token.strip(),
            check_revoked=True,
        )
    except Exception as exc:
        logger.error("Firebase token verification failed: %s: %s", type(exc).__name__, exc)
        raise HTTPException(
            401, "Invalid or expired Firebase token"
        ) from exc
    uid = decoded.get("uid")
    if not uid:
        raise HTTPException(401, "Missing user ID")
    snapshot = db.collection("users").document(uid).get()
    if not snapshot.exists:
        raise HTTPException(403, "Staff account not found")
    user = snapshot.to_dict() or {}
    if user.get("status") != "active":
        raise HTTPException(403, "Staff account inactive")
    if user.get("role") not in ("admin", "employee"):
        raise HTTPException(403, "Insufficient permissions")
    return {"uid": uid, "role": user["role"]}
def require_admin(staff=Depends(require_staff)):
    if staff["role"] != "admin":
        raise HTTPException(403, "Admin only")
    return staff
def get_document(collection, document_id):
    if (
        not isinstance(document_id, str)
        or not document_id.strip()
        or "/" in document_id
    ):
        raise HTTPException(400, "Invalid document ID")
    snapshot = (
        db.collection(collection)
        .document(document_id)
        .get()
    )
    if not snapshot.exists:
        raise HTTPException(
            404, f"{collection} document not found"
        )
    return snapshot.to_dict() or {}
def log_event(event_type, staff_uid, **fields):
    db.collection("audit_logs").add({
        "eventType": event_type,
        "staffUid": staff_uid,
        "isTestData": True,
        "createdAt": firestore.SERVER_TIMESTAMP,
        **fields,
    })
def utc_datetime(value):
    if not isinstance(value, datetime):
        return None
    if value.tzinfo is None:
        value = value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc)
def safe_duration(value):
    if isinstance(value, bool):
        return None
    if isinstance(value, (int, float)):
        if math.isfinite(value) and value >= 0:
            return float(value)
    return None
# ============================================================
# Existing InsightFace functionality
# ============================================================
async def extract_face_embedding(uploaded_file):
    allowed = ("image/jpeg", "image/png", "image/webp")
    declared_type = (
        uploaded_file.content_type or ""
    ).lower()
    content = await uploaded_file.read(
        MAX_IMAGE_BYTES + 1
    )
    if not content:
        raise HTTPException(400, "Empty image")
    if len(content) > MAX_IMAGE_BYTES:
        raise HTTPException(413, "Image exceeds 5 MB")
    is_jpeg = content.startswith(b"\xff\xd8\xff")
    is_png = content.startswith(b"\x89PNG\r\n\x1a\n")
    is_webp = (
        len(content) >= 12
        and content[:4] == b"RIFF"
        and content[8:12] == b"WEBP"
    )
    if not (is_jpeg or is_png or is_webp):
        raise HTTPException(
            415, "Unsupported image format"
        )
    if declared_type not in allowed:
        logger.info(
            "Camera image MIME corrected from %s",
            declared_type,
        )
    image = cv2.imdecode(
        np.frombuffer(content, dtype=np.uint8),
        cv2.IMREAD_COLOR,
    )
    if image is None:
        raise HTTPException(
            400, "Unable to decode image"
        )
    # Match the Colab notebook: PIL converts input images to RGB before FaceAnalysis.get.
    # OpenCV imdecode returns BGR, so convert to RGB for embedding compatibility.
    image_rgb = cv2.cvtColor(image, cv2.COLOR_BGR2RGB)
    faces = face_model.get(image_rgb)
    if len(faces) == 0:
        raise HTTPException(422, "No face detected")
    if len(faces) > 1:
        raise HTTPException(
            422, "Multiple faces detected"
        )
    try:
        return normalize_embedding(faces[0].embedding)
    except ValueError as exc:
        raise HTTPException(
            422, "Invalid face embedding"
        ) from exc
def parse_embedding_record(data):
    if normalize_model_name(
        data.get("model")
    ) != MODEL_NAME:
        return None
    dimension = data.get("dimension")
    if (
        dimension is not None
        and dimension != EMBEDDING_SIZE
    ):
        return None
    try:
        return normalize_embedding(data["embedding"])
    except (KeyError, TypeError, ValueError):
        return None
def get_parent_embeddings(parent_id):
    documents = (
        db.collection("face_embeddings")
        .where("parentId", "==", parent_id)
        .stream()
    )
    embeddings = []
    for document in documents:
        vector = parse_embedding_record(
            document.to_dict() or {}
        )
        if vector is not None:
            embeddings.append(vector)
    return embeddings
def get_identification_candidates():
    candidates = {}
    for document in db.collection(
        "face_embeddings"
    ).stream():
        data = document.to_dict() or {}
        parent_id = data.get("parentId")
        if (
            not isinstance(parent_id, str)
            or not parent_id
        ):
            continue
        vector = parse_embedding_record(data)
        if vector is None:
            continue
        candidates.setdefault(
            parent_id, []
        ).append(vector)
    return candidates
def get_children_for_parent(parent_id):
    results = []
    documents = (
        db.collection("children")
        .where("parentId", "==", parent_id)
        .stream()
    )
    for document in documents:
        child = document.to_dict() or {}
        if child.get("status") != "active":
            continue
        results.append({
            "child_id": document.id,
            "name": (
                child.get("fullName")
                or child.get("name")
                or "طفل بدون اسم"
            ),
            "age": child.get("age"),
            "pickup_authorized": (
                child.get("pickupAuthorized") is True
            ),
            "is_test_data": (
                child.get("isTestData") is True
            ),
        })
    return results
def create_verification_log(
    staff_uid,
    parent_id=None,
    child_id=None,
    score=None,
    threshold=None,
    duration_ms=None,
    matched=False,
    is_test_data=True,
    verification_type="child_verification",
    reason=None,
):
    reference = (
        db.collection("verification_logs").document()
    )
    reference.set({
        "childId": child_id,
        "parentId": parent_id,
        "verifiedBy": staff_uid,
        "result": "match" if matched else "no_match",
        "verificationType": verification_type,
        "score": score,
        "threshold": threshold,
        "durationMs": duration_ms,
        "model": MODEL_NAME,
        "reason": reason,
        "isTestData": is_test_data,
        "createdAt": firestore.SERVER_TIMESTAMP,
    })
    return reference.id
@app.get("/")
def root():
    return {
        "application": "Smart Nursery",
        "version": "4.0.0",
        "status": "running",
    }
@app.get("/health")
def health():
    return {
        "status": "ready",
        "model": MODEL_NAME,
        "embedding_size": EMBEDDING_SIZE,
    }
@app.post("/enroll-face")
async def enroll_face(
    parent_id: str = Form(...),
    file: UploadFile = File(...),
    staff: dict = Depends(require_staff),
):
    if staff["role"] != "admin":
        raise HTTPException(
            403, "Admin approval required for enrollment"
        )
    parent = get_document("parents", parent_id)
    if parent.get("status") != "active":
        raise HTTPException(403, "Guardian inactive")
    if parent.get("biometricConsent") is not True:
        raise HTTPException(
            403, "Biometric consent required"
        )
    existing = get_parent_embeddings(parent_id)
    if len(existing) >= MAX_ENROLLMENTS:
        raise HTTPException(
            409, "Maximum samples reached"
        )
    embedding = await extract_face_embedding(file)
    reference = (
        db.collection("face_embeddings").document()
    )
    reference.set({
        "parentId": parent_id,
        "embedding": embedding.tolist(),
        "dimension": EMBEDDING_SIZE,
        "model": MODEL_NAME,
        "enrolledBy": staff["uid"],
        "createdAt": firestore.SERVER_TIMESTAMP,
    })
    return {
        "success": True,
        "embedding_id": reference.id,
        "saved_samples": len(existing) + 1,
        "maximum_samples": MAX_ENROLLMENTS,
    }
@app.post("/identify-guardian")
async def identify_guardian(
    file: UploadFile = File(...),
    staff: dict = Depends(require_staff),
):
    started = time.perf_counter()
    threshold = get_threshold()
    margin = get_identification_margin()
    probe = await extract_face_embedding(file)
    candidates = get_identification_candidates()
    if not candidates:
        raise HTTPException(
            422, "No valid InsightFace embeddings"
        )
    rankings = []
    for parent_id, embeddings in candidates.items():
        snapshot = (
            db.collection("parents")
            .document(parent_id)
            .get()
        )
        if not snapshot.exists:
            continue
        parent = snapshot.to_dict() or {}
        if parent.get("status") != "active":
            continue
        if parent.get("biometricConsent") is not True:
            continue
        score = max(
            float(np.dot(probe, reference))
            for reference in embeddings
        )
        rankings.append({
            "parent_id": parent_id,
            "parent": parent,
            "score": score,
        })
    rankings.sort(
        key=lambda item: item["score"],
        reverse=True,
    )
    duration_ms = round(
        (time.perf_counter() - started) * 1000, 2
    )
    if not rankings:
        reason = "No eligible guardians"
        verification_id = create_verification_log(
            staff_uid=staff["uid"],
            duration_ms=duration_ms,
            matched=False,
            verification_type="guardian_identification",
            reason=reason,
        )
        log_event(
            "guardian_identification_rejected",
            staff["uid"],
            verificationLogId=verification_id,
            reason=reason,
        )
        return {
            "identified": False,
            "verified": False,
            "verification_log_id": verification_id,
            "message": reason,
            "children": [],
            "handover_allowed": False,
        }
    best = rankings[0]
    second_score = (
        rankings[1]["score"]
        if len(rankings) > 1
        else None
    )
    above_threshold = best["score"] >= threshold
    unambiguous = (
        second_score is None
        or best["score"] - second_score >= margin
    )
    matched = above_threshold and unambiguous
    if not matched:
        reason = (
            "Ambiguous match"
            if above_threshold
            else "Below threshold"
        )
        # Do not assign a rejected probe to a guardian.
        verification_id = create_verification_log(
            staff_uid=staff["uid"],
            score=best["score"],
            threshold=threshold,
            duration_ms=duration_ms,
            matched=False,
            verification_type="guardian_identification",
            reason=reason,
        )
        log_event(
            "guardian_identification_rejected",
            staff["uid"],
            verificationLogId=verification_id,
            reason=reason,
        )
        return {
            "identified": False,
            "verified": False,
            "best_score": round(best["score"], 4),
            "threshold": threshold,
            "duration_ms": duration_ms,
            "verification_log_id": verification_id,
            "message": reason,
            "children": [],
            "handover_allowed": False,
        }
    parent_id = best["parent_id"]
    parent = best["parent"]
    children = get_children_for_parent(parent_id)
    verification_id = create_verification_log(
        staff_uid=staff["uid"],
        parent_id=parent_id,
        child_id=None,
        score=best["score"],
        threshold=threshold,
        duration_ms=duration_ms,
        matched=True,
        is_test_data=parent.get("isTestData") is True,
        verification_type="guardian_identification",
    )
    return {
        "identified": True,
        "verified": True,
        "parent_id": parent_id,
        "parent_name": (
            parent.get("fullName")
            or parent.get("name")
            or parent.get("displayName")
            or "ولي أمر"
        ),
        "best_score": round(best["score"], 4),
        "threshold": threshold,
        "duration_ms": duration_ms,
        "verification_log_id": verification_id,
        "children": children,
        "children_count": len(children),
        "identity_check_required": True,
        "liveness_check_required": True,
        "staff_confirmation_required": True,
        "handover_allowed": False,
        "message": (
            "Possible face match; manual checks required"
        ),
    }
@app.post("/verify-face")
async def verify_face(
    child_id: str = Form(...),
    file: UploadFile = File(...),
    staff: dict = Depends(require_staff),
):
    started = time.perf_counter()
    child = get_document("children", child_id)
    parent_id = child.get("parentId")
    if not isinstance(parent_id, str) or not parent_id:
        raise HTTPException(
            422, "Child has no linked guardian"
        )
    parent = get_document("parents", parent_id)
    if child.get("status") != "active":
        raise HTTPException(403, "Child inactive")
    if parent.get("status") != "active":
        raise HTTPException(403, "Guardian inactive")
    if parent.get("biometricConsent") is not True:
        raise HTTPException(
            403, "Biometric consent required"
        )
    threshold = get_threshold()
    enrolled = get_parent_embeddings(parent_id)
    if not enrolled:
        raise HTTPException(
            422, "No valid InsightFace embeddings"
        )
    is_test_data = (
        child.get("isTestData") is True
        and parent.get("isTestData") is True
    )
    try:
        probe = await extract_face_embedding(file)
    except HTTPException as exc:
        duration_ms = round(
            (time.perf_counter() - started) * 1000,
            2,
        )
        verification_id = create_verification_log(
            staff_uid=staff["uid"],
            parent_id=parent_id,
            child_id=child_id,
            threshold=threshold,
            duration_ms=duration_ms,
            matched=False,
            is_test_data=is_test_data,
            reason=str(exc.detail),
        )
        log_event(
            "face_verification_error",
            staff["uid"],
            childId=child_id,
            verificationLogId=verification_id,
            reason=str(exc.detail),
        )
        raise
    score = max(
        float(np.dot(probe, reference))
        for reference in enrolled
    )
    matched = score >= threshold
    duration_ms = round(
        (time.perf_counter() - started) * 1000,
        2,
    )
    verification_id = create_verification_log(
        staff_uid=staff["uid"],
        parent_id=parent_id,
        child_id=child_id,
        score=score,
        threshold=threshold,
        duration_ms=duration_ms,
        matched=matched,
        is_test_data=is_test_data,
    )
    if not matched:
        log_event(
            "face_verification_rejected",
            staff["uid"],
            childId=child_id,
            verificationLogId=verification_id,
            reason="Below threshold",
        )
    return {
        "verified": matched,
        "best_score": round(score, 4),
        "threshold": threshold,
        "duration_ms": duration_ms,
        "verification_log_id": verification_id,
        "handover_allowed": False,
        "simulation_available": (
            matched and is_test_data
        ),
        "message": (
            "Face matched; manual confirmation required"
            if matched
            else "Face did not match"
        ),
    }
# ============================================================
# Academic handover
# ============================================================
class HandoverRequest(BaseModel):
    child_id: str = Field(min_length=1)
    verification_log_id: str = Field(min_length=1)
    staff_confirmed: bool
    identity_checked: bool
    authorization_checked: bool
@app.post("/academic/simulate-handover")
def simulate_handover(
    request: HandoverRequest,
    staff: dict = Depends(require_staff),
):
    if "/" in request.child_id or "/" in request.verification_log_id:
        raise HTTPException(400, "Invalid document ID")
    child_ref = db.collection(
        "children"
    ).document(request.child_id)
    verification_ref = db.collection(
        "verification_logs"
    ).document(request.verification_log_id)
    handover_ref = db.collection(
        "handover_logs"
    ).document(request.verification_log_id)
    audit_ref = db.collection("audit_logs").document()
    transaction = db.transaction()
    @firestore.transactional
    def commit_simulation(tx):
        child_doc = child_ref.get(transaction=tx)
        verification_doc = verification_ref.get(
            transaction=tx
        )
        previous_doc = handover_ref.get(transaction=tx)
        if not child_doc.exists or not verification_doc.exists:
            raise HTTPException(404, "Record not found")
        child = child_doc.to_dict() or {}
        verification = verification_doc.to_dict() or {}
        parent_id = child.get("parentId")
        if not isinstance(parent_id, str) or not parent_id:
            raise HTTPException(403, "Missing guardian")
        parent_ref = db.collection(
            "parents"
        ).document(parent_id)
        parent_doc = parent_ref.get(transaction=tx)
        parent = (
            parent_doc.to_dict() or {}
            if parent_doc.exists
            else {}
        )
        if (
            child.get("isTestData") is not True
            or parent.get("isTestData") is not True
        ):
            raise HTTPException(403, "Demo records only")
        if (
            child.get("status") != "active"
            or parent.get("status") != "active"
        ):
            raise HTTPException(403, "Inactive record")
        if child.get("pickupAuthorized") is not True:
            raise HTTPException(
                403, "Pickup not authorized"
            )
        if parent.get("biometricConsent") is not True:
            raise HTTPException(403, "Consent missing")
        if not all([
            request.staff_confirmed,
            request.identity_checked,
            request.authorization_checked,
        ]):
            raise HTTPException(
                403, "Manual confirmations required"
            )
        if previous_doc.exists:
            raise HTTPException(
                409, "Verification already used"
            )
        if (
            verification.get("result") != "match"
            or verification.get("parentId") != parent_id
            or verification.get("verifiedBy") != staff["uid"]
            or verification.get("isTestData") is not True
        ):
            raise HTTPException(
                403, "Invalid verification record"
            )
        verification_type = verification.get(
            "verificationType"
        )
        if verification_type == "guardian_identification":
            if verification.get("childId") is not None:
                raise HTTPException(
                    403, "Invalid guardian identification"
                )
        elif verification.get("childId") != request.child_id:
            raise HTTPException(
                403, "Child verification mismatch"
            )
        created_at = utc_datetime(
            verification.get("createdAt")
        )
        if created_at is None:
            raise HTTPException(
                403, "Invalid timestamp"
            )
        elapsed = (
            datetime.now(timezone.utc) - created_at
        )
        if not timedelta(0) <= elapsed <= timedelta(
            minutes=VERIFICATION_MINUTES
        ):
            raise HTTPException(
                403, "Verification has expired"
            )
        tx.create(handover_ref, {
            "childId": request.child_id,
            "parentId": parent_id,
            "verificationLogId": request.verification_log_id,
            "confirmedBy": staff["uid"],
            "result": "simulated",
            "isTestData": True,
            "createdAt": firestore.SERVER_TIMESTAMP,
        })
        tx.create(audit_ref, {
            "eventType": "demo_handover_simulated",
            "childId": request.child_id,
            "staffUid": staff["uid"],
            "handoverLogId": handover_ref.id,
            "isTestData": True,
            "createdAt": firestore.SERVER_TIMESTAMP,
        })
        return handover_ref.id
    try:
        log_id = commit_simulation(transaction)
    except HTTPException as exc:
        log_event(
            "demo_handover_rejected",
            staff["uid"],
            childId=request.child_id,
            reason=str(exc.detail),
        )
        raise
    return {
        "success": True,
        "simulation_only": False,
        "handover_allowed": False,
        "handover_log_id": log_id,
        "message": "Academic simulation recorded",
    }
# ============================================================
# Analytics
# ============================================================
def get_test_rows(collection):
    return [
        doc.to_dict() or {}
        for doc in db.collection(collection)
        .where("isTestData", "==", True)
        .stream()
    ]
def build_summary():
    """
    Phase 7:
    Analyze academic Firestore records using Pandas.
    Preserve the existing JSON response structure
    used by the Flutter analytics dashboard.
    """
    # Parent-initiated pickup requests, separate from academic demo records.
    # Read directly from Firestore each time the analytics endpoint is called.
    actual_handovers = [
        doc.to_dict() or {}
        for doc in db.collection("handover_logs")
        .where("requestSource", "==", "parent")
        .stream()
    ]
    pending_pickups = sum(
        row.get("status") == "pending_review" for row in actual_handovers
    )
    approved_pickups = sum(
        row.get("status") in ("approved", "completed", "awaiting_parent_confirmation") for row in actual_handovers
    )
    rejected_pickups = sum(
        row.get("status") == "rejected" for row in actual_handovers
    )
    # Real parent pickup face-check attempts, not academic simulations.
    actual_verifications = [
        doc.to_dict() or {}
        for doc in db.collection("verification_logs")
        .where("verificationType", "==", "parent_pickup")
        .stream()
    ]
    actual_matched = sum(
        row.get("result") == "match" for row in actual_verifications
    )
    actual_rejected = sum(
        row.get("result") == "no_match" for row in actual_verifications
    )
    actual_durations = [
        safe_duration(row.get("durationMs")) for row in actual_verifications
    ]
    actual_durations = [x for x in actual_durations if x is not None]
    actual_average_ms = (
        round(sum(actual_durations) / len(actual_durations), 2)
        if actual_durations else None
    )
    actual_security_alerts = sum(
        (row.get("eventType") in SECURITY_EVENTS)
        for row in (
            doc.to_dict() or {}
            for doc in db.collection("audit_logs")
            .where("isTestData", "==", False).stream()
        )
    )
    verifications = pd.DataFrame(
        get_test_rows("verification_logs")
    )
    handovers = pd.DataFrame(
        get_test_rows("handover_logs")
    )
    events = pd.DataFrame(
        get_test_rows("audit_logs")
    )
    total = len(verifications)
    # Face verification results
    matched = 0
    rejected = 0
    if "result" in verifications.columns:
        results = verifications["result"]
        matched = int(
            (results == "match").sum()
        )
        rejected = int(
            (results == "no_match").sum()
        )
    # Academic handover simulations
    simulated = 0
    if "result" in handovers.columns:
        simulated = int(
            (
                handovers["result"] == "simulated"
            ).sum()
        )
    # Academic handover statistics
    handover_successful = simulated
    handover_rejected = 0
    if "eventType" in events.columns:
        handover_rejected = int(
            (
                events["eventType"]
                == "demo_handover_rejected"
            ).sum()
        )
    total_handovers = handover_successful + handover_rejected
    # Security alerts
    alerts = 0
    if "eventType" in events.columns:
        alerts = int(
            events["eventType"].isin(
                SECURITY_EVENTS
            ).sum()
        )
    # Average verification response time
    average_duration = None
    if "durationMs" in verifications.columns:
        durations = pd.to_numeric(
            verifications["durationMs"],
            errors="coerce",
        )
        durations = durations[
            durations.notna()
            & (durations >= 0)
            & (durations != float("inf"))
        ]
        if not durations.empty:
            average_duration = round(
                float(durations.mean()),
                2,
            )
    # Existing Flutter-compatible response
    return {
        "actual_face_verifications": len(actual_verifications),
        "actual_face_matches": actual_matched,
        "actual_face_rejections": actual_rejected,
        "actual_average_response_ms": actual_average_ms,
        "actual_security_alerts": actual_security_alerts,
        "actual_pickup_requests": len(actual_handovers),
        "pending_pickups": pending_pickups,
        "approved_pickups": approved_pickups,
        "rejected_pickups": rejected_pickups,
        "total_verifications": total,
        "matched": matched,
        "rejected": rejected,
        "simulated_handovers": simulated,
        "total_handovers": total_handovers,
        "successful_handovers": handover_successful,
        "rejected_handovers": handover_rejected,
        "handover_success_rate_percent": (
            round(
                handover_successful / total_handovers * 100,
                2,
            )
            if total_handovers else 0
        ),
        "handover_failure_rate_percent": (
            round(
                handover_rejected / total_handovers * 100,
                2,
            )
            if total_handovers else 0
        ),
        "security_alerts": alerts,
        "match_rate_percent": (
            round(matched / total * 100, 2)
            if total else 0
        ),
        "failure_rate_percent": (
            round(rejected / total * 100, 2)
            if total else 0
        ),
        "average_response_ms": average_duration,
        "note": (
            "Academic test data only. "
            "Analytics calculated using Pandas. "
            "Match rate is not biometric accuracy, "
            "FAR or FRR. "
            "Rejected attempts include processing "
            "errors where logged."
        ),
    }
@app.get("/analytics/summary")
def analytics_summary(
    staff: dict = Depends(require_admin),
):
    return build_summary()
def build_security_details():
    events = get_test_rows("audit_logs")
    security_events = [
        row for row in events
        if row.get("eventType") in SECURITY_EVENTS
    ]
    hourly = Counter()
    daily = Counter()
    event_types = Counter()
    staff_failures = Counter()
    timeline = []
    for row in security_events:
        event_type = row.get("eventType")
        event_types[event_type] += 1
        # Staff UID is used only for aggregate counts.
        staff_uid = row.get("staffUid")
        if staff_uid:
            staff_failures[staff_uid] += 1
        created_at = utc_datetime(
            row.get("createdAt")
        )
        if created_at is None:
            continue
        hour = created_at.hour
        date = created_at.date().isoformat()
        hourly[hour] += 1
        daily[date] += 1
        timeline.append({
            "event_type": event_type,
            "created_at": created_at.isoformat(),
            "reason": str(
                row.get("reason") or "Not specified"
            ),
        })
    timeline.sort(
        key=lambda row: row["created_at"],
        reverse=True,
    )
    return {
        "total_security_events": len(security_events),
        "event_types": dict(event_types),
        "peak_hours_utc": [
            {
                "hour_utc": hour,
                "count": count,
            }
            for hour, count in sorted(
                hourly.items(),
                key=lambda item: (-item[1], item[0]),
            )[:5]
        ],
        "hourly_distribution_utc": [
            {
                "hour_utc": hour,
                "count": hourly.get(hour, 0),
            }
            for hour in range(24)
        ],
        "daily_counts": [
            {"date": day, "count": count}
            for day, count in sorted(daily.items())
        ],
        "repeated_staff_attempts": {
            "staff_accounts_with_multiple_events": sum(
                count >= 2
                for count in staff_failures.values()
            ),
            "note": (
                "Grouped by staff account, not by "
                "the identity of the person in an image."
            ),
        },
        "events": timeline[:100],
        "timezone": "UTC",
        "note": (
            "Academic test events only. Peak event "
            "frequency is not proof of actual risk."
        ),
    }
@app.get("/analytics/security-details")
def security_details(
    staff: dict = Depends(require_admin),
):
    return build_security_details()
@app.get("/analytics/report")
def analytics_report(
    staff: dict = Depends(require_admin),
):
    summary = build_summary()
    security = build_security_details()
    return {
        "title": "Smart Nursery Analytics Report",
        "generated_at": datetime.now(
            timezone.utc
        ).isoformat(),
        "summary": summary,
        "security": security,
        "recommendations": [
            "Review repeated failed verification attempts.",
            "Investigate periods with frequent alerts.",
            "Validate biometric thresholds using labeled tests.",
            "Require independent identity checks for real handovers.",
        ],
        "simulation_only": False,
    }
# ============================================================
# Testing and evaluation
# ============================================================
class EvaluationCase(BaseModel):
    actual_same_person: bool
    predicted_match: bool
    response_ms: float = Field(ge=0)
class EvaluationRequest(BaseModel):
    cases: list[EvaluationCase] = Field(min_length=1)
def safe_divide(a, b):
    return round(a / b, 4) if b else None
@app.post("/evaluation/calculate")
def calculate_evaluation(
    payload: EvaluationRequest,
    staff: dict = Depends(require_admin),
):
    cases = payload.cases
    tp = sum(
        c.actual_same_person and c.predicted_match
        for c in cases
    )
    tn = sum(
        not c.actual_same_person
        and not c.predicted_match
        for c in cases
    )
    fp = sum(
        not c.actual_same_person
        and c.predicted_match
        for c in cases
    )
    fn = sum(
        c.actual_same_person
        and not c.predicted_match
        for c in cases
    )
    durations = [c.response_ms for c in cases]
    return {
        "total_tests": len(cases),
        "true_positive": tp,
        "true_negative": tn,
        "false_positive": fp,
        "false_negative": fn,
        "accuracy": safe_divide(
            tp + tn, len(cases)
        ),
        "far": safe_divide(fp, fp + tn),
        "frr": safe_divide(fn, fn + tp),
        "precision": safe_divide(tp, tp + fp),
        "recall": safe_divide(tp, tp + fn),
        "average_response_ms": round(
            sum(durations) / len(durations), 2
        ),
        "note": (
            "Metrics calculated from submitted "
            "labeled test cases only. "
            "Results are not independently verified."
        ),
    }
# ============================================================
# Gemini generative analytics
# ============================================================
class AnalyticsQuestion(BaseModel):
    question: str = Field(
        min_length=1,
        max_length=500,
    )
@app.post("/analytics/ask")
def ask_analytics(
    payload: AnalyticsQuestion,
    staff: dict = Depends(require_admin),
):
    api_key = os.environ.get("GEMINI_API_KEY")
    if not api_key:
        raise HTTPException(
            503, "GEMINI_API_KEY is not configured"
        )
    try:
        from google import genai
    except ImportError as exc:
        raise HTTPException(
            503, "Install google-genai"
        ) from exc
    summary = build_summary()
    security = build_security_details()
    # Share aggregates only, not event-level records.
    aggregate_security = {
        key: value
        for key, value in security.items()
        if key != "events"
    }
    prompt = (
        "You are an academic nursery analytics assistant.\n"
        "Answer in Arabic using only the aggregate data.\n"
        "Do not invent facts, identities, biometric accuracy, "
        "FAR, FRR, or test results.\n"
        "An approved pickup request is not proof of completed handover.\n"
        "Explain that peak periods are based on UTC.\n"
        "Security alerts represent recorded events, "
        "not confirmed security breaches.\n\n"
        f"Verification and pickup summary: {summary}\n"
        f"Security statistics: {aggregate_security}\n"
        f"Question: {payload.question}"
    )
    model = os.environ.get(
        "GEMINI_MODEL", "gemini-2.5-flash"
    )
    try:
        client = genai.Client(api_key=api_key)
        response = client.models.generate_content(
            model=model,
            contents=prompt,
        )
        answer = response.text
    except Exception as exc:
        logger.exception(
            "Gemini request failed for model %s",
            model,
        )
        status = getattr(exc, "code", None)
        if status is None:
            status = getattr(
                exc, "status_code", None
            )
        try:
            status = int(status)
        except (TypeError, ValueError):
            status = None
        if status == 404:
            detail = (
                "Gemini model unavailable. "
                "Check available models."
            )
        elif status == 429:
            detail = (
                "Gemini quota exceeded. "
                "Check usage and billing."
            )
        elif status in (400, 401, 403):
            detail = (
                "Gemini API key or permissions rejected."
            )
        else:
            detail = (
                "Gemini request failed. "
                "Check backend logs."
            )
        raise HTTPException(
            status_code=502,
            detail=detail,
        ) from exc
    if not answer or not answer.strip():
        raise HTTPException(
            502, "Gemini returned an empty response"
        )
    return {
        "answer": answer,
        "model": model,
        "provider": "Gemini",
    }
# Parent self-enrollment. Never accept parent_id from the client.
def require_parent(authorization: Optional[str] = Header(default=None)):
    if not authorization:
        raise HTTPException(401, "Authentication required")
    scheme, sep, token = authorization.partition(" ")
    if not sep or scheme.lower() != "bearer" or not token.strip():
        raise HTTPException(401, "Invalid Authorization header")
    try:
        decoded = auth.verify_id_token(token.strip(), check_revoked=True)
    except Exception as exc:
        raise HTTPException(401, "Invalid Firebase token") from exc
    uid = decoded.get("uid")
    if not uid:
        raise HTTPException(401, "Missing user ID")
    user_doc = db.collection("users").document(uid).get()
    user = user_doc.to_dict() if user_doc.exists else {}
    if user.get("role") != "parent" or user.get("status") != "active":
        raise HTTPException(403, "Active parent account required")
    parent_id = user.get("parentId")
    if not isinstance(parent_id, str) or not parent_id or "/" in parent_id:
        raise HTTPException(403, "Missing parent link")
    parent_doc = db.collection("parents").document(parent_id).get()
    parent = parent_doc.to_dict() if parent_doc.exists else {}
    if parent.get("status") != "active":
        raise HTTPException(403, "Parent record inactive")
    return {"uid": uid, "parent_id": parent_id, "parent": parent}
@app.get("/parent/face-status")
def parent_face_status(parent=Depends(require_parent)):
    consented = parent["parent"].get("biometricConsent") is True
    enrolled = get_parent_embeddings(parent["parent_id"]) if consented else []
    return {"enrolled": bool(enrolled), "samples": len(enrolled)}
@app.post("/parent/enroll-face")
async def parent_enroll_face(
    file: UploadFile = File(...),
    consent: bool = Form(...),
    parent=Depends(require_parent),
):
    if not consent:
        raise HTTPException(403, "Explicit biometric consent required")
    parent_id = parent["parent_id"]
    if get_parent_embeddings(parent_id):
        raise HTTPException(409, "Face already enrolled")
    embedding = await extract_face_embedding(file)
    # Commit consent and biometric template together to avoid partial writes.
    parent_ref = db.collection("parents").document(parent_id)
    reference = db.collection("face_embeddings").document()
    batch = db.batch()
    batch.update(parent_ref, {
        "biometricConsent": True,
        "biometricConsentAt": firestore.SERVER_TIMESTAMP,
        "biometricConsentBy": parent["uid"],
    })
    batch.set(reference, {
        "parentId": parent_id,
        "embedding": embedding.tolist(),
        "dimension": EMBEDDING_SIZE,
        "model": MODEL_NAME,
        "enrolledBy": parent["uid"],
        "createdAt": firestore.SERVER_TIMESTAMP,
    })
    batch.commit()
    return {"success": True, "enrolled": True}
# ============================================================
# Admin pickup notifications (Firestore inbox + FCM push)
# ============================================================
class AdminDeviceToken(BaseModel):
    token: str = Field(min_length=20, max_length=4096)


def _device_doc_id(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


@app.post("/admin/notifications/device")
def register_admin_device(
    payload: AdminDeviceToken,
    staff: dict = Depends(require_admin),
):
    """Call from Flutter after FCM getToken and onTokenRefresh."""
    token = payload.token.strip()
    if len(token) < 20:
        raise HTTPException(400, "Invalid FCM token")
    db.collection("users").document(staff["uid"]).collection(
        "fcm_devices"
    ).document(_device_doc_id(token)).set({
        "token": token,
        "updatedAt": firestore.SERVER_TIMESTAMP,
    })
    return {"success": True}


@app.delete("/admin/notifications/device")
def unregister_admin_device(
    payload: AdminDeviceToken,
    staff: dict = Depends(require_admin),
):
    """Call before admin signs out, where possible."""
    db.collection("users").document(staff["uid"]).collection(
        "fcm_devices"
    ).document(_device_doc_id(payload.token.strip())).delete()
    return {"success": True}


def notify_admins_new_pickup(request_id: str, child_name: str, child_id: str):
    """Best-effort push; Firestore inbox persists even if FCM is unavailable."""
    admins = db.collection("users").where("role", "==", "admin").stream()
    for admin_doc in admins:
        admin = admin_doc.to_dict() or {}
        if admin.get("status") != "active":
            continue
        uid = admin_doc.id
        notification_ref = db.collection("admin_notifications").document(
            f"{request_id}_{uid}"
        )
        notification_ref.set({
            "adminId": uid,
            "type": "pickup_request",
            "title": "طلب استلام جديد",
            "body": f"طلب استلام للطفل {child_name}",
            "childId": child_id,
            "requestId": request_id,
            "isRead": False,
            "createdAt": firestore.SERVER_TIMESTAMP,
        })
        for device in db.collection("users").document(uid).collection(
            "fcm_devices"
        ).stream():
            token = (device.to_dict() or {}).get("token")
            if not isinstance(token, str) or not token:
                continue
            try:
                messaging.send(messaging.Message(
                    token=token,
                    notification=messaging.Notification(
                        title="طلب استلام جديد",
                        body=f"طلب استلام للطفل {child_name}",
                    ),
                    data={
                        "type": "pickup_request",
                        "requestId": request_id,
                        "childId": child_id,
                    },
                    android=messaging.AndroidConfig(priority="high"),
                    apns=messaging.APNSConfig(
                        payload=messaging.APNSPayload(
                            aps=messaging.Aps(sound="default")
                        )
                    ),
                ))
            except messaging.UnregisteredError:
                device.reference.delete()
            except Exception:
                logger.exception("FCM delivery failed for admin device")


# Parent inbox is stored in Firestore; FCM is best-effort.
@app.post("/parent/notifications/device")
def register_parent_device(payload: AdminDeviceToken, parent=Depends(require_parent)):
    token = payload.token.strip()
    db.collection("users").document(parent["uid"]).collection(
        "fcm_devices"
    ).document(_device_doc_id(token)).set({
        "token": token, "updatedAt": firestore.SERVER_TIMESTAMP,
    })
    return {"success": True}


@app.delete("/parent/notifications/device")
def unregister_parent_device(payload: AdminDeviceToken, parent=Depends(require_parent)):
    db.collection("users").document(parent["uid"]).collection(
        "fcm_devices"
    ).document(_device_doc_id(payload.token.strip())).delete()
    return {"success": True}


def notify_parent_pickup(request_id: str, parent_id: str, child_id: str,
                         child_name: str, event: str):
    messages = {
        "approved": ("تمت الموافقة على طلب الاستلام", f"تمت الموافقة على طلب استلام {child_name}. يمكنك تحديد وقت الوصول."),
        "rejected": ("تحديث طلب الاستلام", f"تم رفض طلب استلام {child_name}. تواصل مع إدارة الحضانة."),
        "confirm_delivery": ("تأكيد الاستلام", f"أكدت الإدارة تسليم {child_name}. أكّد الاستلام من التطبيق بعد استلام الطفل فعليًا."),
        "completed": ("اكتمل التسليم", f"تم تأكيد استلام {child_name} من الطرفين."),
    }
    title, body = messages[event]
    db.collection("parent_notifications").document(f"{request_id}_{event}").set({
        "parentId": parent_id, "childId": child_id, "requestId": request_id,
        "type": event, "title": title, "body": body,
        "createdAt": firestore.SERVER_TIMESTAMP,
    })
    users = db.collection("users").where("parentId", "==", parent_id).stream()
    for user_doc in users:
        user = user_doc.to_dict() or {}
        if user.get("role") != "parent" or user.get("status") != "active":
            continue
        for device in user_doc.reference.collection("fcm_devices").stream():
            token = (device.to_dict() or {}).get("token")
            if not isinstance(token, str) or not token:
                continue
            try:
                messaging.send(messaging.Message(
                    token=token,
                    notification=messaging.Notification(title=title, body=body),
                    data={"type": event, "requestId": request_id, "childId": child_id},
                    android=messaging.AndroidConfig(priority="high"),
                    apns=messaging.APNSConfig(payload=messaging.APNSPayload(
                        aps=messaging.Aps(sound="default"))),
                ))
            except messaging.UnregisteredError:
                device.reference.delete()
            except Exception:
                logger.exception("Parent FCM delivery failed")


# Two-step handover confirmation and parent arrival status.
@app.post("/parent/handover/{request_id}/on-way")
def parent_on_way(request_id: str, payload: dict, parent=Depends(require_parent)):
    raw_minutes = payload.get("minutes")
    if str(raw_minutes) not in ("0", "15", "30", "60"):
        raise HTTPException(400, "Invalid arrival minutes")
    minutes = int(raw_minutes)
    expected_at = datetime.now(timezone.utc) + timedelta(minutes=minutes)
    label = "الآن" if minutes == 0 else "بعد ساعة" if minutes == 60 else f"بعد {minutes} دقيقة"
    if not request_id or "/" in request_id:
        raise HTTPException(400, "Invalid request ID")
    ref = db.collection("handover_logs").document(request_id)
    @firestore.transactional
    def update(tx):
        snap = ref.get(transaction=tx)
        if not snap.exists:
            raise HTTPException(404, "Request not found")
        data = snap.to_dict() or {}
        if data.get("parentId") != parent["parent_id"]:
            raise HTTPException(403, "Not your request")
        if data.get("status") != "approved":
            raise HTTPException(409, "Request is not approved")
        if data.get("requestSource") != "parent":
            raise HTTPException(403, "Not a parent pickup request")
        changed = data.get("parentOnWay") is not True
        tx.update(ref, {"parentOnWay": True, "parentOnWayAt": firestore.SERVER_TIMESTAMP,
                        "pickupDelayMinutes": minutes, "pickupTimeLabel": label,
                        "pickupExpectedAt": expected_at})
        return data, changed
    data, changed = update(db.transaction())
    if changed:
        try:
            for user in db.collection("users").where("role", "==", "admin").stream():
                if (user.to_dict() or {}).get("status") != "active":
                    continue
                db.collection("admin_notifications").document(f"{request_id}_{user.id}_on_way").set({
                    "adminId": user.id, "type": "parent_on_way", "title": "ولي الأمر في الطريق",
                    "body": f"ولي أمر {data.get('childName') or 'الطفل'} في الطريق للاستلام",
                    "childId": data["childId"], "requestId": request_id,
                    "isRead": False, "createdAt": firestore.SERVER_TIMESTAMP,
                })
        except Exception:
            logger.exception("Admin arrival notification failed")
    return {"success": True, "parentOnWay": True}


@app.post("/admin/handover/{request_id}/confirm-delivery")
def staff_confirm_delivery(
    request_id: str,
    staff=Depends(require_admin),
):
    if not request_id or "/" in request_id:
        raise HTTPException(400, "Invalid request ID")
    ref = db.collection("handover_logs").document(request_id)
    @firestore.transactional
    def update(tx):
        snap = ref.get(transaction=tx)
        if not snap.exists:
            raise HTTPException(404, "Request not found")
        data = snap.to_dict() or {}
        if data.get("requestSource") != "parent":
            raise HTTPException(403, "Not a parent pickup request")
        if data.get("status") != "approved":
            raise HTTPException(409, "Only approved requests can be handed over")
        if data.get("faceVerificationStatus") != "matched" or not data.get("verificationLogId"):
            raise HTTPException(403, "Verified parent pickup required")
        tx.update(ref, {
            "staffDeliveryConfirmed": True,
            "staffDeliveryConfirmedBy": staff["uid"],
            "staffDeliveryConfirmedAt": firestore.SERVER_TIMESTAMP,
            "status": "awaiting_parent_confirmation",
        })
        return data
    data = update(db.transaction())
    try:
        notify_parent_pickup(request_id, data["parentId"], data["childId"],
                             data.get("childName") or "طفلك", "confirm_delivery")
    except Exception:
        logger.exception("Parent confirmation notification failed")
    return {"success": True, "status": "awaiting_parent_confirmation"}


@app.post("/parent/handover/{request_id}/confirm-receipt")
def parent_confirm_receipt(request_id: str, parent=Depends(require_parent)):
    if not request_id or "/" in request_id:
        raise HTTPException(400, "Invalid request ID")
    ref = db.collection("handover_logs").document(request_id)
    @firestore.transactional
    def update(tx):
        snap = ref.get(transaction=tx)
        if not snap.exists:
            raise HTTPException(404, "Request not found")
        data = snap.to_dict() or {}
        if data.get("parentId") != parent["parent_id"]:
            raise HTTPException(403, "Not your request")
        delivery_confirmed = (
            data.get("staffDeliveryConfirmed") is True
            or (
                data.get("physicallyHandedOver") is True
                and data.get("deliveryConfirmedAt") is not None
                and bool(data.get("deliveryConfirmedBy"))
            )
        )
        if data.get("status") != "awaiting_parent_confirmation" or not delivery_confirmed:
            raise HTTPException(409, "Staff must confirm delivery first")
        tx.update(ref, {"parentReceiptConfirmed": True, "parentReceiptConfirmedBy": parent["uid"],
                        "parentReceiptConfirmedAt": firestore.SERVER_TIMESTAMP,
                        "status": "completed", "completedAt": firestore.SERVER_TIMESTAMP})
        return data
    data = update(db.transaction())
    try:
        notify_parent_pickup(request_id, data["parentId"], data["childId"],
                             data.get("childName") or "طفلك", "completed")
    except Exception:
        logger.exception("Completion notification failed")
    return {"success": True, "status": "completed"}


@app.post("/parent/request-pickup")
async def parent_request_pickup(
    child_id: str = Form(...),
    file: UploadFile = File(...),
    parent=Depends(require_parent),
):
    parent_id = parent["parent_id"]
    uid = parent["uid"]
    if not child_id or "/" in child_id:
        raise HTTPException(400, "Invalid child ID")
    child_doc = db.collection("children").document(child_id).get()
    if not child_doc.exists:
        raise HTTPException(404, "Child not found")
    child = child_doc.to_dict() or {}
    if child.get("parentId") != parent_id:
        raise HTTPException(403, "Child not linked to this parent")
    if child.get("status") != "active":
        raise HTTPException(403, "Child inactive")
    if parent["parent"].get("biometricConsent") is not True:
        raise HTTPException(403, "Biometric consent required")
    references = get_parent_embeddings(parent_id)
    if not references:
        raise HTTPException(422, "Parent face not enrolled")
    started = time.perf_counter()
    threshold = get_threshold()
    try:
        probe = await extract_face_embedding(file)
    except HTTPException as exc:
        duration_ms = round((time.perf_counter() - started) * 1000, 2)
        create_verification_log(
            staff_uid=uid, parent_id=parent_id, child_id=child_id,
            threshold=threshold, duration_ms=duration_ms, matched=False,
            is_test_data=False, verification_type="parent_pickup",
            reason=str(exc.detail),
        )
        raise
    score = max(float(np.dot(probe, ref)) for ref in references)
    matched = score >= threshold
    duration_ms = round((time.perf_counter() - started) * 1000, 2)
    verification_id = create_verification_log(
        staff_uid=uid, parent_id=parent_id, child_id=child_id,
        score=score, threshold=threshold, duration_ms=duration_ms,
        matched=matched, is_test_data=False,
        verification_type="parent_pickup",
    )
    if not matched:
        log_event(
            "face_verification_rejected",
            uid,
            childId=child_id,
            parentId=parent_id,
            isTestData=False,
        )
        return {
            "success": False,
            "verified": False,
            "best_score": round(score, 4),
            "threshold": threshold,
            "message": "Face does not match registered parent",
        }
    # One immutable document per request; the per-child pointer serializes
    # concurrent parent submissions and prevents duplicate pending requests.
    handovers = db.collection("handover_logs")
    active_ref = db.collection("parent_pickup_active").document(child_id)
    legacy_ref = handovers.document("parent_pickup_" + child_id)
    request_ref = handovers.document()
    transaction = db.transaction()
    @firestore.transactional
    def create_request(tx):
        active_doc = active_ref.get(transaction=tx)
        active_data = active_doc.to_dict() or {} if active_doc.exists else {}
        previous_id = active_data.get("requestId")
        # Read all documents before making any transactional writes.
        previous_doc = None
        if isinstance(previous_id, str) and previous_id:
            previous_doc = handovers.document(previous_id).get(transaction=tx)
        legacy_doc = legacy_ref.get(transaction=tx)
        if previous_doc is not None and previous_doc.exists:
            previous = previous_doc.to_dict() or {}
            if previous.get("status") in ("pending_review", "approved", "awaiting_parent_confirmation"):
                raise HTTPException(409, "An active pickup request already exists")
        # Preserve and respect pending requests created by the old backend.
        if legacy_doc.exists:
            legacy = legacy_doc.to_dict() or {}
            if legacy.get("status") in ("pending_review", "approved", "awaiting_parent_confirmation"):
                raise HTTPException(409, "An active pickup request already exists")
        tx.create(request_ref, {
            "childId": child_id,
            "childName": child.get("fullName") or child.get("name") or child_id,
            "parentId": parent_id,
            "requestedBy": uid,
            "requestSource": "parent",
            "status": "pending_review",
            "faceVerificationStatus": "matched",
            "faceSimilarityScore": round(score, 4),
            "faceThreshold": threshold,
            "verificationMethod": "insightface",
            "verificationLogId": verification_id,
            "createdAt": firestore.SERVER_TIMESTAMP,
            "reviewedBy": None,
            "reviewedAt": None,
        })
        tx.set(active_ref, {
            "requestId": request_ref.id,
            "childId": child_id,
            "updatedAt": firestore.SERVER_TIMESTAMP,
        })
    create_request(transaction)
    # Notification failure must not cancel an already-created pickup request.
    try:
        notify_admins_new_pickup(
            request_ref.id,
            child.get("fullName") or child.get("name") or child_id,
            child_id,
        )
    except Exception:
        logger.exception("Could not publish pickup notification")
    return {
        "success": True,
        "verified": True,
        "request_id": request_ref.id,
        "status": "pending_review",
        "best_score": round(score, 4),
        "threshold": threshold,
    }
@app.post("/admin/handover/{request_id}/decision")
def admin_handover_decision(
    request_id: str,
    decision: str = Form(...),
    staff=Depends(require_admin),
):
    if not request_id or "/" in request_id:
        raise HTTPException(400, "Invalid request ID")
    if decision not in ("approved", "rejected"):
        raise HTTPException(400, "Invalid decision")
    ref = db.collection("handover_logs").document(request_id)
    transaction = db.transaction()
    @firestore.transactional
    def update_request(tx):
        snapshot = ref.get(transaction=tx)
        if not snapshot.exists:
            raise HTTPException(404, "Request not found")
        data = snapshot.to_dict() or {}
        if data.get("requestSource") != "parent":
            raise HTTPException(403, "Not a parent pickup request")
        if data.get("status") != "pending_review":
            raise HTTPException(409, "Request already reviewed")
        if decision == "approved" and (data.get("faceVerificationStatus") != "matched" or not data.get("verificationLogId")):
            raise HTTPException(403, "Verified parent pickup required")
        tx.update(ref, {
            "status": decision,
            "reviewedBy": staff["uid"],
            "reviewedAt": firestore.SERVER_TIMESTAMP,
        })
    update_request(transaction)
    try:
        data = ref.get().to_dict() or {}
        notify_parent_pickup(request_id, data["parentId"], data["childId"],
                             data.get("childName") or "طفلك", decision)
    except Exception:
        logger.exception("Parent decision notification failed")
    return {"success": True, "status": decision}


# ============================================================
# Parent / administration chat messages
# ============================================================
@app.post("/parent/messages/send")
def parent_send_message(
    message: str = Form(...),
    parent=Depends(require_parent),
):
    body = message.strip()
    if not body or len(body) > 1000:
        raise HTTPException(400, "Message must contain 1-1000 characters")
    ref = db.collection("admin_messages").document()
    ref.set({
        "parentId": parent["parent_id"],
        "senderRole": "parent",
        "senderUid": parent["uid"],
        "message": body,
        "readByAdmin": False,
        "createdAt": firestore.SERVER_TIMESTAMP,
    })
    return {"success": True, "message_id": ref.id}


@app.post("/admin/messages/send")
def admin_send_message(
    parent_id: str = Form(...),
    message: str = Form(...),
    staff=Depends(require_admin),
):
    parent_id = parent_id.strip()
    body = message.strip()
    if not parent_id or "/" in parent_id:
        raise HTTPException(400, "Invalid parent ID")
    if not body or len(body) > 1000:
        raise HTTPException(400, "Message must contain 1-1000 characters")
    parent_doc = db.collection("parents").document(parent_id).get()
    if not parent_doc.exists or (parent_doc.to_dict() or {}).get("status") != "active":
        raise HTTPException(404, "Active parent not found")
    ref = db.collection("admin_messages").document()
    ref.set({
        "parentId": parent_id,
        "senderRole": "admin",
        "senderUid": staff["uid"],
        "message": body,
        "readByAdmin": True,
        "createdAt": firestore.SERVER_TIMESTAMP,
    })
    return {"success": True, "message_id": ref.id}
