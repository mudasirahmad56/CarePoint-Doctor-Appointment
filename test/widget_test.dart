import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:doctor_appointment_app/auth_screen.dart';
import 'package:doctor_appointment_app/models/app_notification.dart';
import 'package:doctor_appointment_app/models/appointment.dart';
import 'package:doctor_appointment_app/models/doctor.dart';
import 'package:doctor_appointment_app/models/patient_profile.dart';
import 'package:doctor_appointment_app/models/prescription.dart';
import 'package:doctor_appointment_app/models/review.dart';
import 'package:doctor_appointment_app/screens/patient/doctor_details_screen.dart';
import 'package:doctor_appointment_app/screens/patient/patient_main_screen.dart';
import 'package:doctor_appointment_app/screens/patient/patient_profile_edit_screen.dart';
import 'package:doctor_appointment_app/screens/shared/prescription_screens.dart';
import 'package:doctor_appointment_app/screens/shared/role_profile_screens.dart';
import 'package:doctor_appointment_app/services/firestore_service.dart';
import 'package:doctor_appointment_app/services/doctor_personal_info_service.dart';
import 'package:doctor_appointment_app/services/profile_image_service.dart';
import 'package:doctor_appointment_app/theme/app_theme.dart';
import 'package:doctor_appointment_app/utils/formatters.dart';
import 'package:doctor_appointment_app/widgets/carepoint_widgets.dart';
import 'package:doctor_appointment_app/widgets/profile_photo_picker.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthUser extends Fake implements User {
  _FakeAuthUser({required this.uid, this.displayName, this.email});

  @override
  final String uid;
  @override
  final String? displayName;
  @override
  final String? email;
  @override
  String? get phoneNumber => null;
  @override
  String? get photoURL => null;
  @override
  Future<void> updateDisplayName(String? displayName) async {}
}

class _FakeFirebaseAuth extends Fake implements FirebaseAuth {
  _FakeFirebaseAuth(this._user);

  final User? _user;

  @override
  User? get currentUser => _user;
}

final _samplePngBytes = Uint8List.fromList(const [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ProfileImageService.clearMemoryCache();
  });

  group('FeeHelper', () {
    test('formats valid numeric and prefixed fees consistently', () {
      expect(FeeHelper.hasValidFee('2000'), isTrue);
      expect(FeeHelper.formatFee('2000'), 'PKR 2,000');
      expect(FeeHelper.formatFee('Rs. 1,500'), 'PKR 1,500');
      expect(FeeHelper.formatFee(2500), 'PKR 2,500');
    });

    test('returns Contact Clinic when fee is missing or non-positive', () {
      expect(FeeHelper.hasValidFee(null), isFalse);
      expect(FeeHelper.hasValidFee(''), isFalse);
      expect(FeeHelper.hasValidFee('0'), isFalse);
      expect(FeeHelper.hasValidFee('Contact clinic'), isFalse);
      expect(FeeHelper.formatFee(''), 'Contact Clinic');
      expect(FeeHelper.formatFee(null), 'Contact Clinic');
    });
  });

  group('PhoneHelper', () {
    test('validates and normalizes clinic and patient phone numbers', () {
      expect(PhoneHelper.isValid('+92 300 1234567'), isTrue);
      expect(PhoneHelper.isValid('0300-1234567'), isTrue);
      expect(PhoneHelper.normalize('+92 300-1234567'), '+923001234567');
      expect(PhoneHelper.isValid('12345'), isFalse);
      expect(PhoneHelper.isValid('abc-1234567'), isFalse);
    });
  });

  group('ScheduleHelper', () {
    test('builds deterministic slot keys and detects past slots', () {
      final date = DateTime(2026, 12, 1);
      expect(ScheduleHelper.toDateKey(date), '2026-12-01');
      expect(
        ScheduleHelper.buildSlotId('doc123', '2026-12-01', '09:00 AM'),
        'doc123_2026-12-01_09_00_AM',
      );
      expect(ScheduleHelper.parseTimeToMinutes('02:00 PM'), 14 * 60);

      final now = DateTime(2026, 12, 1, 11, 30);
      expect(ScheduleHelper.isSlotInPast(date, '09:00 AM', now: now), isTrue);
      expect(ScheduleHelper.isSlotInPast(date, '02:00 PM', now: now), isFalse);
    });

    test('generates time slots honoring duration and break window', () {
      final slots = ScheduleHelper.generateTimeSlots(
        startTime: '09:00 AM',
        endTime: '02:00 PM',
        durationMinutes: 60,
        breakStart: '12:00 PM',
        breakEnd: '01:00 PM',
      );
      expect(slots, ['09:00 AM', '10:00 AM', '11:00 AM', '01:00 PM']);

      final halfHourSlots = ScheduleHelper.generateTimeSlots(
        startTime: '09:00 AM',
        endTime: '11:00 AM',
        durationMinutes: 30,
      );
      expect(halfHourSlots, ['09:00 AM', '09:30 AM', '10:00 AM', '10:30 AM']);
    });
  });

  group('Models', () {
    test('Doctor.fromFirestore preserves uid, schedule, and blocked dates', () {
      final doctor = Doctor.fromFirestore('doc_uid_1', {
        'name': 'Dr. Sarah Ahmed',
        'specialty': 'Cardiologist',
        'hospital': 'City Care Hospital',
        'city': 'Lahore',
        'fee': '2000',
        'clinicPhone': '+923001234567',
        'verificationStatus': 'approved',
        'availableDays': ['Mon', 'Wed', 'Fri'],
        'blockedDates': ['2026-12-04'],
        'ratingCount': 4,
        'averageRating': 4.75,
        'rating': '4.8',
      });

      expect(doctor.id, 'doc_uid_1');
      expect(doctor.formattedFee, 'PKR 2,000');
      expect(doctor.hasClinicPhone, isTrue);
      expect(doctor.ratingCount, 4);
      expect(doctor.averageRating, 4.75);
      expect(doctor.rating, '4.8');
      // 2026-12-04 is a Friday, but blocked via blockedDates.
      expect(doctor.isDateBlocked(DateTime(2026, 12, 4)), isTrue);
      expect(doctor.isAvailableOnDay(DateTime(2026, 12, 4)), isFalse);
      // 2026-12-02 is a Wednesday and not blocked.
      expect(doctor.isAvailableOnDay(DateTime(2026, 12, 2)), isTrue);
    });

    test(
      'AppointmentRecord tracks cancel, reschedule, review, and reminder state',
      () {
        final tomorrow = DateTime.now().add(const Duration(days: 1));
        final appt = AppointmentRecord.fromFirestore('appt_1', {
          'patientId': 'p1',
          'patientName': 'Ayesha Khan',
          'patientEmail': 'ayesha@example.com',
          'patientPhone': '03001112233',
          'doctorId': 'd1',
          'doctorName': 'Dr. Ali',
          'doctorSpecialty': 'Neurologist',
          'appointmentDate': Timestamp.fromDate(tomorrow),
          'appointmentTime': '10:00 AM',
          'status': 'accepted',
          'fee': '',
          'hasPrescription': true,
          'hasReview': false,
        });

        expect(appt.canPatientCancel, isTrue);
        expect(appt.canPatientReschedule, isTrue);
        expect(appt.canPatientReview, isTrue);
        expect(appt.isUpcomingSoon, isTrue);
        expect(appt.hasPrescription, isTrue);
        expect(appt.formattedFee, 'Contact Clinic');
        expect(appt.patientName, 'Ayesha Khan');
        expect(appt.patientPhone, '03001112233');

        final completedAppt = AppointmentRecord(
          id: 'appt_2',
          patientId: 'p1',
          patientName: 'Ayesha Khan',
          patientEmail: 'ayesha@example.com',
          doctorId: 'd1',
          doctorName: 'Dr. Ali',
          doctorSpecialty: 'Neurologist',
          appointmentDate: tomorrow,
          dateKey: ScheduleHelper.toDateKey(tomorrow),
          appointmentTime: '11:00 AM',
          status: 'completed',
          rawFee: '2500',
        );
        expect(completedAppt.isCompleted, isTrue);
        expect(completedAppt.canPatientReview, isTrue);
        expect(completedAppt.toReceiptText(), contains('PKR 2,500'));
        expect(completedAppt.toReceiptText(), contains('Pay at Clinic'));
      },
    );

    test(
      'Prescription, DoctorReview, and AppNotification parse Firestore maps',
      () {
        final pres = Prescription.fromFirestore('appt_1', {
          'appointmentId': 'appt_1',
          'patientId': 'p1',
          'patientName': 'Ayesha Khan',
          'doctorId': 'd1',
          'doctorName': 'Dr. Ali',
          'doctorSpecialty': 'Neurologist',
          'diagnosis': 'Migraine',
          'medications': [
            {
              'name': 'Paracetamol 500mg',
              'dosage': '1 tab',
              'frequency': 'Twice daily',
              'duration': '3 days',
            },
          ],
          'advice': 'Stay hydrated',
        });

        expect(pres.diagnosis, 'Migraine');
        expect(pres.medications.length, 1);
        expect(pres.medications.first.name, 'Paracetamol 500mg');

        final review = DoctorReview.fromFirestore('appt_1', {
          'appointmentId': 'appt_1',
          'doctorId': 'd1',
          'patientId': 'p1',
          'patientName': 'Ayesha Khan',
          'rating': 5,
          'comment': 'Very thorough consultation.',
        });
        expect(review.rating, 5);
        expect(review.comment, 'Very thorough consultation.');

        final notif = AppNotification.fromFirestore('n1', {
          'recipientId': 'p1',
          'senderId': 'd1',
          'title': 'Appointment Accepted',
          'body': 'Confirmed for tomorrow.',
          'type': 'appointment_accepted',
          'appointmentId': 'appt_1',
          'isRead': false,
        });
        expect(notif.isRead, isFalse);
        expect(notif.title, 'Appointment Accepted');
      },
    );
  });

  group('Widget tests', () {
    testWidgets(
      'RoleSelectionScreen renders Patient, Doctor, and Admin cards',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme(),
            home: const RoleSelectionScreen(),
          ),
        );

        expect(find.text('Welcome to CarePoint'), findsOneWidget);
        expect(find.text('Continue as Patient'), findsOneWidget);
        expect(find.text('Continue as Doctor'), findsOneWidget);
        expect(find.text('Admin Login'), findsOneWidget);
      },
    );

    testWidgets('DoctorCard shows fee or Contact Clinic appropriately', (
      tester,
    ) async {
      const doctorWithFee = Doctor(
        id: 'd1',
        name: 'Dr. Sarah Ahmed',
        specialty: 'Cardiologist',
        rawFee: '2000',
        hospital: 'Heart Center',
        city: 'Lahore',
        initials: 'SA',
        icon: Icons.favorite,
      );

      const doctorNoFee = Doctor(
        id: 'd2',
        name: 'Dr. Usman Shah',
        specialty: 'Dentist',
        rawFee: '',
        hospital: 'Smile Clinic',
        city: 'Karachi',
        initials: 'US',
        icon: Icons.health_and_safety,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme(),
          home: Scaffold(
            body: Column(
              children: [
                DoctorCard(doctor: doctorWithFee, onTap: () {}),
                DoctorCard(doctor: doctorNoFee, onTap: () {}),
              ],
            ),
          ),
        ),
      );

      expect(find.text('PKR 2,000'), findsOneWidget);
      expect(find.text('Contact Clinic'), findsOneWidget);
    });

    testWidgets(
      'DoctorDetailsScreen Contact Clinic shows helpful message when phone is missing and renders reviews',
      (tester) async {
        const doctorNoPhone = Doctor(
          id: 'd2',
          name: 'Dr. Usman Shah',
          specialty: 'Dentist',
          rawFee: '',
          clinicPhone: '',
          hospital: 'Smile Clinic',
          city: 'Karachi',
          initials: 'US',
          icon: Icons.health_and_safety,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme(),
            home: DoctorDetailsScreen(
              doctor: doctorNoPhone,
              onBook: (_, _, _, _) async {},
              reviewsStream: Stream.value([
                const DoctorReview(
                  id: 'r1',
                  appointmentId: 'a1',
                  doctorId: 'd2',
                  patientId: 'p1',
                  patientName: 'Bilal',
                  rating: 5,
                  comment: 'Great dental care!',
                ),
              ]),
            ),
          ),
        );
        await tester.pump();

        await tester.ensureVisible(
          find.widgetWithText(FilledButton, 'Contact Clinic'),
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Contact Clinic'));
        await tester.pump();

        expect(
          find.text('Smile Clinic has not provided a clinic phone number yet.'),
          findsOneWidget,
        );

        await tester.scrollUntilVisible(
          find.text('Great dental care!'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Great dental care!'), findsOneWidget);
      },
    );

    testWidgets('HomeTab displays upcoming appointment reminder banner', (
      tester,
    ) async {
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final reminderAppt = AppointmentRecord(
        id: 'a1',
        patientId: 'p1',
        patientName: 'Ayesha',
        patientEmail: 'ayesha@example.com',
        doctorId: 'd1',
        doctorName: 'Dr. Sarah Ahmed',
        doctorSpecialty: 'Cardiologist',
        appointmentDate: tomorrow,
        dateKey: ScheduleHelper.toDateKey(tomorrow),
        appointmentTime: '10:00 AM',
        status: 'accepted',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme(),
          home: Scaffold(
            body: HomeTab(
              doctors: const [],
              upcomingReminders: [reminderAppt],
              unreadNotifications: 2,
              onDoctorTap: (_) {},
              onSearchSubmitted: (_) {},
              onSpecialtyTap: (_) {},
              onSeeAll: () {},
            ),
          ),
        ),
      );

      expect(find.text('Upcoming Appointment Reminder'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('DoctorsTab filters doctors by search query', (tester) async {
      const doctors = [
        Doctor(
          id: 'd1',
          name: 'Dr. Sarah Ahmed',
          specialty: 'Cardiologist',
          city: 'Lahore',
          initials: 'SA',
          icon: Icons.favorite,
        ),
        Doctor(
          id: 'd2',
          name: 'Dr. Ali Khan',
          specialty: 'Neurologist',
          city: 'Islamabad',
          initials: 'AK',
          icon: Icons.psychology,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme(),
          home: Scaffold(
            body: DoctorsTab(doctors: doctors, onDoctorTap: (_) {}),
          ),
        ),
      );

      expect(find.text('Dr. Sarah Ahmed'), findsOneWidget);
      expect(find.text('Dr. Ali Khan'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Neuro');
      await tester.pump();

      expect(find.text('Dr. Sarah Ahmed'), findsNothing);
      expect(find.text('Dr. Ali Khan'), findsOneWidget);
    });

    testWidgets(
      'ProfileOptionCard, LogoutCard, and AuthSignOutHelper show confirmation dialog',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme(),
            home: Scaffold(
              body: Builder(
                builder: (context) => Column(
                  children: [
                    ProfileOptionCard(
                      icon: Icons.person_outline_rounded,
                      title: 'Personal Information',
                      subtitle: 'View and edit details',
                      onTap: () {},
                    ),
                    LogoutCard(
                      onTap: () => AuthSignOutHelper.confirmAndSignOut(context),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        expect(find.text('Personal Information'), findsOneWidget);
        expect(find.text('Logout'), findsOneWidget);

        await tester.tap(find.text('Logout'));
        await tester.pumpAndSettle();

        expect(find.text('Sign out?'), findsOneWidget);
        expect(
          find.text(
            'Are you sure you want to sign out of your CarePoint account?',
          ),
          findsOneWidget,
        );

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('Sign out?'), findsNothing);
      },
    );

    testWidgets(
      'ProfileTab renders immediately from PatientProfile data stream',
      (tester) async {
        final fakeFirestore = FakeFirebaseFirestore();
        final service = FirestoreService(firestore: fakeFirestore);

        const profile = PatientProfile(
          uid: 'p1',
          name: 'Ayesha Khan',
          email: 'ayesha@example.com',
          phone: '03001234567',
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme(),
            home: Scaffold(
              body: ProfileTab(
                profileStream: Stream.value(profile),
                firestoreService: service,
                onOpenHistory: () {},
              ),
            ),
          ),
        );

        // Let the stream emit.
        await tester.pump();

        expect(find.text('My Profile'), findsOneWidget);
        expect(find.text('Ayesha Khan'), findsOneWidget);
        expect(find.text('ayesha@example.com'), findsOneWidget);
        // Logout icon in AppBar is always visible even before scrolling.
        expect(find.byIcon(Icons.logout_rounded), findsOneWidget);
      },
    );

    testWidgets(
      'ProfileTab shows error, Retry button, and Logout when stream fails and recovers on Retry',
      (tester) async {
        final fakeFirestore = FakeFirebaseFirestore();
        final service = FirestoreService(firestore: fakeFirestore);
        var retried = false;

        late StateSetter outerSetState;
        Stream<PatientProfile> currentStream = Stream<PatientProfile>.error(
          Exception('PERMISSION_DENIED'),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme(),
            home: StatefulBuilder(
              builder: (context, setState) {
                outerSetState = setState;
                return Scaffold(
                  body: ProfileTab(
                    profileStream: currentStream,
                    firestoreService: service,
                    onOpenHistory: () {},
                    onRetry: () {
                      retried = true;
                      outerSetState(() {
                        currentStream = Stream.value(
                          const PatientProfile(
                            uid: 'p1',
                            name: 'Ayesha Khan',
                            email: 'ayesha@example.com',
                          ),
                        );
                      });
                    },
                  ),
                );
              },
            ),
          ),
        );

        await tester.pump();

        expect(find.text('Unable to Load Profile'), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
        expect(find.byIcon(Icons.logout_rounded), findsWidgets);
        expect(find.text('Logout'), findsWidgets);

        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(retried, isTrue);
        expect(find.text('My Profile'), findsOneWidget);
        expect(find.text('Ayesha Khan'), findsOneWidget);
      },
    );

    testWidgets(
      'ProfileTab resolves infinite waiting via timeout to Firebase Auth fallback with Retry and Logout',
      (tester) async {
        final fakeFirestore = FakeFirebaseFirestore();
        final service = FirestoreService(firestore: fakeFirestore);
        final neverController = StreamController<PatientProfile>();
        addTearDown(neverController.close);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme(),
            home: Scaffold(
              body: ProfileTab(
                profileStream: neverController.stream,
                firestoreService: service,
                authUser: _FakeAuthUser(
                  uid: 'patient_auth_1',
                  displayName: 'Zainab Tariq',
                  email: 'zainab@example.com',
                ),
                loadingTimeout: const Duration(milliseconds: 50),
                onOpenHistory: () {},
              ),
            ),
          ),
        );

        await tester.pump();

        // Initially waiting, but Logout and Retry are already accessible.
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.text('Logout'), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);

        // After timeout elapses, spinner resolves to Firebase Auth fallback.
        await tester.pump(const Duration(milliseconds: 80));

        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text('Zainab Tariq'), findsOneWidget);
        expect(find.text('zainab@example.com'), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
        expect(find.text('Logout'), findsWidgets);
      },
    );

    testWidgets(
      'ProfileTab displays fallback banner when Firestore document is missing',
      (tester) async {
        final fakeFirestore = FakeFirebaseFirestore();
        final service = FirestoreService(firestore: fakeFirestore);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme(),
            home: Scaffold(
              body: ProfileTab(
                profileStream: service.streamPatientProfile('missing_uid'),
                firestoreService: service,
                authUser: _FakeAuthUser(
                  uid: 'missing_uid',
                  displayName: 'Hassan Raza',
                  email: 'hassan@example.com',
                ),
                onOpenHistory: () {},
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text('My Profile'), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
        expect(
          find.textContaining('Profile record is missing'),
          findsOneWidget,
        );
        expect(find.text('Logout'), findsWidgets);
      },
    );

    testWidgets(
      'MainScreen switches from Home to Profile without infinite spinner and logs out clearing back stack',
      (tester) async {
        final fakeFirestore = FakeFirebaseFirestore();
        await fakeFirestore.collection('users').doc('patient_1').set({
          'name': 'Ayesha Khan',
          'email': 'ayesha@example.com',
          'phone': '+923001234567',
          'role': 'patient',
          'isActive': true,
          'notificationsEnabled': true,
        });
        await fakeFirestore.collection('doctors').doc('doc_1').set({
          'name': 'Dr. Sarah Ahmed',
          'specialty': 'Cardiologist',
          'verificationStatus': 'approved',
          'hospital': 'City Care',
          'city': 'Lahore',
          'fee': '2000',
        });

        final service = FirestoreService(firestore: fakeFirestore);
        var signedOut = false;
        var clearedState = false;
        final navKey = GlobalKey<NavigatorState>();

        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: navKey,
            theme: AppTheme.lightTheme(),
            home: MainScreen(firestoreService: service, patientId: 'patient_1'),
          ),
        );

        // HomeTab has a continuous pulse; pump its one-shot entrance instead.
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Welcome back, Ayesha Khan'), findsOneWidget);

        // Tap Profile destination in bottom NavigationBar.
        await tester.tap(find.text('Profile'));
        await tester.pumpAndSettle();

        // Profile renders immediately without infinite spinner.
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text('My Profile'), findsOneWidget);
        expect(find.text('Ayesha Khan'), findsOneWidget);
        expect(find.text('ayesha@example.com'), findsOneWidget);

        // Verify AuthSignOutHelper clears state, calls signOut, and prevents Back navigation.
        final profileContext = tester.element(find.text('My Profile'));
        unawaited(
          AuthSignOutHelper.confirmAndSignOut(
            profileContext,
            onClearState: () => clearedState = true,
            signOut: () async => signedOut = true,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Sign out?'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
        await tester.pumpAndSettle();

        expect(signedOut, isTrue);
        expect(clearedState, isTrue);
        expect(find.text('Welcome to CarePoint'), findsOneWidget);
        expect(find.text('My Profile'), findsNothing);
        expect(navKey.currentState!.canPop(), isFalse);
        expect(await navKey.currentState!.maybePop(), isFalse);
        await tester.pumpAndSettle();
        expect(find.text('My Profile'), findsNothing);
      },
    );

    test('checkTrustedAdmin authorizes when admins/{uid} exists and diagnoses missing/denied states', () async {
      final fakeFirestore = FakeFirebaseFirestore();
      await fakeFirestore.collection('admins').doc('admin_uid_1').set({
        'enabled': true,
      });

      final service = FirestoreService(firestore: fakeFirestore);

      final authorized = await service.checkTrustedAdmin(
        _FakeAuthUser(uid: 'admin_uid_1', email: 'admin@example.com'),
      );
      expect(authorized.isAuthorized, isTrue);
      expect(authorized.adminDocExists, isTrue);

      final missing = await service.checkTrustedAdmin(
        _FakeAuthUser(uid: 'missing_admin', email: 'other@example.com'),
      );
      expect(missing.isAuthorized, isFalse);
      expect(missing.adminDocExists, isFalse);
      expect(
        missing.diagnosticSummary,
        contains('No document found at admins/missing_admin'),
      );

      const denied = AdminVerificationResult(
        isAuthorized: false,
        projectId: 'doctor-appointment-app-c73bb',
        uid: 'admin_uid_1',
        errorCode: 'permission-denied',
      );
      expect(denied.diagnosticSummary, contains('permission-denied'));
      expect(denied.diagnosticSummary, contains('firestore.rules'));
    });
  });

  group('Prescription access', () {
    test(
      'patient prescription stream is scoped to the authenticated UID',
      () async {
        final fakeFirestore = FakeFirebaseFirestore();
        await fakeFirestore
            .collection('prescriptions')
            .doc('appt_patient_1')
            .set({
              'appointmentId': 'appt_patient_1',
              'patientId': 'patient_uid_1',
              'doctorId': 'doctor_uid_1',
              'diagnosis': 'Migraine',
              'medications': const [],
            });
        await fakeFirestore
            .collection('prescriptions')
            .doc('appt_patient_2')
            .set({
              'appointmentId': 'appt_patient_2',
              'patientId': 'patient_uid_2',
              'doctorId': 'doctor_uid_1',
              'diagnosis': 'Allergy',
              'medications': const [],
            });

        final service = FirestoreService(
          firestore: fakeFirestore,
          auth: _FakeFirebaseAuth(_FakeAuthUser(uid: 'patient_uid_1')),
        );

        final prescriptions = await service
            .streamPatientPrescriptions('patient_uid_1')
            .first;
        expect(prescriptions, hasLength(1));
        expect(prescriptions.single.patientId, 'patient_uid_1');
        expect(prescriptions.single.doctorId, 'doctor_uid_1');
        await expectLater(
          service.streamPatientPrescriptions('patient_uid_2').first,
          throwsA(isA<Exception>()),
        );
      },
    );

    testWidgets(
      'prescription access errors are not displayed as an empty list',
      (tester) async {
        final service = FirestoreService(
          firestore: FakeFirebaseFirestore(),
          auth: _FakeFirebaseAuth(_FakeAuthUser(uid: 'patient_uid_1')),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: PatientPrescriptionsScreen(
              patientId: 'patient_uid_2',
              firestoreService: service,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Unable to load prescriptions'), findsOneWidget);
        expect(find.text('No prescriptions yet'), findsNothing);
      },
    );

    test('doctor profile updates keep private legacy fields out of Firestore writes', () async {
      final fakeFirestore = FakeFirebaseFirestore();
      await fakeFirestore.collection('users').doc('doctor_uid_1').set({
        'name': 'Doctor',
        'email': 'doctor@example.com',
        'role': 'doctor',
        'phone': 'legacy-mobile',
        'emergencyContact': 'legacy-emergency',
      });
      await fakeFirestore.collection('doctors').doc('doctor_uid_1').set({
        'name': 'Doctor',
        'email': 'doctor@example.com',
        'specialty': 'General',
        'qualification': 'MBBS',
        'pmdcNumber': 'PMDC-1',
        'hospital': 'Care Clinic',
        'city': 'Lahore',
        'verificationStatus': 'approved',
        'mobilePhone': 'legacy-mobile',
        'emergencyContact': 'legacy-emergency',
      });
      final service = FirestoreService(
        firestore: fakeFirestore,
        auth: _FakeFirebaseAuth(_FakeAuthUser(uid: 'doctor_uid_1')),
      );

      await service.updateDoctorProfile(
        doctorUid: 'doctor_uid_1',
        name: 'Updated Doctor',
        specialty: 'General',
        qualification: 'MBBS',
        hospital: 'Care Clinic',
        city: 'Lahore',
        clinicPhone: '03001234567',
        clinicAddress: 'Main Road',
        experience: '8 years',
        fee: '2000',
        bio: 'Profile',
      );

      final doctor =
          (await fakeFirestore.collection('doctors').doc('doctor_uid_1').get())
              .data()!;
      final user =
          (await fakeFirestore.collection('users').doc('doctor_uid_1').get())
              .data()!;
      expect(doctor['mobilePhone'], 'legacy-mobile');
      expect(doctor['emergencyContact'], 'legacy-emergency');
      expect(user['phone'], 'legacy-mobile');
      expect(user['emergencyContact'], 'legacy-emergency');
      expect(doctor['clinicPhone'], '03001234567');
      expect(doctor['clinicAddress'], 'Main Road');
    });
  });

  group('Doctor personal information storage', () {
    test(
      'legacy contact values migrate once into UID-scoped local storage',
      () async {
        final auth = _FakeFirebaseAuth(_FakeAuthUser(uid: 'doctor_uid_legacy'));
        final firstService = DoctorPersonalInfoService(auth: auth);
        final imported = await firstService.load(
          uid: 'doctor_uid_legacy',
          fallbackMobilePhone: 'legacy-mobile',
          fallbackEmergencyContact: 'legacy-emergency',
        );
        expect(imported.mobilePhone, 'legacy-mobile');
        expect(imported.emergencyContact, 'legacy-emergency');

        final afterRestart = await DoctorPersonalInfoService(auth: auth).load(
          uid: 'doctor_uid_legacy',
          fallbackMobilePhone: 'stale-cloud-mobile',
          fallbackEmergencyContact: 'stale-cloud-emergency',
        );
        expect(afterRestart.mobilePhone, 'legacy-mobile');
        expect(afterRestart.emergencyContact, 'legacy-emergency');
      },
    );

    test(
      'values persist across service instances and remain UID-isolated',
      () async {
        final firstAuth = _FakeFirebaseAuth(_FakeAuthUser(uid: 'doctor_uid_1'));
        final firstService = DoctorPersonalInfoService(auth: firstAuth);
        await firstService.save(
          uid: 'doctor_uid_1',
          mobilePhone: '+92 300 1234567',
          emergencyContact: '+92 300 7654321',
        );

        final restartedService = DoctorPersonalInfoService(auth: firstAuth);
        final restored = await restartedService.load(uid: 'doctor_uid_1');
        expect(restored.mobilePhone, '+92 300 1234567');
        expect(restored.emergencyContact, '+92 300 7654321');

        final secondService = DoctorPersonalInfoService(
          auth: _FakeFirebaseAuth(_FakeAuthUser(uid: 'doctor_uid_2')),
        );
        final secondDoctorInfo = await secondService.load(uid: 'doctor_uid_2');
        expect(secondDoctorInfo.mobilePhone, isEmpty);
        expect(secondDoctorInfo.emergencyContact, isEmpty);

        await restartedService.save(
          uid: 'doctor_uid_1',
          mobilePhone: '+92 300 0000000',
          emergencyContact: '',
        );
        final replaced = await firstService.load(uid: 'doctor_uid_1');
        expect(replaced.mobilePhone, '+92 300 0000000');
        expect(replaced.emergencyContact, isEmpty);
      },
    );
  });

  group('Local profile image storage & persistence', () {
    test('PlatformLocalImageStore saves, persists across restarts, replaces, handles missing files, and deletes', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'carepoint_img_test_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final fakeAuth = _FakeFirebaseAuth(_FakeAuthUser(uid: 'user_local_1'));
      final store = PlatformLocalImageStore(directoryOverride: tempDir);
      final service1 = ProfileImageService(auth: fakeAuth, store: store);

      // Save image locally.
      await service1.saveLocalProfileImage(
        uid: 'user_local_1',
        image: PickedProfileImage(bytes: _samplePngBytes),
      );

      final firstPath = await store.loadPath('user_local_1');
      expect(firstPath, isNotNull);
      expect(File(firstPath!).existsSync(), isTrue);

      // Simulate app restart: clear in-memory cache and instantiate fresh service.
      ProfileImageService.clearMemoryCache();
      final service2 = ProfileImageService(
        auth: fakeAuth,
        store: PlatformLocalImageStore(directoryOverride: tempDir),
      );
      final reloaded = await service2.loadLocalProfileImage('user_local_1');
      expect(reloaded, _samplePngBytes);

      // Replace image: writes new file and removes old file.
      final replacementBytes = Uint8List.fromList([..._samplePngBytes, 0x00]);
      await service2.saveLocalProfileImage(
        uid: 'user_local_1',
        image: PickedProfileImage(bytes: replacementBytes),
      );
      final secondPath = await store.loadPath('user_local_1');
      expect(secondPath, isNotNull);
      expect(secondPath, isNot(firstPath));
      expect(File(firstPath).existsSync(), isFalse);
      expect(File(secondPath!).existsSync(), isTrue);

      // Missing/deleted file on disk falls back gracefully without crashing.
      await File(secondPath).delete();
      ProfileImageService.clearMemoryCache();
      final afterMissing = await service2.loadLocalProfileImage('user_local_1');
      expect(afterMissing, isNull);
      expect(await store.loadPath('user_local_1'), isNull);

      // Save again and delete explicitly.
      await service2.saveLocalProfileImage(
        uid: 'user_local_1',
        image: PickedProfileImage(bytes: _samplePngBytes),
      );
      final thirdPath = await store.loadPath('user_local_1');
      expect(File(thirdPath!).existsSync(), isTrue);
      await service2.deleteLocalProfileImage(uid: 'user_local_1');
      expect(File(thirdPath).existsSync(), isFalse);
      expect(await service2.loadLocalProfileImage('user_local_1'), isNull);
    });

    testWidgets(
      'ProfilePhotoAvatar shows initials, saves locally, and supports Remove Photo',
      (tester) async {
        final localMemory = <String, Uint8List>{};
        final fakeAuth = _FakeFirebaseAuth(_FakeAuthUser(uid: 'doc_1'));
        bool? lastLocalFlag;
        final imageService = ProfileImageService(
          auth: fakeAuth,
          pickAndCropOverride: (_, _) async =>
              PickedProfileImage(bytes: _samplePngBytes),
          saveBytesOverride: (uid, bytes) async {
            localMemory[uid] = bytes;
          },
          loadBytesOverride: (uid) async => localMemory[uid],
          deleteOverride: (uid) async {
            localMemory.remove(uid);
          },
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme(),
            home: Scaffold(
              body: Center(
                child: ProfilePhotoAvatar(
                  uid: 'doc_1',
                  initials: 'SA',
                  imageService: imageService,
                  onLocalPhotoChanged: (hasPhoto) => lastLocalFlag = hasPhoto,
                ),
              ),
            ),
          ),
        );

        // Missing local image fallback shows initials.
        expect(find.text('SA'), findsOneWidget);
        expect(find.byIcon(Icons.camera_alt_rounded), findsOneWidget);

        // Tap avatar -> Choose from Gallery -> Preview -> Save Locally.
        await tester.tap(find.byIcon(Icons.camera_alt_rounded));
        await tester.pumpAndSettle();
        expect(find.text('Stored locally on this device only'), findsOneWidget);
        await tester.tap(find.text('Choose from Gallery'));
        await tester.pumpAndSettle();

        expect(find.text('Preview Local Profile Photo'), findsOneWidget);
        expect(
          find.text('Saved on this device only (not synced across devices).'),
          findsOneWidget,
        );
        await tester.tap(find.text('Save Locally'));
        await tester.pumpAndSettle();

        expect(lastLocalFlag, isTrue);
        expect(find.text('Saved on this device.'), findsOneWidget);
        expect(localMemory['doc_1'], _samplePngBytes);

        ScaffoldMessenger.of(tester.element(find.byType(ProfilePhotoAvatar)))
            .clearSnackBars();
        await tester.pumpAndSettle();

        // Remove Photo deletes local file and reverts flag.
        await tester.tap(find.byIcon(Icons.camera_alt_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Remove Photo'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
        await tester.pumpAndSettle();

        expect(lastLocalFlag, isFalse);
        expect(
          find.text('Local profile picture removed from this device.'),
          findsOneWidget,
        );
        expect(localMemory['doc_1'], isNull);
      },
    );

    testWidgets(
      'ProfilePhotoAvatar handles save failures cleanly without corrupting existing local photo',
      (tester) async {
        final fakeAuth = _FakeFirebaseAuth(_FakeAuthUser(uid: 'p_1'));
        final imageService = ProfileImageService(
          auth: fakeAuth,
          pickAndCropOverride: (_, _) async =>
              PickedProfileImage(bytes: _samplePngBytes),
          loadBytesOverride: (_) async => _samplePngBytes,
          saveBytesOverride: (_, _) async {
            throw StateError('Disk full');
          },
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme(),
            home: Scaffold(
              body: Center(
                child: ProfilePhotoAvatar(
                  uid: 'p_1',
                  initials: 'AK',
                  imageService: imageService,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.byIcon(Icons.camera_alt_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Choose from Gallery'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save Locally'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Disk full'), findsOneWidget);
      },
    );

    testWidgets(
      'PatientProfileEditScreen has no manual Photo URL field and persists text data to Firestore',
      (tester) async {
        final fakeFirestore = FakeFirebaseFirestore();
        await fakeFirestore.collection('users').doc('p1').set({
          'name': 'Ayesha Khan',
          'email': 'ayesha@example.com',
          'phone': '+923001112233',
          'role': 'patient',
          'profileImageUrl': 'https://legacy.example/p1.jpg',
        });

        final fakeAuth = _FakeFirebaseAuth(_FakeAuthUser(uid: 'p1'));
        final service = FirestoreService(
          firestore: fakeFirestore,
          auth: fakeAuth,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme(),
            home: PatientProfileEditScreen(
              profile: const PatientProfile(
                uid: 'p1',
                name: 'Ayesha Khan',
                email: 'ayesha@example.com',
                phone: '+923001112233',
              ),
              firestoreService: service,
            ),
          ),
        );

        expect(find.textContaining('Photo URL'), findsNothing);
        expect(find.byIcon(Icons.camera_alt_rounded), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Ayesha Khan'),
          'Ayesha Ali',
        );
        await tester.scrollUntilVisible(
          find.text('Save Changes'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(
          find.widgetWithText(FilledButton, 'Save Changes'),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Save Changes'));
        await tester.pumpAndSettle();

        final doc = await fakeFirestore.collection('users').doc('p1').get();
        expect(doc.data()?['name'], 'Ayesha Ali');
        expect(doc.data()?['profileImageUrl'], 'https://legacy.example/p1.jpg');
      },
    );

    testWidgets(
      'DoctorProfileEditScreen loads existing data, removes Photo URL field, and saves mobile, clinic, and emergency contacts',
      (tester) async {
        final fakeFirestore = FakeFirebaseFirestore();
        await fakeFirestore.collection('users').doc('doc_1').set({
          'name': 'Dr. Sarah Ahmed',
          'email': 'sarah@example.com',
          'phone': '+923001111111',
          'role': 'doctor',
          'profileImageUrl': 'https://legacy.example/doc_1.jpg',
        });
        await fakeFirestore.collection('doctors').doc('doc_1').set({
          'name': 'Dr. Sarah Ahmed',
          'email': 'sarah@example.com',
          'specialty': 'Cardiologist',
          'qualification': 'MBBS, FCPS',
          'pmdcNumber': 'PMDC-12345',
          'hospital': 'City Care',
          'city': 'Lahore',
          'mobilePhone': '+923001111111',
          'clinicPhone': '+924235551234',
          'emergencyContact': '+923009998887',
          'experience': '8 years',
          'fee': '2000',
          'verificationStatus': 'approved',
          'profileImageUrl': 'https://legacy.example/doc_1.jpg',
        });

        final fakeAuth = _FakeFirebaseAuth(_FakeAuthUser(uid: 'doc_1'));
        final service = FirestoreService(
          firestore: fakeFirestore,
          auth: fakeAuth,
        );
        final personalInfoService = DoctorPersonalInfoService(auth: fakeAuth);

        final docSnap = await fakeFirestore
            .collection('doctors')
            .doc('doc_1')
            .get();
        final existingDoctor = Doctor.fromFirestore('doc_1', docSnap.data()!);

        expect(existingDoctor.mobilePhone, '+923001111111');
        expect(existingDoctor.clinicPhone, '+924235551234');
        expect(existingDoctor.emergencyContact, '+923009998887');

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme(),
            home: DoctorProfileEditScreen(
              doctor: existingDoctor,
              firestoreService: service,
              personalInfoService: personalInfoService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // No manual Photo URL field; existing values loaded cleanly.
        expect(find.textContaining('Photo URL'), findsNothing);
        expect(find.text('Dr. Sarah Ahmed'), findsOneWidget);
        expect(find.text('+923001111111'), findsOneWidget);
        expect(find.text('+924235551234'), findsOneWidget);
        expect(find.text('+923009998887'), findsOneWidget);

        // Update mobile, clinic contact, emergency contact, and fee.
        await tester.enterText(
          find.widgetWithText(TextFormField, '+923001111111'),
          '+92 301-2223344',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, '+924235551234'),
          '+92 42-35559999',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, '+923009998887'),
          '+92 321-7776655',
        );
        await tester.scrollUntilVisible(
          find.widgetWithText(TextFormField, '2000'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, '2000'),
          '2500',
        );

        await tester.scrollUntilVisible(
          find.text('Save Changes'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(
          find.widgetWithText(FilledButton, 'Save Changes'),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Save Changes'));
        await tester.pumpAndSettle();

        final updatedDoctor = await fakeFirestore
            .collection('doctors')
            .doc('doc_1')
            .get();
        final updatedUser = await fakeFirestore
            .collection('users')
            .doc('doc_1')
            .get();

        expect(updatedDoctor.data()?['mobilePhone'], '+923001111111');
        expect(updatedDoctor.data()?['clinicPhone'], '+924235559999');
        expect(updatedDoctor.data()?['emergencyContact'], '+923009998887');
        expect(updatedDoctor.data()?['fee'], '2500');
        expect(updatedDoctor.data()?['pmdcNumber'], 'PMDC-12345');
        expect(updatedDoctor.data()?['verificationStatus'], 'approved');
        expect(
          updatedDoctor.data()?['profileImageUrl'],
          'https://legacy.example/doc_1.jpg',
        );
        expect(updatedUser.data()?['phone'], '+923001111111');
        expect(updatedUser.data()?['emergencyContact'], isNull);
        final localInfo = await personalInfoService.load(uid: 'doc_1');
        expect(localInfo.mobilePhone, '+92 301-2223344');
        expect(localInfo.emergencyContact, '+92 321-7776655');
      },
    );

    test(
      'Prevents unauthorized updates to another user profile or image',
      () async {
        final fakeFirestore = FakeFirebaseFirestore();
        await fakeFirestore.collection('users').doc('other_user').set({
          'name': 'Target User',
          'email': 'target@example.com',
          'role': 'patient',
        });
        await fakeFirestore.collection('doctors').doc('other_doctor').set({
          'name': 'Dr. Target',
          'specialty': 'General Physician',
          'verificationStatus': 'approved',
        });

        final attackerAuth = _FakeFirebaseAuth(
          _FakeAuthUser(uid: 'attacker_1'),
        );
        final firestoreService = FirestoreService(
          firestore: fakeFirestore,
          auth: attackerAuth,
        );
        final imageService = ProfileImageService(auth: attackerAuth);

        await expectLater(
          () => firestoreService.updatePatientProfile(
            uid: 'other_user',
            name: 'Hacked',
            phone: '03001234567',
          ),
          throwsA(isA<Exception>()),
        );

        await expectLater(
          () => firestoreService.updateDoctorProfile(
            doctorUid: 'other_doctor',
            name: 'Dr. Hacked',
            specialty: 'Cardiologist',
            qualification: 'MBBS',
            hospital: 'X',
            city: 'Y',
            clinicPhone: '03001234567',
            clinicAddress: '',
            experience: '5 years',
            fee: '1000',
            bio: '',
          ),
          throwsA(isA<Exception>()),
        );

        await expectLater(
          () => imageService.saveLocalProfileImage(
            uid: 'other_user',
            image: PickedProfileImage(bytes: _samplePngBytes),
          ),
          throwsA(isA<ProfileImageException>()),
        );

        await expectLater(
          () => imageService.deleteLocalProfileImage(uid: 'other_user'),
          throwsA(isA<ProfileImageException>()),
        );
      },
    );

    test(
      'Admin profile updates preserve role and existing contact details',
      () async {
        final fakeFirestore = FakeFirebaseFirestore();
        await fakeFirestore.collection('users').doc('admin_1').set({
          'name': 'Platform Admin',
          'email': 'admin@example.com',
          'phone': '+923000000001',
          'role': 'admin',
          'isActive': true,
          'gender': 'Other',
          'age': '45',
          'bloodGroup': 'O+',
          'address': 'Existing admin address',
          'emergencyContact': '+923000000099',
        });

        final fakeAuth = _FakeFirebaseAuth(_FakeAuthUser(uid: 'admin_1'));
        final service = FirestoreService(
          firestore: fakeFirestore,
          auth: fakeAuth,
        );

        await service.updatePatientProfile(
          uid: 'admin_1',
          name: 'Senior CarePoint Admin',
          phone: '+92 300-1110002',
        );

        final updated = await fakeFirestore
            .collection('users')
            .doc('admin_1')
            .get();
        expect(updated.data()?['name'], 'Senior CarePoint Admin');
        expect(updated.data()?['phone'], '+923001110002');
        expect(updated.data()?['role'], 'admin');
        expect(updated.data()?['gender'], 'Other');
        expect(updated.data()?['age'], '45');
        expect(updated.data()?['bloodGroup'], 'O+');
        expect(updated.data()?['address'], 'Existing admin address');
        expect(updated.data()?['emergencyContact'], '+923000000099');
      },
    );

    test(
      'Partial doctor profile updates preserve omitted contact fields',
      () async {
        final fakeFirestore = FakeFirebaseFirestore();
        await fakeFirestore.collection('doctors').doc('doctor_1').set({
          'name': 'Dr. Existing',
          'specialty': 'General Physician',
          'qualification': 'MBBS',
          'hospital': 'Care Clinic',
          'city': 'Lahore',
          'mobilePhone': '+923001112233',
          'clinicPhone': '+924211122233',
          'clinicAddress': 'Existing clinic address',
          'emergencyContact': '+923009998877',
          'experience': '8 years',
          'fee': '2000',
          'bio': 'Existing biography',
          'pmdcNumber': 'PMDC-100',
          'verificationStatus': 'approved',
        });

        final service = FirestoreService(
          firestore: fakeFirestore,
          auth: _FakeFirebaseAuth(_FakeAuthUser(uid: 'doctor_1')),
        );
        await service.updateDoctorProfile(
          doctorUid: 'doctor_1',
          name: 'Dr. Updated',
          specialty: 'General Physician',
          qualification: 'MBBS',
          hospital: 'Care Clinic',
          city: 'Lahore',
          clinicPhone: '+924211122233',
          clinicAddress: 'Existing clinic address',
          experience: '8 years',
          fee: '2000',
          bio: 'Existing biography',
        );

        final updated = await fakeFirestore
            .collection('doctors')
            .doc('doctor_1')
            .get();
        expect(updated.data()?['mobilePhone'], '+923001112233');
        expect(updated.data()?['emergencyContact'], '+923009998877');
      },
    );
  });
}
