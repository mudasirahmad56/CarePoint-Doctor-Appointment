import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/appointment.dart';
import '../../models/doctor.dart';
import '../../models/patient_profile.dart';
import '../../services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../utils/phone_launcher.dart';
import '../../widgets/appointment_detail_sheet.dart';
import '../../widgets/carepoint_animations.dart';
import '../../widgets/carepoint_branding.dart';
import '../../widgets/carepoint_widgets.dart';
import '../shared/role_profile_screens.dart';

class AdminDashboard extends StatefulWidget {
  final FirestoreService? firestoreService;

  const AdminDashboard({super.key, this.firestoreService});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  int _selectedTab = 0;
  bool _checkingAuth = true;
  bool _isTrustedAdmin = false;
  AdminVerificationResult? _verificationResult;

  late final FirestoreService _service =
      widget.firestoreService ?? FirestoreService();

  @override
  void initState() {
    super.initState();
    _verifyAdmin();
  }

  Future<void> _verifyAdmin() async {
    setState(() => _checkingAuth = true);
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() {
        _isTrustedAdmin = false;
        _verificationResult = null;
        _checkingAuth = false;
      });
      return;
    }

    final result = await _service.checkTrustedAdmin(user);
    if (!mounted) return;
    setState(() {
      _isTrustedAdmin = result.isAuthorized;
      _verificationResult = result;
      _checkingAuth = false;
    });
  }

  Future<void> _updateDoctorStatus(Doctor doctor, String status) async {
    String note = '';
    if (status == 'rejected') {
      final controller = TextEditingController();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Reject ${doctor.name}?'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(
              labelText: 'Rejection Note (Optional)',
              hintText: 'e.g. Invalid PMDC registration number',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.errorRed),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Reject'),
            ),
          ],
        ),
      );
      note = controller.text;
      controller.dispose();
      if (confirmed != true) return;
    }

    try {
      await _service.adminUpdateDoctorStatus(
        doctorId: doctor.id,
        status: status,
        reason: note,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            status == 'approved'
                ? '${doctor.name} approved.'
                : '${doctor.name} marked as $status.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Failed to update status: $e')));
    }
  }

  Future<void> _toggleUserActive(PatientProfile patient) async {
    final nextActive = !patient.isActive;
    try {
      await _service.adminSetUserActive(uid: patient.uid, isActive: nextActive);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            nextActive
                ? '${patient.name} account reactivated.'
                : '${patient.name} account suspended.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Action failed: $e')));
    }
  }

  Future<void> _cancelAppointment(AppointmentRecord appt) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancel Appointment?'),
        content: Text(
          'Cancel appointment for ${appt.patientName} with ${appt.doctorName} on ${ScheduleHelper.formatReadableDate(appt.appointmentDate)}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.errorRed),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Cancel Appointment'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await _service.adminCancelAppointment(appointment: appt);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Appointment cancelled by admin.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Cancel failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (_checkingAuth) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (!_isTrustedAdmin) {
      return _AdminAuthorizationNotice(
        uid: user?.uid ?? '',
        email: user?.email ?? '',
        verificationResult: _verificationResult,
        onRetry: _verifyAdmin,
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: AppBar(
        title: const Row(
          children: [
            CarePointRoleMark(
              role: CarePointRole.admin,
              size: 34,
              iconSize: 19,
            ),
            SizedBox(width: 10),
            Text('Admin Dashboard'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Admin Profile',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => AdminProfileScreen(firestoreService: _service),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Logout',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => AuthSignOutHelper.confirmAndSignOut(context),
          ),
        ],
      ),
      body: StreamBuilder<List<Doctor>>(
        stream: _service.streamAllDoctors(),
        builder: (context, doctorSnap) {
          return StreamBuilder<List<PatientProfile>>(
            stream: _service.streamAllPatients(),
            builder: (context, patientSnap) {
              return StreamBuilder<List<AppointmentRecord>>(
                stream: _service.streamAllAppointments(),
                builder: (context, apptSnap) {
                  if (doctorSnap.connectionState == ConnectionState.waiting ||
                      patientSnap.connectionState == ConnectionState.waiting ||
                      apptSnap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final error =
                      doctorSnap.error ?? patientSnap.error ?? apptSnap.error;
                  if (error != null) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: EmptyStateCard(
                          icon: Icons.lock_outline,
                          title: 'Unable to load admin records',
                          message:
                              'Please verify Firestore Security Rules are deployed and your admin account is authorized.\n\nDetails: $error',
                        ),
                      ),
                    );
                  }

                  final doctors = doctorSnap.data ?? const <Doctor>[];
                  final patients = patientSnap.data ?? const <PatientProfile>[];
                  final appointments =
                      apptSnap.data ?? const <AppointmentRecord>[];

                  final pages = [
                    _AdminOverviewTab(
                      doctors: doctors,
                      patients: patients,
                      appointments: appointments,
                      onApprove: (d) => _updateDoctorStatus(d, 'approved'),
                      onReject: (d) => _updateDoctorStatus(d, 'rejected'),
                      onDoctorTap: _showDoctorProfileDialog,
                    ),
                    _AdminDoctorsTab(
                      doctors: doctors,
                      onApprove: (d) => _updateDoctorStatus(d, 'approved'),
                      onReject: (d) => _updateDoctorStatus(d, 'rejected'),
                      onDoctorTap: _showDoctorProfileDialog,
                    ),
                    _AdminPatientsTab(
                      patients: patients,
                      appointments: appointments,
                      onToggleActive: _toggleUserActive,
                    ),
                    _AdminAppointmentsTab(
                      appointments: appointments,
                      onCancel: _cancelAppointment,
                    ),
                    _AdminAnalyticsTab(
                      doctors: doctors,
                      patients: patients,
                      appointments: appointments,
                    ),
                  ];

                  return SafeArea(child: pages[_selectedTab]);
                },
              );
            },
          );
        },
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTab,
        onDestinationSelected: (i) => setState(() => _selectedTab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Overview',
          ),
          NavigationDestination(
            icon: Icon(Icons.medical_services_outlined),
            selectedIcon: Icon(Icons.medical_services),
            label: 'Doctors',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'Patients',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: 'Bookings',
          ),
          NavigationDestination(
            icon: Icon(Icons.analytics_outlined),
            selectedIcon: Icon(Icons.analytics),
            label: 'Reports',
          ),
        ],
      ),
    );
  }

  void _showDoctorProfileDialog(Doctor doctor) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: [
            Expanded(child: Text(doctor.name)),
            StatusBadge(status: doctor.verificationStatus),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InfoRow(
                icon: Icons.medical_services_outlined,
                label: 'Specialty',
                value: doctor.specialty,
              ),
              InfoRow(
                icon: Icons.school_outlined,
                label: 'Qualification',
                value: doctor.qualification.isEmpty
                    ? 'Not provided'
                    : doctor.qualification,
              ),
              InfoRow(
                icon: Icons.badge_outlined,
                label: 'PMDC No.',
                value: doctor.pmdcNumber.isEmpty
                    ? 'Not provided'
                    : doctor.pmdcNumber,
              ),
              InfoRow(
                icon: Icons.local_hospital_outlined,
                label: 'Hospital',
                value: doctor.hospital.isEmpty
                    ? 'Not provided'
                    : doctor.hospital,
              ),
              InfoRow(
                icon: Icons.location_city_outlined,
                label: 'City',
                value: doctor.city.isEmpty ? 'Not provided' : doctor.city,
              ),
              InfoRow(
                icon: Icons.phone_outlined,
                label: 'Clinic Phone',
                value: doctor.clinicPhone.isEmpty
                    ? 'Not provided'
                    : doctor.clinicPhone,
              ),
              InfoRow(
                icon: Icons.payments_outlined,
                label: 'Fee',
                value: doctor.formattedFee,
              ),
              InfoRow(
                icon: Icons.email_outlined,
                label: 'Email',
                value: doctor.email.isEmpty ? 'Not provided' : doctor.email,
              ),
              InfoRow(
                icon: Icons.schedule_outlined,
                label: 'Working Days',
                value: doctor.availableDays.join(', '),
              ),
            ],
          ),
        ),
        actions: [
          if (doctor.verificationStatus != 'approved')
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.successGreen,
              ),
              onPressed: () {
                Navigator.pop(dialogContext);
                _updateDoctorStatus(doctor, 'approved');
              },
              child: const Text('Approve'),
            ),
          if (doctor.verificationStatus != 'rejected')
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.errorRed,
              ),
              onPressed: () {
                Navigator.pop(dialogContext);
                _updateDoctorStatus(doctor, 'rejected');
              },
              child: const Text('Reject'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _AdminAuthorizationNotice extends StatelessWidget {
  final String uid;
  final String email;
  final AdminVerificationResult? verificationResult;
  final VoidCallback onRetry;

  const _AdminAuthorizationNotice({
    required this.uid,
    required this.email,
    this.verificationResult,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Admin Authorization Required')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.verified_user_outlined,
                      size: 64,
                      color: AppTheme.warningOrange,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Trusted Admin Authorization Needed',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.darkText,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'For security, CarePoint does not grant admin access based only on a user profile role field. '
                      'Authorize this account in Firebase Console by adding a document in the "admins" collection with this User UID, or by setting the custom claim admin: true.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.mutedText, height: 1.5),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.backgroundColor,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (verificationResult != null) ...[
                            Text(
                              'Firebase Project: ${verificationResult!.projectId}',
                              style: const TextStyle(fontSize: 13),
                            ),
                            const SizedBox(height: 4),
                          ],
                          Text(
                            'Email: $email',
                            style: const TextStyle(fontSize: 13),
                          ),
                          const SizedBox(height: 4),
                          SelectableText(
                            'UID: $uid',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          if (verificationResult != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              verificationResult!.diagnosticSummary,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppTheme.errorRed,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: uid));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('UID copied.')),
                              );
                            },
                            icon: const Icon(Icons.copy),
                            label: const Text('Copy UID'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: onRetry,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Re-check'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: () =>
                          AuthSignOutHelper.confirmAndSignOut(context),
                      child: const Text('Logout'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AdminOverviewTab extends StatelessWidget {
  final List<Doctor> doctors;
  final List<PatientProfile> patients;
  final List<AppointmentRecord> appointments;
  final ValueChanged<Doctor> onApprove;
  final ValueChanged<Doctor> onReject;
  final ValueChanged<Doctor> onDoctorTap;

  const _AdminOverviewTab({
    required this.doctors,
    required this.patients,
    required this.appointments,
    required this.onApprove,
    required this.onReject,
    required this.onDoctorTap,
  });

  @override
  Widget build(BuildContext context) {
    final pendingDoctors = doctors
        .where((d) => d.verificationStatus == 'pending')
        .toList();
    final approvedDoctors = doctors
        .where((d) => d.verificationStatus == 'approved')
        .length;
    final pendingAppts = appointments.where((a) => a.isPending).length;
    final acceptedAppts = appointments.where((a) => a.isAccepted).length;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppTheme.primaryNavy, AppTheme.adminPurple],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: const [
                      CarePointLogoAsset(size: 48, cornerRadius: 12),
                      Spacer(),
                      Icon(
                        Icons.admin_panel_settings,
                        color: Colors.white,
                        size: 38,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Welcome, Admin',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Platform statistics, doctor verifications, and booking oversight.',
                    style: TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, constraints) {
                final crossCount = constraints.maxWidth > 680 ? 4 : 2;
                return GridView.count(
                  crossAxisCount: crossCount,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.45,
                  children: [
                    _StatTile(
                      label: 'Total Patients',
                      value: '${patients.length}',
                      icon: Icons.people_outline,
                      color: AppTheme.primaryBlue,
                    ),
                    _StatTile(
                      label: 'Total Doctors',
                      value: '${doctors.length}',
                      subtitle: '$approvedDoctors approved',
                      icon: Icons.medical_services_outlined,
                      color: AppTheme.successGreen,
                    ),
                    _StatTile(
                      label: 'Pending Doctors',
                      value: '${pendingDoctors.length}',
                      icon: Icons.hourglass_top_rounded,
                      color: AppTheme.warningOrange,
                    ),
                    _StatTile(
                      label: 'Appointments',
                      value: '${appointments.length}',
                      subtitle:
                          '$pendingAppts pending • $acceptedAppts accepted',
                      icon: Icons.calendar_month_outlined,
                      color: AppTheme.primaryDarkBlue,
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Pending Doctor Verifications',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkText,
                  ),
                ),
                Text(
                  '${pendingDoctors.length} waiting',
                  style: const TextStyle(
                    color: AppTheme.mutedText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (pendingDoctors.isEmpty)
              const EmptyStateCard(
                icon: Icons.verified_user_outlined,
                title: 'No Pending Applications',
                message:
                    'New doctor registrations will appear here for review.',
              )
            else
              ...pendingDoctors.map(
                (doctor) => _AdminDoctorCard(
                  doctor: doctor,
                  onTap: () => onDoctorTap(doctor),
                  onApprove: () => onApprove(doctor),
                  onReject: () => onReject(doctor),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final String? subtitle;
  final IconData icon;
  final Color color;

  const _StatTile({
    required this.label,
    required this.value,
    this.subtitle,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(icon, color: color, size: 22),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: AppTheme.darkText,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.mutedText,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminDoctorsTab extends StatefulWidget {
  final List<Doctor> doctors;
  final ValueChanged<Doctor> onApprove;
  final ValueChanged<Doctor> onReject;
  final ValueChanged<Doctor> onDoctorTap;

  const _AdminDoctorsTab({
    required this.doctors,
    required this.onApprove,
    required this.onReject,
    required this.onDoctorTap,
  });

  @override
  State<_AdminDoctorsTab> createState() => _AdminDoctorsTabState();
}

class _AdminDoctorsTabState extends State<_AdminDoctorsTab> {
  String _query = '';
  String _statusFilter = 'all';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final filtered = widget.doctors.where((d) {
      final matchesStatus =
          _statusFilter == 'all' || d.verificationStatus == _statusFilter;
      final matchesQuery =
          q.isEmpty ||
          d.name.toLowerCase().contains(q) ||
          d.specialty.toLowerCase().contains(q) ||
          d.hospital.toLowerCase().contains(q) ||
          d.city.toLowerCase().contains(q) ||
          d.pmdcNumber.toLowerCase().contains(q);
      return matchesStatus && matchesQuery;
    }).toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Manage Doctors',
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkText,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(
                hintText: 'Search by name, specialty, PMDC, hospital, or city',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final s in const [
                    'all',
                    'pending',
                    'approved',
                    'rejected',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(s.toUpperCase()),
                        selected: _statusFilter == s,
                        onSelected: (_) => setState(() => _statusFilter = s),
                        selectedColor: AppTheme.softBlueSurface,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (filtered.isEmpty)
              const EmptyStateCard(
                icon: Icons.medical_services_outlined,
                title: 'No doctors match this filter',
                message:
                    'Try adjusting your search or verification status filter.',
              )
            else
              ...filtered.map(
                (doctor) => _AdminDoctorCard(
                  doctor: doctor,
                  onTap: () => widget.onDoctorTap(doctor),
                  onApprove: doctor.verificationStatus != 'approved'
                      ? () => widget.onApprove(doctor)
                      : null,
                  onReject: doctor.verificationStatus != 'rejected'
                      ? () => widget.onReject(doctor)
                      : null,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AdminDoctorCard extends StatelessWidget {
  final Doctor doctor;
  final VoidCallback onTap;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;

  const _AdminDoctorCard({
    required this.doctor,
    required this.onTap,
    this.onApprove,
    this.onReject,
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
                    child: Icon(
                      Icons.medical_services,
                      color: AppTheme.primaryBlue,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          doctor.name,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.darkText,
                          ),
                        ),
                        Text(
                          '${doctor.specialty} • ${doctor.formattedFee}',
                          style: const TextStyle(
                            color: AppTheme.mutedText,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  StatusBadge(status: doctor.verificationStatus),
                ],
              ),
              const Divider(height: 22),
              InfoRow(
                icon: Icons.badge_outlined,
                label: 'PMDC',
                value: doctor.pmdcNumber.isEmpty
                    ? 'Not provided'
                    : doctor.pmdcNumber,
              ),
              InfoRow(
                icon: Icons.local_hospital_outlined,
                label: 'Hospital',
                value: doctor.hospital.isEmpty
                    ? 'Not provided'
                    : '${doctor.hospital}${doctor.city.isNotEmpty ? ', ${doctor.city}' : ''}',
              ),
              InfoRow(
                icon: Icons.phone_outlined,
                label: 'Clinic Phone',
                value: doctor.clinicPhone.isEmpty
                    ? 'Not provided'
                    : doctor.clinicPhone,
              ),
              if (onApprove != null || onReject != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (onApprove != null)
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: onApprove,
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Approve'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.successGreen,
                          ),
                        ),
                      ),
                    if (onApprove != null && onReject != null)
                      const SizedBox(width: 10),
                    if (onReject != null)
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: onReject,
                          icon: const Icon(Icons.close),
                          label: const Text('Reject'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.errorRed,
                            side: const BorderSide(color: AppTheme.errorRed),
                          ),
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

class _AdminPatientsTab extends StatefulWidget {
  final List<PatientProfile> patients;
  final List<AppointmentRecord> appointments;
  final ValueChanged<PatientProfile> onToggleActive;

  const _AdminPatientsTab({
    required this.patients,
    required this.appointments,
    required this.onToggleActive,
  });

  @override
  State<_AdminPatientsTab> createState() => _AdminPatientsTabState();
}

class _AdminPatientsTabState extends State<_AdminPatientsTab> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final filtered = widget.patients.where((p) {
      return q.isEmpty ||
          p.name.toLowerCase().contains(q) ||
          p.email.toLowerCase().contains(q) ||
          p.phone.toLowerCase().contains(q);
    }).toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Registered Patients',
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkText,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(
                hintText: 'Search patients by name, email, or phone',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 16),
            if (filtered.isEmpty)
              const EmptyStateCard(
                icon: Icons.people_outline,
                title: 'No patients found',
                message: 'Registered patient accounts will appear here.',
              )
            else
              ...filtered.map((patient) {
                final apptCount = widget.appointments
                    .where((a) => a.patientId == patient.uid)
                    .length;

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: AppTheme.softBlueSurface,
                              child: Text(
                                patient.initials,
                                style: const TextStyle(
                                  color: AppTheme.primaryBlue,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    patient.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                  Text(
                                    patient.email,
                                    style: const TextStyle(
                                      color: AppTheme.mutedText,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            StatusBadge(
                              status: patient.isActive ? 'active' : 'suspended',
                            ),
                          ],
                        ),
                        const Divider(height: 20),
                        InfoRow(
                          icon: Icons.phone_outlined,
                          label: 'Phone',
                          value: patient.phone.isEmpty
                              ? 'Not provided'
                              : patient.phone,
                          trailing: patient.phone.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(
                                    Icons.call,
                                    size: 18,
                                    color: AppTheme.primaryBlue,
                                  ),
                                  onPressed: () => ContactDialer.callClinic(
                                    context,
                                    phoneNumber: patient.phone,
                                    clinicOrDoctorName: patient.name,
                                  ),
                                )
                              : null,
                        ),
                        InfoRow(
                          icon: Icons.calendar_month_outlined,
                          label: 'Appointments',
                          value: '$apptCount booked',
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton.icon(
                            onPressed: () => widget.onToggleActive(patient),
                            icon: Icon(
                              patient.isActive
                                  ? Icons.block
                                  : Icons.check_circle_outline,
                            ),
                            label: Text(
                              patient.isActive
                                  ? 'Suspend Account'
                                  : 'Reactivate Account',
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: patient.isActive
                                  ? AppTheme.errorRed
                                  : AppTheme.successGreen,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _AdminAppointmentsTab extends StatefulWidget {
  final List<AppointmentRecord> appointments;
  final ValueChanged<AppointmentRecord> onCancel;

  const _AdminAppointmentsTab({
    required this.appointments,
    required this.onCancel,
  });

  @override
  State<_AdminAppointmentsTab> createState() => _AdminAppointmentsTabState();
}

class _AdminAppointmentsTabState extends State<_AdminAppointmentsTab> {
  String _query = '';
  String _statusFilter = 'all';
  String _doctorFilter = 'all';
  DateTime? _dateFilter;

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final doctorNames = <String>{
      'all',
      ...widget.appointments
          .map((a) => a.doctorName)
          .where((n) => n.isNotEmpty),
    }.toList();
    final dateFilterKey = _dateFilter == null
        ? null
        : ScheduleHelper.toDateKey(_dateFilter!);

    final filtered = widget.appointments.where((a) {
      final matchesStatus = _statusFilter == 'all' || a.status == _statusFilter;
      final matchesDoctor =
          _doctorFilter == 'all' || a.doctorName == _doctorFilter;
      final matchesDate = dateFilterKey == null || a.dateKey == dateFilterKey;
      final matchesQuery =
          q.isEmpty ||
          a.doctorName.toLowerCase().contains(q) ||
          a.patientName.toLowerCase().contains(q) ||
          a.patientEmail.toLowerCase().contains(q) ||
          a.doctorSpecialty.toLowerCase().contains(q);
      return matchesStatus && matchesDoctor && matchesDate && matchesQuery;
    }).toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'All Appointments',
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkText,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(
                hintText: 'Search by patient, doctor, or specialty',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _dateFilter ?? DateTime.now(),
                      firstDate: DateTime(2024),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (picked != null) {
                      setState(() => _dateFilter = picked);
                    }
                  },
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text(
                    _dateFilter == null
                        ? 'Filter by Date'
                        : ScheduleHelper.formatReadableDate(_dateFilter!),
                  ),
                ),
                if (_dateFilter != null)
                  IconButton(
                    tooltip: 'Clear date filter',
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(() => _dateFilter = null),
                  ),
                DropdownButton<String>(
                  value: doctorNames.contains(_doctorFilter)
                      ? _doctorFilter
                      : 'all',
                  items: doctorNames
                      .map(
                        (d) => DropdownMenuItem(
                          value: d,
                          child: Text(d == 'all' ? 'All Doctors' : d),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _doctorFilter = v ?? 'all'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final s in const [
                    'all',
                    'pending',
                    'accepted',
                    'completed',
                    'rejected',
                    'cancelled',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(s.toUpperCase()),
                        selected: _statusFilter == s,
                        onSelected: (_) => setState(() => _statusFilter = s),
                        selectedColor: AppTheme.softBlueSurface,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (filtered.isEmpty)
              const EmptyStateCard(
                icon: Icons.calendar_today_outlined,
                title: 'No appointments found',
                message: 'Try adjusting your search or status filter.',
              )
            else
              ...filtered.map(
                (appt) => Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(14),
                    onTap: () => AppointmentDetailSheet.show(
                      context,
                      appointment: appt,
                      isAdminView: true,
                      onCancel: (appt.isPending || appt.isAccepted)
                          ? () => widget.onCancel(appt)
                          : null,
                    ),
                    leading: const CircleAvatar(
                      backgroundColor: AppTheme.softBlueSurface,
                      child: Icon(
                        Icons.event_note,
                        color: AppTheme.primaryBlue,
                      ),
                    ),
                    title: Text(
                      '${appt.patientName} → ${appt.doctorName}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '${ScheduleHelper.formatReadableDate(appt.appointmentDate)} • ${appt.appointmentTime}\n'
                        'Fee: ${appt.formattedFee}',
                      ),
                    ),
                    trailing: StatusBadge(status: appt.status),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AdminAnalyticsTab extends StatelessWidget {
  final List<Doctor> doctors;
  final List<PatientProfile> patients;
  final List<AppointmentRecord> appointments;

  const _AdminAnalyticsTab({
    required this.doctors,
    required this.patients,
    required this.appointments,
  });

  @override
  Widget build(BuildContext context) {
    final totalAppts = appointments.length;
    final pendingCount = appointments.where((a) => a.isPending).length;
    final acceptedCount = appointments.where((a) => a.isAccepted).length;
    final completedCount = appointments.where((a) => a.isCompleted).length;
    final rejectedCount = appointments.where((a) => a.isRejected).length;
    final cancelledCount = appointments.where((a) => a.isCancelled).length;
    final prescriptionCount = appointments
        .where((a) => a.hasPrescription)
        .length;

    double scheduledFeeSum = 0;
    int contactClinicCount = 0;
    final specialtyCounts = <String, int>{};
    final doctorCounts = <String, int>{};

    for (final a in appointments) {
      final fee = FeeHelper.parseNumericFee(a.rawFee);
      if (fee != null) {
        if (a.isAccepted || a.isPending || a.isCompleted) {
          scheduledFeeSum += fee;
        }
      } else {
        contactClinicCount++;
      }
      specialtyCounts[a.doctorSpecialty] =
          (specialtyCounts[a.doctorSpecialty] ?? 0) + 1;
      doctorCounts[a.doctorName] = (doctorCounts[a.doctorName] ?? 0) + 1;
    }

    final topSpecialties = specialtyCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topDoctors = doctorCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Analytics & Reports',
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkText,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Live operational metrics computed from Cloud Firestore.',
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
                      'Appointment Status Breakdown',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _ProgressMetricRow(
                      label: 'Accepted',
                      count: acceptedCount,
                      total: totalAppts,
                      color: AppTheme.successGreen,
                    ),
                    _ProgressMetricRow(
                      label: 'Completed',
                      count: completedCount,
                      total: totalAppts,
                      color: AppTheme.completedTeal,
                    ),
                    _ProgressMetricRow(
                      label: 'Pending',
                      count: pendingCount,
                      total: totalAppts,
                      color: AppTheme.warningOrange,
                    ),
                    _ProgressMetricRow(
                      label: 'Rejected',
                      count: rejectedCount,
                      total: totalAppts,
                      color: AppTheme.errorRed,
                    ),
                    _ProgressMetricRow(
                      label: 'Cancelled',
                      count: cancelledCount,
                      total: totalAppts,
                      color: AppTheme.mutedText,
                    ),
                    const Divider(height: 20),
                    Text(
                      'Digital prescriptions issued: $prescriptionCount',
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.darkText,
                        fontWeight: FontWeight.w500,
                      ),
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
                      'Saved Consultation Fee Summary',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Total scheduled clinic fees (Pending + Accepted): ${FeeHelper.formatFee(scheduledFeeSum)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryBlue,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Appointments marked "Contact Clinic": $contactClinicCount • Active platform users: ${patients.where((p) => p.isActive).length}/${patients.length} patients, ${doctors.where((d) => d.verificationStatus == 'approved').length}/${doctors.length} approved doctors',
                      style: const TextStyle(
                        color: AppTheme.mutedText,
                        fontSize: 12.5,
                      ),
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
                      'Top Specialties by Bookings',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (topSpecialties.isEmpty)
                      const Text(
                        'No appointment data yet.',
                        style: TextStyle(color: AppTheme.mutedText),
                      )
                    else
                      ...topSpecialties
                          .take(5)
                          .map(
                            (e) => _ProgressMetricRow(
                              label: e.key,
                              count: e.value,
                              total: totalAppts,
                              color: AppTheme.primaryBlue,
                            ),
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
                      'Most Booked Doctors',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (topDoctors.isEmpty)
                      const Text(
                        'No appointment data yet.',
                        style: TextStyle(color: AppTheme.mutedText),
                      )
                    else
                      ...topDoctors
                          .take(5)
                          .map(
                            (e) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      e.key,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${e.value} appointments',
                                    style: const TextStyle(
                                      color: AppTheme.primaryBlue,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressMetricRow extends StatelessWidget {
  final String label;
  final int count;
  final int total;
  final Color color;

  const _ProgressMetricRow({
    required this.label,
    required this.count,
    required this.total,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final ratio = total == 0 ? 0.0 : (count / total).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
              Text(
                '$count',
                style: TextStyle(fontWeight: FontWeight.bold, color: color),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              backgroundColor: color.withValues(alpha: 0.12),
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
