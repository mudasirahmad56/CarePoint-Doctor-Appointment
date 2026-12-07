import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/doctor.dart';
import '../../models/patient_profile.dart';
import '../../services/doctor_personal_info_service.dart';
import '../../services/firestore_service.dart';
import '../../services/profile_image_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/carepoint_widgets.dart';
import '../../widgets/profile_photo_picker.dart';

/// Profile & Settings screen for verified Doctors.
class DoctorProfileScreen extends StatelessWidget {
  final String doctorUid;
  final FirestoreService firestoreService;
  final VoidCallback onOpenScheduleEditor;
  final ProfileImageService? imageService;

  const DoctorProfileScreen({
    super.key,
    required this.doctorUid,
    required this.firestoreService,
    required this.onOpenScheduleEditor,
    this.imageService,
  });

  void _openEditProfile(BuildContext context, Doctor doctor) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DoctorProfileEditScreen(
          doctor: doctor,
          firestoreService: firestoreService,
          imageService: imageService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Doctor Profile')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: firestoreService.streamDoctorDoc(doctorUid),
        builder: (context, doctorSnap) {
          if (doctorSnap.connectionState == ConnectionState.waiting &&
              !doctorSnap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (doctorSnap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: EmptyStateCard(
                  icon: Icons.error_outline_rounded,
                  title: 'Unable to load doctor profile',
                  message: '${doctorSnap.error}',
                ),
              ),
            );
          }

          final parsedDoctor = Doctor.fromFirestore(
            doctorUid,
            doctorSnap.data?.data() ?? const {},
          );

          return StreamBuilder<PatientProfile>(
            stream: firestoreService.streamPatientProfile(doctorUid),
            builder: (context, userSnap) {
              final userProfile = userSnap.data;
              final notificationsEnabled =
                  userProfile?.notificationsEnabled ?? true;

              // Merge fallback contact fields from users/{uid} when legacy
              // doctors/{uid} documents haven't stored them yet.
              final effectiveDoctor = Doctor(
                id: parsedDoctor.id,
                name: parsedDoctor.name == 'Doctor' && userProfile != null
                    ? userProfile.name
                    : parsedDoctor.name,
                email: parsedDoctor.email.isNotEmpty
                    ? parsedDoctor.email
                    : (userProfile?.email ?? ''),
                specialty: parsedDoctor.specialty,
                experience: parsedDoctor.experience,
                rating: parsedDoctor.rating,
                rawFee: parsedDoctor.rawFee,
                mobilePhone: parsedDoctor.mobilePhone.isNotEmpty
                    ? parsedDoctor.mobilePhone
                    : (userProfile?.phone ?? ''),
                clinicPhone: parsedDoctor.clinicPhone,
                emergencyContact: parsedDoctor.emergencyContact.isNotEmpty
                    ? parsedDoctor.emergencyContact
                    : (userProfile?.emergencyContact ?? ''),
                initials: parsedDoctor.initials,
                icon: parsedDoctor.icon,
                qualification: parsedDoctor.qualification,
                pmdcNumber: parsedDoctor.pmdcNumber,
                hospital: parsedDoctor.hospital,
                city: parsedDoctor.city,
                clinicAddress: parsedDoctor.clinicAddress,
                bio: parsedDoctor.bio,
                verificationStatus: parsedDoctor.verificationStatus,
                availableDays: parsedDoctor.availableDays,
                availableTimeSlots: parsedDoctor.availableTimeSlots,
                blockedDates: parsedDoctor.blockedDates,
                startTime: parsedDoctor.startTime,
                endTime: parsedDoctor.endTime,
                breakStart: parsedDoctor.breakStart,
                breakEnd: parsedDoctor.breakEnd,
                slotDurationMinutes: parsedDoctor.slotDurationMinutes,
                ratingCount: parsedDoctor.ratingCount,
                averageRating: parsedDoctor.averageRating,
                createdAt: parsedDoctor.createdAt,
              );

              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryNavy,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Row(
                          children: [
                            ProfilePhotoAvatar(
                              uid: doctorUid,
                              initials: effectiveDoctor.initials,
                              radius: 36,
                              backgroundColor: AppTheme.surfaceColor,
                              foregroundColor: AppTheme.primaryBlue,
                              imageService: imageService,
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    effectiveDoctor.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 19,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    effectiveDoctor.specialty,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    effectiveDoctor.email,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Edit Profile',
                              onPressed: () =>
                                  _openEditProfile(context, effectiveDoctor),
                              icon: const Icon(
                                Icons.edit_outlined,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'Professional & Contact Details',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                        color: AppTheme.darkText,
                                      ),
                                    ),
                                  ),
                                  StatusBadge(
                                    status: effectiveDoctor.verificationStatus,
                                  ),
                                ],
                              ),
                              const Divider(height: 22),
                              FutureBuilder<DoctorPersonalInfo>(
                                future: DoctorPersonalInfoService().load(
                                  uid: doctorUid,
                                  fallbackMobilePhone:
                                      effectiveDoctor.mobilePhone,
                                  fallbackEmergencyContact:
                                      effectiveDoctor.emergencyContact,
                                ),
                                builder: (context, personalInfoSnapshot) {
                                  if (personalInfoSnapshot.hasError) {
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      child: Text(
                                        'Unable to load device-only contact details: ${personalInfoSnapshot.error}',
                                        style: const TextStyle(
                                          color: AppTheme.errorRed,
                                        ),
                                      ),
                                    );
                                  }
                                  if (!personalInfoSnapshot.hasData) {
                                    return const Padding(
                                      padding: EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      child: LinearProgressIndicator(),
                                    );
                                  }

                                  final personalInfo =
                                      personalInfoSnapshot.data!;
                                  return Column(
                                    children: [
                                      InfoRow(
                                        icon: Icons.phone_android_outlined,
                                        label:
                                            'Personal Mobile (on this device)',
                                        value: personalInfo.mobilePhone.isEmpty
                                            ? 'Not provided'
                                            : personalInfo.mobilePhone,
                                      ),
                                      InfoRow(
                                        icon: Icons.phone_outlined,
                                        label: 'Clinic Contact',
                                        value:
                                            effectiveDoctor.clinicPhone.isEmpty
                                            ? 'Not provided'
                                            : effectiveDoctor.clinicPhone,
                                      ),
                                      InfoRow(
                                        icon: Icons.contact_phone_outlined,
                                        label: 'Emergency (on this device)',
                                        value:
                                            personalInfo
                                                .emergencyContact
                                                .isEmpty
                                            ? 'Not provided'
                                            : personalInfo.emergencyContact,
                                      ),
                                    ],
                                  );
                                },
                              ),
                              InfoRow(
                                icon: Icons.school_outlined,
                                label: 'Qualification',
                                value: effectiveDoctor.qualification.isEmpty
                                    ? 'Not provided'
                                    : effectiveDoctor.qualification,
                              ),
                              InfoRow(
                                icon: Icons.badge_outlined,
                                label: 'PMDC No.',
                                value: effectiveDoctor.pmdcNumber.isEmpty
                                    ? 'Not provided'
                                    : effectiveDoctor.pmdcNumber,
                              ),
                              InfoRow(
                                icon: Icons.local_hospital_outlined,
                                label: 'Hospital',
                                value: effectiveDoctor.hospital.isEmpty
                                    ? 'Not provided'
                                    : '${effectiveDoctor.hospital}${effectiveDoctor.city.isNotEmpty ? ', ${effectiveDoctor.city}' : ''}',
                              ),
                              InfoRow(
                                icon: Icons.work_history_outlined,
                                label: 'Experience',
                                value: effectiveDoctor.experience,
                              ),
                              InfoRow(
                                icon: Icons.payments_outlined,
                                label: 'Fee',
                                value: effectiveDoctor.formattedFee,
                              ),
                              InfoRow(
                                icon: Icons.schedule_outlined,
                                label: 'Working Days',
                                value: effectiveDoctor.availableDays.join(', '),
                              ),
                              InfoRow(
                                icon: Icons.access_time_outlined,
                                label: 'Schedule',
                                value:
                                    '${effectiveDoctor.startTime} – ${effectiveDoctor.endTime} (${effectiveDoctor.availableTimeSlots.length} slots)',
                              ),
                              if (effectiveDoctor.blockedDates.isNotEmpty)
                                InfoRow(
                                  icon: Icons.event_busy_outlined,
                                  label: 'Blocked Dates',
                                  value: effectiveDoctor.blockedDates.join(
                                    ', ',
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'ACCOUNT & SETTINGS',
                        style: TextStyle(
                          color: AppTheme.mutedText,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ProfileOptionCard(
                        icon: Icons.person_outline_rounded,
                        title: 'Edit Doctor Profile',
                        subtitle: 'Update name, mobile, clinic contact, emergency contact, fee & photo',
                        onTap: () => _openEditProfile(context, effectiveDoctor),
                      ),
                      ProfileOptionCard(
                        icon: Icons.edit_calendar_outlined,
                        title: 'Schedule & Availability',
                        subtitle:
                            'Configure working days, time slots & leave dates',
                        onTap: () {
                          Navigator.pop(context);
                          onOpenScheduleEditor();
                        },
                      ),
                      Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: SwitchListTile(
                          secondary: const Icon(
                            Icons.notifications_outlined,
                            color: AppTheme.primaryBlue,
                          ),
                          title: const Text(
                            'Notification Preferences',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Receive alerts for booking requests & cancellations',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.mutedText,
                            ),
                          ),
                          value: notificationsEnabled,
                          onChanged: (val) async {
                            try {
                              await firestoreService
                                  .updateNotificationPreference(
                                    uid: doctorUid,
                                    enabled: val,
                                  );
                            } catch (e) {
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Could not update preference: $e',
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      ),
                      ProfileOptionCard(
                        icon: Icons.help_outline_rounded,
                        title: 'Help & Support',
                        subtitle: 'Doctor workflow, prescriptions, and schedule rules',
                        onTap: () => showDialog<void>(
                          context: context,
                          builder: (dialogContext) => AlertDialog(
                            title: const Text('Doctor Help & Support'),
                            content: const Text(
                              '• Review patient details and accept or reject pending bookings.\n'
                              '• Rejecting an appointment automatically releases the locked slot.\n'
                              '• Mark accepted visits completed and issue digital prescriptions.\n'
                              '• Use Schedule & Availability to configure slots, break windows, and blocked leave dates.',
                            ),
                            actions: [
                              FilledButton(
                                onPressed: () => Navigator.pop(dialogContext),
                                child: const Text('Close'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      LogoutCard(
                        onTap: () =>
                            AuthSignOutHelper.confirmAndSignOut(context),
                      ),
                      const SizedBox(height: 18),
                      const Center(
                        child: Text(
                          'CarePoint Doctor Portal • Version 1.0.0',
                          style: TextStyle(
                            color: AppTheme.mutedText,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Focused form screen allowing doctors to update personal, clinic, emergency,
/// fee, and profile picture details without resetting schedule settings.
class DoctorProfileEditScreen extends StatefulWidget {
  final Doctor doctor;
  final FirestoreService firestoreService;
  final ProfileImageService? imageService;
  final DoctorPersonalInfoService? personalInfoService;

  const DoctorProfileEditScreen({
    super.key,
    required this.doctor,
    required this.firestoreService,
    this.imageService,
    this.personalInfoService,
  });

  @override
  State<DoctorProfileEditScreen> createState() =>
      _DoctorProfileEditScreenState();
}

class _DoctorProfileEditScreenState extends State<DoctorProfileEditScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _mobilePhoneController;
  late final TextEditingController _clinicPhoneController;
  late final TextEditingController _emergencyContactController;
  late final TextEditingController _specialtyController;
  late final TextEditingController _qualificationController;
  late final TextEditingController _pmdcController;
  late final TextEditingController _hospitalController;
  late final TextEditingController _cityController;
  late final TextEditingController _clinicAddressController;
  late final TextEditingController _experienceController;
  late final TextEditingController _feeController;
  late final TextEditingController _bioController;

  bool _saving = false;
  bool _loadingPersonalInfo = true;
  String? _personalInfoLoadError;
  late final DoctorPersonalInfoService _personalInfoService;

  @override
  void initState() {
    super.initState();
    _personalInfoService =
        widget.personalInfoService ?? DoctorPersonalInfoService();
    _nameController = TextEditingController(text: widget.doctor.name);
    _mobilePhoneController = TextEditingController(
      text: widget.doctor.mobilePhone,
    );
    _clinicPhoneController = TextEditingController(
      text: widget.doctor.clinicPhone,
    );
    _emergencyContactController = TextEditingController(
      text: widget.doctor.emergencyContact,
    );
    _specialtyController = TextEditingController(text: widget.doctor.specialty);
    _qualificationController = TextEditingController(
      text: widget.doctor.qualification,
    );
    _pmdcController = TextEditingController(text: widget.doctor.pmdcNumber);
    _hospitalController = TextEditingController(text: widget.doctor.hospital);
    _cityController = TextEditingController(text: widget.doctor.city);
    _clinicAddressController = TextEditingController(
      text: widget.doctor.clinicAddress,
    );
    _experienceController = TextEditingController(
      text: widget.doctor.experience == 'Not specified'
          ? ''
          : widget.doctor.experience,
    );
    _feeController = TextEditingController(text: widget.doctor.rawFee);
    _bioController = TextEditingController(text: widget.doctor.bio);
    _loadPersonalInfo();
  }

  Future<void> _loadPersonalInfo() async {
    setState(() {
      _loadingPersonalInfo = true;
      _personalInfoLoadError = null;
    });
    try {
      final info = await _personalInfoService.load(
        uid: widget.doctor.id,
        fallbackMobilePhone: widget.doctor.mobilePhone,
        fallbackEmergencyContact: widget.doctor.emergencyContact,
      );
      if (!mounted) return;
      _mobilePhoneController.text = info.mobilePhone;
      _emergencyContactController.text = info.emergencyContact;
      setState(() => _loadingPersonalInfo = false);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _personalInfoLoadError = error.toString();
        _loadingPersonalInfo = false;
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _mobilePhoneController.dispose();
    _clinicPhoneController.dispose();
    _emergencyContactController.dispose();
    _specialtyController.dispose();
    _qualificationController.dispose();
    _pmdcController.dispose();
    _hospitalController.dispose();
    _cityController.dispose();
    _clinicAddressController.dispose();
    _experienceController.dispose();
    _feeController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_loadingPersonalInfo || _personalInfoLoadError != null) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    var personalInfoSaved = false;
    try {
      await _personalInfoService.save(
        uid: widget.doctor.id,
        mobilePhone: _mobilePhoneController.text,
        emergencyContact: _emergencyContactController.text,
      );
      personalInfoSaved = true;
      await widget.firestoreService.updateDoctorProfile(
        doctorUid: widget.doctor.id,
        name: _nameController.text,
        specialty: _specialtyController.text,
        qualification: _qualificationController.text,
        pmdcNumber: widget.doctor.pmdcNumber.isEmpty
            ? _pmdcController.text
            : null,
        hospital: _hospitalController.text,
        city: _cityController.text,
        clinicPhone: _clinicPhoneController.text,
        clinicAddress: _clinicAddressController.text,
        experience: _experienceController.text,
        fee: _feeController.text,
        bio: _bioController.text,
      );

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Doctor profile updated. Personal contact details were saved on this device.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            personalInfoSaved
                ? 'Contact details were saved on this device, but the shared clinic profile could not be updated: $e'
                : 'Could not save doctor profile: $e',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Doctor Profile')),
      body: _loadingPersonalInfo
          ? const Center(child: CircularProgressIndicator())
          : _personalInfoLoadError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: AppTheme.errorRed,
                      size: 40,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Unable to load saved contact details: $_personalInfoLoadError',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _loadPersonalInfo,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          : SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Form(
                    key: _formKey,
                    child: ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        Center(
                          child: Column(
                            children: [
                              ProfilePhotoAvatar(
                                uid: widget.doctor.id,
                                initials: widget.doctor.initials,
                                radius: 44,
                                imageService: widget.imageService,
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Tap camera icon to change photo (saved on this device only)',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppTheme.mutedText,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        TextFormField(
                          controller: _nameController,
                          decoration: const InputDecoration(
                            labelText: 'Full Name',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                          ),
                          validator: (v) => v == null || v.trim().isEmpty
                              ? 'Full name is required'
                              : null,
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          initialValue: widget.doctor.email,
                          enabled: false,
                          decoration: const InputDecoration(
                            labelText: 'Email Address',
                            prefixIcon: Icon(Icons.email_outlined),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _mobilePhoneController,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText:
                                'Personal Mobile Number (saved on this device)',
                            hintText: 'e.g. +92 300 1234567',
                            prefixIcon: Icon(Icons.phone_android_outlined),
                          ),
                          validator: PhoneHelper.validateOptional,
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _clinicPhoneController,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Clinic Contact Number',
                            hintText: 'Used when patients tap Contact Clinic',
                            prefixIcon: Icon(Icons.phone_outlined),
                          ),
                          validator: PhoneHelper.validateOptional,
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _emergencyContactController,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Emergency Contact Number (saved on this device)',
                            hintText: 'e.g. +92 300 7654321',
                            prefixIcon: Icon(Icons.contact_phone_outlined),
                          ),
                          validator: PhoneHelper.validateOptional,
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _specialtyController,
                          decoration: const InputDecoration(
                            labelText: 'Medical Specialty',
                            prefixIcon: Icon(Icons.medical_services_outlined),
                          ),
                          validator: (v) => v == null || v.trim().isEmpty
                              ? 'Specialty is required'
                              : null,
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _qualificationController,
                          decoration: const InputDecoration(
                            labelText: 'Qualification',
                            prefixIcon: Icon(Icons.school_outlined),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _pmdcController,
                          enabled: widget.doctor.pmdcNumber.isEmpty,
                          decoration: InputDecoration(
                            labelText: 'PMDC Registration Number',
                            prefixIcon: const Icon(Icons.badge_outlined),
                            helperText: widget.doctor.pmdcNumber.isNotEmpty
                                ? 'Verified registration numbers cannot be modified'
                                : null,
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _hospitalController,
                          decoration: const InputDecoration(
                            labelText: 'Hospital / Clinic Name',
                            prefixIcon: Icon(Icons.local_hospital_outlined),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _cityController,
                          decoration: const InputDecoration(
                            labelText: 'City',
                            prefixIcon: Icon(Icons.location_city_outlined),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _clinicAddressController,
                          decoration: const InputDecoration(
                            labelText: 'Clinic Address (shared with patients)',
                            prefixIcon: Icon(Icons.place_outlined),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _experienceController,
                          decoration: const InputDecoration(
                            labelText: 'Years of Experience',
                            hintText: 'e.g. 8 years',
                            prefixIcon: Icon(Icons.work_history_outlined),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _feeController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Consultation Fee (PKR)',
                            hintText: 'Leave empty to show "Contact Clinic"',
                            prefixIcon: Icon(Icons.payments_outlined),
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) return null;
                            if (FeeHelper.parseNumericFee(v) == null) {
                              return 'Enter a valid positive amount or leave blank';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _bioController,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'About / Bio (Optional)',
                            prefixIcon: Icon(Icons.notes_outlined),
                          ),
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          height: 52,
                          child: FilledButton(
                            onPressed: _saving || _loadingPersonalInfo
                                ? null
                                : _save,
                            child: _saving
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('Save Changes'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

/// Profile & Settings screen for authorized Administrators.
class AdminProfileScreen extends StatefulWidget {
  final FirestoreService firestoreService;
  final ProfileImageService? imageService;

  const AdminProfileScreen({
    super.key,
    required this.firestoreService,
    this.imageService,
  });

  @override
  State<AdminProfileScreen> createState() => _AdminProfileScreenState();
}

class _AdminProfileScreenState extends State<AdminProfileScreen> {
  Future<void> _editAdminProfile(PatientProfile profile) async {
    final nameController = TextEditingController(text: profile.name);
    final phoneController = TextEditingController(text: profile.phone);
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit Admin Profile'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ProfilePhotoAvatar(
                  uid: profile.uid,
                  initials: profile.initials,
                  radius: 38,
                  imageService: widget.imageService,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Full Name',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Please enter your name'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Contact Phone (Optional)',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                  validator: PhoneHelper.validateOptional,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (saved == true) {
      try {
        await widget.firestoreService.updatePatientProfile(
          uid: profile.uid,
          name: nameController.text,
          phone: phoneController.text,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Admin profile updated.')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not update profile: $e')),
          );
        }
      }
    }

    nameController.dispose();
    phoneController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Admin Profile')),
      body: StreamBuilder<PatientProfile>(
        stream: widget.firestoreService.streamPatientProfile(user.uid),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final profile =
              snapshot.data ??
              PatientProfile(
                uid: user.uid,
                name: user.displayName ?? 'Administrator',
                email: user.email ?? '',
                role: 'admin',
              );

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
                children: [
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryNavy,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Row(
                      children: [
                        ProfilePhotoAvatar(
                          uid: profile.uid,
                          initials: profile.initials,
                          radius: 36,
                          backgroundColor: AppTheme.surfaceColor,
                          foregroundColor: AppTheme.primaryBlue,
                          imageService: widget.imageService,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                profile.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                profile.email,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: const Text(
                                  'Trusted Administrator',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Edit Profile',
                          onPressed: () => _editAdminProfile(profile),
                          icon: const Icon(
                            Icons.edit_outlined,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Administrator Account Details',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: AppTheme.darkText,
                            ),
                          ),
                          const Divider(height: 22),
                          InfoRow(
                            icon: Icons.person_outline_rounded,
                            label: 'Name',
                            value: profile.name,
                          ),
                          InfoRow(
                            icon: Icons.email_outlined,
                            label: 'Email',
                            value: profile.email,
                          ),
                          InfoRow(
                            icon: Icons.phone_outlined,
                            label: 'Phone',
                            value: profile.phone.isEmpty
                                ? 'Not provided'
                                : profile.phone,
                          ),
                          InfoRow(
                            icon: Icons.fingerprint_rounded,
                            label: 'Admin UID',
                            value: profile.uid,
                            trailing: IconButton(
                              tooltip: 'Copy UID',
                              icon: const Icon(
                                Icons.copy_rounded,
                                size: 18,
                                color: AppTheme.primaryBlue,
                              ),
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: profile.uid),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Admin UID copied.'),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'ACCOUNT & SETTINGS',
                    style: TextStyle(
                      color: AppTheme.mutedText,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ProfileOptionCard(
                    icon: Icons.person_outline_rounded,
                    title: 'Edit Profile',
                    subtitle: 'Update administrator display name & phone',
                    onTap: () => _editAdminProfile(profile),
                  ),
                  Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: SwitchListTile(
                      secondary: const Icon(
                        Icons.notifications_outlined,
                        color: AppTheme.primaryBlue,
                      ),
                      title: const Text(
                        'Notification Preferences',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Save admin alert preference',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.mutedText,
                        ),
                      ),
                      value: profile.notificationsEnabled,
                      onChanged: (val) async {
                        try {
                          await widget.firestoreService
                              .updateNotificationPreference(
                                uid: profile.uid,
                                enabled: val,
                              );
                        } catch (e) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Could not update preference: $e'),
                            ),
                          );
                        }
                      },
                    ),
                  ),
                  ProfileOptionCard(
                    icon: Icons.help_outline_rounded,
                    title: 'Help & Support',
                    subtitle:
                        'Verification guidelines, user moderation & security',
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (dialogContext) => AlertDialog(
                        title: const Text('Admin Help & Support'),
                        content: const Text(
                          '• Review PMDC numbers and clinic details before approving doctors.\n'
                          '• Use Patients & Bookings tabs to monitor activity, suspend/reactivate accounts, or cancel bookings.\n'
                          '• Admin privileges require a trusted Firebase custom claim (admin: true) or an admins/{uid} document.',
                        ),
                        actions: [
                          FilledButton(
                            onPressed: () => Navigator.pop(dialogContext),
                            child: const Text('Close'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  LogoutCard(
                    onTap: () => AuthSignOutHelper.confirmAndSignOut(context),
                  ),
                  const SizedBox(height: 18),
                  const Center(
                    child: Text(
                      'CarePoint Admin Console • Version 1.0.0',
                      style: TextStyle(color: AppTheme.mutedText, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
