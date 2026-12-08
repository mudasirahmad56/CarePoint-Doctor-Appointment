import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../models/app_notification.dart';
import '../../models/appointment.dart';
import '../../models/doctor.dart';
import '../../models/patient_profile.dart';
import '../../services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../utils/phone_launcher.dart';
import '../../widgets/appointment_detail_sheet.dart';
import '../../widgets/carepoint_animations.dart';
import '../../widgets/carepoint_widgets.dart';
import '../../widgets/profile_photo_picker.dart';
import '../shared/medical_records_screen.dart';
import '../shared/notifications_screen.dart';
import '../shared/prescription_screens.dart';
import 'doctor_details_screen.dart';
import 'patient_profile_edit_screen.dart';
import 'reschedule_screen.dart';
import 'review_dialog.dart';

class MainScreen extends StatefulWidget {
  final FirestoreService? firestoreService;
  final String? patientId;

  const MainScreen({super.key, this.firestoreService, this.patientId});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int selectedIndex = 0;
  String _searchQuery = '';
  String _selectedSpecialty = 'All';

  late final FirestoreService _service =
      widget.firestoreService ?? FirestoreService();

  String? get _uid {
    if (widget.patientId != null) return widget.patientId;
    try {
      return FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  late Stream<List<Doctor>> _approvedDoctorsStream = _service
      .streamApprovedDoctors();

  Stream<List<AppointmentRecord>>? _appointmentsStream;
  Stream<List<AppointmentRecord>>? _appointmentsTabStream;
  Stream<PatientProfile>? _profileStream;
  Stream<PatientProfile>? _profileTabStream;
  Stream<List<AppNotification>>? _notificationsStream;
  Stream<FirestoreSyncState>? _syncStream;

  @override
  void initState() {
    super.initState();
    _initUserStreams();
  }

  void _initUserStreams() {
    final uid = _uid;
    if (uid != null && uid.isNotEmpty) {
      _appointmentsStream = _service.streamPatientAppointments(uid);
      _appointmentsTabStream = _service.streamPatientAppointments(uid);
      _profileStream = _service.streamPatientProfile(uid);
      _profileTabStream = _service.streamPatientProfile(uid);
      _notificationsStream = _service.streamNotifications(uid);
      _syncStream = _service.streamSyncState(uid);
    }
  }

  void _retryProfileStreams() {
    final uid = _uid;
    if (!mounted) return;
    setState(() {
      _approvedDoctorsStream = _service.streamApprovedDoctors();
      if (uid != null && uid.isNotEmpty) {
        _profileStream = _service.streamPatientProfile(uid);
        _profileTabStream = _service.streamPatientProfile(uid);
      }
    });
  }

  void _clearUserState() {
    if (!mounted) return;
    setState(() {
      selectedIndex = 0;
      _searchQuery = '';
      _selectedSpecialty = 'All';
      _appointmentsStream = null;
      _appointmentsTabStream = null;
      _profileStream = null;
      _profileTabStream = null;
      _notificationsStream = null;
      _syncStream = null;
    });
  }

  Future<void> _bookAppointment(
    Doctor doctor,
    DateTime date,
    String timeSlot,
    String notes,
  ) async {
    await _service.bookAppointment(
      doctor: doctor,
      date: date,
      timeSlot: timeSlot,
      notes: notes,
    );
    if (!mounted) return;
    setState(() => selectedIndex = 2);
  }

  void _openDoctorsWithFilter({String query = '', String specialty = 'All'}) {
    setState(() {
      _searchQuery = query;
      _selectedSpecialty = specialty;
      selectedIndex = 1;
    });
  }

  void _openDoctor(Doctor doctor) {
    Navigator.push(
      context,
      CarePointPageRoute(
        builder: (_) => DoctorDetailsScreen(
          doctor: doctor,
          onBook: _bookAppointment,
          firestoreService: _service,
        ),
      ),
    );
  }

  void _openNotifications() {
    final uid = _uid;
    if (uid == null) return;
    Navigator.push(
      context,
      CarePointPageRoute(
        builder: (_) =>
            NotificationsScreen(userId: uid, firestoreService: _service),
      ),
    );
  }

  void _openMedicalRecords() {
    final uid = _uid;
    if (uid == null) return;
    Navigator.push(
      context,
      CarePointPageRoute(builder: (_) => MedicalRecordsScreen(uid: uid)),
    );
  }

  void _openPrescriptions() {
    final uid = _uid;
    if (uid == null) return;
    Navigator.push(
      context,
      CarePointPageRoute(
        builder: (_) => PatientPrescriptionsScreen(
          patientId: uid,
          firestoreService: _service,
        ),
      ),
    );
  }

  void _openBilling() {
    final uid = _uid;
    if (uid == null) return;
    Navigator.push(
      context,
      CarePointPageRoute(
        builder: (_) =>
            BillingHistoryScreen(patientId: uid, firestoreService: _service),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: StreamBuilder<List<Doctor>>(
        stream: _approvedDoctorsStream,
        builder: (context, doctorSnap) {
          final approvedDoctors = doctorSnap.data ?? const <Doctor>[];
          final doctorsWaiting =
              doctorSnap.connectionState == ConnectionState.waiting &&
              !doctorSnap.hasData;
          final doctorsError = doctorSnap.hasError ? doctorSnap.error : null;

          return StreamBuilder<PatientProfile>(
            stream: _profileStream,
            builder: (context, profileSnap) {
              final profile = profileSnap.data;

              return StreamBuilder<List<AppointmentRecord>>(
                stream: _appointmentsStream,
                builder: (context, apptSnap) {
                  final appointments =
                      apptSnap.data ?? const <AppointmentRecord>[];
                  final upcomingSoon = appointments
                      .where((a) => a.isUpcomingSoon)
                      .toList();

                  return StreamBuilder<List<AppNotification>>(
                    stream: _notificationsStream,
                    builder: (context, notifSnap) {
                      final unreadCount = (notifSnap.data ?? const [])
                          .where((n) => !n.isRead)
                          .length;

                      Widget doctorsLoadingOrError(Widget child) {
                        if (doctorsWaiting) {
                          return const ListCardSkeleton(count: 4);
                        }
                        if (doctorsError != null) {
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: EmptyStateCard(
                                icon: Icons.error_outline,
                                title: 'Unable to load doctors',
                                message: '$doctorsError',
                              ),
                            ),
                          );
                        }
                        return child;
                      }

                      final pages = [
                        doctorsLoadingOrError(
                          KeyedSubtree(
                            key: const ValueKey('patient_tab_0'),
                            child: StreamBuilder<FirestoreSyncState>(
                              stream: _syncStream,
                              builder: (context, syncSnap) => HomeTab(
                                doctors: approvedDoctors,
                                profile: profile,
                                upcomingReminders: upcomingSoon,
                                unreadNotifications: unreadCount,
                                syncState: syncSnap.data,
                                onDoctorTap: _openDoctor,
                                onSearchSubmitted: (q) =>
                                    _openDoctorsWithFilter(query: q),
                                onSpecialtyTap: (spec) =>
                                    _openDoctorsWithFilter(specialty: spec),
                                onSeeAll: () => _openDoctorsWithFilter(),
                                onCompleteProfile: profile == null
                                    ? null
                                    : () => _openEditProfile(profile),
                                onNotificationsTap: _openNotifications,
                                onReminderTap: () =>
                                    setState(() => selectedIndex = 2),
                                onOpenPrescriptions: _openPrescriptions,
                                onOpenMedicalRecords: _openMedicalRecords,
                                onOpenBilling: _openBilling,
                                onOpenProfile: () =>
                                    setState(() => selectedIndex = 3),
                              ),
                            ),
                          ),
                        ),
                        doctorsLoadingOrError(
                          KeyedSubtree(
                            key: const ValueKey('patient_tab_1'),
                            child: DoctorsTab(
                              doctors: approvedDoctors,
                              initialQuery: _searchQuery,
                              initialSpecialty: _selectedSpecialty,
                              onDoctorTap: _openDoctor,
                              onFilterChanged: (q, spec) {
                                _searchQuery = q;
                                _selectedSpecialty = spec;
                              },
                            ),
                          ),
                        ),
                        KeyedSubtree(
                          key: const ValueKey('patient_tab_2'),
                          child: AppointmentsTab(
                            appointmentsStream:
                                _appointmentsTabStream ?? const Stream.empty(),
                            initialAppointments: apptSnap.data,
                            firestoreService: _service,
                          ),
                        ),
                        KeyedSubtree(
                          key: const ValueKey('patient_tab_3'),
                          child: ProfileTab(
                            profileStream: _profileTabStream,
                            initialProfile: profile,
                            firestoreService: _service,
                            onOpenHistory: () =>
                                setState(() => selectedIndex = 2),
                            onRetry: _retryProfileStreams,
                            onBeforeSignOut: _clearUserState,
                          ),
                        ),
                      ];

                      return SafeArea(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          child: pages[selectedIndex],
                        ),
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) {
          setState(() => selectedIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_search_outlined),
            selectedIcon: Icon(Icons.person_search_rounded),
            label: 'Doctors',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: 'Bookings',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  void _openEditProfile(PatientProfile profile) {
    Navigator.push(
      context,
      CarePointPageRoute(
        builder: (_) => PatientProfileEditScreen(
          profile: profile,
          firestoreService: _service,
        ),
      ),
    );
  }
}

class HomeTab extends StatefulWidget {
  final List<Doctor> doctors;
  final PatientProfile? profile;
  final List<AppointmentRecord> upcomingReminders;
  final int unreadNotifications;
  final FirestoreSyncState? syncState;
  final ValueChanged<Doctor> onDoctorTap;
  final ValueChanged<String> onSearchSubmitted;
  final ValueChanged<String> onSpecialtyTap;
  final VoidCallback onSeeAll;
  final VoidCallback? onCompleteProfile;
  final VoidCallback? onNotificationsTap;
  final VoidCallback? onReminderTap;
  final VoidCallback? onOpenPrescriptions;
  final VoidCallback? onOpenMedicalRecords;
  final VoidCallback? onOpenBilling;
  final VoidCallback? onOpenProfile;

  const HomeTab({
    super.key,
    required this.doctors,
    this.profile,
    this.upcomingReminders = const [],
    this.unreadNotifications = 0,
    this.syncState,
    required this.onDoctorTap,
    required this.onSearchSubmitted,
    required this.onSpecialtyTap,
    required this.onSeeAll,
    this.onCompleteProfile,
    this.onNotificationsTap,
    this.onReminderTap,
    this.onOpenPrescriptions,
    this.onOpenMedicalRecords,
    this.onOpenBilling,
    this.onOpenProfile,
  });

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final displayName = widget.profile?.name.trim() ?? '';
    final missingPhone =
        widget.profile != null && widget.profile!.phone.trim().isEmpty;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 840),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              children: [
                GestureDetector(
                  onTap: widget.onOpenProfile,
                  child: UserAvatar(
                    initials: widget.profile?.initials ?? 'CP',
                    localUid: widget.profile?.uid,
                    radius: 25,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName.isNotEmpty
                            ? 'Welcome back, $displayName'
                            : 'Welcome back,',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.mutedText,
                          fontSize: 13,
                        ),
                      ),
                      const Text(
                        'Find your doctor',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.darkText,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.syncState != null) ...[
                  SyncStatusChip(
                    isFromCache: widget.syncState!.isFromCache,
                    hasPendingWrites: widget.syncState!.hasPendingWrites,
                  ),
                  const SizedBox(width: 6),
                ],
                IconButton(
                  tooltip: 'Notifications',
                  onPressed: widget.onNotificationsTap,
                  icon: Badge(
                    isLabelVisible: widget.unreadNotifications > 0,
                    label: Text('${widget.unreadNotifications}'),
                    child: const Icon(
                      Icons.notifications_none,
                      size: 27,
                      color: AppTheme.darkText,
                    ),
                  ),
                ),
              ],
            ),
            if (widget.upcomingReminders.isNotEmpty) ...[
              const SizedBox(height: 16),
              StaggeredFadeSlide(
                index: 0,
                child: _UpcomingReminderBanner(
                  appointment: widget.upcomingReminders.first,
                  totalUpcoming: widget.upcomingReminders.length,
                  onTap: widget.onReminderTap,
                ),
              ),
            ],
            if (missingPhone && widget.onCompleteProfile != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.warningOrange.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppTheme.warningOrange.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.phone_missed_outlined,
                      color: AppTheme.warningOrange,
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Add your phone number so clinics and doctors can contact you about your appointments.',
                        style: TextStyle(fontSize: 12.5),
                      ),
                    ),
                    TextButton(
                      onPressed: widget.onCompleteProfile,
                      child: const Text('Update'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            StaggeredFadeSlide(
              index: 1,
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: AppTheme.deepHeroGradient,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.primaryGreen.withValues(alpha: 0.22),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              'Trusted CarePoint Clinics',
                              style: TextStyle(
                                color: AppTheme.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Your health matters!',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Book appointments with verified doctors, check clinic schedules, and receive digital prescriptions.',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.92),
                              fontSize: 13.5,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 14),
                          FilledButton.tonalIcon(
                            onPressed: widget.onSeeAll,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.white,
                              foregroundColor: AppTheme.primaryGreen,
                            ),
                            icon: const Icon(
                              Icons.calendar_month_rounded,
                              size: 18,
                            ),
                            label: const Text('Explore Verified Doctors'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    const CarePointLogoAsset(size: 52, cornerRadius: 14),
                  ],
                ),
              ),
            ),
            if (widget.onOpenPrescriptions != null ||
                widget.onOpenMedicalRecords != null ||
                widget.onOpenBilling != null) ...[
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  if (widget.onOpenPrescriptions != null)
                    _QuickCareChip(
                      icon: Icons.medication_outlined,
                      label: 'Prescriptions',
                      onTap: widget.onOpenPrescriptions!,
                    ),
                  if (widget.onOpenMedicalRecords != null)
                    _QuickCareChip(
                      icon: Icons.folder_shared_outlined,
                      label: 'Medical Records',
                      onTap: widget.onOpenMedicalRecords!,
                    ),
                  if (widget.onOpenBilling != null)
                    _QuickCareChip(
                      icon: Icons.receipt_long_outlined,
                      label: 'Fees & Billing',
                      onTap: widget.onOpenBilling!,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 22),
            const Text(
              'Search Doctors',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkText,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search by name, specialty, hospital, or city',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  tooltip: 'Search',
                  icon: const Icon(Icons.arrow_forward_rounded),
                  onPressed: () =>
                      widget.onSearchSubmitted(_searchController.text.trim()),
                ),
              ),
              onSubmitted: (value) => widget.onSearchSubmitted(value.trim()),
            ),
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Specialties',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkText,
                  ),
                ),
                TextButton(
                  onPressed: widget.onSeeAll,
                  child: const Text('See all'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 14,
              runSpacing: 12,
              alignment: WrapAlignment.spaceBetween,
              children: [
                _SpecialtyItem(
                  icon: Icons.favorite_rounded,
                  label: 'Heart',
                  onTap: () => widget.onSpecialtyTap('Cardiologist'),
                ),
                _SpecialtyItem(
                  icon: Icons.psychology_rounded,
                  label: 'Brain',
                  onTap: () => widget.onSpecialtyTap('Neurologist'),
                ),
                _SpecialtyItem(
                  icon: Icons.face_retouching_natural_rounded,
                  label: 'Skin',
                  onTap: () => widget.onSpecialtyTap('Dermatologist'),
                ),
                _SpecialtyItem(
                  icon: Icons.health_and_safety_rounded,
                  label: 'Dental',
                  onTap: () => widget.onSpecialtyTap('Dentist'),
                ),
                _SpecialtyItem(
                  icon: Icons.medical_services_rounded,
                  label: 'General',
                  onTap: () => widget.onSpecialtyTap('General'),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Top Doctors',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkText,
                  ),
                ),
                TextButton(
                  onPressed: widget.onSeeAll,
                  child: const Text('See all'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (widget.doctors.isEmpty)
              const EmptyStateCard(
                icon: Icons.medical_services_outlined,
                title: 'No approved doctors yet',
                message: 'Approved doctors will appear here as soon as an administrator verifies them.',
              )
            else
              ...widget.doctors
                  .take(4)
                  .toList()
                  .asMap()
                  .entries
                  .map(
                    (entry) => StaggeredFadeSlide(
                      index: entry.key + 2,
                      child: DoctorCard(
                        doctor: entry.value,
                        onTap: () => widget.onDoctorTap(entry.value),
                      ),
                    ),
                  ),
          ],
        ),
      ),
    );
  }
}

class _QuickCareChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickCareChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedScaleTap(
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          decoration: BoxDecoration(
            color: AppTheme.surfaceColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.borderColor),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: AppTheme.primaryGreen),
              const SizedBox(width: 7),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.darkText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UpcomingReminderBanner extends StatelessWidget {
  final AppointmentRecord appointment;
  final int totalUpcoming;
  final VoidCallback? onTap;

  const _UpcomingReminderBanner({
    required this.appointment,
    required this.totalUpcoming,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedScaleTap(
      onTap: onTap,
      child: Material(
        color: AppTheme.lightGreen,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: AppTheme.primaryGreen.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.alarm_on_rounded,
                  color: AppTheme.primaryGreen,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        totalUpcoming > 1
                            ? 'Upcoming Reminder ($totalUpcoming appointments soon)'
                            : 'Upcoming Appointment Reminder',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppTheme.deepGreen,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${appointment.doctorName} • ${ScheduleHelper.formatReadableDate(appointment.appointmentDate)} at ${appointment.appointmentTime} (${appointment.status.toUpperCase()})',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.darkText,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_ios,
                  size: 14,
                  color: AppTheme.primaryGreen,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SpecialtyItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _SpecialtyItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedScaleTap(
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: AppTheme.lightGreen,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Icon(icon, color: AppTheme.primaryGreen, size: 25),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class DoctorsTab extends StatefulWidget {
  final List<Doctor> doctors;
  final String initialQuery;
  final String initialSpecialty;
  final ValueChanged<Doctor> onDoctorTap;
  final void Function(String query, String specialty)? onFilterChanged;

  const DoctorsTab({
    super.key,
    required this.doctors,
    this.initialQuery = '',
    this.initialSpecialty = 'All',
    required this.onDoctorTap,
    this.onFilterChanged,
  });

  @override
  State<DoctorsTab> createState() => _DoctorsTabState();
}

class _DoctorsTabState extends State<DoctorsTab> {
  late final TextEditingController _searchController;
  late String _selectedSpecialty;
  String _selectedCity = 'All';
  String _sortBy = 'name'; // name, rating, fee

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.initialQuery);
    _selectedSpecialty = widget.initialSpecialty;
  }

  @override
  void didUpdateWidget(covariant DoctorsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialQuery != oldWidget.initialQuery) {
      _searchController.text = widget.initialQuery;
    }
    if (widget.initialSpecialty != oldWidget.initialSpecialty) {
      _selectedSpecialty = widget.initialSpecialty;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final specialties = <String>{
      'All',
      ...widget.doctors.map((d) => d.specialty).where((s) => s.isNotEmpty),
    }.toList();

    final cities = <String>{
      'All',
      ...widget.doctors.map((d) => d.city).where((c) => c.isNotEmpty),
    }.toList();

    final query = _searchController.text.trim().toLowerCase();

    final filtered = widget.doctors.where((d) {
      final matchesQuery =
          query.isEmpty ||
          d.name.toLowerCase().contains(query) ||
          d.specialty.toLowerCase().contains(query) ||
          d.hospital.toLowerCase().contains(query) ||
          d.city.toLowerCase().contains(query);

      final matchesSpecialty =
          _selectedSpecialty == 'All' ||
          d.specialty.toLowerCase().contains(_selectedSpecialty.toLowerCase());

      final matchesCity =
          _selectedCity == 'All' ||
          d.city.toLowerCase() == _selectedCity.toLowerCase();

      return matchesQuery && matchesSpecialty && matchesCity;
    }).toList();

    if (_sortBy == 'rating') {
      filtered.sort((a, b) => b.averageRating.compareTo(a.averageRating));
    } else if (_sortBy == 'fee') {
      filtered.sort((a, b) {
        final fa = FeeHelper.parseNumericFee(a.rawFee) ?? double.infinity;
        final fb = FeeHelper.parseNumericFee(b.rawFee) ?? double.infinity;
        return fa.compareTo(fb);
      });
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 840),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Find Doctors',
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkText,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Choose the right specialist for your health.',
              style: TextStyle(color: AppTheme.mutedText),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search doctor, specialty, hospital, or city',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          setState(() => _searchController.clear());
                          widget.onFilterChanged?.call('', _selectedSpecialty);
                        },
                      )
                    : null,
              ),
              onChanged: (value) {
                setState(() {});
                widget.onFilterChanged?.call(value, _selectedSpecialty);
              },
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (cities.length > 1)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 18,
                        color: AppTheme.primaryGreen,
                      ),
                      const SizedBox(width: 6),
                      DropdownButton<String>(
                        value: cities.contains(_selectedCity)
                            ? _selectedCity
                            : 'All',
                        underline: const SizedBox.shrink(),
                        items: cities
                            .map(
                              (city) => DropdownMenuItem(
                                value: city,
                                child: Text(
                                  city == 'All' ? 'All Cities' : city,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          setState(() => _selectedCity = value ?? 'All');
                        },
                      ),
                    ],
                  ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.sort_rounded,
                      size: 18,
                      color: AppTheme.primaryGreen,
                    ),
                    const SizedBox(width: 6),
                    DropdownButton<String>(
                      value: _sortBy,
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(
                          value: 'name',
                          child: Text('Sort: A-Z'),
                        ),
                        DropdownMenuItem(
                          value: 'rating',
                          child: Text('Top Rated'),
                        ),
                        DropdownMenuItem(
                          value: 'fee',
                          child: Text('Lowest Fee'),
                        ),
                      ],
                      onChanged: (value) {
                        setState(() => _sortBy = value ?? 'name');
                      },
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: specialties.map((spec) {
                  final isSelected = _selectedSpecialty == spec;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(spec),
                      selected: isSelected,
                      onSelected: (_) {
                        setState(() => _selectedSpecialty = spec);
                        widget.onFilterChanged?.call(
                          _searchController.text,
                          spec,
                        );
                      },
                      selectedColor: AppTheme.lightGreen,
                      labelStyle: TextStyle(
                        color: isSelected
                            ? AppTheme.primaryGreen
                            : AppTheme.darkText,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),
            if (filtered.isEmpty)
              EmptyStateCard(
                icon: Icons.search_off_rounded,
                title: widget.doctors.isEmpty
                    ? 'No approved doctors available yet'
                    : 'No matching doctors found',
                message: widget.doctors.isEmpty
                    ? 'Doctors will appear here once approved by the administrator.'
                    : 'Try clearing your search or specialty filter.',
                action: widget.doctors.isNotEmpty
                    ? OutlinedButton(
                        onPressed: () {
                          setState(() {
                            _searchController.clear();
                            _selectedSpecialty = 'All';
                            _selectedCity = 'All';
                            _sortBy = 'name';
                          });
                          widget.onFilterChanged?.call('', 'All');
                        },
                        child: const Text('Clear Filters'),
                      )
                    : null,
              )
            else
              ...filtered.asMap().entries.map(
                (entry) => StaggeredFadeSlide(
                  index: entry.key,
                  child: DoctorCard(
                    doctor: entry.value,
                    onTap: () => widget.onDoctorTap(entry.value),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class AppointmentsTab extends StatefulWidget {
  final Stream<List<AppointmentRecord>> appointmentsStream;
  final List<AppointmentRecord>? initialAppointments;
  final FirestoreService firestoreService;

  const AppointmentsTab({
    super.key,
    required this.appointmentsStream,
    this.initialAppointments,
    required this.firestoreService,
  });

  @override
  State<AppointmentsTab> createState() => _AppointmentsTabState();
}

class _AppointmentsTabState extends State<AppointmentsTab> {
  String _selectedFilter = 'all';

  Future<void> _confirmCancel(AppointmentRecord appointment) async {
    final reasonController = TextEditingController();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancel Appointment?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cancel your appointment with ${appointment.doctorName} on ${ScheduleHelper.formatReadableDate(appointment.appointmentDate)} at ${appointment.appointmentTime}?',
            ),
            const SizedBox(height: 14),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                labelText: 'Reason (optional)',
                hintText: 'e.g. Rescheduling for next week',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.errorRed),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Cancel Booking'),
          ),
        ],
      ),
    );

    final reason = reasonController.text;
    reasonController.dispose();

    if (confirm != true) return;

    try {
      await widget.firestoreService.cancelAppointmentByPatient(
        appointment: appointment,
        reason: reason,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Appointment cancelled.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not cancel appointment: $e')),
      );
    }
  }

  void _openReschedule(AppointmentRecord appt) {
    Navigator.push(
      context,
      CarePointPageRoute(
        builder: (_) => RescheduleScreen(
          appointment: appt,
          firestoreService: widget.firestoreService,
        ),
      ),
    );
  }

  void _openPrescription(AppointmentRecord appt) {
    Navigator.push(
      context,
      CarePointPageRoute(
        builder: (_) => PrescriptionViewScreen(
          appointmentId: appt.id,
          firestoreService: widget.firestoreService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'My Appointments',
                style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkText,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Track status, reschedule, view prescriptions, or rate your visits.',
                style: TextStyle(color: AppTheme.mutedText),
              ),
              const SizedBox(height: 14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final entry in const {
                      'all': 'All',
                      'pending': 'Pending',
                      'accepted': 'Accepted',
                      'completed': 'Completed',
                      'history': 'History',
                    }.entries)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(entry.value),
                          selected: _selectedFilter == entry.key,
                          onSelected: (_) =>
                              setState(() => _selectedFilter = entry.key),
                          selectedColor: AppTheme.lightGreen,
                          labelStyle: TextStyle(
                            color: _selectedFilter == entry.key
                                ? AppTheme.primaryGreen
                                : AppTheme.darkText,
                            fontWeight: _selectedFilter == entry.key
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: StreamBuilder<List<AppointmentRecord>>(
                  stream: widget.appointmentsStream,
                  initialData: widget.initialAppointments,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting &&
                        !snapshot.hasData) {
                      return const ListCardSkeleton(count: 3);
                    }

                    if (snapshot.hasError) {
                      return Center(
                        child: EmptyStateCard(
                          icon: Icons.error_outline,
                          title: 'Unable to load appointments',
                          message: '${snapshot.error}',
                        ),
                      );
                    }

                    final all = snapshot.data ?? const <AppointmentRecord>[];
                    final filtered = all.where((appt) {
                      switch (_selectedFilter) {
                        case 'pending':
                          return appt.isPending;
                        case 'accepted':
                          return appt.isAccepted && !appt.isPastDate;
                        case 'completed':
                          return appt.isCompleted;
                        case 'history':
                          return appt.isHistory;
                        case 'all':
                        default:
                          return true;
                      }
                    }).toList();

                    if (filtered.isEmpty) {
                      return Center(
                        child: EmptyStateCard(
                          icon: Icons.calendar_today_outlined,
                          title: all.isEmpty
                              ? 'No appointments yet'
                              : 'No appointments in this filter',
                          message: all.isEmpty
                              ? 'Your booked appointments and status updates will appear here.'
                              : 'Switch tabs above to view other appointments.',
                        ),
                      );
                    }

                    return ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final appt = filtered[index];
                        final clinicName = appt.doctorHospital.isNotEmpty
                            ? appt.doctorHospital
                            : appt.doctorName;

                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => AppointmentDetailSheet.show(
                              context,
                              appointment: appt,
                              onCancel: appt.canPatientCancel
                                  ? () => _confirmCancel(appt)
                                  : null,
                              onReschedule: appt.canPatientReschedule
                                  ? () => _openReschedule(appt)
                                  : null,
                              onViewPrescription: appt.hasPrescription
                                  ? () => _openPrescription(appt)
                                  : null,
                              onWriteReview: appt.canPatientReview
                                  ? () => ReviewDialog.show(
                                      context,
                                      appointment: appt,
                                      firestoreService: widget.firestoreService,
                                    )
                                  : null,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(15),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const CircleAvatar(
                                        backgroundColor: AppTheme.lightGreen,
                                        child: Icon(
                                          Icons.medical_services,
                                          color: AppTheme.primaryGreen,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              appt.doctorName,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15.5,
                                                color: AppTheme.darkText,
                                              ),
                                            ),
                                            Text(
                                              appt.doctorSpecialty,
                                              style: const TextStyle(
                                                color: AppTheme.primaryGreen,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      StatusBadge(status: appt.status),
                                    ],
                                  ),
                                  const Divider(height: 20),
                                  Wrap(
                                    spacing: 16,
                                    runSpacing: 8,
                                    children: [
                                      _MetaChip(
                                        icon: Icons.calendar_today_outlined,
                                        text: ScheduleHelper.formatReadableDate(
                                          appt.appointmentDate,
                                        ),
                                      ),
                                      _MetaChip(
                                        icon: Icons.access_time,
                                        text: appt.appointmentTime,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      ConsultationFeePill(
                                        rawFee: appt.rawFee,
                                        clinicPhone: appt.clinicPhone,
                                        clinicName: clinicName,
                                        compact: true,
                                      ),
                                      if (appt.hasPrescription)
                                        ActionChip(
                                          avatar: const Icon(
                                            Icons.medication_outlined,
                                            size: 16,
                                            color: AppTheme.primaryGreen,
                                          ),
                                          label: const Text('Prescription'),
                                          onPressed: () =>
                                              _openPrescription(appt),
                                        ),
                                      if (appt.isPaid)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppTheme.lightGreen,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: const Text(
                                            'PAID',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.bold,
                                              color: AppTheme.primaryGreen,
                                            ),
                                          ),
                                        ),
                                      if (appt.canPatientReview)
                                        ActionChip(
                                          avatar: const Icon(
                                            Icons.star_outline_rounded,
                                            size: 16,
                                            color: AppTheme.starAmber,
                                          ),
                                          label: const Text('Review'),
                                          onPressed: () => ReviewDialog.show(
                                            context,
                                            appointment: appt,
                                            firestoreService:
                                                widget.firestoreService,
                                          ),
                                        ),
                                      if (appt.canPatientReschedule)
                                        TextButton(
                                          onPressed: () =>
                                              _openReschedule(appt),
                                          child: const Text('Reschedule'),
                                        ),
                                      if (appt.canPatientCancel)
                                        TextButton(
                                          onPressed: () => _confirmCancel(appt),
                                          style: TextButton.styleFrom(
                                            foregroundColor: AppTheme.errorRed,
                                          ),
                                          child: const Text('Cancel'),
                                        ),
                                      if (appt.clinicPhone.isNotEmpty)
                                        IconButton(
                                          tooltip: 'Contact Clinic',
                                          icon: const Icon(
                                            Icons.phone_outlined,
                                            color: AppTheme.primaryGreen,
                                            size: 20,
                                          ),
                                          onPressed: () =>
                                              ContactDialer.callClinic(
                                                context,
                                                phoneNumber: appt.clinicPhone,
                                                clinicOrDoctorName: clinicName,
                                              ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final IconData icon;
  final String text;

  const _MetaChip({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: AppTheme.mutedText),
        const SizedBox(width: 5),
        Text(
          text,
          style: const TextStyle(fontSize: 13, color: AppTheme.darkText),
        ),
      ],
    );
  }
}

class ProfileTab extends StatefulWidget {
  final Stream<PatientProfile>? profileStream;
  final PatientProfile? initialProfile;
  final FirestoreService firestoreService;
  final VoidCallback onOpenHistory;
  final User? authUser;
  final Duration loadingTimeout;
  final VoidCallback? onRetry;
  final VoidCallback? onBeforeSignOut;
  final Future<void> Function()? signOut;

  const ProfileTab({
    super.key,
    required this.profileStream,
    required this.firestoreService,
    required this.onOpenHistory,
    this.initialProfile,
    this.authUser,
    this.loadingTimeout = const Duration(seconds: 4),
    this.onRetry,
    this.onBeforeSignOut,
    this.signOut,
  });

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  Timer? _loadingTimer;
  bool _loadingTimedOut = false;
  int _streamGeneration = 0;

  @override
  void initState() {
    super.initState();
    _startLoadingTimer();
  }

  @override
  void didUpdateWidget(covariant ProfileTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.profileStream != oldWidget.profileStream ||
        widget.initialProfile != oldWidget.initialProfile) {
      if (widget.initialProfile != null) {
        _cancelLoadingTimer();
        _loadingTimedOut = false;
      } else if (widget.profileStream != oldWidget.profileStream) {
        _loadingTimedOut = false;
        _startLoadingTimer();
      }
    }
  }

  @override
  void dispose() {
    _cancelLoadingTimer();
    super.dispose();
  }

  void _cancelLoadingTimer() {
    _loadingTimer?.cancel();
    _loadingTimer = null;
  }

  void _startLoadingTimer() {
    _cancelLoadingTimer();
    if (widget.profileStream == null || widget.initialProfile != null) {
      return;
    }
    _loadingTimer = Timer(widget.loadingTimeout, () {
      if (!mounted) return;
      setState(() => _loadingTimedOut = true);
    });
  }

  void _handleRetry() {
    setState(() {
      _loadingTimedOut = false;
      if (widget.onRetry == null &&
          (widget.profileStream?.isBroadcast ?? false)) {
        _streamGeneration++;
      }
    });
    _startLoadingTimer();
    widget.onRetry?.call();
  }

  User? _resolveAuthUser() {
    if (widget.authUser != null) return widget.authUser;
    try {
      return FirebaseAuth.instance.currentUser;
    } catch (_) {
      return null;
    }
  }

  Future<void> _confirmAndSignOut() {
    return AuthSignOutHelper.confirmAndSignOut(
      context,
      onClearState: widget.onBeforeSignOut,
      signOut: widget.signOut,
    );
  }

  void _openEditProfile(PatientProfile profile) {
    if (profile.uid.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Account ID unavailable right now. Please tap Retry or sign in again.',
          ),
        ),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PatientProfileEditScreen(
          profile: profile,
          firestoreService: widget.firestoreService,
        ),
      ),
    );
  }

  /// Builds a scaffold with a persistent logout action in the app bar so the
  /// user can always sign out even while loading or when Firestore fails.
  Widget _scaffold({required Widget body}) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        actions: [
          TextButton.icon(
            onPressed: _confirmAndSignOut,
            icon: const Icon(Icons.logout_rounded, color: AppTheme.errorRed),
            label: const Text(
              'Logout',
              style: TextStyle(
                color: AppTheme.errorRed,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: body,
    );
  }

  Widget _buildUnavailableState({
    required IconData icon,
    required String title,
    required String message,
  }) {
    return _scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                EmptyStateCard(icon: icon, title: title, message: message),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _handleRetry,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Retry'),
                  ),
                ),
                const SizedBox(height: 12),
                LogoutCard(onTap: _confirmAndSignOut),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authUser = _resolveAuthUser();

    if (widget.profileStream == null) {
      if (authUser != null) {
        return _scaffold(
          body: _ProfileContent(
            profile: PatientProfile.fromAuthUser(authUser),
            firestoreService: widget.firestoreService,
            onOpenHistory: widget.onOpenHistory,
            onEditProfile: _openEditProfile,
            onLogout: _confirmAndSignOut,
            onRetry: _handleRetry,
            isFallback: true,
            statusMessage: 'Profile sync is unavailable. Showing your signed-in account details.',
          ),
        );
      }

      return _buildUnavailableState(
        icon: Icons.person_off_outlined,
        title: 'Profile Unavailable',
        message: 'We could not find an active profile stream. Tap Retry or log out and sign in again.',
      );
    }

    return StreamBuilder<PatientProfile>(
      key: ValueKey('profile_stream_$_streamGeneration'),
      stream: widget.profileStream,
      initialData: widget.initialProfile,
      builder: (context, snapshot) {
        // ── Error state ──────────────────────────────────────────────────────
        if (snapshot.hasError) {
          if (authUser != null) {
            return _scaffold(
              body: _ProfileContent(
                profile: PatientProfile.fromAuthUser(authUser),
                firestoreService: widget.firestoreService,
                onOpenHistory: widget.onOpenHistory,
                onEditProfile: _openEditProfile,
                onLogout: _confirmAndSignOut,
                onRetry: _handleRetry,
                isFallback: true,
                statusMessage: 'Could not load full profile from Firestore. Showing your account details.',
              ),
            );
          }

          return _buildUnavailableState(
            icon: Icons.cloud_off_rounded,
            title: 'Unable to Load Profile',
            message:
                'We could not reach your profile right now. Check your connection and tap Retry.\n\nDetails: ${snapshot.error}',
          );
        }

        // ── Initial waiting state (with guaranteed timeout resolution) ──────
        if (snapshot.connectionState == ConnectionState.waiting &&
            snapshot.data == null) {
          if (_loadingTimedOut) {
            if (authUser != null) {
              return _scaffold(
                body: _ProfileContent(
                  profile: PatientProfile.fromAuthUser(authUser),
                  firestoreService: widget.firestoreService,
                  onOpenHistory: widget.onOpenHistory,
                  onEditProfile: _openEditProfile,
                  onLogout: _confirmAndSignOut,
                  onRetry: _handleRetry,
                  isFallback: true,
                  statusMessage: 'Profile sync took too long. Showing your account details.',
                ),
              );
            }

            return _buildUnavailableState(
              icon: Icons.hourglass_disabled_rounded,
              title: 'Profile Loading Timed Out',
              message: 'Your profile is taking too long to load. Tap Retry or log out safely.',
            );
          }

          return _scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 14),
                    const Text(
                      'Loading your profile...',
                      style: TextStyle(color: AppTheme.mutedText, fontSize: 14),
                    ),
                    const SizedBox(height: 14),
                    TextButton.icon(
                      onPressed: _handleRetry,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        // ── Stream completed without data ────────────────────────────────────
        final data = snapshot.data;
        if (data == null) {
          if (authUser != null) {
            return _scaffold(
              body: _ProfileContent(
                profile: PatientProfile.fromAuthUser(authUser),
                firestoreService: widget.firestoreService,
                onOpenHistory: widget.onOpenHistory,
                onEditProfile: _openEditProfile,
                onLogout: _confirmAndSignOut,
                onRetry: _handleRetry,
                isFallback: true,
                statusMessage: 'Profile document was not found. Showing your signed-in account details.',
              ),
            );
          }

          return _buildUnavailableState(
            icon: Icons.person_search_outlined,
            title: 'Profile Not Found',
            message: 'Your profile record could not be loaded. Tap Retry or log out.',
          );
        }

        _cancelLoadingTimer();

        final statusMessage = data.existsInFirestore
            ? null
            : 'Profile record is missing in Firestore. Showing your account details — tap Edit Profile to save.';

        return _scaffold(
          body: _ProfileContent(
            profile: data,
            firestoreService: widget.firestoreService,
            onOpenHistory: widget.onOpenHistory,
            onEditProfile: _openEditProfile,
            onLogout: _confirmAndSignOut,
            onRetry: data.existsInFirestore ? null : _handleRetry,
            isFallback: false,
            statusMessage: statusMessage,
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _ProfileContent — the actual scrollable profile body, reused across loaded,
// missing-document, and Auth-fallback states in ProfileTab.
// ─────────────────────────────────────────────────────────────────────────────
class _ProfileContent extends StatelessWidget {
  final PatientProfile profile;
  final FirestoreService firestoreService;
  final VoidCallback onOpenHistory;
  final ValueChanged<PatientProfile> onEditProfile;
  final VoidCallback onLogout;
  final VoidCallback? onRetry;

  /// When [isFallback] is true, the notification toggle is disabled because
  /// Firestore profile syncing failed or timed out.
  final bool isFallback;

  /// Optional non-blocking banner shown below the subtitle.
  final String? statusMessage;

  const _ProfileContent({
    required this.profile,
    required this.firestoreService,
    required this.onOpenHistory,
    required this.onEditProfile,
    required this.onLogout,
    this.onRetry,
    this.isFallback = false,
    this.statusMessage,
  });

  void _openPatientScreen(BuildContext context, Widget screen) {
    if (profile.uid.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Account ID unavailable right now. Please tap Retry or sign in again.',
          ),
        ),
      );
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 30),
          children: [
            const Text(
              'My Profile',
              style: TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkText,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Manage your personal details, prescriptions, and billing.',
              style: TextStyle(color: AppTheme.mutedText, fontSize: 14),
            ),
            if (statusMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.warningOrange.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppTheme.warningOrange.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      color: AppTheme.warningOrange,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        statusMessage!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.darkText,
                        ),
                      ),
                    ),
                    if (onRetry != null)
                      TextButton(
                        onPressed: onRetry,
                        child: const Text('Retry'),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            // ── Header card ────────────────────────────────────────────────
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
                    enabled: !isFallback && profile.uid.isNotEmpty,
                    backgroundColor: AppTheme.surfaceColor,
                    foregroundColor: AppTheme.primaryBlue,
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
                          profile.email.isEmpty
                              ? 'Email not set'
                              : profile.email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          profile.phone.isEmpty
                              ? 'Phone number not set'
                              : profile.phone,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Edit Profile',
                    onPressed: () => onEditProfile(profile),
                    icon: const Icon(Icons.edit_outlined, color: Colors.white),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 26),
            // ── Account & Records ──────────────────────────────────────────
            const Text(
              'ACCOUNT & RECORDS',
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
              title: 'Personal Information',
              subtitle: profile.phone.isEmpty
                  ? 'Add your phone number and health details'
                  : '${profile.phone}${profile.bloodGroup.isNotEmpty ? ' • Blood Group ${profile.bloodGroup}' : ''}',
              onTap: () => onEditProfile(profile),
            ),
            ProfileOptionCard(
              icon: Icons.edit_outlined,
              title: 'Edit Profile',
              subtitle: 'Update name, phone, profile photo & emergency contact',
              onTap: () => onEditProfile(profile),
            ),
            ProfileOptionCard(
              icon: Icons.medication_outlined,
              title: 'My Prescriptions',
              subtitle: 'View digital prescriptions issued by your doctors',
              onTap: () => _openPatientScreen(
                context,
                PatientPrescriptionsScreen(
                  patientId: profile.uid,
                  firestoreService: firestoreService,
                ),
              ),
            ),
            ProfileOptionCard(
              icon: Icons.receipt_long_outlined,
              title: 'Consultation Fees & Billing',
              subtitle: 'Review saved consultation fees and payment state',
              onTap: () => _openPatientScreen(
                context,
                BillingHistoryScreen(
                  patientId: profile.uid,
                  firestoreService: firestoreService,
                ),
              ),
            ),
            ProfileOptionCard(
              icon: Icons.history_rounded,
              title: 'Appointment History',
              subtitle: 'View pending, accepted, and past appointments',
              onTap: onOpenHistory,
            ),
            const SizedBox(height: 20),
            // ── Preferences ────────────────────────────────────────────────
            const Text(
              'PREFERENCES',
              style: TextStyle(
                color: AppTheme.mutedText,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 10),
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
                subtitle: Text(
                  isFallback
                      ? 'Unavailable while profile sync is offline'
                      : 'Enable in-app & reminder preference',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.mutedText,
                  ),
                ),
                value: profile.notificationsEnabled,
                onChanged: isFallback || profile.uid.isEmpty
                    ? null
                    : (val) async {
                        try {
                          await firestoreService.updateNotificationPreference(
                            uid: profile.uid,
                            enabled: val,
                          );
                        } catch (e) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Could not update notification preference: $e',
                              ),
                            ),
                          );
                        }
                      },
              ),
            ),
            ProfileOptionCard(
              icon: Icons.help_outline_rounded,
              title: 'Help and Support',
              subtitle: 'How CarePoint bookings and clinic contact work',
              onTap: () => showDialog<void>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('CarePoint Help & Support'),
                  content: const Text(
                    '• Browse verified doctors and tap "Contact Clinic" to call the clinic directly.\n'
                    '• Book available slots — confirmed slots are locked to prevent double booking.\n'
                    '• Reschedule or cancel eligible appointments in the Bookings tab.\n'
                    '• View digital prescriptions and leave ratings after accepted consultations.\n\n'
                    'For medical emergencies, please contact local emergency services immediately.',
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
            const SizedBox(height: 18),
            LogoutCard(onTap: onLogout),
            const SizedBox(height: 18),
            const Center(
              child: Text(
                'CarePoint • Version 1.0.0',
                style: TextStyle(color: AppTheme.mutedText, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
