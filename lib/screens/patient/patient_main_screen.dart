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
import '../../widgets/carepoint_widgets.dart';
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

  String? get _uid =>
      widget.patientId ?? FirebaseAuth.instance.currentUser?.uid;

  late final Stream<List<Doctor>> _approvedDoctorsStream =
      _service.streamApprovedDoctors();

  Stream<List<AppointmentRecord>>? _appointmentsStream;
  Stream<PatientProfile>? _profileStream;
  Stream<List<AppNotification>>? _notificationsStream;

  @override
  void initState() {
    super.initState();
    final uid = _uid;
    if (uid != null) {
      _appointmentsStream = _service.streamPatientAppointments(uid);
      _profileStream = _service.streamPatientProfile(uid);
      _notificationsStream = _service.streamNotifications(uid);
    }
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
      MaterialPageRoute(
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
      MaterialPageRoute(
        builder: (_) => NotificationsScreen(
          userId: uid,
          firestoreService: _service,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: StreamBuilder<List<Doctor>>(
        stream: _approvedDoctorsStream,
        builder: (context, doctorSnap) {
          if (doctorSnap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (doctorSnap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: EmptyStateCard(
                  icon: Icons.error_outline,
                  title: 'Unable to load doctors',
                  message: '${doctorSnap.error}',
                ),
              ),
            );
          }

          final approvedDoctors = doctorSnap.data ?? const <Doctor>[];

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

                      final pages = [
                        HomeTab(
                          doctors: approvedDoctors,
                          profile: profile,
                          upcomingReminders: upcomingSoon,
                          unreadNotifications: unreadCount,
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
                        ),
                        DoctorsTab(
                          doctors: approvedDoctors,
                          initialQuery: _searchQuery,
                          initialSpecialty: _selectedSpecialty,
                          onDoctorTap: _openDoctor,
                          onFilterChanged: (q, spec) {
                            _searchQuery = q;
                            _selectedSpecialty = spec;
                          },
                        ),
                        AppointmentsTab(
                          appointmentsStream:
                              _appointmentsStream ?? const Stream.empty(),
                          firestoreService: _service,
                        ),
                        ProfileTab(
                          profileStream: _profileStream,
                          firestoreService: _service,
                          onOpenHistory: () =>
                              setState(() => selectedIndex = 2),
                        ),
                      ];

                      return SafeArea(child: pages[selectedIndex]);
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
        backgroundColor: Colors.white,
        indicatorColor: AppTheme.primaryBlue.withValues(alpha: 0.12),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.medical_services_outlined),
            selectedIcon: Icon(Icons.medical_services),
            label: 'Doctors',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: 'Bookings',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  void _openEditProfile(PatientProfile profile) {
    Navigator.push(
      context,
      MaterialPageRoute(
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
  final ValueChanged<Doctor> onDoctorTap;
  final ValueChanged<String> onSearchSubmitted;
  final ValueChanged<String> onSpecialtyTap;
  final VoidCallback onSeeAll;
  final VoidCallback? onCompleteProfile;
  final VoidCallback? onNotificationsTap;
  final VoidCallback? onReminderTap;

  const HomeTab({
    super.key,
    required this.doctors,
    this.profile,
    this.upcomingReminders = const [],
    this.unreadNotifications = 0,
    required this.onDoctorTap,
    required this.onSearchSubmitted,
    required this.onSpecialtyTap,
    required this.onSeeAll,
    this.onCompleteProfile,
    this.onNotificationsTap,
    this.onReminderTap,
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
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 25,
                  backgroundColor: AppTheme.softBlueSurface,
                  child: Text(
                    widget.profile?.initials ?? 'CP',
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
                IconButton(
                  tooltip: 'Notifications',
                  onPressed: widget.onNotificationsTap,
                  icon: Badge(
                    isLabelVisible: widget.unreadNotifications > 0,
                    label: Text('${widget.unreadNotifications}'),
                    child: const Icon(Icons.notifications_none, size: 28),
                  ),
                ),
              ],
            ),
            if (widget.upcomingReminders.isNotEmpty) ...[
              const SizedBox(height: 16),
              _UpcomingReminderBanner(
                appointment: widget.upcomingReminders.first,
                totalUpcoming: widget.upcomingReminders.length,
                onTap: widget.onReminderTap,
              ),
            ],
            if (missingPhone && widget.onCompleteProfile != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.warningOrange.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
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
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppTheme.primaryDarkBlue, AppTheme.primaryLightBlue],
                ),
                borderRadius: BorderRadius.circular(22),
              ),
              child: const Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Your health matters!',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Book appointments with verified doctors, check clinic schedules, and receive digital prescriptions.',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 14),
                  Icon(Icons.health_and_safety, color: Colors.white, size: 52),
                ],
              ),
            ),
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
                  icon: const Icon(Icons.arrow_forward),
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
                  icon: Icons.favorite,
                  label: 'Heart',
                  onTap: () => widget.onSpecialtyTap('Cardiologist'),
                ),
                _SpecialtyItem(
                  icon: Icons.psychology,
                  label: 'Brain',
                  onTap: () => widget.onSpecialtyTap('Neurologist'),
                ),
                _SpecialtyItem(
                  icon: Icons.face,
                  label: 'Skin',
                  onTap: () => widget.onSpecialtyTap('Dermatologist'),
                ),
                _SpecialtyItem(
                  icon: Icons.health_and_safety,
                  label: 'Dental',
                  onTap: () => widget.onSpecialtyTap('Dentist'),
                ),
                _SpecialtyItem(
                  icon: Icons.medical_services,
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
                message:
                    'Approved doctors will appear here as soon as an administrator verifies them.',
              )
            else
              ...widget.doctors.take(4).map(
                    (doctor) => DoctorCard(
                      doctor: doctor,
                      onTap: () => widget.onDoctorTap(doctor),
                    ),
                  ),
          ],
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
    return Material(
      color: AppTheme.softBlueSurface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(Icons.alarm_on_rounded, color: AppTheme.primaryBlue),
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
                        color: AppTheme.primaryDarkBlue,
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
                color: AppTheme.primaryBlue,
              ),
            ],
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(15),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: const Color(0xFFE7F0FF),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(icon, color: AppTheme.primaryBlue, size: 25),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
          ),
        ],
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
      final matchesQuery = query.isEmpty ||
          d.name.toLowerCase().contains(query) ||
          d.specialty.toLowerCase().contains(query) ||
          d.hospital.toLowerCase().contains(query) ||
          d.city.toLowerCase().contains(query);

      final matchesSpecialty = _selectedSpecialty == 'All' ||
          d.specialty.toLowerCase().contains(
                _selectedSpecialty.toLowerCase(),
              );

      final matchesCity = _selectedCity == 'All' ||
          d.city.toLowerCase() == _selectedCity.toLowerCase();

      return matchesQuery && matchesSpecialty && matchesCity;
    }).toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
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
            if (cities.length > 1) ...[
              Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 18,
                    color: AppTheme.primaryBlue,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'City:',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 10),
                  DropdownButton<String>(
                    value: cities.contains(_selectedCity) ? _selectedCity : 'All',
                    underline: const SizedBox.shrink(),
                    items: cities
                        .map(
                          (city) => DropdownMenuItem(
                            value: city,
                            child: Text(city),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      setState(() => _selectedCity = value ?? 'All');
                    },
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],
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
                      selectedColor: AppTheme.softBlueSurface,
                      labelStyle: TextStyle(
                        color: isSelected
                            ? AppTheme.primaryBlue
                            : AppTheme.darkText,
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.normal,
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
                          });
                          widget.onFilterChanged?.call('', 'All');
                        },
                        child: const Text('Clear Filters'),
                      )
                    : null,
              )
            else
              ...filtered.map(
                (doctor) => DoctorCard(
                  doctor: doctor,
                  onTap: () => widget.onDoctorTap(doctor),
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
  final FirestoreService firestoreService;

  const AppointmentsTab({
    super.key,
    required this.appointmentsStream,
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Appointment cancelled.')),
      );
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
      MaterialPageRoute(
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
      MaterialPageRoute(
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
                      'history': 'History',
                    }.entries)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(entry.value),
                          selected: _selectedFilter == entry.key,
                          onSelected: (_) =>
                              setState(() => _selectedFilter = entry.key),
                          selectedColor: AppTheme.softBlueSurface,
                          labelStyle: TextStyle(
                            color: _selectedFilter == entry.key
                                ? AppTheme.primaryBlue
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
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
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
                                        firestoreService:
                                            widget.firestoreService,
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
                                        backgroundColor:
                                            AppTheme.softBlueSurface,
                                        child: Icon(
                                          Icons.medical_services,
                                          color: AppTheme.primaryBlue,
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
                                                color: AppTheme.primaryBlue,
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
                                            color: AppTheme.primaryBlue,
                                          ),
                                          label: const Text('Prescription'),
                                          onPressed: () =>
                                              _openPrescription(appt),
                                        ),
                                      if (appt.canPatientReview)
                                        ActionChip(
                                          avatar: const Icon(
                                            Icons.star_outline,
                                            size: 16,
                                            color: Colors.orange,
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
                                          onPressed: () =>
                                              _confirmCancel(appt),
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
                                            color: AppTheme.primaryBlue,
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

class ProfileTab extends StatelessWidget {
  final Stream<PatientProfile>? profileStream;
  final FirestoreService firestoreService;
  final VoidCallback onOpenHistory;

  const ProfileTab({
    super.key,
    required this.profileStream,
    required this.firestoreService,
    required this.onOpenHistory,
  });

  Future<void> _logout(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'Are you sure you want to sign out of your account?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    await FirebaseAuth.instance.signOut();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<PatientProfile>(
      stream: profileStream,
      builder: (context, snapshot) {
        final profile = snapshot.data;
        if (profile == null) {
          return const Center(child: CircularProgressIndicator());
        }

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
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
                const SizedBox(height: 22),
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        AppTheme.primaryDarkBlue,
                        AppTheme.primaryLightBlue,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 34,
                        backgroundColor: Colors.white,
                        child: Text(
                          profile.initials,
                          style: const TextStyle(
                            color: AppTheme.primaryBlue,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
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
                        tooltip: 'Edit profile',
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PatientProfileEditScreen(
                              profile: profile,
                              firestoreService: firestoreService,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.edit, color: Colors.white),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 26),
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
                _ProfileOption(
                  icon: Icons.person_outline,
                  title: 'Personal Information',
                  subtitle: profile.phone.isEmpty
                      ? 'Add your phone number and health details'
                      : 'Name, phone, blood group & emergency contact',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PatientProfileEditScreen(
                        profile: profile,
                        firestoreService: firestoreService,
                      ),
                    ),
                  ),
                ),
                _ProfileOption(
                  icon: Icons.medication_outlined,
                  title: 'My Prescriptions',
                  subtitle: 'View digital prescriptions issued by your doctors',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PatientPrescriptionsScreen(
                        patientId: profile.uid,
                        firestoreService: firestoreService,
                      ),
                    ),
                  ),
                ),
                _ProfileOption(
                  icon: Icons.receipt_long_outlined,
                  title: 'Consultation Fees & Billing',
                  subtitle: 'Review saved consultation fees and payment state',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => BillingHistoryScreen(
                        patientId: profile.uid,
                        firestoreService: firestoreService,
                      ),
                    ),
                  ),
                ),
                _ProfileOption(
                  icon: Icons.history,
                  title: 'Appointment History',
                  subtitle: 'View pending, accepted, and past appointments',
                  onTap: onOpenHistory,
                ),
                const SizedBox(height: 20),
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
                    title: const Text('Appointment Notifications'),
                    subtitle: const Text(
                      'Enable in-app & reminder preference',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: profile.notificationsEnabled,
                    onChanged: (val) async {
                      await firestoreService.updateNotificationPreference(
                        uid: profile.uid,
                        enabled: val,
                      );
                    },
                  ),
                ),
                _ProfileOption(
                  icon: Icons.help_outline,
                  title: 'Help & Support',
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
                Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: Colors.red.shade100),
                  ),
                  child: ListTile(
                    leading: const Icon(Icons.logout_rounded, color: Colors.red),
                    title: const Text(
                      'Sign Out',
                      style: TextStyle(
                        color: Colors.red,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: const Icon(
                      Icons.arrow_forward_ios,
                      size: 15,
                      color: Colors.red,
                    ),
                    onTap: () => _logout(context),
                  ),
                ),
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
      },
    );
  }
}

class _ProfileOption extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ProfileOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: Icon(icon, color: AppTheme.primaryBlue),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          subtitle,
          style: const TextStyle(fontSize: 12, color: AppTheme.mutedText),
        ),
        trailing: const Icon(Icons.arrow_forward_ios, size: 15),
        onTap: onTap,
      ),
    );
  }
}
