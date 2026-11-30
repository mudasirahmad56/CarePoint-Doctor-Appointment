import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:doctor_appointment_app/auth_screen.dart';
import 'package:doctor_appointment_app/models/appointment.dart';
import 'package:doctor_appointment_app/models/doctor.dart';
import 'package:doctor_appointment_app/screens/patient/doctor_details_screen.dart';
import 'package:doctor_appointment_app/screens/patient/patient_main_screen.dart';
import 'package:doctor_appointment_app/theme/app_theme.dart';
import 'package:doctor_appointment_app/utils/formatters.dart';
import 'package:doctor_appointment_app/widgets/carepoint_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
  });

  group('Models', () {
    test('Doctor.fromFirestore preserves uid and defaults schedule', () {
      final doctor = Doctor.fromFirestore('doc_uid_1', {
        'name': 'Dr. Sarah Ahmed',
        'specialty': 'Cardiologist',
        'hospital': 'City Care Hospital',
        'city': 'Lahore',
        'fee': '2000',
        'clinicPhone': '+923001234567',
        'verificationStatus': 'approved',
      });

      expect(doctor.id, 'doc_uid_1');
      expect(doctor.formattedFee, 'PKR 2,000');
      expect(doctor.hasClinicPhone, isTrue);
      expect(doctor.availableDays, ScheduleHelper.defaultAvailableDays);
      expect(doctor.availableTimeSlots, ScheduleHelper.defaultAvailableSlots);
    });

    test('AppointmentRecord tracks cancellation eligibility', () {
      final futureDate = DateTime.now().add(const Duration(days: 3));
      final appt = AppointmentRecord.fromFirestore('appt_1', {
        'patientId': 'p1',
        'patientName': 'Ayesha Khan',
        'patientEmail': 'ayesha@example.com',
        'patientPhone': '03001112233',
        'doctorId': 'd1',
        'doctorName': 'Dr. Ali',
        'doctorSpecialty': 'Neurologist',
        'appointmentDate': Timestamp.fromDate(futureDate),
        'appointmentTime': '10:00 AM',
        'status': 'accepted',
        'fee': '',
      });

      expect(appt.canPatientCancel, isTrue);
      expect(appt.formattedFee, 'Contact Clinic');
      expect(appt.patientName, 'Ayesha Khan');
      expect(appt.patientPhone, '03001112233');
    });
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
      'DoctorDetailsScreen Contact Clinic shows helpful message when phone is missing',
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
            ),
          ),
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Contact Clinic'));
        await tester.pump();

        expect(
          find.text('Smile Clinic has not provided a clinic phone number yet.'),
          findsOneWidget,
        );
      },
    );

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
  });
}
