# CarePoint – Doctor Appointment App

**CarePoint** is a Flutter-based Doctor Appointment Booking System powered by Firebase Authentication and Cloud Firestore, designed with separate real-time experiences for **Patients**, **Doctors**, and **Administrators**.

---

## Key Features

### Patient Module
- Patient registration (with full name, email, validated phone number) and login.
- Editable patient profile (`users/{uid}`) including phone number, age, gender, blood group, address, and emergency contact.
- Browse verified doctors with live search and specialty/city filters.
- View full doctor profiles (qualification, hospital, city, experience, working days, fee).
- **Consultation Fee & Contact Clinic**: displays formatted `PKR` consultation fees consistently, or a clickable **Contact Clinic** button that validates and opens the phone dialer (`tel:`) or shows clear feedback if no clinic phone number is available.
- **Schedule-Aware Atomic Booking**: selects available working days, hides past/already-booked time slots in real time, and reserves slots using a Firestore transaction (`appointment_slots`) to prevent double booking.
- Track appointments in real time (**All**, **Pending**, **Accepted**, **History**), view full appointment details, and cancel eligible bookings (automatically releasing the slot).

### Doctor Module
- Doctor registration with PMDC number, qualification, specialty, hospital, city, clinic phone, and optional consultation fee.
- Pending / Approved / Rejected verification gating (`DoctorApprovalScreen`).
- Tabbed **Doctor Dashboard** with **Pending**, **Accepted**, **Rejected**, **History**, and **Schedule & Profile** sections.
- Displays full patient information (name, email, clickable phone number) and visit notes.
- Accept or Reject pending appointments with optional rejection reasons and atomic slot release.
- Manage working days, available time slots, clinic phone, consultation fee, and clinic bio.

### Administrator Module
- Dedicated Admin Login guarded by trusted authorization (`admin: true` Firebase Auth custom claim or server-managed `admins/{uid}` document — never a client-editable role field).
- Platform statistics overview (total patients, total/approved/pending doctors, total/pending/accepted appointments).
- Search and filter Doctors, Patients, and Appointments.
- Review full doctor profiles and Approve/Reject verification requests.
- Suspend/reactivate user accounts and manage appointments.

---

## Project Structure

```text
lib/
├── main.dart                                  # App entry point, theme wiring, AuthGate
├── auth_screen.dart                           # RoleSelectionScreen & AuthScreen
├── firebase_options.dart                      # FlutterFire configuration
├── theme/
│   └── app_theme.dart                         # Material 3 healthcare blue & white theme
├── models/
│   ├── doctor.dart                            # Doctor model & schedule/fee helpers
│   ├── patient_profile.dart                   # PatientProfile model
│   └── appointment.dart                       # AppointmentRecord model
├── services/
│   └── firestore_service.dart                 # Streams & atomic Firestore transactions
├── utils/
│   ├── formatters.dart                        # FeeHelper, PhoneHelper, ScheduleHelper
│   └── phone_launcher.dart                    # Cross-platform phone dialer helper
├── widgets/
│   ├── carepoint_widgets.dart                 # DoctorCard, StatusBadge, ConsultationFeePill, EmptyStateCard
│   └── appointment_detail_sheet.dart          # Shared appointment detail modal
└── screens/
    ├── patient/
    │   ├── patient_main_screen.dart           # HomeTab, DoctorsTab, AppointmentsTab, ProfileTab
    │   ├── doctor_details_screen.dart         # Full doctor & clinic profile + Contact Clinic
    │   ├── booking_screen.dart                # Real-time slot availability & booking
    │   └── patient_profile_edit_screen.dart   # Edit patient personal & contact details
    ├── doctor/
    │   └── doctor_dashboard.dart              # Tabbed appointments + schedule & clinic editor
    └── admin/
        └── admin_dashboard.dart               # Overview stats, doctor verification, user & booking management
```

---

## Firebase Console Setup Required

Before running in production or testing all roles on a live Firebase project:

1. **Deploy Firestore Security Rules**:
   - Deploy `firestore.rules` (configured in `firebase.json`) using Firebase CLI (`firebase deploy --only firestore:rules`) or paste `firestore.rules` into **Firebase Console → Firestore Database → Rules**.
2. **Authorize Administrator Accounts Securely**:
   - Create the admin user in **Firebase Console → Authentication** and create `users/{uid}` with `role: "admin"`.
   - Grant trusted admin authorization using either:
     - **Option A (No server code needed)**: Create a document in Firestore `admins/{adminUid}` (e.g. `{ "enabled": true }`).
     - **Option B (Recommended for production)**: Set Firebase Auth custom claim `{ "admin": true }` via Firebase Admin SDK.
   - Note: Signing in as an admin without either `admins/{uid}` or the `admin: true` claim will display your UID and exact authorization steps rather than granting access.
3. **Optional Phase 5 Integrations (Require Your Credentials)**:
   - **Push Notifications (FCM)**: Add `firebase_messaging`, configure APNs/Android notification channels in Firebase Console, and deploy a Cloud Function to send push notifications when appointment status changes.
   - **Online Payments**: Configure a real payment provider (e.g., Stripe, JazzCash, EasyPaisa) with server-side webhook verification before updating `paymentStatus` to `'paid'`. Until configured, CarePoint clearly labels fees as payable at the clinic.

---

## Running & Testing

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```
