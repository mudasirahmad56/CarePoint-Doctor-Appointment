# CarePoint – Deployment, Security, and Testing Guide

## 1. Firestore Security Rules Verification Matrix

Security rules live in [firestore.rules](firestore.rules) and are referenced in [firebase.json](firebase.json).

| Resource | Patient | Assigned Doctor | Other Doctor | Admin |
|---|---|---|---|---|
| `admins/{uid}` | Own doc `get` only (no write) | Own doc `get` only (no write) | Own doc `get` only (no write) | Verified via `admins/{uid}` or `admin: true` claim |
| `users/{uid}` | Read/update own profile (`role` & `isActive` locked) | Read/update own profile (`role` & `isActive` locked) | Denied | Read all, update `isActive` |
| `doctors/{uid}` | Read `approved` doctors only | Read/update own profile (`verificationStatus` & `pmdcNumber` locked) | Read `approved` only | Read all, approve/reject |
| `appointments/{id}` | Create `pending` (`paymentStatus: unpaid`), cancel, reschedule, mark `hasReview` | Read own, `pending` -> `accepted`/`rejected`, `accepted` -> `completed`, mark `hasPrescription` | Denied | Read all, cancel any |
| `appointment_slots/{slotId}` | Create only if `!exists(...)`; delete own | Delete slot on reject | Denied | Delete any |
| `prescriptions/{apptId}` | Read own | Create/update for own `accepted`/`completed` appointment | Denied | Read all |
| `reviews/{apptId}` | Create once for own `accepted`/`completed` appointment | Read | Read | Read |
| `notifications/{id}` | Read/mark-read/delete own | Read/mark-read/delete own | Read/mark-read/delete own | Read/mark-read/delete own |

---

## 2. Automated Test Coverage (`test/widget_test.dart`)

- **Fee formatting & validation (`FeeHelper`)**: numeric/prefixed PKR formatting and `"Contact Clinic"` fallback for missing, empty, or non-positive values.
- **Phone validation (`PhoneHelper`)**: local/international phone validation and `tel:` normalization.
- **Scheduling (`ScheduleHelper`)**: deterministic slot keys, past-slot detection, and smart slot generation with custom durations & break windows.
- **Models**: `Doctor.fromFirestore` (schedule + blocked dates + rating aggregates), `AppointmentRecord` (cancel, reschedule, review, upcoming reminder, completed status, formatted receipt text), `Prescription`, `DoctorReview`, and `AppNotification`.
- **Widgets**: `RoleSelectionScreen`, `DoctorCard` fee & Contact Clinic rendering, `DoctorDetailsScreen` missing-phone feedback & reviews list, `HomeTab` reminder banner & unread badge, `DoctorsTab` search filtering.

---

## 3. Firebase Console & Deployment Steps

1. **Deploy Firestore Rules**:
   ```bash
   firebase deploy --only firestore:rules
   ```
2. **Provision Trusted Admin Account**:
   - Create an admin user in **Firebase Console → Authentication** and `users/{uid}` with `role: "admin"`.
   - Create `admins/{uid}` (e.g. `{ "enabled": true }`) in Firestore or set custom claim `{ "admin": true }` using Firebase Admin SDK.
3. **Build Web / Android Artifacts**:
   ```bash
   flutter analyze
   flutter test
   flutter build web
   flutter build apk --release
   flutter build appbundle --release
   ```
4. **Optional Production Extensions (Credentials Required)**:
   - **FCM Push Notifications**: Add `firebase_messaging`, configure APNs/FCM keys in Firebase Console, and deploy a Cloud Function trigger on `notifications/{id}`.
   - **Online Payments**: Integrate your merchant payment gateway (e.g., Stripe, JazzCash, EasyPaisa) with server-side webhook verification before updating `paymentStatus` to `'paid'`.
