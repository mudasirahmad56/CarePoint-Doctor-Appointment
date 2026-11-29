import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'firebase_options.dart';
import 'auth_screen.dart';

const Color primaryBlue = Color(0xFF2376E8);
const Color backgroundColor = Color(0xFFF5F8FD);
const Color darkText = Color(0xFF172B4D);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  runApp(const DoctorAppointmentApp());
}

class DoctorAppointmentApp extends StatelessWidget {
  const DoctorAppointmentApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Doctor Appointment',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: backgroundColor,
        colorScheme: ColorScheme.fromSeed(
          seedColor: primaryBlue,
          primary: primaryBlue,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: backgroundColor,
          foregroundColor: darkText,
          elevation: 0,
          centerTitle: false,
        ),
        fontFamily: 'Roboto',
      ),
      home: const AuthGate(),
    );
  }
}

// AUTHENTICATION GATE
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        if (authSnapshot.connectionState == ConnectionState.waiting) {
          return const LoadingScreen();
        }

        final user = authSnapshot.data;

        if (user == null) {
          return const RoleSelectionScreen();
        }

        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .snapshots(),
          builder: (context, userSnapshot) {
            if (userSnapshot.connectionState == ConnectionState.waiting) {
              return const LoadingScreen();
            }

            if (userSnapshot.hasError) {
              return const AccountMessageScreen(
                title: 'Unable to load account',
                message: 'Please check your internet connection and try again.',
              );
            }

            if (!userSnapshot.hasData || !userSnapshot.data!.exists) {
              return const AccountMessageScreen(
                title: 'Account information missing',
                message: 'Your account profile could not be found. Please contact support.',
              );
            }

            final userData = userSnapshot.data!.data() ?? {};
            final role = userData['role'];

            // ADMIN ROUTING
            if (role == 'admin') {
              return const AdminDashboard();
            }

            // PATIENT ROUTING
            if (role == 'patient') {
              return const MainScreen();
            }

            // DOCTOR ROUTING
            if (role == 'doctor') {
              return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('doctors')
                    .doc(user.uid)
                    .snapshots(),
                builder: (context, doctorSnapshot) {
                  if (doctorSnapshot.connectionState ==
                      ConnectionState.waiting) {
                    return const LoadingScreen();
                  }

                  if (doctorSnapshot.hasError) {
                    return const AccountMessageScreen(
                      title: 'Unable to check verification',
                      message: 'Please try again later or contact support.',
                    );
                  }

                  final doctorData = doctorSnapshot.data?.data();
                  final status = doctorData?['verificationStatus'] ?? 'pending';

                  if (status == 'approved') {
                    return const DoctorDashboard();
                  }

                  if (status == 'rejected') {
                    return const DoctorApprovalScreen(rejected: true);
                  }

                  return const DoctorApprovalScreen();
                },
              );
            }

            // UNKNOWN OR MISSING ROLE
            return const AccountMessageScreen(
              title: 'Invalid account role',
              message: 'Your account role is missing or not recognised. Please contact support.',
            );
          },
        );
      },
    );
  }
}

// LOADING SCREEN
class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator(color: primaryBlue)),
    );
  }
}

// ACCOUNT MESSAGE SCREEN
class AccountMessageScreen extends StatelessWidget {
  final String title;
  final String message;

  const AccountMessageScreen({
    super.key,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.info_outline, color: primaryBlue, size: 55),
              const SizedBox(height: 18),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                  color: darkText,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 22),
              FilledButton(
                onPressed: () => FirebaseAuth.instance.signOut(),
                child: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// DOCTOR APPROVAL SCREEN
class DoctorApprovalScreen extends StatelessWidget {
  final bool rejected;

  const DoctorApprovalScreen({super.key, this.rejected = false});

  @override
  Widget build(BuildContext context) {
    final title = rejected
        ? 'Application not approved'
        : 'Verification pending';

    final message = rejected
        ? 'Your doctor registration was not approved. Please contact the administrator for more information.'
        : 'Thank you for registering. Your professional details are being reviewed. You will be able to access your doctor dashboard after approval.';

    return Scaffold(
      backgroundColor: backgroundColor,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              children: [
                Icon(
                  rejected
                      ? Icons.cancel_outlined
                      : Icons.hourglass_top_rounded,
                  size: 85,
                  color: rejected ? Colors.red : Colors.orange,
                ),
                const SizedBox(height: 25),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                    color: darkText,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.6,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 30),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: OutlinedButton.icon(
                    onPressed: () => FirebaseAuth.instance.signOut(),
                    icon: const Icon(Icons.logout),
                    label: const Text('Sign out'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// DOCTOR DASHBOARD
class DoctorDashboard extends StatelessWidget {
  const DoctorDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return const LoadingScreen();
    }

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        title: const Text(
          'Doctor Dashboard',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => FirebaseAuth.instance.signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('doctors')
            .doc(user.uid)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingScreen();
          }

          if (snapshot.hasError) {
            return const Center(
              child: Text('Unable to load doctor information.'),
            );
          }

          final doctor = snapshot.data?.data() ?? {};
          final name = doctor['name'] ?? 'Doctor';
          final specialty = doctor['specialty'] ?? 'Specialist';
          final hospital = doctor['hospital'] ?? 'Hospital not provided';

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF1769D2), Color(0xFF4899F5)],
                  ),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.medical_services_rounded,
                      color: Colors.white,
                      size: 38,
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Welcome, $name',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      specialty,
                      style: const TextStyle(color: Colors.white),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      hospital,
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 25),
              const Text(
                'Your workspace',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                  color: darkText,
                ),
              ),
              const SizedBox(height: 12),
              Card(
                color: Colors.white,
                elevation: 0,
                child: const ListTile(
                  leading: Icon(
                    Icons.calendar_month,
                    color: primaryBlue,
                    size: 30,
                  ),
                  title: Text('Appointment Requests'),
                  subtitle: Text(
                    'Your patient appointment requests will appear here.',
                  ),
                ),
              ),
              Card(
                color: Colors.white,
                elevation: 0,
                child: const ListTile(
                  leading: Icon(
                    Icons.person_outline,
                    color: primaryBlue,
                    size: 30,
                  ),
                  title: Text('Professional Profile'),
                  subtitle: Text(
                    'Your submitted professional details are registered.',
                  ),
                ),
              ),
              const SizedBox(height: 15),
              const Text(
                'The appointment management tools will be added in the next stage.',
                style: TextStyle(color: Colors.grey, height: 1.5),
              ),
            ],
          );
        },
      ),
    );
  }
}

class Doctor {
  final String id;
  final String name;
  final String specialty;
  final String experience;
  final String rating;
  final String fee;
  final String initials;
  final IconData icon;
  final String qualification;
  final String hospital;
  final String city;

  const Doctor({
    this.id = '',
    required this.name,
    required this.specialty,
    this.experience = 'Not specified',
    this.rating = 'New',
    this.fee = 'Contact clinic',
    required this.initials,
    required this.icon,
    this.qualification = '',
    this.hospital = '',
    this.city = '',
  });

  factory Doctor.fromFirestore(String id, Map<String, dynamic> data) {
    final name = data['name']?.toString() ?? 'Doctor';

    final specialty = data['specialty']?.toString() ?? 'General Physician';

    return Doctor(
      id: id,
      name: name,
      specialty: specialty,
      experience: data['experience']?.toString() ?? 'Not specified',
      rating: data['rating']?.toString() ?? 'New',
      fee: data['fee']?.toString() ?? 'Contact clinic',
      initials: name
          .split(' ')
          .where((part) => part.isNotEmpty)
          .map((part) => part[0])
          .take(2)
          .join()
          .toUpperCase(),
      icon: _doctorIconForSpecialty(specialty),
      qualification: data['qualification']?.toString() ?? '',
      hospital: data['hospital']?.toString() ?? '',
      city: data['city']?.toString() ?? '',
    );
  }
}

IconData _doctorIconForSpecialty(String specialty) {
  final value = specialty.toLowerCase();

  if (value.contains('cardio')) return Icons.favorite;
  if (value.contains('neuro')) return Icons.psychology;
  if (value.contains('derma')) return Icons.face;
  if (value.contains('dent')) return Icons.health_and_safety;

  return Icons.medical_services;
}

const List<Doctor> doctors = [
  Doctor(
    name: 'Dr. Sarah Ahmed',
    specialty: 'Cardiologist',
    experience: '8 years experience',
    rating: '4.9',
    fee: 'Rs. 2,000',
    initials: 'SA',
    icon: Icons.favorite,
  ),
  Doctor(
    name: 'Dr. Ali Khan',
    specialty: 'Neurologist',
    experience: '10 years experience',
    rating: '4.8',
    fee: 'Rs. 2,500',
    initials: 'AK',
    icon: Icons.psychology,
  ),
  Doctor(
    name: 'Dr. Ayesha Malik',
    specialty: 'Dermatologist',
    experience: '6 years experience',
    rating: '4.9',
    fee: 'Rs. 1,500',
    initials: 'AM',
    icon: Icons.face,
  ),
  Doctor(
    name: 'Dr. Usman Shah',
    specialty: 'Dentist',
    experience: '7 years experience',
    rating: '4.7',
    fee: 'Rs. 1,200',
    initials: 'US',
    icon: Icons.health_and_safety,
  ),
];

// APPOINTMENT MODEL
class Appointment {
  final Doctor doctor;
  final DateTime date;
  final String time;

  const Appointment({
    required this.doctor,
    required this.date,
    required this.time,
  });
}

// MAIN PATIENT NAVIGATION
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int selectedIndex = 0;
  final List<Appointment> appointments = [];
  late final Stream<QuerySnapshot<Map<String, dynamic>>>
  patientAppointmentsStream = FirebaseFirestore.instance
      .collection('appointments')
      .where('patientId', isEqualTo: FirebaseAuth.instance.currentUser!.uid)
      .snapshots();

  late final Stream<QuerySnapshot<Map<String, dynamic>>> approvedDoctorsStream =
      FirebaseFirestore.instance
          .collection('doctors')
          .where('verificationStatus', isEqualTo: 'approved')
          .snapshots();

  Future<void> addAppointment(Appointment appointment) async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('Please log in before booking an appointment.');
    }

    await FirebaseFirestore.instance.collection('appointments').add({
      'patientId': user.uid,
      'patientEmail': user.email ?? '',
      'doctorId': appointment.doctor.id,
      'doctorName': appointment.doctor.name,
      'doctorSpecialty': appointment.doctor.specialty,
      'fee': appointment.doctor.fee,
      'appointmentDate': Timestamp.fromDate(appointment.date),
      'appointmentTime': appointment.time,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });

    if (!mounted) return;

    setState(() {
      appointments.add(appointment);
      selectedIndex = 2;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: approvedDoctorsStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: Text('Unable to load doctors: ${snapshot.error}'),
            );
          }

          final approvedDoctors =
              snapshot.data?.docs.map((document) {
                return Doctor.fromFirestore(document.id, document.data());
              }).toList() ??
              [];

          final pages = [
            HomeTab(
              doctors: approvedDoctors,
              onDoctorTap: openDoctor,
              onSeeAll: () => setState(() => selectedIndex = 1),
            ),
            DoctorsTab(doctors: approvedDoctors, onDoctorTap: openDoctor),
            AppointmentsTab(appointmentsStream: patientAppointmentsStream),
            const ProfileTab(),
          ];

          return SafeArea(child: pages[selectedIndex]);
        },
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) {
          setState(() => selectedIndex = index);
        },
        backgroundColor: Colors.white,
        indicatorColor: primaryBlue.withValues(alpha: 0.12),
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

  void openDoctor(Doctor doctor) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            DoctorDetailsScreen(doctor: doctor, onBook: addAppointment),
      ),
    );
  }
}

// HOME TAB
class HomeTab extends StatelessWidget {
  final List<Doctor> doctors;
  final Function(Doctor) onDoctorTap;
  final VoidCallback onSeeAll;

  const HomeTab({
    super.key,
    required this.doctors,
    required this.onDoctorTap,
    required this.onSeeAll,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            const CircleAvatar(
              radius: 25,
              backgroundColor: Color(0xFFE2EDFF),
              child: Icon(Icons.person, color: primaryBlue, size: 30),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Welcome back,',
                    style: TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                  Text(
                    'Find your doctor',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                      color: darkText,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () {},
              icon: const Icon(Icons.notifications_none, size: 28),
            ),
          ],
        ),
        const SizedBox(height: 25),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF2376E8), Color(0xFF56A4F5)],
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: const Column(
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
                'Book appointments with trusted doctors easily.',
                style: TextStyle(color: Colors.white, fontSize: 14),
              ),
              SizedBox(height: 18),
              Icon(Icons.health_and_safety, color: Colors.white, size: 48),
            ],
          ),
        ),
        const SizedBox(height: 25),
        const Text(
          'Search Doctors',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.bold,
            color: darkText,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          decoration: InputDecoration(
            hintText: 'Search doctors or specialties',
            prefixIcon: const Icon(Icons.search),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(15),
              borderSide: BorderSide.none,
            ),
          ),
          onSubmitted: (_) => onSeeAll(),
        ),
        const SizedBox(height: 25),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Specialities',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
            TextButton(onPressed: onSeeAll, child: const Text('See all')),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: const [
            SpecialtyItem(icon: Icons.favorite, title: 'Heart'),
            SpecialtyItem(icon: Icons.psychology, title: 'Brain'),
            SpecialtyItem(icon: Icons.face, title: 'Skin'),
            SpecialtyItem(icon: Icons.medical_services, title: 'General'),
          ],
        ),
        const SizedBox(height: 25),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Top Doctors',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
            TextButton(onPressed: onSeeAll, child: const Text('See all')),
          ],
        ),
        const SizedBox(height: 10),
        if (doctors.isEmpty)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: Text('No approved doctors available yet.')),
          )
        else
          ...doctors
              .take(3)
              .map(
                (doctor) => DoctorCard(
                  doctor: doctor,
                  onTap: () => onDoctorTap(doctor),
                ),
              ),
      ],
    );
  }
}

// SPECIALTY ITEM
class SpecialtyItem extends StatelessWidget {
  final IconData icon;
  final String title;

  const SpecialtyItem({super.key, required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: const Color(0xFFE7F0FF),
            borderRadius: BorderRadius.circular(15),
          ),
          child: Icon(icon, color: primaryBlue, size: 25),
        ),
        const SizedBox(height: 7),
        Text(title, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}

// DOCTORS LIST
class DoctorsTab extends StatelessWidget {
  final List<Doctor> doctors;
  final Function(Doctor) onDoctorTap;

  const DoctorsTab({
    super.key,
    required this.doctors,
    required this.onDoctorTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Find Doctors',
          style: TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.bold,
            color: darkText,
          ),
        ),
        const SizedBox(height: 8),
        const Text('Choose the right specialist for your health.'),
        const SizedBox(height: 20),

        if (doctors.isEmpty)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(25),
              child: Text(
                'No approved doctors available yet.',
                style: TextStyle(color: Colors.grey),
              ),
            ),
          )
        else
          ...doctors.map(
            (doctor) =>
                DoctorCard(doctor: doctor, onTap: () => onDoctorTap(doctor)),
          ),
      ],
    );
  }
}

// REUSABLE DOCTOR CARD
class DoctorCard extends StatelessWidget {
  final Doctor doctor;
  final VoidCallback onTap;

  const DoctorCard({super.key, required this.doctor, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 13),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(17),
        side: BorderSide(color: Colors.grey.shade100),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                radius: 29,
                backgroundColor: const Color(0xFFE5EFFF),
                child: Text(
                  doctor.initials,
                  style: const TextStyle(
                    color: primaryBlue,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      doctor.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      doctor.specialty,
                      style: const TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        const Icon(Icons.star, color: Colors.orange, size: 16),
                        Text(
                          ' ${doctor.rating}  •  ${doctor.experience}',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios, size: 15, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }
}

// DOCTOR DETAILS
class DoctorDetailsScreen extends StatelessWidget {
  final Doctor doctor;
  final Future<void> Function(Appointment) onBook;

  const DoctorDetailsScreen({
    super.key,
    required this.doctor,
    required this.onBook,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Doctor Details')),
      body: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            const SizedBox(height: 20),
            CircleAvatar(
              radius: 55,
              backgroundColor: const Color(0xFFE5EFFF),
              child: Text(
                doctor.initials,
                style: const TextStyle(
                  color: primaryBlue,
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 15),
            Text(
              doctor.name,
              style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              doctor.specialty,
              style: const TextStyle(color: primaryBlue, fontSize: 16),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                DetailStat(title: 'Rating', value: doctor.rating),
                DetailStat(title: 'Experience', value: doctor.experience),
                DetailStat(title: 'Fee', value: doctor.fee),
              ],
            ),
            const SizedBox(height: 25),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'About Doctor',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '${doctor.name} is an experienced ${doctor.specialty.toLowerCase()} specialist. Book an appointment to discuss your health concerns.',
              style: const TextStyle(color: Colors.grey, height: 1.6),
            ),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          BookingScreen(doctor: doctor, onBook: onBook),
                    ),
                  );
                },
                child: const Text('Book Appointment'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// DETAIL STAT
class DetailStat extends StatelessWidget {
  final String title;
  final String value;

  const DetailStat({super.key, required this.title, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            color: primaryBlue,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 5),
        Text(title, style: const TextStyle(color: Colors.grey, fontSize: 11)),
      ],
    );
  }
}

// APPOINTMENT BOOKING
class BookingScreen extends StatefulWidget {
  final Doctor doctor;
  final Function(Appointment) onBook;

  const BookingScreen({super.key, required this.doctor, required this.onBook});

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  DateTime selectedDate = DateTime.now().add(const Duration(days: 1));

  String selectedTime = '10:00 AM';

  final List<String> timeSlots = [
    '09:00 AM',
    '10:00 AM',
    '11:00 AM',
    '12:00 PM',
    '02:00 PM',
    '03:00 PM',
    '04:00 PM',
    '05:00 PM',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Book Appointment')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DoctorCard(doctor: widget.doctor, onTap: () {}),
            const SizedBox(height: 25),
            const Text(
              'Select Appointment Date',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: selectedDate,
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 90)),
                );

                if (date != null) {
                  setState(() => selectedDate = date);
                }
              },
              icon: const Icon(Icons.calendar_month),
              label: Text(
                '${selectedDate.day}/${selectedDate.month}/${selectedDate.year}',
              ),
            ),
            const SizedBox(height: 25),
            const Text(
              'Available Time Slots',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: timeSlots.map((time) {
                return ChoiceChip(
                  label: Text(time),
                  selected: selectedTime == time,
                  onSelected: (_) {
                    setState(() => selectedTime = time);
                  },
                  selectedColor: const Color(0xFFDCEAFF),
                  labelStyle: TextStyle(
                    color: selectedTime == time ? primaryBlue : darkText,
                  ),
                );
              }).toList(),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(15),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Consultation Fee'),
                  Text(
                    widget.doctor.fee,
                    style: const TextStyle(
                      color: primaryBlue,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 15),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: () async {
                  final navigator = Navigator.of(context);
                  final messenger = ScaffoldMessenger.of(context);

                  try {
                    await widget.onBook(
                      Appointment(
                        doctor: widget.doctor,
                        date: selectedDate,
                        time: selectedTime,
                      ),
                    );

                    if (!mounted) return;

                    navigator.popUntil((route) => route.isFirst);

                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text('Appointment booked successfully!'),
                      ),
                    );
                  } catch (e) {
                    if (!mounted) return;

                    messenger.showSnackBar(
                      SnackBar(content: Text('Booking failed: $e')),
                    );
                  }
                },
                child: const Text('Confirm Appointment'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// MY APPOINTMENTS
class AppointmentsTab extends StatelessWidget {
  final Stream<QuerySnapshot<Map<String, dynamic>>> appointmentsStream;

  const AppointmentsTab({super.key, required this.appointmentsStream});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'My Appointments',
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.bold,
              color: darkText,
            ),
          ),
          const SizedBox(height: 15),

          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: appointmentsStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      'Unable to load appointments: ${snapshot.error}',
                    ),
                  );
                }

                final documents = snapshot.data?.docs ?? [];

                if (documents.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.calendar_today_outlined,
                          size: 65,
                          color: Colors.grey,
                        ),
                        SizedBox(height: 15),
                        Text(
                          'No appointments yet',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          'Your booked appointments will appear here.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  itemCount: documents.length,
                  itemBuilder: (context, index) {
                    final data = documents[index].data();

                    final dateValue = data['appointmentDate'];
                    final date = dateValue is Timestamp
                        ? dateValue.toDate()
                        : DateTime.now();

                    final status = data['status'] ?? 'pending';

                    return Card(
                      color: Colors.white,
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(12),
                        leading: const CircleAvatar(
                          backgroundColor: Color(0xFFE5EFFF),
                          child: Icon(
                            Icons.medical_services,
                            color: primaryBlue,
                          ),
                        ),
                        title: Text(
                          data['doctorName'] ?? 'Doctor',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            '${data['doctorSpecialty'] ?? 'Specialist'}\n'
                            'Date: ${date.day}/${date.month}/${date.year}\n'
                            'Time: ${data['appointmentTime'] ?? ''}\n'
                            'Fee: PKR ${data['fee'] ?? 'Not available'}',
                          ),
                        ),
                        isThreeLine: true,
                        trailing: Text(
                          status.toString().toUpperCase(),
                          style: TextStyle(
                            color: status == 'accepted'
                                ? Colors.green
                                : status == 'rejected'
                                ? Colors.red
                                : Colors.orange,
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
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
    );
  }
}

// PROFILE
class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key});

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

    try {
      await FirebaseAuth.instance.signOut();
    } catch (e) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Unable to sign out: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return const Center(child: Text('No user is signed in.'));
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .snapshots(),
      builder: (context, snapshot) {
        final profile = snapshot.data?.data();

        final name =
            (profile?['name'] as String?) ?? user.displayName ?? 'User';

        final email = (profile?['email'] as String?) ?? user.email ?? '';

        final initials = name.trim().isEmpty
            ? 'U'
            : name
                  .trim()
                  .split(RegExp(r'\s+'))
                  .take(2)
                  .map((part) => part[0].toUpperCase())
                  .join();

        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
          children: [
            const Text(
              'My Profile',
              style: TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.bold,
                color: darkText,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Manage your account and preferences.',
              style: TextStyle(color: Colors.grey, fontSize: 14),
            ),
            const SizedBox(height: 25),
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF1769D2), Color(0xFF4899F5)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: primaryBlue.withValues(alpha: 0.18),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 34,
                    backgroundColor: Colors.white,
                    child: Text(
                      initials,
                      style: const TextStyle(
                        color: primaryBlue,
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
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            'Registered Account',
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
                ],
              ),
            ),
            const SizedBox(height: 30),
            const Text(
              'ACCOUNT',
              style: TextStyle(
                color: Colors.grey,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 12),
            const ProfileOption(
              icon: Icons.person_outline,
              title: 'Personal Information',
            ),
            const ProfileOption(
              icon: Icons.history,
              title: 'Appointment History',
            ),
            const SizedBox(height: 22),
            const Text(
              'PREFERENCES',
              style: TextStyle(
                color: Colors.grey,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 12),
            const ProfileOption(
              icon: Icons.notifications_outlined,
              title: 'Notifications',
            ),
            const ProfileOption(
              icon: Icons.help_outline,
              title: 'Help & Support',
            ),
            const ProfileOption(
              icon: Icons.settings_outlined,
              title: 'Settings',
            ),
            const SizedBox(height: 22),
            Card(
              color: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Colors.red.shade100),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 5,
                ),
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
            const SizedBox(height: 20),
            const Center(
              child: Text(
                'Doctor Appointment App • Version 1.0.0',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ),
          ],
        );
      },
    );
  }
}

// PROFILE OPTION
class ProfileOption extends StatelessWidget {
  final IconData icon;
  final String title;

  const ProfileOption({super.key, required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: Icon(icon, color: primaryBlue),
        title: Text(title),
        trailing: const Icon(Icons.arrow_forward_ios, size: 15),
        onTap: () {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$title will be added in a later step.')),
          );
        },
      ),
    );
  }
}

// ADMIN DASHBOARD
class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key});

  Future<void> updateDoctorStatus(
    BuildContext context,
    String doctorId,
    String status,
  ) async {
    try {
      await FirebaseFirestore.instance
          .collection('doctors')
          .doc(doctorId)
          .update({
            'verificationStatus': status,
            'reviewedAt': FieldValue.serverTimestamp(),
          });

      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            status == 'approved'
                ? 'Doctor approved successfully'
                : 'Doctor application rejected',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        title: const Text(
          'Admin Dashboard',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await FirebaseAuth.instance.signOut();
            },
          ),
        ],
      ),
      body: SafeArea(
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('doctors')
              .where('verificationStatus', isEqualTo: 'pending')
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(color: primaryBlue),
              );
            }

            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    'Unable to load applications:\n${snapshot.error}',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }

            final doctors = snapshot.data?.docs ?? [];

            return ListView(
              padding: const EdgeInsets.all(18),
              children: [
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF1769D2), Color(0xFF4899F5)],
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.admin_panel_settings,
                        color: Colors.white,
                        size: 42,
                      ),
                      const SizedBox(height: 15),
                      const Text(
                        'Welcome, Admin',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 7),
                      const Text(
                        'Manage doctor registrations and verification.',
                        style: TextStyle(color: Colors.white70),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        '${doctors.length} Pending Applications',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 25),
                const Text(
                  'Doctor Verification Requests',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: darkText,
                  ),
                ),
                const SizedBox(height: 15),
                if (doctors.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(30),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Column(
                      children: [
                        Icon(
                          Icons.verified_user_outlined,
                          size: 65,
                          color: primaryBlue,
                        ),
                        SizedBox(height: 15),
                        Text(
                          'No Pending Applications',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: darkText,
                          ),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'New doctor registrations will appear here.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ...doctors.map((doctorDoc) {
                  final doctor = doctorDoc.data();

                  final name = doctor['name'] ?? 'Name not provided';
                  final specialty = doctor['specialty'] ?? 'Not provided';
                  final qualification =
                      doctor['qualification'] ?? 'Not provided';
                  final pmdcNumber = doctor['pmdcNumber'] ?? 'Not provided';
                  final hospital = doctor['hospital'] ?? 'Not provided';
                  final city = doctor['city'] ?? 'Not provided';

                  return Card(
                    color: Colors.white,
                    elevation: 1,
                    margin: const EdgeInsets.only(bottom: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(17),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const CircleAvatar(
                                backgroundColor: Color(0xFFEAF2FF),
                                child: Icon(
                                  Icons.medical_services,
                                  color: primaryBlue,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  name.toString(),
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: darkText,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 25),
                          _info('Specialty', specialty),
                          _info('Qualification', qualification),
                          _info('PMDC Number', pmdcNumber),
                          _info('Hospital', hospital),
                          _info('City', city),
                          const SizedBox(height: 18),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () => updateDoctorStatus(
                                    context,
                                    doctorDoc.id,
                                    'approved',
                                  ),
                                  icon: const Icon(Icons.check_circle_outline),
                                  label: const Text('Approve'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.green,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => updateDoctorStatus(
                                    context,
                                    doctorDoc.id,
                                    'rejected',
                                  ),
                                  icon: const Icon(Icons.close),
                                  label: const Text('Reject'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.red,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _info(String label, dynamic value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 115,
            child: Text(
              '$label:',
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: darkText,
              ),
            ),
          ),
          Expanded(child: Text(value.toString())),
        ],
      ),
    );
  }
}
