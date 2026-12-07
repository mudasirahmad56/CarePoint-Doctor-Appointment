import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { after, before, beforeEach, test } from 'node:test';
import {
  Timestamp,
  addDoc,
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  query,
  runTransaction,
  setDoc,
  updateDoc,
  where,
} from 'firebase/firestore';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore as getAdminFirestore } from 'firebase-admin/firestore';
import { removeLegacySlotPatientIds } from '../scripts/migrate_legacy_appointment_slots.mjs';

const projectId = 'demo-carepoint-rules';
const now = Timestamp.fromDate(new Date('2026-01-15T12:00:00Z'));
let testEnv;

before(async () => {
  const rules = await readFile(new URL('../firestore.rules', import.meta.url), 'utf8');
  testEnv = await initializeTestEnvironment({
    projectId,
    firestore: { rules },
  });
});

after(async () => {
  await testEnv.cleanup();
});

beforeEach(async () => {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    const approvedDoctor = {
      name: 'Dr One',
      email: 'doctor1@example.test',
      specialty: 'General Practice',
      qualification: 'MBBS',
      pmdcNumber: 'PMDC-1',
      hospital: 'CarePoint',
      city: 'Lahore',
      clinicPhone: '',
      clinicAddress: 'CarePoint Clinic',
      fee: '1000',
      availableDays: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
      availableTimeSlots: ['09:00 AM', '10:00 AM', '11:00 AM', '12:00 PM'],
      blockedDates: ['2026-01-16'],
      verificationStatus: 'approved',
      ratingCount: 0,
    };
    const pendingDoctor = {
      ...approvedDoctor,
      name: 'Dr Two',
      email: 'doctor2@example.test',
      pmdcNumber: 'PMDC-2',
      verificationStatus: 'pending',
    };

    await Promise.all([
      setDoc(doc(db, 'doctors', 'doctor-1'), approvedDoctor),
      setDoc(doc(db, 'doctors', 'doctor-2'), pendingDoctor),
      setDoc(doc(db, 'admins', 'trusted-admin'), { source: 'test-fixture' }),
      setDoc(doc(db, 'users', 'untrusted-admin'), {
        role: 'admin',
        name: 'Untrusted Admin',
      }),
      setDoc(doc(db, 'appointments', 'own-appointment'), {
        appointmentId: 'own-appointment',
        patientId: 'patient-1',
        patientName: 'Patient One',
        patientEmail: 'patient1@example.test',
        patientPhone: '',
        doctorId: 'doctor-1',
        doctorName: 'Dr One',
        doctorSpecialty: 'General Practice',
        doctorHospital: 'CarePoint',
        doctorCity: 'Lahore',
        clinicPhone: '',
        fee: '1000',
        appointmentDate: now,
        dateKey: '2026-01-15',
        appointmentTime: '09:00 AM',
        status: 'accepted',
        notes: '',
        paymentStatus: 'unpaid',
        slotId: 'doctor-1_2026-01-15_09_00_AM',
        hasPrescription: false,
        hasReview: false,
        createdAt: now,
        updatedAt: now,
      }),
      setDoc(doc(db, 'appointments', 'other-appointment'), {
        appointmentId: 'other-appointment',
        patientId: 'patient-2',
        patientName: 'Patient Two',
        patientEmail: 'patient2@example.test',
        patientPhone: '',
        doctorId: 'doctor-2',
        doctorName: 'Dr Two',
        doctorSpecialty: 'General Practice',
        doctorHospital: 'CarePoint',
        doctorCity: 'Lahore',
        clinicPhone: '',
        fee: '1000',
        appointmentDate: now,
        dateKey: '2026-01-15',
        appointmentTime: '10:00 AM',
        status: 'accepted',
        notes: '',
        paymentStatus: 'unpaid',
        slotId: 'doctor-2_2026-01-15_10_00_AM',
        hasPrescription: false,
        hasReview: false,
        createdAt: now,
        updatedAt: now,
      }),
      setDoc(doc(db, 'appointments', 'pending-appointment'), {
        patientId: 'patient-1',
        patientName: 'Patient One',
        patientEmail: 'patient1@example.test',
        patientPhone: '',
        doctorId: 'doctor-1',
        doctorName: 'Dr One',
        doctorSpecialty: 'General Practice',
        doctorHospital: 'CarePoint',
        doctorCity: 'Lahore',
        clinicPhone: '',
        fee: '1000',
        appointmentDate: now,
        dateKey: '2026-01-15',
        appointmentTime: '11:00 AM',
        status: 'pending',
        notes: '',
        paymentStatus: 'unpaid',
        slotId: 'doctor-1_2026-01-15_11_00_AM',
        hasPrescription: false,
        hasReview: false,
        createdAt: now,
        updatedAt: now,
      }),
      setDoc(doc(db, 'prescriptions', 'own-appointment'), {
        appointmentId: 'own-appointment',
        patientId: 'patient-1',
        patientName: 'Patient One',
        doctorId: 'doctor-1',
        doctorName: 'Dr One',
        doctorSpecialty: 'General Practice',
        diagnosis: 'Test',
        medications: [],
        advice: '',
        followUpDate: '',
        createdAt: now,
        updatedAt: now,
      }),
      setDoc(doc(db, 'prescriptions', 'other-appointment'), {
        appointmentId: 'other-appointment',
        patientId: 'patient-2',
        patientName: 'Patient Two',
        doctorId: 'doctor-2',
        doctorName: 'Dr Two',
        doctorSpecialty: 'General Practice',
        diagnosis: 'Test',
        medications: [],
        advice: '',
        followUpDate: '',
        createdAt: now,
        updatedAt: now,
      }),
      setDoc(doc(db, 'appointment_slots', 'doctor-1_2026-01-15_09_00_AM'), {
        doctorId: 'doctor-1',
        appointmentId: 'own-appointment',
        dateKey: '2026-01-15',
        appointmentTime: '09:00 AM',
        status: 'booked',
        createdAt: now,
      }),
    ]);
    await setDoc(doc(db, 'appointments', 'new-prescription'), {
      patientId: 'patient-1',
      patientName: 'Patient One',
      patientEmail: 'patient1@example.test',
      patientPhone: '',
      doctorId: 'doctor-1',
      doctorName: 'Dr One',
      doctorSpecialty: 'General Practice',
      doctorHospital: 'CarePoint',
      doctorCity: 'Lahore',
      clinicPhone: '',
      fee: '1000',
      appointmentDate: now,
      dateKey: '2026-01-15',
      appointmentTime: '12:00 PM',
      status: 'accepted',
      notes: '',
      paymentStatus: 'unpaid',
      slotId: 'doctor-1_2026-01-15_12_00_PM',
      hasPrescription: false,
      hasReview: false,
      createdAt: now,
      updatedAt: now,
    });
  });
});

function dbFor(uid, claims = {}) {
  return testEnv.authenticatedContext(uid, claims).firestore();
}

test('patients can query only their own prescriptions', async () => {
  const db = dbFor('patient-1');
  const own = await assertSucceeds(
    getDocs(query(collection(db, 'prescriptions'), where('patientId', '==', 'patient-1'))),
  );
  assert.equal(own.size, 1);
  await assertFails(getDoc(doc(db, 'prescriptions', 'other-appointment')));
  await assertFails(getDocs(collection(db, 'prescriptions')));
});

test('only the assigned doctor can read or write an appointment prescription', async () => {
  const assignedDoctor = dbFor('doctor-1');
  const otherDoctor = dbFor('doctor-2');

  await assertSucceeds(getDoc(doc(assignedDoctor, 'prescriptions', 'own-appointment')));
  await assertFails(getDoc(doc(otherDoctor, 'prescriptions', 'own-appointment')));

  await assertSucceeds(
    runTransaction(assignedDoctor, async (transaction) => {
      const prescriptionRef = doc(assignedDoctor, 'prescriptions', 'own-appointment');
      const appointmentRef = doc(assignedDoctor, 'appointments', 'own-appointment');
      const existing = await transaction.get(prescriptionRef);
      const appointment = await transaction.get(appointmentRef);
      assert.equal(existing.exists(), true);
      assert.equal(appointment.data().doctorId, 'doctor-1');
      transaction.set(
        prescriptionRef,
        { diagnosis: 'Updated diagnosis', updatedAt: Timestamp.now() },
        { merge: true },
      );
    }),
  );
  await assertFails(
    setDoc(doc(otherDoctor, 'prescriptions', 'own-appointment'), {
      appointmentId: 'own-appointment',
      patientId: 'patient-1',
      patientName: 'Patient One',
      doctorId: 'doctor-2',
      doctorName: 'Dr Two',
      doctorSpecialty: 'General Practice',
      diagnosis: 'Not authorized',
      medications: [],
      advice: '',
      followUpDate: '',
      createdAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
    }),
  );
});

test('pending or rejected doctors cannot create or update prescriptions', async () => {
  const pendingDoctor = dbFor('doctor-2');

  await assertFails(
    setDoc(doc(pendingDoctor, 'prescriptions', 'other-appointment'), {
      appointmentId: 'other-appointment',
      patientId: 'patient-2',
      patientName: 'Patient Two',
      doctorId: 'doctor-2',
      doctorName: 'Dr Two',
      doctorSpecialty: 'General Practice',
      diagnosis: 'Should be denied',
      medications: [],
      advice: '',
      followUpDate: '',
      createdAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
    }),
  );

  await assertFails(
    updateDoc(doc(pendingDoctor, 'prescriptions', 'other-appointment'), {
      diagnosis: 'Should also be denied',
      updatedAt: Timestamp.now(),
    }),
  );
});

test('assigned doctor creates a prescription with its appointment atomically', async () => {
  const db = dbFor('doctor-1');
  const appointmentRef = doc(db, 'appointments', 'new-prescription');
  const prescriptionRef = doc(db, 'prescriptions', 'new-prescription');

  await assertSucceeds(
    runTransaction(db, async (transaction) => {
      const appointment = await transaction.get(appointmentRef);
      const existing = await transaction.get(prescriptionRef);
      assert.equal(appointment.data().status, 'accepted');
      assert.equal(existing.exists(), false);
      transaction.set(prescriptionRef, {
        appointmentId: 'new-prescription',
        patientId: 'patient-1',
        patientName: 'Patient One',
        doctorId: 'doctor-1',
        doctorName: 'Dr One',
        doctorSpecialty: 'General Practice',
        diagnosis: 'Test diagnosis',
        medications: [{ name: 'Medicine', dosage: '1 tablet', frequency: 'Daily', duration: '5 days' }],
        advice: '',
        followUpDate: '',
        createdAt: Timestamp.now(),
        updatedAt: Timestamp.now(),
      });
      transaction.update(appointmentRef, {
        hasPrescription: true,
        updatedAt: Timestamp.now(),
      });
    }),
  );
});

test('trusted admin access uses the registry, not a client role field', async () => {
  const trustedAdmin = dbFor('trusted-admin');
  const claimAdmin = dbFor('claim-admin', { admin: true });
  const untrustedAdmin = dbFor('untrusted-admin');

  await assertSucceeds(getDocs(collection(trustedAdmin, 'appointments')));
  await assertSucceeds(getDocs(collection(claimAdmin, 'appointments')));
  await assertSucceeds(getDoc(doc(trustedAdmin, 'prescriptions', 'other-appointment')));
  await assertFails(getDocs(collection(untrustedAdmin, 'appointments')));
  await assertFails(
    setDoc(doc(untrustedAdmin, 'admins', 'untrusted-admin'), { enabled: true }),
  );
  await assertFails(
    updateDoc(doc(untrustedAdmin, 'doctors', 'doctor-2'), {
      verificationStatus: 'approved',
      reviewedAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
    }),
  );
});

test('appointments are readable only by their patient, assigned doctor, or trusted admin', async () => {
  await assertSucceeds(getDoc(doc(dbFor('patient-1'), 'appointments', 'own-appointment')));
  await assertFails(getDoc(doc(dbFor('patient-1'), 'appointments', 'other-appointment')));
  await assertSucceeds(getDoc(doc(dbFor('doctor-1'), 'appointments', 'own-appointment')));
  await assertFails(getDoc(doc(dbFor('doctor-2'), 'appointments', 'own-appointment')));
});

test('doctor owners cannot self-approve, and admins can approve verified profiles', async () => {
  const owner = dbFor('doctor-2');
  const approvedDoctors = query(
    collection(owner, 'doctors'),
    where('verificationStatus', '==', 'approved'),
  );

  await assertFails(
    updateDoc(doc(owner, 'doctors', 'doctor-2'), {
      verificationStatus: 'approved',
      reviewedAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
    }),
  );
  await assertFails(
    updateDoc(doc(owner, 'doctors', 'doctor-2'), {
      pmdcNumber: 'CHANGED',
      updatedAt: Timestamp.now(),
    }),
  );
  await assertSucceeds(getDocs(approvedDoctors));
  assert.equal((await getDocs(approvedDoctors)).size, 1);

  await assertSucceeds(
    updateDoc(doc(dbFor('trusted-admin'), 'doctors', 'doctor-2'), {
      verificationStatus: 'approved',
      reviewedAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
    }),
  );
});

test('booking creates a linked slot and appointment atomically', async () => {
  const db = dbFor('patient-1');
  const appointmentRef = doc(db, 'appointments', 'new-booking');
  const slotId = 'doctor-1_2026-01-17_09_00_AM';
  const slotRef = doc(db, 'appointment_slots', slotId);
  const bookingDate = Timestamp.fromDate(new Date('2026-01-17T00:00:00Z'));
  const slotData = {
    doctorId: 'doctor-1',
    appointmentId: 'new-booking',
    dateKey: '2026-01-17',
    appointmentTime: '09:00 AM',
    status: 'booked',
    createdAt: Timestamp.now(),
  };
  const appointmentData = {
    patientId: 'patient-1',
    patientName: 'Patient One',
    patientEmail: 'patient1@example.test',
    patientPhone: '',
    doctorId: 'doctor-1',
    doctorName: 'Dr One',
    doctorSpecialty: 'General Practice',
    doctorHospital: 'CarePoint',
    doctorCity: 'Lahore',
    clinicPhone: '',
    fee: '1000',
    appointmentDate: bookingDate,
    dateKey: '2026-01-17',
    appointmentTime: '09:00 AM',
    status: 'pending',
    notes: '',
    paymentStatus: 'unpaid',
    slotId,
    hasPrescription: false,
    hasReview: false,
    createdAt: Timestamp.now(),
    updatedAt: Timestamp.now(),
  };

  await assertSucceeds(
    runTransaction(db, async (transaction) => {
      transaction.set(slotRef, slotData);
      transaction.set(appointmentRef, appointmentData);
    }),
  );

  const forgedSlotId = `${slotId}_duplicate`;
  await assertFails(
    runTransaction(db, async (transaction) => {
      transaction.set(doc(db, 'appointment_slots', forgedSlotId), {
        ...slotData,
        appointmentId: 'forged-booking',
      });
      transaction.set(doc(db, 'appointments', 'forged-booking'), {
        ...appointmentData,
        slotId: forgedSlotId,
      });
    }),
  );

  const inconsistentSlotId = 'doctor-1_2026-01-16_08_00_AM';
  await assertFails(
    runTransaction(db, async (transaction) => {
      transaction.set(doc(db, 'appointment_slots', inconsistentSlotId), {
        ...slotData,
        appointmentId: 'inconsistent-booking',
        appointmentTime: '08:00 AM',
        dateKey: '2026-01-16',
      });
      transaction.set(doc(db, 'appointments', 'inconsistent-booking'), {
        ...appointmentData,
        appointmentTime: '08:00 AM',
        slotId: inconsistentSlotId,
        fee: '9999',
      });
    }),
  );

  await assertFails(
    setDoc(doc(db, 'appointments', 'unlocked-booking'), {
      patientId: 'patient-1',
      doctorId: 'doctor-1',
      status: 'pending',
    }),
  );
});

test('active slots cannot be deleted without cancelling or rescheduling the appointment', async () => {
  const db = dbFor('patient-1');
  const slotRef = doc(db, 'appointment_slots', 'doctor-1_2026-01-15_09_00_AM');
  const appointmentRef = doc(db, 'appointments', 'own-appointment');

  await assertFails(deleteDoc(slotRef));

  await assertSucceeds(
    runTransaction(db, async (transaction) => {
      transaction.update(appointmentRef, {
        status: 'cancelled',
        cancelledBy: 'patient',
        updatedAt: Timestamp.now(),
      });
      transaction.delete(slotRef);
    }),
  );

  const deletedSlot = await assertSucceeds(getDoc(slotRef));
  assert.equal(deletedSlot.exists(), false);
});

test('notification writes must match an appointment participant and event', async () => {
  const db = dbFor('patient-1');
  const baseNotification = {
    senderId: 'patient-1',
    title: 'Appointment request',
    body: 'A request was made.',
    type: 'booking_request',
    appointmentId: 'pending-appointment',
    isRead: false,
    createdAt: Timestamp.now(),
  };

  await assertSucceeds(
    addDoc(collection(db, 'notifications'), {
      ...baseNotification,
      recipientId: 'doctor-1',
    }),
  );
  await assertFails(
    addDoc(collection(db, 'notifications'), {
      ...baseNotification,
      recipientId: 'patient-2',
    }),
  );
});

test('reviews must match the appointment doctor and update the appointment atomically', async () => {
  const db = dbFor('patient-1');
  const reviewRef = doc(db, 'reviews', 'own-appointment');
  const appointmentRef = doc(db, 'appointments', 'own-appointment');
  const doctorRef = doc(db, 'doctors', 'doctor-1');

  await assertSucceeds(
    runTransaction(db, async (transaction) => {
      const appointment = await transaction.get(appointmentRef);
      const doctor = await transaction.get(doctorRef);
      assert.equal(appointment.data().patientId, 'patient-1');
      assert.equal(doctor.exists(), true);
      transaction.set(reviewRef, {
        appointmentId: 'own-appointment',
        doctorId: 'doctor-1',
        patientId: 'patient-1',
        patientName: 'Patient One',
        rating: 5,
        comment: 'Good care',
        createdAt: Timestamp.now(),
      });
      transaction.update(appointmentRef, {
        hasReview: true,
        updatedAt: Timestamp.now(),
      });
      transaction.update(doctorRef, {
        ratingCount: 1,
        averageRating: 5,
        lastReviewId: 'own-appointment',
        updatedAt: Timestamp.now(),
      });
    }),
  );
});

test('patients cannot forge a doctor rating aggregate in their review transaction', async () => {
  const db = dbFor('patient-1');
  const reviewRef = doc(db, 'reviews', 'own-appointment');
  const appointmentRef = doc(db, 'appointments', 'own-appointment');
  const doctorRef = doc(db, 'doctors', 'doctor-1');

  await assertFails(
    runTransaction(db, async (transaction) => {
      await transaction.get(appointmentRef);
      await transaction.get(doctorRef);
      transaction.set(reviewRef, {
        appointmentId: 'own-appointment',
        doctorId: 'doctor-1',
        patientId: 'patient-1',
        patientName: 'Patient One',
        rating: 5,
        comment: 'Good care',
        createdAt: Timestamp.now(),
      });
      transaction.update(appointmentRef, {
        hasReview: true,
        updatedAt: Timestamp.now(),
      });
      transaction.update(doctorRef, {
        ratingCount: 1,
        averageRating: 1,
        lastReviewId: 'own-appointment',
        updatedAt: Timestamp.now(),
      });
    }),
  );
});

test('legacy slot migration is dry-run by default and removes only patientId', async () => {
  const app = initializeApp({ projectId }, 'legacy-slot-migration-test');
  try {
    const db = getAdminFirestore(app);
    const slotRef = db.collection('appointment_slots').doc('legacy-slot');
    await slotRef.set({
      patientId: 'patient-1',
      doctorId: 'doctor-1',
      appointmentId: 'own-appointment',
      dateKey: '2026-01-15',
      appointmentTime: '09:00 AM',
      status: 'booked',
    });

    assert.equal(await removeLegacySlotPatientIds(db), 1);
    assert.equal((await slotRef.get()).get('patientId'), 'patient-1');

    assert.equal(await removeLegacySlotPatientIds(db, { apply: true }), 1);
    const migratedSlot = (await slotRef.get()).data();
    assert.equal(Object.hasOwn(migratedSlot, 'patientId'), false);
    assert.equal(migratedSlot.appointmentId, 'own-appointment');
  } finally {
    await deleteApp(app);
  }
});

