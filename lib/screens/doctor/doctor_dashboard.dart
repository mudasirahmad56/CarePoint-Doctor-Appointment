import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../models/app_notification.dart';
import '../../models/appointment.dart';
import '../../models/doctor.dart';
import '../../services/doctor_personal_info_service.dart';
import '../../services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../utils/phone_launcher.dart';
import '../../widgets/appointment_detail_sheet.dart';
import '../../widgets/carepoint_animations.dart';
import '../../widgets/carepoint_branding.dart';
import '../../widgets/carepoint_widgets.dart';
import '../../widgets/profile_photo_picker.dart';
import '../shared/notifications_screen.dart';
import '../shared/prescription_screens.dart';
import '../shared/role_profile_screens.dart';

class DoctorDashboard extends StatefulWidget {
  final FirestoreService? firestoreService;

  const DoctorDashboard({super.key, this.firestoreService});

  @override
  State<DoctorDashboard> createState() => _DoctorDashboardState();
}

class _DoctorDashboardState extends State<DoctorDashboard> {
  int _selectedSection =
      0; // 0: Pending, 1: Accepted, 2: Rejected, 3: History, 4: Schedule
  final Set<String> _processingIds = {};

  late final FirestoreService _service =
      widget.firestoreService ?? FirestoreService();

  Future<void> _handleDecision(
    AppointmentRecord appointment,
    String newStatus,
  ) async {
    String reason = '';
    if (newStatus == 'rejected') {
      final controller = TextEditingController();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Reject Appointment?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Reject request from ${appointment.patientName} on ${ScheduleHelper.formatReadableDate(appointment.appointmentDate)} at ${appointment.appointmentTime}?',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  labelText: 'Reason (optional)',
                  hintText: 'e.g. Clinic closed during this hour',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Back'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.errorRed),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Reject'),
            ),
          ],
        ),
      );
      reason = controller.text;
      controller.dispose();
      if (confirmed != true) return;
    }

    setState(() => _processingIds.add(appointment.id));
    try {
      await _service.updateAppointmentStatusByDoctor(
        appointment: appointment,
        newStatus: newStatus,
        rejectionReason: reason,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            newStatus == 'accepted'
                ? 'Appointment accepted.'
                : 'Appointment rejected and slot released.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Update failed: $e')));
    } finally {
      if (mounted) {
        setState(() => _processingIds.remove(appointment.id));
      }
    }
  }

  void _openPrescriptionEditor(AppointmentRecord appt) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PrescriptionEditorScreen(
          appointment: appt,
          firestoreService: _service,
        ),
      ),
    );
  }

  Future<void> _markCompleted(AppointmentRecord appt) async {
    setState(() => _processingIds.add(appt.id));
    try {
      await _service.markAppointmentCompletedByDoctor(appt);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Consultation marked as completed.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Update failed: $e')));
    } finally {
      if (mounted) {
        setState(() => _processingIds.remove(appt.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: AppBar(
        title: const Row(
          children: [
            CarePointRoleMark(
              role: CarePointRole.doctor,
              size: 34,
              iconSize: 19,
            ),
            SizedBox(width: 10),
            Text('Doctor Dashboard'),
          ],
        ),
        actions: [
          StreamBuilder<List<AppNotification>>(
            stream: _service.streamNotifications(user.uid),
            builder: (context, notifSnap) {
              final unread = (notifSnap.data ?? const [])
                  .where((n) => !n.isRead)
                  .length;
              return IconButton(
                tooltip: 'Notifications',
                icon: Badge(
                  isLabelVisible: unread > 0,
                  label: Text('$unread'),
                  child: const Icon(Icons.notifications_none),
                ),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => NotificationsScreen(
                      userId: user.uid,
                      firestoreService: _service,
                    ),
                  ),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Doctor Profile',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => DoctorProfileScreen(
                  doctorUid: user.uid,
                  firestoreService: _service,
                  onOpenScheduleEditor: () {
                    if (mounted) {
                      setState(() => _selectedSection = 4);
                    }
                  },
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Logout',
            onPressed: () => AuthSignOutHelper.confirmAndSignOut(context),
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _service.streamDoctorDoc(user.uid),
        builder: (context, doctorSnapshot) {
          if (doctorSnapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (doctorSnapshot.hasError) {
            return const Center(
              child: Text('Unable to load doctor information.'),
            );
          }

          final doctor = Doctor.fromFirestore(
            user.uid,
            doctorSnapshot.data?.data() ?? const {},
          );

          if (_selectedSection == 4) {
            return _DoctorScheduleProfileTab(
              doctor: doctor,
              firestoreService: _service,
            );
          }

          return StreamBuilder<List<AppointmentRecord>>(
            stream: _service.streamDoctorAppointments(user.uid),
            builder: (context, appointmentSnapshot) {
              if (appointmentSnapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'Unable to load appointments:\n${appointmentSnapshot.error}',
                    ),
                  ),
                );
              }
              if (appointmentSnapshot.connectionState ==
                  ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              final all =
                  appointmentSnapshot.data ?? const <AppointmentRecord>[];
              final pending = all.where((a) => a.isPending).toList();
              final accepted = all
                  .where((a) => a.isAccepted && !a.isPastDate)
                  .toList();
              final rejected = all.where((a) => a.isRejected).toList();
              final completed = all.where((a) => a.isCompleted).toList();
              final history = all.where((a) => !a.isPending).toList();
              final upcomingSoon = accepted
                  .where((a) => a.isUpcomingSoon)
                  .toList();

              final List<AppointmentRecord> visible;
              final String sectionTitle;
              switch (_selectedSection) {
                case 1:
                  visible = accepted;
                  sectionTitle = 'Accepted Appointments';
                  break;
                case 2:
                  visible = rejected;
                  sectionTitle = 'Rejected Appointments';
                  break;
                case 3:
                  visible = history;
                  sectionTitle = 'Appointment History';
                  break;
                case 0:
                default:
                  visible = pending;
                  sectionTitle = 'Pending Appointments';
                  break;
              }

              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 880),
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      _DoctorHeaderCard(
                        doctor: doctor,
                        totalCount: all.length,
                        pendingCount: pending.length,
                        acceptedCount: accepted.length,
                        rejectedCount: rejected.length,
                        completedCount: completed.length,
                      ),
                      if (upcomingSoon.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppTheme.softBlueSurface,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.alarm_on_rounded,
                                color: AppTheme.primaryBlue,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${upcomingSoon.length} upcoming accepted appointment(s) within the next 48 hours. Next: ${upcomingSoon.first.patientName} on ${ScheduleHelper.formatReadableDate(upcomingSoon.first.appointmentDate)} at ${upcomingSoon.first.appointmentTime}.',
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            sectionTitle,
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.darkText,
                            ),
                          ),
                          Text(
                            '${visible.length} total',
                            style: const TextStyle(
                              color: AppTheme.mutedText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (visible.isEmpty)
                        EmptyStateCard(
                          icon: Icons.calendar_today_outlined,
                          title: 'No $sectionTitle',
                          message: _selectedSection == 0
                              ? 'New patient appointment requests will appear here.'
                              : 'No records found in this section.',
                        )
                      else
                        ...visible.map(
                          (appt) => _DoctorAppointmentCard(
                            appointment: appt,
                            isProcessing: _processingIds.contains(appt.id),
                            onTap: () => AppointmentDetailSheet.show(
                              context,
                              appointment: appt,
                              isDoctorView: true,
                              onAccept: appt.isPending
                                  ? () => _handleDecision(appt, 'accepted')
                                  : null,
                              onReject: appt.isPending
                                  ? () => _handleDecision(appt, 'rejected')
                                  : null,
                              onEditPrescription:
                                  (appt.isAccepted || appt.isCompleted)
                                  ? () => _openPrescriptionEditor(appt)
                                  : null,
                              onMarkCompleted: appt.isAccepted
                                  ? () => _markCompleted(appt)
                                  : null,
                            ),
                            onAccept: appt.isPending
                                ? () => _handleDecision(appt, 'accepted')
                                : null,
                            onReject: appt.isPending
                                ? () => _handleDecision(appt, 'rejected')
                                : null,
                            onPrescription:
                                (appt.isAccepted || appt.isCompleted)
                                ? () => _openPrescriptionEditor(appt)
                                : null,
                            onMarkCompleted: appt.isAccepted
                                ? () => _markCompleted(appt)
                                : null,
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
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedSection,
        onDestinationSelected: (i) => setState(() => _selectedSection = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.pending_actions_outlined),
            selectedIcon: Icon(Icons.pending_actions),
            label: 'Pending',
          ),
          NavigationDestination(
            icon: Icon(Icons.check_circle_outline),
            selectedIcon: Icon(Icons.check_circle),
            label: 'Accepted',
          ),
          NavigationDestination(
            icon: Icon(Icons.cancel_outlined),
            selectedIcon: Icon(Icons.cancel),
            label: 'Rejected',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(Icons.history_rounded),
            label: 'History',
          ),
          NavigationDestination(
            icon: Icon(Icons.schedule_outlined),
            selectedIcon: Icon(Icons.schedule),
            label: 'Schedule',
          ),
        ],
      ),
    );
  }
}

class _DoctorHeaderCard extends StatelessWidget {
  final Doctor doctor;
  final int totalCount;
  final int pendingCount;
  final int acceptedCount;
  final int rejectedCount;
  final int completedCount;

  const _DoctorHeaderCard({
    required this.doctor,
    required this.totalCount,
    required this.pendingCount,
    required this.acceptedCount,
    required this.rejectedCount,
    required this.completedCount,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppTheme.primaryNavy, AppTheme.doctorTeal],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              UserAvatar(
                initials: doctor.initials,
                localUid: doctor.id,
                radius: 26,
                backgroundColor: Colors.white,
                foregroundColor: AppTheme.primaryBlue,
              ),
              const Spacer(),
              const CarePointLogoAsset(size: 48, cornerRadius: 12),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  doctor.formattedFee,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Welcome, ${doctor.name}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${doctor.specialty}${doctor.hospital.isNotEmpty ? ' • ${doctor.hospital}' : ''}',
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              _HeaderStatPill(label: 'Total', value: '$totalCount'),
              _HeaderStatPill(label: 'Pending', value: '$pendingCount'),
              _HeaderStatPill(label: 'Accepted', value: '$acceptedCount'),
              _HeaderStatPill(label: 'Completed', value: '$completedCount'),
              _HeaderStatPill(label: 'Rejected', value: '$rejectedCount'),
              _HeaderStatPill(label: 'Rating', value: doctor.rating),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderStatPill extends StatelessWidget {
  final String label;
  final String value;

  const _HeaderStatPill({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _DoctorAppointmentCard extends StatelessWidget {
  final AppointmentRecord appointment;
  final bool isProcessing;
  final VoidCallback onTap;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;
  final VoidCallback? onPrescription;
  final VoidCallback? onMarkCompleted;

  const _DoctorAppointmentCard({
    required this.appointment,
    required this.isProcessing,
    required this.onTap,
    this.onAccept,
    this.onReject,
    this.onPrescription,
    this.onMarkCompleted,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: AppTheme.softBlueSurface,
                    child: Icon(Icons.person, color: AppTheme.primaryBlue),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          appointment.patientName,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: AppTheme.darkText,
                          ),
                        ),
                        Text(
                          appointment.patientEmail,
                          style: const TextStyle(
                            color: AppTheme.mutedText,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  StatusBadge(status: appointment.status),
                ],
              ),
              const Divider(height: 22),
              InfoRow(
                icon: Icons.phone_outlined,
                label: 'Patient Phone',
                value: appointment.patientPhone.isEmpty
                    ? 'Not provided'
                    : appointment.patientPhone,
                trailing: appointment.patientPhone.isNotEmpty
                    ? IconButton(
                        tooltip: 'Call patient',
                        icon: const Icon(
                          Icons.call,
                          size: 18,
                          color: AppTheme.primaryBlue,
                        ),
                        onPressed: () => ContactDialer.callClinic(
                          context,
                          phoneNumber: appointment.patientPhone,
                          clinicOrDoctorName: appointment.patientName,
                        ),
                      )
                    : null,
              ),
              InfoRow(
                icon: Icons.calendar_today_outlined,
                label: 'Date',
                value: ScheduleHelper.formatReadableDate(
                  appointment.appointmentDate,
                ),
              ),
              InfoRow(
                icon: Icons.access_time_outlined,
                label: 'Time',
                value: appointment.appointmentTime,
              ),
              InfoRow(
                icon: Icons.payments_outlined,
                label: 'Fee',
                value: appointment.formattedFee,
              ),
              if (appointment.notes.isNotEmpty)
                InfoRow(
                  icon: Icons.notes_outlined,
                  label: 'Visit Notes',
                  value: appointment.notes,
                ),
              if (onPrescription != null || onMarkCompleted != null) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    if (onPrescription != null)
                      FilledButton.tonalIcon(
                        onPressed: onPrescription,
                        icon: const Icon(Icons.description_outlined, size: 18),
                        label: Text(
                          appointment.hasPrescription
                              ? 'Edit Prescription'
                              : 'Issue Prescription',
                        ),
                      ),
                    if (onMarkCompleted != null)
                      FilledButton.icon(
                        onPressed: isProcessing ? null : onMarkCompleted,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.completedTeal,
                        ),
                        icon: const Icon(Icons.task_alt, size: 18),
                        label: const Text('Mark Completed'),
                      ),
                  ],
                ),
              ],
              if (onAccept != null && onReject != null) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: isProcessing ? null : onAccept,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.successGreen,
                        ),
                        icon: isProcessing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check),
                        label: const Text('Accept'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: isProcessing ? null : onReject,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.errorRed,
                          side: const BorderSide(color: AppTheme.errorRed),
                        ),
                        icon: const Icon(Icons.close),
                        label: const Text('Reject'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DoctorScheduleProfileTab extends StatefulWidget {
  final Doctor doctor;
  final FirestoreService firestoreService;

  const _DoctorScheduleProfileTab({
    required this.doctor,
    required this.firestoreService,
  });

  @override
  State<_DoctorScheduleProfileTab> createState() =>
      _DoctorScheduleProfileTabState();
}

class _DoctorScheduleProfileTabState extends State<_DoctorScheduleProfileTab> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _specialtyController;
  late final TextEditingController _qualificationController;
  late final TextEditingController _pmdcController;
  late final TextEditingController _hospitalController;
  late final TextEditingController _cityController;
  late final TextEditingController _mobilePhoneController;
  late final TextEditingController _clinicPhoneController;
  late final TextEditingController _emergencyContactController;
  late final TextEditingController _clinicAddressController;
  late final TextEditingController _experienceController;
  late final TextEditingController _feeController;
  late final TextEditingController _bioController;

  late Set<String> _selectedDays;
  late Set<String> _selectedSlots;
  late Set<String> _blockedDates;
  late String _startTime;
  late String _endTime;
  late String _breakStart;
  late String _breakEnd;
  late int _durationMinutes;
  bool _hasBreak = true;
  bool _saving = false;
  bool _loadingPersonalInfo = true;
  String? _personalInfoLoadError;
  late final DoctorPersonalInfoService _personalInfoService;
  int _personalInfoLoadGeneration = 0;

  static const _timeChoices = [
    '07:00 AM',
    '08:00 AM',
    '09:00 AM',
    '10:00 AM',
    '11:00 AM',
    '12:00 PM',
    '01:00 PM',
    '02:00 PM',
    '03:00 PM',
    '04:00 PM',
    '05:00 PM',
    '06:00 PM',
    '07:00 PM',
    '08:00 PM',
    '09:00 PM',
  ];

  @override
  void initState() {
    super.initState();
    _personalInfoService = DoctorPersonalInfoService();
    _nameController = TextEditingController();
    _specialtyController = TextEditingController();
    _qualificationController = TextEditingController();
    _pmdcController = TextEditingController();
    _hospitalController = TextEditingController();
    _cityController = TextEditingController();
    _mobilePhoneController = TextEditingController();
    _clinicPhoneController = TextEditingController();
    _emergencyContactController = TextEditingController();
    _clinicAddressController = TextEditingController();
    _experienceController = TextEditingController();
    _feeController = TextEditingController();
    _bioController = TextEditingController();
    _syncFromDoctor(widget.doctor);
    _loadPersonalInfo();
  }

  void _syncFromDoctor(Doctor doc) {
    _nameController.text = doc.name;
    _specialtyController.text = doc.specialty;
    _qualificationController.text = doc.qualification;
    _pmdcController.text = doc.pmdcNumber;
    _hospitalController.text = doc.hospital;
    _cityController.text = doc.city;
    _clinicPhoneController.text = doc.clinicPhone;
    _clinicAddressController.text = doc.clinicAddress;
    _experienceController.text = doc.experience == 'Not specified'
        ? ''
        : doc.experience;
    _feeController.text = doc.rawFee;
    _bioController.text = doc.bio;
    _selectedDays = doc.availableDays.toSet();
    _selectedSlots = doc.availableTimeSlots.toSet();
    _blockedDates = doc.blockedDates.toSet();
    _startTime = _timeChoices.contains(doc.startTime)
        ? doc.startTime
        : '09:00 AM';
    _endTime = _timeChoices.contains(doc.endTime) ? doc.endTime : '06:00 PM';
    _hasBreak = doc.breakStart.isNotEmpty && doc.breakEnd.isNotEmpty;
    _breakStart = _timeChoices.contains(doc.breakStart)
        ? doc.breakStart
        : '01:00 PM';
    _breakEnd = _timeChoices.contains(doc.breakEnd) ? doc.breakEnd : '02:00 PM';
    _durationMinutes = const [15, 30, 45, 60].contains(doc.slotDurationMinutes)
        ? doc.slotDurationMinutes
        : 60;
  }

  Future<void> _loadPersonalInfo() async {
    final generation = ++_personalInfoLoadGeneration;
    final doctor = widget.doctor;
    setState(() {
      _loadingPersonalInfo = true;
      _personalInfoLoadError = null;
    });
    try {
      final info = await _personalInfoService.load(
        uid: doctor.id,
        fallbackMobilePhone: doctor.mobilePhone,
        fallbackEmergencyContact: doctor.emergencyContact,
      );
      if (!mounted ||
          generation != _personalInfoLoadGeneration ||
          doctor.id != widget.doctor.id) {
        return;
      }
      _mobilePhoneController.text = info.mobilePhone;
      _emergencyContactController.text = info.emergencyContact;
      setState(() => _loadingPersonalInfo = false);
    } catch (error) {
      if (!mounted || generation != _personalInfoLoadGeneration) return;
      setState(() {
        _personalInfoLoadError = error.toString();
        _loadingPersonalInfo = false;
      });
    }
  }

  @override
  void didUpdateWidget(covariant _DoctorScheduleProfileTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_saving) return;
    final doctorChanged = oldWidget.doctor.id != widget.doctor.id;
    if (doctorChanged) {
      _loadPersonalInfo();
    }
    if (oldWidget.doctor.id != widget.doctor.id ||
        oldWidget.doctor.name != widget.doctor.name ||
        oldWidget.doctor.mobilePhone != widget.doctor.mobilePhone ||
        oldWidget.doctor.clinicPhone != widget.doctor.clinicPhone ||
        oldWidget.doctor.emergencyContact != widget.doctor.emergencyContact ||
        oldWidget.doctor.specialty != widget.doctor.specialty ||
        oldWidget.doctor.qualification != widget.doctor.qualification ||
        oldWidget.doctor.pmdcNumber != widget.doctor.pmdcNumber ||
        oldWidget.doctor.hospital != widget.doctor.hospital ||
        oldWidget.doctor.city != widget.doctor.city ||
        oldWidget.doctor.clinicAddress != widget.doctor.clinicAddress ||
        oldWidget.doctor.experience != widget.doctor.experience ||
        oldWidget.doctor.rawFee != widget.doctor.rawFee ||
        oldWidget.doctor.bio != widget.doctor.bio ||
        oldWidget.doctor.availableDays.join(',') !=
            widget.doctor.availableDays.join(',') ||
        oldWidget.doctor.availableTimeSlots.join(',') !=
            widget.doctor.availableTimeSlots.join(',') ||
        oldWidget.doctor.blockedDates.join(',') !=
            widget.doctor.blockedDates.join(',')) {
      _syncFromDoctor(widget.doctor);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _specialtyController.dispose();
    _qualificationController.dispose();
    _pmdcController.dispose();
    _hospitalController.dispose();
    _cityController.dispose();
    _mobilePhoneController.dispose();
    _clinicPhoneController.dispose();
    _emergencyContactController.dispose();
    _clinicAddressController.dispose();
    _experienceController.dispose();
    _feeController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  void _generateSlotsFromWindow() {
    final generated = ScheduleHelper.generateTimeSlots(
      startTime: _startTime,
      endTime: _endTime,
      durationMinutes: _durationMinutes,
      breakStart: _hasBreak ? _breakStart : null,
      breakEnd: _hasBreak ? _breakEnd : null,
    );

    if (generated.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('End time must be after start time to generate slots.'),
        ),
      );
      return;
    }

    setState(() {
      _selectedSlots = generated.toSet();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Generated ${generated.length} time slots.')),
    );
  }

  Future<void> _addBlockedDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 1)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 180)),
    );
    if (picked == null) return;
    setState(() {
      _blockedDates.add(ScheduleHelper.toDateKey(picked));
    });
  }

  Future<void> _saveAll() async {
    if (_loadingPersonalInfo || _personalInfoLoadError != null) return;
    if (!_formKey.currentState!.validate()) return;
    if (_selectedDays.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one working day.')),
      );
      return;
    }
    if (_selectedSlots.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one time slot.')),
      );
      return;
    }

    setState(() => _saving = true);
    var personalInfoSaved = false;
    try {
      final orderedDays = ScheduleHelper.allWeekdays
          .where((d) => _selectedDays.contains(d))
          .toList();
      final orderedSlots = _selectedSlots.toList()
        ..sort(
          (a, b) => (ScheduleHelper.parseTimeToMinutes(a) ?? 0).compareTo(
            ScheduleHelper.parseTimeToMinutes(b) ?? 0,
          ),
        );
      final sortedBlocked = _blockedDates.toList()..sort();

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
        availableDays: orderedDays,
        availableTimeSlots: orderedSlots,
        blockedDates: sortedBlocked,
        startTime: _startTime,
        endTime: _endTime,
        breakStart: _hasBreak ? _breakStart : '',
        breakEnd: _hasBreak ? _breakEnd : '',
        slotDurationMinutes: _durationMinutes,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Clinic profile and schedule saved. Personal contact details are saved on this device.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            personalInfoSaved
                ? 'Personal contact details were saved on this device, but the clinic profile could not be updated: $e'
                : 'Save failed: $e',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sortedBlocked = _blockedDates.toList()..sort();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text(
                'Schedule & Clinic Profile',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkText,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Configure your working days, time slots, leave dates, consultation fee, and clinic phone.',
                style: TextStyle(color: AppTheme.mutedText),
              ),
              const SizedBox(height: 18),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Available Working Days',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: ScheduleHelper.allWeekdays.map((day) {
                          final active = _selectedDays.contains(day);
                          return FilterChip(
                            label: Text(day),
                            selected: active,
                            selectedColor: AppTheme.softBlueSurface,
                            onSelected: (val) {
                              setState(() {
                                if (val) {
                                  _selectedDays.add(day);
                                } else {
                                  _selectedDays.remove(day);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Smart Slot Generator',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _startTime,
                              decoration: const InputDecoration(
                                labelText: 'Start Time',
                              ),
                              items: _timeChoices
                                  .map(
                                    (t) => DropdownMenuItem(
                                      value: t,
                                      child: Text(t),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) setState(() => _startTime = v);
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _endTime,
                              decoration: const InputDecoration(
                                labelText: 'End Time',
                              ),
                              items: _timeChoices
                                  .map(
                                    (t) => DropdownMenuItem(
                                      value: t,
                                      child: Text(t),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) setState(() => _endTime = v);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<int>(
                              initialValue: _durationMinutes,
                              decoration: const InputDecoration(
                                labelText: 'Slot Duration',
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 15,
                                  child: Text('15 minutes'),
                                ),
                                DropdownMenuItem(
                                  value: 30,
                                  child: Text('30 minutes'),
                                ),
                                DropdownMenuItem(
                                  value: 45,
                                  child: Text('45 minutes'),
                                ),
                                DropdownMenuItem(
                                  value: 60,
                                  child: Text('60 minutes'),
                                ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _durationMinutes = v);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                'Break Window',
                                style: TextStyle(fontSize: 13),
                              ),
                              value: _hasBreak,
                              onChanged: (v) => setState(() => _hasBreak = v),
                            ),
                          ),
                        ],
                      ),
                      if (_hasBreak) ...[
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _breakStart,
                                decoration: const InputDecoration(
                                  labelText: 'Break Start',
                                ),
                                items: _timeChoices
                                    .map(
                                      (t) => DropdownMenuItem(
                                        value: t,
                                        child: Text(t),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => _breakStart = v);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _breakEnd,
                                decoration: const InputDecoration(
                                  labelText: 'Break End',
                                ),
                                items: _timeChoices
                                    .map(
                                      (t) => DropdownMenuItem(
                                        value: t,
                                        child: Text(t),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => _breakEnd = v);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.tonalIcon(
                          onPressed: _generateSlotsFromWindow,
                          icon: const Icon(Icons.auto_fix_high, size: 18),
                          label: const Text('Generate Available Slots'),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Available Time Slots',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children:
                            ({
                                  ...ScheduleHelper.masterTimeSlots,
                                  ..._selectedSlots,
                                }.toList()..sort(
                                  (a, b) =>
                                      (ScheduleHelper.parseTimeToMinutes(a) ??
                                              0)
                                          .compareTo(
                                            ScheduleHelper.parseTimeToMinutes(
                                                  b,
                                                ) ??
                                                0,
                                          ),
                                ))
                                .map((slot) {
                                  final active = _selectedSlots.contains(slot);
                                  return FilterChip(
                                    label: Text(slot),
                                    selected: active,
                                    selectedColor: AppTheme.softBlueSurface,
                                    onSelected: (val) {
                                      setState(() {
                                        if (val) {
                                          _selectedSlots.add(slot);
                                        } else {
                                          _selectedSlots.remove(slot);
                                        }
                                      });
                                    },
                                  );
                                })
                                .toList(),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Availability Calendar (Blocked / Leave Dates)',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _addBlockedDate,
                            icon: const Icon(Icons.event_busy, size: 18),
                            label: const Text('Block Date'),
                          ),
                        ],
                      ),
                      if (sortedBlocked.isEmpty)
                        const Text(
                          'No specific leave dates blocked.',
                          style: TextStyle(
                            color: AppTheme.mutedText,
                            fontSize: 12.5,
                          ),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: sortedBlocked.map((dateKey) {
                            return InputChip(
                              label: Text(dateKey),
                              onDeleted: () {
                                setState(() => _blockedDates.remove(dateKey));
                              },
                            );
                          }).toList(),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Clinic & Profile Information',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Center(
                        child: Column(
                          children: [
                            ProfilePhotoAvatar(
                              uid: widget.doctor.id,
                              initials: widget.doctor.initials,
                              radius: 44,
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Tap camera icon to update photo (saved on this device only)',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppTheme.mutedText,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_loadingPersonalInfo ||
                          _personalInfoLoadError != null)
                        Card(
                          color: _personalInfoLoadError != null
                              ? AppTheme.errorRed.withValues(alpha: 0.08)
                              : AppTheme.lightGreen,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _personalInfoLoadError ?? 'Loading personal contact details saved on this device…',
                                    style: TextStyle(
                                      color: _personalInfoLoadError != null
                                          ? AppTheme.errorRed
                                          : AppTheme.darkText,
                                    ),
                                  ),
                                ),
                                if (_personalInfoLoadError != null)
                                  TextButton(
                                    onPressed: _loadPersonalInfo,
                                    child: const Text('Retry'),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      TextFormField(
                        controller: _nameController,
                        decoration: const InputDecoration(
                          labelText: 'Full Name',
                          prefixIcon: Icon(Icons.person_outline_rounded),
                        ),
                        validator: (v) => v == null || v.trim().isEmpty
                            ? 'Name is required'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: widget.doctor.email,
                        enabled: false,
                        decoration: const InputDecoration(
                          labelText: 'Email Address',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _mobilePhoneController,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Personal Mobile Number (on this device)',
                          hintText: 'e.g. +92 300 1234567',
                          prefixIcon: Icon(Icons.phone_android_outlined),
                        ),
                        enabled:
                            !_loadingPersonalInfo &&
                            _personalInfoLoadError == null,
                        validator: PhoneHelper.validateOptional,
                      ),
                      const SizedBox(height: 12),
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
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _emergencyContactController,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText:
                              'Emergency Contact Number (on this device)',
                          hintText: 'e.g. +92 300 7654321',
                          prefixIcon: Icon(Icons.contact_phone_outlined),
                        ),
                        enabled:
                            !_loadingPersonalInfo &&
                            _personalInfoLoadError == null,
                        validator: PhoneHelper.validateOptional,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _specialtyController,
                        decoration: const InputDecoration(
                          labelText: 'Specialty',
                          prefixIcon: Icon(Icons.medical_services_outlined),
                        ),
                        validator: (v) => v == null || v.trim().isEmpty
                            ? 'Specialty is required'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _qualificationController,
                        decoration: const InputDecoration(
                          labelText: 'Qualification',
                          prefixIcon: Icon(Icons.school_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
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
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _hospitalController,
                        decoration: const InputDecoration(
                          labelText: 'Hospital / Clinic',
                          prefixIcon: Icon(Icons.local_hospital_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _cityController,
                        decoration: const InputDecoration(
                          labelText: 'City',
                          prefixIcon: Icon(Icons.location_city_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _clinicAddressController,
                        decoration: const InputDecoration(
                          labelText: 'Clinic Address',
                          prefixIcon: Icon(Icons.place_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _experienceController,
                        decoration: const InputDecoration(
                          labelText: 'Years of Experience',
                          hintText: 'e.g. 8 years',
                          prefixIcon: Icon(Icons.work_history_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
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
                            return 'Enter a valid amount or leave empty';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _bioController,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'About / Bio',
                          prefixIcon: Icon(Icons.notes_outlined),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 52,
                child: FilledButton(
                  onPressed: _saving ? null : _saveAll,
                  child: _saving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text('Save Schedule & Clinic Profile'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
