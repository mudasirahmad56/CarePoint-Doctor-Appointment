# CarePoint – Doctor Appointment Booking System

**CarePoint** is a complete Flutter and Firebase Healthcare Appointment Booking System built with Flutter, Dart, Firebase Authentication, and Cloud Firestore, delivering dedicated real-time experiences for **Patients**, **Doctors**, and **Administrators**.

---

## Core & Advanced Features

### Patient Module
- **Authentication & Profile**: Patient registration (name, email, validated phone number) and editable personal/health profile (`users/{uid}` — phone, age, gender, blood group, address, emergency contact).
- **Doctor Discovery**: Live search by name, specialty, hospital, or city, plus interactive specialty and city filters.
- **Consultation Fee & Contact Clinic**: Displays formatted `PKR` consultation fees consistently across cards, details, booking, and history, or a clickable **Contact Clinic** action that validates clinic phone numbers and launches the phone dialer (`tel:`), showing clear feedback if a clinic has not provided a phone number.
- **Schedule-Aware Atomic Booking**: Respects doctor working days and blocked/leave dates, disables past or already-booked slots in real time, and reserves slots via a Cloud Firestore transaction (`appointment_slots`) to prevent double booking.
- **Appointment Management**: Filterable real-time views (**All**, **Pending**, **Accepted**, **History**), detailed appointment sheets, atomic **Rescheduling**, and **Cancellation** (releasing the slot lock).
- **Digital Prescriptions, Reviews & Billing**: View issued digital prescriptions (`My Prescriptions`), rate & review accepted consultations (1–5 stars), view upcoming appointment reminder banners and in-app notifications, and inspect saved consultation fee / clinic-settlement history (`Consultation Fees & Billing`).

### Doctor Module
- **Verification Workflow**: Registration with PMDC number, qualification, specialty, hospital, city, clinic phone, and optional fee, gated by `Pending`, `Approved`, and `Rejected` verification states.
- **Appointment Management**: Tabbed dashboard for **Pending**, **Accepted**, **Rejected**, **History**, and **Schedule** views, displaying patient name, email, clickable phone number, visit notes, and fee.
- **Accept / Reject & Digital Prescriptions**: Atomic accept/reject actions (with optional rejection reason and automatic slot release on rejection) plus a **Digital Prescription Editor** for accepted appointments.
- **Availability Calendar & Clinic Profile**: Configure working weekdays, available daily time slots, specific blocked/leave dates (`blockedDates`), clinic phone, consultation fee, and bio.
- **Reminders & Notifications**: Real-time unread notification center and upcoming 48-hour appointment reminder banner.

### Administrator Module
- **Trusted Authorization**: Guarded by Firebase Auth custom claim (`admin: true`) or server-managed `admins/{uid}` document — never a user-editable `users/{uid}.role` field.
- **Overview & Doctor Verification**: Platform stats (total patients, total/approved/pending doctors, total/pending/accepted appointments) and full doctor profile review with Approve/Reject actions.
- **User & Booking Oversight**: Search and filter Doctors, Patients (including suspend/reactivate account control), and Appointments (with admin cancellation + slot release).
- **Analytics & Reports**: Visual appointment status breakdown, prescription counts, top booked specialties, most booked doctors, and scheduled consultation fee summaries.

---

## Project Architecture & Firestore Collections

```text
lib/
├── main.dart                                  # App entry point, Material 3 theme, AuthGate
├── auth_screen.dart                           # RoleSelectionScreen & AuthScreen
├── firebase_options.dart                      # FlutterFire configuration
├── theme/app_theme.dart                       # Shared blue-and-white healthcare theme
├── models/                                    # Doctor, PatientProfile, AppointmentRecord, Prescription, DoctorReview, AppNotification
├── services/firestore_service.dart            # Real-time streams & atomic Firestore transactions
├── utils/
│   ├── formatters.dart                        # FeeHelper, PhoneHelper, ScheduleHelper
│   └── phone_launcher.dart                    # Cross-platform phone dialer launcher
├── widgets/
│   ├── carepoint_widgets.dart                 # DoctorCard, StatusBadge, ConsultationFeePill, EmptyStateCard, InfoRow
│   └── appointment_detail_sheet.dart          # Shared modal detail sheet for all roles
└── screens/
    ├── patient/                               # MainScreen, HomeTab, DoctorsTab, AppointmentsTab, ProfileTab, DoctorDetailsScreen, BookingScreen, RescheduleScreen, PatientProfileEditScreen, ReviewDialog, BillingHistoryScreen
    ├── doctor/                                # DoctorDashboard + Schedule & Profile editor
    ├── admin/                                 # AdminDashboard + Analytics & Reports
    └── shared/                                # NotificationsScreen, PrescriptionEditorScreen, PrescriptionViewScreen, PatientPrescriptionsScreen
```

### Firestore Collections
- `users/{uid}` — Patient, doctor, and admin profile records (`role`, `isActive`, `phone`, personal info).
- `admins/{uid}` — Trusted admin registry (read-only for owner; created exclusively via Firebase Console / Admin SDK).
- `doctors/{uid}` — Doctor profiles (`doctorId == uid == appointment.doctorId`), schedules (`availableDays`, `availableTimeSlots`, `blockedDates`), and rating aggregates (`rating`, `averageRating`, `ratingCount`).
- `appointments/{id}` — Booking records linking `patientId`, `doctorId`, `slotId`, `status`, `fee`, `paymentStatus`, `hasPrescription`, and `hasReview`. Consultation billing/payment fields are stored here; there is no separate billing collection.
- `appointment_slots/{doctorId}_{dateKey}_{slotSlug}` — Transactionally locked schedule metadata. New documents omit `patientId`; legacy documents may still contain it.
- `prescriptions/{appointmentId}` — Digital prescriptions issued by the assigned doctor for accepted or completed appointments.
- `reviews/{appointmentId}` — One patient review per accepted or completed appointment.
- `notifications/{id}` — In-app notifications tied to an appointment and its authorized participants.

The rules restrict patient and doctor appointment reads to participants, prescription reads to the matching patient/doctor or a trusted administrator, review reads to signed-in users, and notification reads to recipients. Slot metadata is readable by signed-in users for availability; migrate legacy slot documents to remove their `patientId` field before treating that identifier as private.

---

## Firebase Console Configuration

1. **Deploy Firestore Security Rules**:
   - Deploy `firestore.rules` (referenced in `firebase.json`) via Firebase CLI:
     ```bash
     firebase deploy --only firestore:rules
     ```
     Or copy `firestore.rules` into **Firebase Console → Firestore Database → Rules**.
2. **Authorize Administrator Account(s)**:
   - Create the admin user in **Firebase Console → Authentication** and create `users/{uid}` with `role: "admin"`.
   - Grant trusted authorization via either:
     - Creating a document at `admins/{adminUid}` (e.g. `{ "enabled": true }`) in Firestore, **or**
     - Setting the Firebase Auth custom claim `{ "admin": true }` using the Firebase Admin SDK.
3. **Optional Future Integrations (Require Credentials)**:
   - **OS Push Notifications (FCM)**: Add `firebase_messaging`, configure APNs/Android push credentials in Firebase Console, and deploy a Cloud Function triggered on `notifications/{id}` or `appointments/{id}`.
   - **Online Payment Provider**: Configure merchant credentials (e.g., Stripe, JazzCash, EasyPaisa) and server-side webhook verification before updating `paymentStatus` to `'paid'`. Until configured, CarePoint accurately displays saved consultation fees as **Pay at Clinic**.

---

## Verification & Commands

```bash
flutter pub get
dart format lib test
flutter analyze
flutter test
flutter build web
```

Firestore rules are tested separately against the local Emulator Suite:

```bash
npm install
npm run test:firestore-rules
```

This command uses the emulator-only project ID `demo-carepoint-rules`; it does not deploy rules or access the configured production project. It requires Firebase CLI, JDK 21 or later, and Node.js 24.12 or later.

Legacy slot cleanup is available in `scripts/migrate_legacy_appointment_slots.mjs`. It requires an explicit `--project=<project-id>` and is dry-run by default. To write, both `--apply` and `--confirm-project=<same-project-id>` are required. The emulator test exercises the write path; no production migration has been run. Review the dry-run output and select the intended Firebase project carefully before any manual use, as the script uses Firebase Admin credentials outside the emulator.

See [DEPLOYMENT_AND_TESTING.md](DEPLOYMENT_AND_TESTING.md) for the Firestore Security Rules matrix, automated test summary, and Android/Web release steps.
