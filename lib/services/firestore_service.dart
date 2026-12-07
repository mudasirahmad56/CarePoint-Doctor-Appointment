import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/app_notification.dart';
import '../models/appointment.dart';
import '../models/doctor.dart';
import '../models/patient_profile.dart';
import '../models/prescription.dart';
import '../models/review.dart';
import '../utils/formatters.dart';

/// Centralized Firestore data access and transaction service for CarePoint.
class FirestoreService {
  FirestoreService({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _authOverride = auth;

  /// Enables Cloud Firestore offline persistence and local caching across
  /// mobile, desktop, and Web platforms.
  static Future<void> configureOfflinePersistence([
    FirebaseFirestore? firestore,
  ]) async {
    final instance = firestore ?? FirebaseFirestore.instance;
    try {
      instance.settings = const Settings(
        persistenceEnabled: true,
        cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
      );
    } catch (e) {
      debugPrint('[FirestoreCache] Offline persistence setup skipped: $e');
    }
  }

  final FirebaseFirestore _firestore;

  /// Optionally injected auth — only falls back to [FirebaseAuth.instance]
  /// the first time an operation actually needs it. This avoids the
  /// `FirebaseApp '[DEFAULT]'` error when constructing the service in widget
  /// tests that don't need auth operations.
  final FirebaseAuth? _authOverride;
  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');
  CollectionReference<Map<String, dynamic>> get _doctors =>
      _firestore.collection('doctors');
  CollectionReference<Map<String, dynamic>> get _appointments =>
      _firestore.collection('appointments');
  CollectionReference<Map<String, dynamic>> get _slots =>
      _firestore.collection('appointment_slots');
  CollectionReference<Map<String, dynamic>> get _admins =>
      _firestore.collection('admins');
  CollectionReference<Map<String, dynamic>> get _prescriptions =>
      _firestore.collection('prescriptions');
  CollectionReference<Map<String, dynamic>> get _reviews =>
      _firestore.collection('reviews');
  CollectionReference<Map<String, dynamic>> get _notifications =>
      _firestore.collection('notifications');

  // ---------------------------------------------------------------------------
  // Auth & Profile
  // ---------------------------------------------------------------------------

  Stream<DocumentSnapshot<Map<String, dynamic>>> streamUserDoc(String uid) {
    return _users.doc(uid).snapshots();
  }

  /// Emits whether the user's primary document is currently served from offline
  /// local cache or has pending unsynced writes.
  Stream<FirestoreSyncState> streamSyncState(String uid) {
    if (uid.trim().isEmpty) {
      return Stream.value(const FirestoreSyncState());
    }
    return _users.doc(uid).snapshots(includeMetadataChanges: true).map((doc) {
      return FirestoreSyncState(
        isFromCache: doc.metadata.isFromCache,
        hasPendingWrites: doc.metadata.hasPendingWrites,
      );
    });
  }

  Stream<PatientProfile> streamPatientProfile(String uid) {
    User? user;
    try {
      user = _auth.currentUser;
    } catch (_) {
      user = null;
    }
    return _users.doc(uid).snapshots().map((doc) {
      return PatientProfile.fromFirestore(
        uid,
        doc.data() ?? const {},
        fallbackName: user?.displayName ?? 'Patient',
        fallbackEmail: user?.email ?? '',
        existsInFirestore: doc.exists,
      );
    });
  }

  User? _resolveCurrentUser() {
    try {
      return _auth.currentUser;
    } catch (_) {
      return null;
    }
  }

  void _ensureActingUserMatches(String targetUid) {
    if (targetUid.trim().isEmpty) {
      throw Exception('User identifier is missing.');
    }
    final currentUser = _resolveCurrentUser();
    if (currentUser != null && currentUser.uid != targetUid) {
      throw Exception('Unauthorized: you can only modify your own profile.');
    }
  }

  Future<void> updatePatientProfile({
    required String uid,
    required String name,
    required String phone,
    String? gender,
    String? age,
    String? bloodGroup,
    String? address,
    String? emergencyContact,
  }) async {
    _ensureActingUserMatches(uid);

    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw Exception('Patient name cannot be empty.');
    }

    final currentUser = _resolveCurrentUser();
    if (currentUser != null &&
        currentUser.uid == uid &&
        trimmedName.isNotEmpty) {
      try {
        await currentUser.updateDisplayName(trimmedName);
      } catch (_) {
        // Non-fatal: Firestore update still persists profile display name.
      }
    }

    final payload = <String, dynamic>{
      'name': trimmedName,
      'phone': PhoneHelper.normalize(phone),
      if (gender != null) 'gender': gender.trim(),
      if (age != null) 'age': age.trim(),
      if (bloodGroup != null) 'bloodGroup': bloodGroup.trim(),
      if (address != null) 'address': address.trim(),
      if (emergencyContact != null)
        'emergencyContact': PhoneHelper.normalize(emergencyContact),
      'updatedAt': FieldValue.serverTimestamp(),
    };

    final existing = await _users.doc(uid).get();
    if (existing.exists) {
      await _users.doc(uid).update(payload);
    } else {
      await _users.doc(uid).set({
        ...payload,
        'email': currentUser?.email ?? '',
        'role': 'patient',
        'isActive': true,
        'notificationsEnabled': true,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  Future<void> updateNotificationPreference({
    required String uid,
    required bool enabled,
  }) async {
    _ensureActingUserMatches(uid);

    final existing = await _users.doc(uid).get();
    if (existing.exists) {
      await _users.doc(uid).update({
        'notificationsEnabled': enabled,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      final currentUser = _resolveCurrentUser();
      final fallbackName = currentUser?.displayName?.trim() ?? '';
      await _users.doc(uid).set({
        'name': fallbackName.isNotEmpty ? fallbackName : 'Patient',
        'email': currentUser?.email ?? '',
        'role': 'patient',
        'isActive': true,
        'notificationsEnabled': enabled,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Doctors & Schedules
  // ---------------------------------------------------------------------------

  Stream<DocumentSnapshot<Map<String, dynamic>>> streamDoctorDoc(String uid) {
    return _doctors.doc(uid).snapshots();
  }

  Stream<List<Doctor>> streamApprovedDoctors() {
    return _doctors
        .where('verificationStatus', isEqualTo: 'approved')
        .snapshots()
        .map(
          (snap) =>
              snap.docs
                  .map((doc) => Doctor.fromFirestore(doc.id, doc.data()))
                  .toList()
                ..sort((a, b) => a.name.compareTo(b.name)),
        );
  }

  Stream<List<Doctor>> streamAllDoctors() {
    return _doctors.snapshots().map(
      (snap) =>
          snap.docs
              .map((doc) => Doctor.fromFirestore(doc.id, doc.data()))
              .toList()
            ..sort((a, b) => a.name.compareTo(b.name)),
    );
  }

  /// Atomically updates doctor profile fields (and optional schedule fields)
  /// across `doctors/{doctorUid}` and `users/{doctorUid}`.
  Future<void> updateDoctorProfile({
    required String doctorUid,
    required String name,
    required String specialty,
    required String qualification,
    required String hospital,
    required String city,
    required String clinicPhone,
    required String clinicAddress,
    required String experience,
    required String fee,
    required String bio,
    String? pmdcNumber,
    List<String>? availableDays,
    List<String>? availableTimeSlots,
    List<String>? blockedDates,
    String? startTime,
    String? endTime,
    String? breakStart,
    String? breakEnd,
    int? slotDurationMinutes,
  }) async {
    _ensureActingUserMatches(doctorUid);

    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw Exception('Doctor name cannot be empty.');
    }

    final currentUser = _resolveCurrentUser();
    if (currentUser != null && currentUser.uid == doctorUid) {
      try {
        await currentUser.updateDisplayName(trimmedName);
      } catch (_) {
        // Non-fatal; Firestore remains source of truth.
      }
    }

    final normalizedFee = FeeHelper.normalizeForStorage(fee);
    final normalizedClinicPhone = PhoneHelper.normalize(clinicPhone);

    final doctorRef = _doctors.doc(doctorUid);
    final userRef = _users.doc(doctorUid);
    final doctorSnap = await doctorRef.get();
    final userSnap = await userRef.get();

    final existingDoctorData = doctorSnap.data() ?? const <String, dynamic>{};
    final existingPmdc =
        existingDoctorData['pmdcNumber']?.toString().trim() ?? '';

    final doctorPayload = <String, dynamic>{
      'name': trimmedName,
      'specialty': specialty.trim(),
      'qualification': qualification.trim(),
      'hospital': hospital.trim(),
      'city': city.trim(),
      'clinicPhone': normalizedClinicPhone,
      'clinicAddress': clinicAddress.trim(),
      'experience': experience.trim().isEmpty
          ? 'Not specified'
          : experience.trim(),
      'fee': normalizedFee,
      'bio': bio.trim(),
      // Only write pmdcNumber if it isn't already set (rules freeze existing pmdcNumber).
      if (existingPmdc.isEmpty &&
          pmdcNumber != null &&
          pmdcNumber.trim().isNotEmpty)
        'pmdcNumber': pmdcNumber.trim(),
      'availableDays': ?availableDays,
      'availableTimeSlots': ?availableTimeSlots,
      'blockedDates': ?blockedDates,
      'startTime': ?startTime,
      'endTime': ?endTime,
      'breakStart': ?breakStart,
      'breakEnd': ?breakEnd,
      'slotDurationMinutes': ?slotDurationMinutes,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    final userPayload = <String, dynamic>{
      'name': trimmedName,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    final batch = _firestore.batch();
    if (doctorSnap.exists) {
      batch.update(doctorRef, doctorPayload);
    } else {
      batch.set(doctorRef, {
        ...doctorPayload,
        'email': currentUser?.email ?? '',
        'pmdcNumber': pmdcNumber?.trim() ?? '',
        'verificationStatus': 'pending',
        'availableDays': availableDays ?? ScheduleHelper.defaultAvailableDays,
        'availableTimeSlots':
            availableTimeSlots ?? ScheduleHelper.defaultAvailableSlots,
        'blockedDates': blockedDates ?? const <String>[],
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    if (userSnap.exists) {
      batch.update(userRef, userPayload);
    } else {
      batch.set(userRef, {
        ...userPayload,
        'email': currentUser?.email ?? '',
        'role': 'doctor',
        'isActive': true,
        'notificationsEnabled': true,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        debugPrint(
          '[DoctorProfileUpdate] permission-denied on doctors/$doctorUid + users/$doctorUid '
          'actingUid=${currentUser?.uid ?? 'none'}',
        );
        throw Exception(
          'Permission denied saving doctor profile in Firestore. '
          'Deploy the updated firestore.rules to Firebase Console and verify you are signed in as this doctor.',
        );
      }
      rethrow;
    }
  }

  Future<void> updateDoctorSchedule({
    required String doctorUid,
    required List<String> availableDays,
    required List<String> availableTimeSlots,
    List<String>? blockedDates,
    String? startTime,
    String? endTime,
    String? breakStart,
    String? breakEnd,
    int? slotDurationMinutes,
  }) async {
    _ensureActingUserMatches(doctorUid);

    await _doctors.doc(doctorUid).update({
      'availableDays': availableDays,
      'availableTimeSlots': availableTimeSlots,
      'blockedDates': ?blockedDates,
      'startTime': ?startTime,
      'endTime': ?endTime,
      'breakStart': ?breakStart,
      'breakEnd': ?breakEnd,
      'slotDurationMinutes': ?slotDurationMinutes,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<AppointmentRecord?> getAppointmentById(String appointmentId) async {
    if (appointmentId.trim().isEmpty) return null;
    final snap = await _appointments.doc(appointmentId).get();
    if (!snap.exists || snap.data() == null) return null;
    return AppointmentRecord.fromFirestore(snap.id, snap.data()!);
  }

  // ---------------------------------------------------------------------------
  // Appointments & Conflict-Free Slot Locking
  // ---------------------------------------------------------------------------

  Stream<Set<String>> streamBookedTimeSlots({
    required String doctorId,
    required String dateKey,
  }) {
    return _slots
        .where('doctorId', isEqualTo: doctorId)
        .where('dateKey', isEqualTo: dateKey)
        .snapshots()
        .map((snap) {
          final booked = <String>{};
          for (final doc in snap.docs) {
            final data = doc.data();
            if (data['status'] == 'booked') {
              final time = data['appointmentTime']?.toString() ?? '';
              if (time.isNotEmpty) {
                booked.add(time);
              }
            }
          }
          return booked;
        });
  }

  Stream<List<AppointmentRecord>> streamPatientAppointments(String patientId) {
    return _appointments
        .where('patientId', isEqualTo: patientId)
        .snapshots()
        .map(_mapAndSortAppointments);
  }

  Stream<List<AppointmentRecord>> streamDoctorAppointments(String doctorId) {
    return _appointments
        .where('doctorId', isEqualTo: doctorId)
        .snapshots()
        .map(_mapAndSortAppointments);
  }

  Stream<List<AppointmentRecord>> streamAllAppointments() {
    return _appointments.snapshots().map(_mapAndSortAppointments);
  }

  List<AppointmentRecord> _mapAndSortAppointments(
    QuerySnapshot<Map<String, dynamic>> snap,
  ) {
    final list = snap.docs
        .map((doc) => AppointmentRecord.fromFirestore(doc.id, doc.data()))
        .toList();
    list.sort((a, b) {
      final dateCmp = b.appointmentDate.compareTo(a.appointmentDate);
      if (dateCmp != 0) return dateCmp;
      return (b.createdAt ?? DateTime(2000)).compareTo(
        a.createdAt ?? DateTime(2000),
      );
    });
    return list;
  }

  /// Books an appointment inside a Firestore transaction with slot locking.
  Future<String> bookAppointment({
    required Doctor doctor,
    required DateTime date,
    required String timeSlot,
    String notes = '',
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('Please log in before booking an appointment.');
    }

    if (doctor.id.isEmpty) {
      throw Exception('Doctor profile identifier is missing.');
    }

    if (ScheduleHelper.isSlotInPast(date, timeSlot)) {
      throw Exception('Cannot book a time slot in the past.');
    }

    final normalizedDate = DateTime(date.year, date.month, date.day);
    final dateKey = ScheduleHelper.toDateKey(normalizedDate);
    final slotId = ScheduleHelper.buildSlotId(doctor.id, dateKey, timeSlot);
    final appointmentRef = _appointments.doc();
    final slotRef = _slots.doc(slotId);
    final doctorRef = _doctors.doc(doctor.id);
    final patientRef = _users.doc(user.uid);

    String resolvedPatientName = user.displayName?.trim() ?? 'Patient';
    String resolvedDoctorName = doctor.name;

    await _firestore.runTransaction((transaction) async {
      final doctorSnap = await transaction.get(doctorRef);
      if (!doctorSnap.exists) {
        throw Exception('Doctor profile no longer exists.');
      }

      final doctorData = doctorSnap.data() ?? const {};
      if (doctorData['verificationStatus'] != 'approved') {
        throw Exception('This doctor is not currently available for booking.');
      }

      final liveDoctor = Doctor.fromFirestore(doctorSnap.id, doctorData);
      resolvedDoctorName = liveDoctor.name;
      final weekday = ScheduleHelper.weekdayShort(normalizedDate);
      if (!liveDoctor.availableDays.contains(weekday)) {
        throw Exception('${liveDoctor.name} is not available on $weekday.');
      }
      if (liveDoctor.isDateBlocked(normalizedDate)) {
        throw Exception(
          '${liveDoctor.name} is unavailable on ${ScheduleHelper.formatReadableDate(normalizedDate)}.',
        );
      }
      if (!liveDoctor.availableTimeSlots.contains(timeSlot)) {
        throw Exception(
          '$timeSlot is no longer in ${liveDoctor.name}\'s schedule.',
        );
      }

      final slotSnap = await transaction.get(slotRef);
      if (slotSnap.exists && slotSnap.data()?['status'] == 'booked') {
        throw Exception(
          'This time slot ($timeSlot) has already been booked. Please choose another slot.',
        );
      }

      final patientSnap = await transaction.get(patientRef);
      final patientData = patientSnap.data() ?? const {};
      final patientName =
          (patientData['name']?.toString().trim() ?? '').isNotEmpty
          ? patientData['name'].toString().trim()
          : (user.displayName?.trim().isNotEmpty == true
                ? user.displayName!.trim()
                : 'Patient');
      resolvedPatientName = patientName;
      final patientPhone = patientData['phone']?.toString().trim() ?? '';

      transaction.set(slotRef, {
        'doctorId': liveDoctor.id,
        'appointmentId': appointmentRef.id,
        'dateKey': dateKey,
        'appointmentTime': timeSlot,
        'status': 'booked',
        'createdAt': FieldValue.serverTimestamp(),
      });

      transaction.set(appointmentRef, {
        'patientId': user.uid,
        'patientName': patientName,
        'patientEmail': user.email ?? '',
        'patientPhone': patientPhone,
        'doctorId': liveDoctor.id,
        'doctorName': liveDoctor.name,
        'doctorSpecialty': liveDoctor.specialty,
        'doctorHospital': liveDoctor.hospital,
        'doctorCity': liveDoctor.city,
        'clinicPhone': liveDoctor.clinicPhone,
        'fee': liveDoctor.rawFee,
        'appointmentDate': Timestamp.fromDate(normalizedDate),
        'dateKey': dateKey,
        'appointmentTime': timeSlot,
        'status': 'pending',
        'notes': notes.trim(),
        'paymentStatus': 'unpaid',
        'slotId': slotId,
        'hasPrescription': false,
        'hasReview': false,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });

    await _createNotification(
      recipientId: doctor.id,
      senderId: user.uid,
      title: 'New Appointment Request',
      body:
          '$resolvedPatientName requested an appointment with $resolvedDoctorName on ${ScheduleHelper.formatReadableDate(normalizedDate)} at $timeSlot.',
      type: 'booking_request',
      appointmentId: appointmentRef.id,
    );

    return appointmentRef.id;
  }

  /// Atomically reschedules a pending/accepted appointment to a new date & slot.
  Future<void> rescheduleAppointment({
    required AppointmentRecord appointment,
    required DateTime newDate,
    required String newTimeSlot,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Not authenticated.');
    if (appointment.patientId != user.uid) {
      throw Exception('You can only reschedule your own appointments.');
    }
    if (ScheduleHelper.isSlotInPast(newDate, newTimeSlot)) {
      throw Exception('Cannot reschedule to a past date or time.');
    }

    final normalizedDate = DateTime(newDate.year, newDate.month, newDate.day);
    final newDateKey = ScheduleHelper.toDateKey(normalizedDate);
    final newSlotId = ScheduleHelper.buildSlotId(
      appointment.doctorId,
      newDateKey,
      newTimeSlot,
    );

    if (newSlotId == appointment.slotId) {
      throw Exception('Please select a different date or time slot.');
    }

    final apptRef = _appointments.doc(appointment.id);
    final doctorRef = _doctors.doc(appointment.doctorId);
    final newSlotRef = _slots.doc(newSlotId);

    await _firestore.runTransaction((transaction) async {
      final apptSnap = await transaction.get(apptRef);
      if (!apptSnap.exists) throw Exception('Appointment not found.');
      final apptData = apptSnap.data() ?? const {};
      final status = apptData['status']?.toString() ?? '';
      if (status != 'pending' && status != 'accepted') {
        throw Exception(
          'Only pending or accepted appointments can be rescheduled.',
        );
      }

      final doctorSnap = await transaction.get(doctorRef);
      if (!doctorSnap.exists) throw Exception('Doctor profile not found.');
      final liveDoctor = Doctor.fromFirestore(
        doctorSnap.id,
        doctorSnap.data() ?? const {},
      );
      if (liveDoctor.verificationStatus != 'approved') {
        throw Exception('Doctor is currently unavailable.');
      }

      final weekday = ScheduleHelper.weekdayShort(normalizedDate);
      if (!liveDoctor.availableDays.contains(weekday) ||
          liveDoctor.isDateBlocked(normalizedDate)) {
        throw Exception('Doctor is unavailable on the selected date.');
      }
      if (!liveDoctor.availableTimeSlots.contains(newTimeSlot)) {
        throw Exception('$newTimeSlot is not in the doctor\'s schedule.');
      }

      final newSlotSnap = await transaction.get(newSlotRef);
      if (newSlotSnap.exists && newSlotSnap.data()?['status'] == 'booked') {
        throw Exception(
          'The selected time slot ($newTimeSlot) is already booked.',
        );
      }

      if (appointment.slotId.isNotEmpty) {
        final oldSlotRef = _slots.doc(appointment.slotId);
        final oldSlotSnap = await transaction.get(oldSlotRef);
        if (oldSlotSnap.exists) {
          transaction.delete(oldSlotRef);
        }
      }

      transaction.set(newSlotRef, {
        'doctorId': appointment.doctorId,
        'appointmentId': appointment.id,
        'dateKey': newDateKey,
        'appointmentTime': newTimeSlot,
        'status': 'booked',
        'createdAt': FieldValue.serverTimestamp(),
      });

      transaction.update(apptRef, {
        'appointmentDate': Timestamp.fromDate(normalizedDate),
        'dateKey': newDateKey,
        'appointmentTime': newTimeSlot,
        'slotId': newSlotId,
        'status': 'pending',
        'rescheduledFrom':
            '${appointment.dateKey} ${appointment.appointmentTime}',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });

    await _createNotification(
      recipientId: appointment.doctorId,
      senderId: user.uid,
      title: 'Appointment Rescheduled',
      body:
          '${appointment.patientName} rescheduled to ${ScheduleHelper.formatReadableDate(normalizedDate)} at $newTimeSlot (requires confirmation).',
      type: 'appointment_rescheduled',
      appointmentId: appointment.id,
    );
  }

  /// Doctor accepts or rejects a pending appointment assigned to them.
  Future<void> updateAppointmentStatusByDoctor({
    required AppointmentRecord appointment,
    required String newStatus,
    String rejectionReason = '',
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Not authenticated.');
    if (appointment.doctorId != user.uid) {
      throw Exception('Only the assigned doctor can manage this appointment.');
    }
    if (newStatus != 'accepted' && newStatus != 'rejected') {
      throw Exception('Invalid doctor status transition.');
    }

    final apptRef = _appointments.doc(appointment.id);

    await _firestore.runTransaction((transaction) async {
      final snap = await transaction.get(apptRef);
      if (!snap.exists) throw Exception('Appointment not found.');
      final data = snap.data() ?? const {};
      if (data['doctorId'] != user.uid) {
        throw Exception('Unauthorized appointment update.');
      }
      if (data['status'] != 'pending') {
        throw Exception('Only pending appointments can be updated.');
      }

      final slotRef = appointment.slotId.isNotEmpty && newStatus == 'rejected'
          ? _slots.doc(appointment.slotId)
          : null;
      final slotSnap = slotRef != null ? await transaction.get(slotRef) : null;

      transaction.update(apptRef, {
        'status': newStatus,
        if (newStatus == 'rejected' && rejectionReason.trim().isNotEmpty)
          'rejectionReason': rejectionReason.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (slotRef != null && slotSnap != null && slotSnap.exists) {
        transaction.delete(slotRef);
      }
    });

    await _createNotification(
      recipientId: appointment.patientId,
      senderId: user.uid,
      title: newStatus == 'accepted'
          ? 'Appointment Accepted'
          : 'Appointment Rejected',
      body: newStatus == 'accepted'
          ? '${appointment.doctorName} confirmed your appointment on ${ScheduleHelper.formatReadableDate(appointment.appointmentDate)} at ${appointment.appointmentTime}.'
          : '${appointment.doctorName} could not accept your appointment on ${ScheduleHelper.formatReadableDate(appointment.appointmentDate)}.',
      type: 'appointment_$newStatus',
      appointmentId: appointment.id,
    );
  }

  /// Marks an accepted appointment as completed after consultation.
  Future<void> markAppointmentCompletedByDoctor(
    AppointmentRecord appointment,
  ) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Not authenticated.');
    if (appointment.doctorId != user.uid) {
      throw Exception(
        'Only the assigned doctor can complete this appointment.',
      );
    }

    final apptRef = _appointments.doc(appointment.id);
    await _firestore.runTransaction((transaction) async {
      final snap = await transaction.get(apptRef);
      if (!snap.exists) throw Exception('Appointment not found.');
      final data = snap.data() ?? const {};
      if (data['doctorId'] != user.uid) {
        throw Exception('Unauthorized appointment update.');
      }
      if (data['status'] != 'accepted') {
        throw Exception('Only accepted appointments can be marked completed.');
      }
      transaction.update(apptRef, {
        'status': 'completed',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });

    await _createNotification(
      recipientId: appointment.patientId,
      senderId: user.uid,
      title: 'Consultation Completed',
      body:
          'Your visit with ${appointment.doctorName} on ${ScheduleHelper.formatReadableDate(appointment.appointmentDate)} is marked completed. You can leave a review in Bookings.',
      type: 'appointment_completed',
      appointmentId: appointment.id,
    );
  }

  /// Records a clinic consultation fee payment on an accepted or completed
  /// appointment (doctor or admin action — never forged client-side on booking).
  Future<void> recordAppointmentPayment({
    required AppointmentRecord appointment,
    required String paymentMethod,
    required String amount,
    String reference = '',
    bool isAdminOverride = false,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Not authenticated.');
    if (!isAdminOverride && appointment.doctorId != user.uid) {
      throw Exception(
        'Only the assigned doctor or administrator can record clinic payments.',
      );
    }

    final normalizedAmount = FeeHelper.normalizeForStorage(amount);
    if (normalizedAmount.isEmpty) {
      throw Exception('Please enter a valid positive payment amount.');
    }

    final method = paymentMethod.trim().isEmpty
        ? 'Cash at Clinic'
        : paymentMethod.trim();
    final refText = reference.trim();
    final collector = user.displayName?.trim().isNotEmpty == true
        ? user.displayName!.trim()
        : (user.email ?? user.uid);

    final apptRef = _appointments.doc(appointment.id);
    await _firestore.runTransaction((transaction) async {
      final snap = await transaction.get(apptRef);
      if (!snap.exists) throw Exception('Appointment not found.');
      final data = snap.data() ?? const {};
      final status = data['status']?.toString().toLowerCase() ?? '';
      if (status != 'accepted' && status != 'completed') {
        throw Exception(
          'Payments can only be recorded for accepted or completed appointments.',
        );
      }
      if (!isAdminOverride && data['doctorId'] != user.uid) {
        throw Exception('Unauthorized payment update.');
      }

      transaction.update(apptRef, {
        'paymentStatus': 'paid',
        'paymentMethod': method,
        if (refText.isNotEmpty) 'paymentReference': refText,
        'paidAmount': normalizedAmount,
        'collectedBy': collector,
        'paidAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });

    await _createNotification(
      recipientId: appointment.patientId,
      senderId: user.uid,
      title: 'Payment Receipt Recorded',
      body:
          '${FeeHelper.formatFee(normalizedAmount)} ($method) recorded for your visit with ${appointment.doctorName} on ${ScheduleHelper.formatReadableDate(appointment.appointmentDate)}.',
      type: 'payment_recorded',
      appointmentId: appointment.id,
    );
  }

  /// Patient cancels their pending or upcoming accepted appointment and frees the slot.
  Future<void> cancelAppointmentByPatient({
    required AppointmentRecord appointment,
    String reason = '',
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Not authenticated.');
    if (appointment.patientId != user.uid) {
      throw Exception('You can only cancel your own appointments.');
    }

    final apptRef = _appointments.doc(appointment.id);

    await _firestore.runTransaction((transaction) async {
      final snap = await transaction.get(apptRef);
      if (!snap.exists) throw Exception('Appointment not found.');
      final data = snap.data() ?? const {};
      final status = data['status']?.toString() ?? '';
      if (status != 'pending' && status != 'accepted') {
        throw Exception('This appointment cannot be cancelled.');
      }

      final slotRef = appointment.slotId.isNotEmpty
          ? _slots.doc(appointment.slotId)
          : null;
      final slotSnap = slotRef != null ? await transaction.get(slotRef) : null;

      transaction.update(apptRef, {
        'status': 'cancelled',
        'cancelledBy': 'patient',
        if (reason.trim().isNotEmpty) 'cancellationReason': reason.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (slotRef != null && slotSnap != null && slotSnap.exists) {
        transaction.delete(slotRef);
      }
    });

    await _createNotification(
      recipientId: appointment.doctorId,
      senderId: user.uid,
      title: 'Appointment Cancelled',
      body:
          '${appointment.patientName} cancelled the appointment on ${ScheduleHelper.formatReadableDate(appointment.appointmentDate)} at ${appointment.appointmentTime}.',
      type: 'appointment_cancelled',
      appointmentId: appointment.id,
    );
  }

  // ---------------------------------------------------------------------------
  // Digital Prescriptions
  // ---------------------------------------------------------------------------

  Stream<Prescription?> streamPrescription(String appointmentId) {
    return _prescriptions.doc(appointmentId).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return Prescription.fromFirestore(doc.id, doc.data()!);
    });
  }

  Stream<List<Prescription>> streamPatientPrescriptions(String patientId) {
    final currentUser = _resolveCurrentUser();
    if (currentUser == null || currentUser.uid != patientId) {
      return Stream.error(
        Exception('You can only view prescriptions belonging to your account.'),
      );
    }
    return _prescriptions
        .where('patientId', isEqualTo: patientId)
        .snapshots()
        .map((snap) {
          final list = snap.docs
              .map((d) => Prescription.fromFirestore(d.id, d.data()))
              .toList();
          list.sort(
            (a, b) => (b.createdAt ?? DateTime(2000)).compareTo(
              a.createdAt ?? DateTime(2000),
            ),
          );
          return list;
        });
  }

  Future<void> savePrescription({
    required AppointmentRecord appointment,
    required String diagnosis,
    required List<PrescriptionMedication> medications,
    String advice = '',
    String followUpDate = '',
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Not authenticated.');
    if (appointment.doctorId != user.uid) {
      throw Exception('Only the assigned doctor can issue a prescription.');
    }
    if (!appointment.isAccepted && !appointment.isCompleted) {
      throw Exception(
        'Prescriptions can only be issued for accepted or completed appointments.',
      );
    }

    final presRef = _prescriptions.doc(appointment.id);
    final apptRef = _appointments.doc(appointment.id);

    await _firestore.runTransaction((transaction) async {
      final existing = await transaction.get(presRef);
      final apptSnap = await transaction.get(apptRef);
      if (!apptSnap.exists) throw Exception('Appointment not found.');

      transaction.set(presRef, {
        'appointmentId': appointment.id,
        'patientId': appointment.patientId,
        'patientName': appointment.patientName,
        'doctorId': appointment.doctorId,
        'doctorName': appointment.doctorName,
        'doctorSpecialty': appointment.doctorSpecialty,
        'diagnosis': diagnosis.trim(),
        'medications': medications.map((m) => m.toMap()).toList(),
        'advice': advice.trim(),
        'followUpDate': followUpDate.trim(),
        if (!existing.exists) 'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      transaction.update(apptRef, {
        'hasPrescription': true,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });

    await _createNotification(
      recipientId: appointment.patientId,
      senderId: user.uid,
      title: 'Digital Prescription Ready',
      body:
          '${appointment.doctorName} added a digital prescription for your appointment on ${ScheduleHelper.formatReadableDate(appointment.appointmentDate)}.',
      type: 'prescription_added',
      appointmentId: appointment.id,
    );
  }

  // ---------------------------------------------------------------------------
  // Patient Reviews & Ratings
  // ---------------------------------------------------------------------------

  Stream<List<DoctorReview>> streamDoctorReviews(String doctorId) {
    return _reviews.where('doctorId', isEqualTo: doctorId).snapshots().map((
      snap,
    ) {
      final list = snap.docs
          .map((d) => DoctorReview.fromFirestore(d.id, d.data()))
          .toList();
      list.sort(
        (a, b) => (b.createdAt ?? DateTime(2000)).compareTo(
          a.createdAt ?? DateTime(2000),
        ),
      );
      return list;
    });
  }

  Future<void> submitDoctorReview({
    required AppointmentRecord appointment,
    required int rating,
    String comment = '',
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Not authenticated.');
    if (appointment.patientId != user.uid) {
      throw Exception('You can only review your own appointments.');
    }
    if (!appointment.isAccepted && !appointment.isCompleted) {
      throw Exception(
        'Only accepted or completed appointments can be reviewed.',
      );
    }
    if (rating < 1 || rating > 5) {
      throw Exception('Rating must be between 1 and 5.');
    }

    final reviewRef = _reviews.doc(appointment.id);
    final apptRef = _appointments.doc(appointment.id);
    final doctorRef = _doctors.doc(appointment.doctorId);

    await _firestore.runTransaction((transaction) async {
      final reviewSnap = await transaction.get(reviewRef);
      if (reviewSnap.exists) {
        throw Exception('You have already reviewed this appointment.');
      }
      final apptSnap = await transaction.get(apptRef);
      if (!apptSnap.exists) throw Exception('Appointment not found.');
      final doctorSnap = await transaction.get(doctorRef);
      if (!doctorSnap.exists) throw Exception('Doctor not found.');

      final docData = doctorSnap.data() ?? const {};
      final oldCount = docData['ratingCount'] is num
          ? (docData['ratingCount'] as num).toInt()
          : 0;
      final oldAvg = docData['averageRating'] is num
          ? (docData['averageRating'] as num).toDouble()
          : 0.0;
      final newCount = oldCount + 1;
      final newAvg = ((oldAvg * oldCount) + rating) / newCount;

      transaction.set(reviewRef, {
        'appointmentId': appointment.id,
        'doctorId': appointment.doctorId,
        'patientId': user.uid,
        'patientName': appointment.patientName,
        'rating': rating,
        'comment': comment.trim(),
        'createdAt': FieldValue.serverTimestamp(),
      });

      transaction.update(apptRef, {
        'hasReview': true,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      transaction.update(doctorRef, {
        'ratingCount': newCount,
        'averageRating': double.parse(newAvg.toStringAsFixed(2)),
        'lastReviewId': appointment.id,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  // ---------------------------------------------------------------------------
  // In-App Notifications & Reminders
  // ---------------------------------------------------------------------------

  Future<void> _createNotification({
    required String recipientId,
    required String senderId,
    required String title,
    required String body,
    required String type,
    required String appointmentId,
  }) async {
    if (recipientId.isEmpty) return;
    try {
      await _notifications.add({
        'recipientId': recipientId,
        'senderId': senderId,
        'title': title,
        'body': body,
        'type': type,
        'appointmentId': appointmentId,
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Notification creation is non-blocking so core booking/updates never fail.
    }
  }

  Stream<List<AppNotification>> streamNotifications(String uid) {
    return _notifications.where('recipientId', isEqualTo: uid).snapshots().map((
      snap,
    ) {
      final list = snap.docs
          .map((d) => AppNotification.fromFirestore(d.id, d.data()))
          .toList();
      list.sort(
        (a, b) => (b.createdAt ?? DateTime(2000)).compareTo(
          a.createdAt ?? DateTime(2000),
        ),
      );
      return list;
    });
  }

  Future<void> markNotificationRead(String notificationId) async {
    await _notifications.doc(notificationId).update({'isRead': true});
  }

  Future<void> markAllNotificationsRead(List<AppNotification> items) async {
    final unread = items.where((n) => !n.isRead).toList();
    if (unread.isEmpty) return;
    final batch = _firestore.batch();
    for (final item in unread) {
      batch.update(_notifications.doc(item.id), {'isRead': true});
    }
    await batch.commit();
  }

  // ---------------------------------------------------------------------------
  // Admin Operations
  // ---------------------------------------------------------------------------

  /// Checks trusted admin authorization via Auth custom claim or `admins/{uid}`
  /// and returns non-sensitive diagnostic details explaining why verification
  /// succeeded or failed.
  Future<AdminVerificationResult> checkTrustedAdmin(User user) async {
    String projectId = 'unknown';
    try {
      projectId = _firestore.app.options.projectId;
    } catch (_) {
      projectId = 'test-or-unconfigured';
    }

    String? claimError;
    try {
      final tokenResult = await user.getIdTokenResult(true);
      final hasClaim = tokenResult.claims?['admin'] == true;
      if (hasClaim) {
        debugPrint(
          '[AdminAuth] project=$projectId uid=${user.uid} authorized=true (custom_claim)',
        );
        return AdminVerificationResult(
          isAuthorized: true,
          projectId: projectId,
          uid: user.uid,
          hasAdminClaim: true,
        );
      }
    } on FirebaseException catch (e) {
      claimError = e.code;
      debugPrint(
        '[AdminAuth] project=$projectId uid=${user.uid} claimCheckError=${e.code}',
      );
    } catch (_) {
      claimError = 'claim-check-failed';
    }

    try {
      DocumentSnapshot<Map<String, dynamic>> adminDoc;
      try {
        adminDoc = await _admins
            .doc(user.uid)
            .get(const GetOptions(source: Source.server));
      } on FirebaseException catch (e) {
        if (e.code == 'unavailable') {
          adminDoc = await _admins.doc(user.uid).get();
        } else {
          rethrow;
        }
      }

      debugPrint(
        '[AdminAuth] project=$projectId uid=${user.uid} '
        'adminDocExists=${adminDoc.exists} fromCache=${adminDoc.metadata.isFromCache} '
        'claimError=${claimError ?? 'none'}',
      );
      return AdminVerificationResult(
        isAuthorized: adminDoc.exists,
        projectId: projectId,
        uid: user.uid,
        adminDocExists: adminDoc.exists,
        fromCache: adminDoc.metadata.isFromCache,
      );
    } on FirebaseException catch (e) {
      debugPrint(
        '[AdminAuth] project=$projectId uid=${user.uid} '
        'firestoreError=${e.code} message=${e.message}',
      );
      return AdminVerificationResult(
        isAuthorized: false,
        projectId: projectId,
        uid: user.uid,
        errorCode: e.code,
        errorMessage: e.message,
      );
    } catch (e) {
      debugPrint(
        '[AdminAuth] project=$projectId uid=${user.uid} unexpectedError=$e',
      );
      return AdminVerificationResult(
        isAuthorized: false,
        projectId: projectId,
        uid: user.uid,
        errorCode: 'unknown',
        errorMessage: '$e',
      );
    }
  }

  /// Verifies trusted admin authorization via Auth custom claim or `admins/{uid}`.
  Future<bool> isTrustedAdmin(User user) async {
    final result = await checkTrustedAdmin(user);
    return result.isAuthorized;
  }

  Stream<List<PatientProfile>> streamAllPatients() {
    return _users
        .where('role', isEqualTo: 'patient')
        .snapshots()
        .map(
          (snap) =>
              snap.docs
                  .map(
                    (doc) => PatientProfile.fromFirestore(doc.id, doc.data()),
                  )
                  .toList()
                ..sort((a, b) => a.name.compareTo(b.name)),
        );
  }

  Future<void> adminUpdateDoctorStatus({
    required String doctorId,
    required String status,
    String reason = '',
  }) async {
    await _doctors.doc(doctorId).update({
      'verificationStatus': status,
      if (reason.trim().isNotEmpty) 'reviewNote': reason.trim(),
      'reviewedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> adminSetUserActive({
    required String uid,
    required bool isActive,
  }) async {
    await _users.doc(uid).update({
      'isActive': isActive,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> adminCancelAppointment({
    required AppointmentRecord appointment,
    String reason = 'Cancelled by administrator',
  }) async {
    final apptRef = _appointments.doc(appointment.id);

    await _firestore.runTransaction((transaction) async {
      final snap = await transaction.get(apptRef);
      if (!snap.exists) throw Exception('Appointment not found.');

      final slotRef = appointment.slotId.isNotEmpty
          ? _slots.doc(appointment.slotId)
          : null;
      final slotSnap = slotRef != null ? await transaction.get(slotRef) : null;

      transaction.update(apptRef, {
        'status': 'cancelled',
        'cancelledBy': 'admin',
        'cancellationReason': reason.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (slotRef != null && slotSnap != null && slotSnap.exists) {
        transaction.delete(slotRef);
      }
    });

    await _createNotification(
      recipientId: appointment.patientId,
      senderId: _auth.currentUser?.uid ?? '',
      title: 'Appointment Cancelled by Admin',
      body:
          'Your appointment with ${appointment.doctorName} on ${ScheduleHelper.formatReadableDate(appointment.appointmentDate)} was cancelled ($reason).',
      type: 'appointment_cancelled',
      appointmentId: appointment.id,
    );
  }
}

/// Lightweight snapshot metadata summary for offline cache / sync UI badges.
class FirestoreSyncState {
  final bool isFromCache;
  final bool hasPendingWrites;

  const FirestoreSyncState({
    this.isFromCache = false,
    this.hasPendingWrites = false,
  });
}

/// Non-sensitive diagnostic summary returned by [FirestoreService.checkTrustedAdmin].
class AdminVerificationResult {
  final bool isAuthorized;
  final String projectId;
  final String uid;
  final bool hasAdminClaim;
  final bool? adminDocExists;
  final bool? fromCache;
  final String? errorCode;
  final String? errorMessage;

  const AdminVerificationResult({
    required this.isAuthorized,
    required this.projectId,
    required this.uid,
    this.hasAdminClaim = false,
    this.adminDocExists,
    this.fromCache,
    this.errorCode,
    this.errorMessage,
  });

  String get diagnosticSummary {
    if (isAuthorized) {
      return hasAdminClaim
          ? 'Authorized via Firebase Auth admin custom claim.'
          : 'Authorized via admins/$uid document.';
    }
    if (errorCode == 'permission-denied') {
      return 'Firestore returned permission-denied when reading admins/$uid '
          'in project "$projectId". Deploy the updated firestore.rules (which '
          'allow owners to read admins/{uid}) to Firebase.';
    }
    if (errorCode != null) {
      return 'Firestore read on admins/$uid failed ($errorCode): '
          '${errorMessage ?? 'unknown error'}.';
    }
    if (adminDocExists == false) {
      return 'No document found at admins/$uid in project "$projectId" '
          '(database: default${fromCache == true ? ', local cache' : ', checked server'}). '
          'Verify the Document ID matches the UID above exactly.';
    }
    return 'Admin authorization check failed in project "$projectId".';
  }
}
