# Phase 1 — Dataset & Face Recognition

Implemented flow:
1. Camera frames are passed to Google ML Kit Face Detection.
2. The detected face bounding box is cropped and resized to 112x112.
3. RGB pixels are normalized to [-1, 1].
4. MobileFaceNet (`assets/models/mobilefacenet.tflite`) produces a 192-value embedding.
5. Enrollment captures 5 spaced samples/angles per guardian.
6. Verification compares a new embedding against all saved guardian samples using cosine similarity.
7. Current default threshold is **0.65**. This is intentionally centralized in `FaceMatcher` and must be calibrated using real validation images from the nursery environment.
8. Result is explicit MATCH / NO MATCH.

## Dataset recommendation for threshold calibration
Keep validation data outside the app repository (do not commit children's/guardians' biometric images):

```
dataset/
  parent_001/
    enroll_01.jpg ... enroll_05.jpg
    test_same_01.jpg ...
  parent_002/
    ...
  impostors/
    ...
```

Choose the threshold by measuring genuine-pair and impostor-pair cosine scores, then selecting the operating point appropriate to the nursery's security requirement. Do not claim 0.65 is universally optimal without this calibration.

# Phase 3 — Registration & Face Enrollment

Firestore schema used by the app:

```
children/{childId}
  name
  authorizedParentIds: [parentId, ...]

parents/{parentId}
  name
  childIds: [childId, ...]

parents/{parentId}/faceEmbeddings/{embeddingId}
  parentId
  vector: [192 doubles]
  dimension: 192
  createdAt
```

Implemented checks:
- Create/update child.
- Create/update guardian.
- Link guardian to child in both directions.
- Save multiple face embeddings under `parentId`.
- Retrieve embeddings from Firestore.
- Compare a new live face against stored embeddings.
- Final authorization requires **both** biometric MATCH and `parentId` being linked to `childId`.

## Firestore security note
Biometric embeddings are sensitive data. Production Firestore rules should deny direct unauthenticated reads/writes and only allow nursery staff/backend roles that need access. The demo code focuses on the requested data flow; authentication/role rules should be completed before production deployment.
