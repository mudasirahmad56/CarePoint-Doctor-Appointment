import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'auth_screen.dart';
import 'firebase_options.dart';
import 'screens/admin/admin_dashboard.dart';
import 'screens/doctor/doctor_dashboard.dart';
import 'screens/patient/patient_main_screen.dart';
import 'services/firestore_service.dart';
import 'theme/app_theme.dart';
import 'widgets/carepoint_animations.dart';
import 'widgets/carepoint_widgets.dart';

export 'models/app_notification.dart';
export 'models/appointment.dart';
export 'models/doctor.dart';
export 'models/patient_profile.dart';
export 'models/prescription.dart';
export 'models/review.dart';
export 'screens/admin/admin_dashboard.dart';
export 'screens/doctor/doctor_dashboard.dart';
export 'screens/patient/patient_main_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await FirestoreService.configureOfflinePersistence();

  runApp(const DoctorAppointmentApp());
}

class DoctorAppointmentApp extends StatelessWidget {
  const DoctorAppointmentApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'CarePoint',
      theme: AppTheme.lightTheme(),
      themeMode: ThemeMode.light,
      home: const AuthGate(),
    );
  }
}

/// Routes signed-in users to Patient, Doctor, or Admin experiences.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return AuthGateScope(
      child: StreamBuilder<User?>(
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
                  message:
                      'Please check your internet connection and try again.',
                );
              }

              if (!userSnapshot.hasData || !userSnapshot.data!.exists) {
                return const AccountMessageScreen(
                  title: 'Account information missing',
                  message: 'Your account profile could not be found. Please contact support.',
                );
              }

              final userData = userSnapshot.data!.data() ?? {};
              final isActive = userData['isActive'] is bool
                  ? userData['isActive'] as bool
                  : true;

              if (!isActive) {
                return const AccountMessageScreen(
                  title: 'Account suspended',
                  message: 'Your account has been suspended by an administrator. Please contact support.',
                );
              }

              final role = userData['role'];

              if (role == 'admin') {
                return AdminDashboard(key: ValueKey('admin_${user.uid}'));
              }

              if (role == 'patient') {
                return MainScreen(key: ValueKey('patient_${user.uid}'));
              }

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
                    final status =
                        doctorData?['verificationStatus'] ?? 'pending';

                    if (status == 'approved') {
                      return DoctorDashboard(
                        key: ValueKey('doctor_${user.uid}'),
                      );
                    }

                    if (status == 'rejected') {
                      return const DoctorApprovalScreen(rejected: true);
                    }

                    return const DoctorApprovalScreen();
                  },
                );
              }

              return const AccountMessageScreen(
                title: 'Invalid account role',
                message: 'Your account role is missing or not recognised. Please contact support.',
              );
            },
          );
        },
      ),
    );
  }
}

class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const CarePointSplashScreen();
  }
}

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
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: StaggeredFadeSlide(
              index: 0,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: const BoxDecoration(
                          color: AppTheme.lightGreen,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.info_outline_rounded,
                          color: AppTheme.primaryGreen,
                          size: 42,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.darkText,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppTheme.mutedText,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 22),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () =>
                              AuthSignOutHelper.signOutAndReset(context),
                          icon: const Icon(Icons.logout_rounded),
                          label: const Text('Logout'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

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

    final accent = rejected ? AppTheme.errorRed : AppTheme.warningOrange;

    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: StaggeredFadeSlide(
                index: 0,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            rejected
                                ? Icons.cancel_outlined
                                : Icons.hourglass_top_rounded,
                            size: 62,
                            color: accent,
                          ),
                        ),
                        const SizedBox(height: 22),
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.darkText,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          message,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14.5,
                            height: 1.55,
                            color: AppTheme.mutedText,
                          ),
                        ),
                        const SizedBox(height: 28),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                AuthSignOutHelper.confirmAndSignOut(context),
                            icon: const Icon(Icons.logout_rounded),
                            label: const Text('Logout'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
