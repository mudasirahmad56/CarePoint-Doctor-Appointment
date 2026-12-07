import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'theme/app_theme.dart';
import 'services/doctor_personal_info_service.dart';
import 'utils/formatters.dart';
import 'widgets/carepoint_animations.dart';

class RoleSelectionScreen extends StatelessWidget {
  const RoleSelectionScreen({super.key});

  void openAuth(BuildContext context, String role) {
    Navigator.push(
      context,
      CarePointPageRoute(builder: (_) => AuthScreen(accountType: role)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Column(
                children: [
                  StaggeredFadeSlide(
                    index: 0,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 28,
                      ),
                      decoration: BoxDecoration(
                        gradient: AppTheme.deepHeroGradient,
                        borderRadius: BorderRadius.circular(28),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.primaryGreen.withValues(
                              alpha: 0.22,
                            ),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          const CarePointLogoAsset(size: 72, cornerRadius: 18),
                          const SizedBox(height: 16),
                          const Text(
                            'Welcome to CarePoint',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                              color: AppTheme.white,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Your healthcare, made simpler.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppTheme.white.withValues(alpha: 0.9),
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              'Verified Doctors • Digital Prescriptions • Offline Cache',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppTheme.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  StaggeredFadeSlide(
                    index: 1,
                    child: _RoleCard(
                      icon: Icons.person_rounded,
                      title: 'Continue as Patient',
                      description: 'Find doctors, explore clinics and book appointments.',
                      badge: 'Patients',
                      onTap: () => openAuth(context, 'patient'),
                    ),
                  ),
                  const SizedBox(height: 14),
                  StaggeredFadeSlide(
                    index: 2,
                    child: _RoleCard(
                      icon: Icons.medical_services_rounded,
                      title: 'Continue as Doctor',
                      description: 'Register your professional profile, clinic schedule and manage requests.',
                      badge: 'Practitioners',
                      onTap: () => openAuth(context, 'doctor'),
                    ),
                  ),
                  const SizedBox(height: 14),
                  StaggeredFadeSlide(
                    index: 3,
                    child: _RoleCard(
                      icon: Icons.admin_panel_settings_rounded,
                      title: 'Admin Login',
                      description: 'Access the administration dashboard and manage platform verification.',
                      badge: 'Console',
                      accentColor: AppTheme.mutedBlue,
                      onTap: () => openAuth(context, 'admin'),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'Trusted healthcare appointment management',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppTheme.mutedText, fontSize: 12),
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

class _RoleCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final String badge;
  final Color accentColor;
  final VoidCallback onTap;

  const _RoleCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.badge,
    this.accentColor = AppTheme.primaryGreen,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedScaleTap(
      onTap: onTap,
      child: Material(
        color: AppTheme.surfaceColor,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppTheme.borderColor),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.darkText.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  height: 58,
                  width: 58,
                  decoration: BoxDecoration(
                    color: accentColor == AppTheme.primaryGreen
                        ? AppTheme.lightGreen
                        : accentColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Icon(icon, color: accentColor, size: 29),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: accentColor == AppTheme.primaryGreen
                              ? AppTheme.lightGreen
                              : accentColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          badge,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: accentColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.darkText,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        description,
                        style: const TextStyle(
                          color: AppTheme.mutedText,
                          height: 1.4,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 16,
                  color: accentColor,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AuthScreen extends StatefulWidget {
  final String accountType;

  const AuthScreen({super.key, required this.accountType});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  final _specialtyController = TextEditingController();
  final _qualificationController = TextEditingController();
  final _pmdcController = TextEditingController();
  final _hospitalController = TextEditingController();
  final _cityController = TextEditingController();
  final _clinicPhoneController = TextEditingController();
  final _emergencyContactController = TextEditingController();
  final _experienceController = TextEditingController();
  final _feeController = TextEditingController();

  bool isLogin = true;
  bool isLoading = false;
  bool obscurePassword = true;

  bool get isDoctor => widget.accountType == 'doctor';
  bool get isAdmin => widget.accountType == 'admin';

  @override
  void initState() {
    super.initState();
    if (isAdmin) {
      isLogin = true;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _specialtyController.dispose();
    _qualificationController.dispose();
    _pmdcController.dispose();
    _hospitalController.dispose();
    _cityController.dispose();
    _clinicPhoneController.dispose();
    _emergencyContactController.dispose();
    _experienceController.dispose();
    _feeController.dispose();
    super.dispose();
  }

  String? requiredValidator(String? value, String field) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter $field';
    }
    return null;
  }

  Widget buildField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? hint,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 15),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: Icon(icon),
        ),
        validator: validator,
      ),
    );
  }

  Future<void> submit() async {
    if (isAdmin && !isLogin) {
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    setState(() => isLoading = true);

    try {
      final auth = FirebaseAuth.instance;
      final firestore = FirebaseFirestore.instance;

      if (isLogin) {
        final credential = await auth.signInWithEmailAndPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );

        final user = credential.user!;
        final userRef = firestore.collection('users').doc(user.uid);
        var userSnapshot = await userRef.get();

        if (!userSnapshot.exists) {
          final doctorSnapshot = await firestore
              .collection('doctors')
              .doc(user.uid)
              .get();
          final recoveredRole = doctorSnapshot.exists
              ? 'doctor'
              : widget.accountType;

          if (recoveredRole == 'admin' ||
              (recoveredRole == 'doctor' && !doctorSnapshot.exists)) {
            await auth.signOut();
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Account profile is incomplete. No new account was created; '
                  'please contact support to restore the missing registration details.',
                ),
              ),
            );
            return;
          }

          final doctorData = doctorSnapshot.data() ?? const <String, dynamic>{};
          final doctorName = doctorData['name'] is String
              ? (doctorData['name'] as String).trim()
              : '';
          final emailName = user.email?.split('@').first.trim() ?? '';
          final displayName = user.displayName?.trim() ?? '';
          final recoveredName = doctorName.isNotEmpty
              ? doctorName
              : displayName.isNotEmpty
              ? displayName
              : emailName.isNotEmpty
              ? emailName
              : 'Patient';

          await firestore.runTransaction((transaction) async {
            final current = await transaction.get(userRef);
            if (!current.exists) {
              transaction.set(userRef, {
                'name': recoveredName,
                'email': user.email ?? '',
                if (recoveredRole != 'doctor' &&
                    doctorData['mobilePhone'] is String)
                  'phone': doctorData['mobilePhone'],
                'role': recoveredRole,
                'isActive': true,
                'notificationsEnabled': true,
                'createdAt': FieldValue.serverTimestamp(),
              });
            }
          });
          userSnapshot = await userRef.get();
        }

        if (!userSnapshot.exists || userSnapshot.data()?['role'] == null) {
          await auth.signOut();
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Account role not found. Please contact the administrator.',
              ),
            ),
          );
          return;
        }

        final userData = userSnapshot.data()!;
        final savedRole = userData['role'];
        final isActive = userData['isActive'] is bool
            ? userData['isActive'] as bool
            : true;

        if (!isActive) {
          await auth.signOut();
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'This account has been deactivated by an administrator.',
              ),
            ),
          );
          return;
        }

        if (savedRole != 'patient' &&
            savedRole != 'doctor' &&
            savedRole != 'admin') {
          await auth.signOut();
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Invalid account role.')),
          );
          return;
        }

        if (savedRole != widget.accountType) {
          await auth.signOut();
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'This account is registered as '
                '${savedRole.toString().toUpperCase()}. '
                'Please select the correct login option.',
              ),
            ),
          );
          return;
        }
      } else {
        if (isAdmin) {
          throw Exception('Admin registration is not allowed.');
        }

        final credential = await auth.createUserWithEmailAndPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );

        final user = credential.user!;
        final name = _nameController.text.trim();
        final mobilePhone = PhoneHelper.normalize(_phoneController.text);
        final clinicPhone = PhoneHelper.normalize(_clinicPhoneController.text);
        final emergencyContact = PhoneHelper.normalize(
          _emergencyContactController.text,
        );

        await user.updateDisplayName(name);

        await firestore.collection('users').doc(user.uid).set({
          'name': name,
          'email': user.email,
          if (!isDoctor) 'phone': mobilePhone,
          'role': widget.accountType,
          'isActive': true,
          'notificationsEnabled': true,
          'createdAt': FieldValue.serverTimestamp(),
        });

        if (isDoctor) {
          final normalizedFee = FeeHelper.normalizeForStorage(
            _feeController.text,
          );
          await firestore.collection('doctors').doc(user.uid).set({
            'name': name,
            'email': user.email,
            'clinicPhone': clinicPhone,
            'specialty': _specialtyController.text.trim(),
            'qualification': _qualificationController.text.trim(),
            'pmdcNumber': _pmdcController.text.trim(),
            'hospital': _hospitalController.text.trim(),
            'city': _cityController.text.trim(),
            'experience': _experienceController.text.trim().isEmpty
                ? 'Not specified'
                : _experienceController.text.trim(),
            'fee': normalizedFee,
            'availableDays': ScheduleHelper.defaultAvailableDays,
            'availableTimeSlots': ScheduleHelper.defaultAvailableSlots,
            'blockedDates': const <String>[],
            'startTime': '09:00 AM',
            'endTime': '06:00 PM',
            'breakStart': '01:00 PM',
            'breakEnd': '02:00 PM',
            'slotDurationMinutes': 60,
            'verificationStatus': 'pending',
            'createdAt': FieldValue.serverTimestamp(),
          });
          await DoctorPersonalInfoService().save(
            uid: user.uid,
            mobilePhone: mobilePhone,
            emergencyContact: emergencyContact,
          );
        }
      }

      if (mounted) {
        Navigator.pop(context);
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;

      String message = e.message ?? 'Authentication failed.';

      if (e.code == 'email-already-in-use') {
        message = 'This email is already registered.';
      } else if (e.code == 'invalid-credential' || e.code == 'wrong-password') {
        message = 'Incorrect email or password.';
      } else if (e.code == 'weak-password') {
        message = 'Password must be at least 6 characters.';
      } else if (e.code == 'invalid-email') {
        message = 'Please enter a valid email address.';
      } else if (e.code == 'user-not-found') {
        message = 'No account was found with this email.';
      } else if (e.code == 'network-request-failed') {
        message = 'Network error. Please check your internet.';
      }

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final roleName = isAdmin
        ? 'Admin'
        : isDoctor
        ? 'Doctor'
        : 'Patient';

    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: isLoading ? null : () => Navigator.pop(context),
        ),
        title: Text('$roleName Portal'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 490),
              child: StaggeredFadeSlide(
                index: 0,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: const CarePointLogoAsset(
                              size: 76,
                              cornerRadius: 19,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            isAdmin
                                ? 'Admin Login'
                                : isLogin
                                ? 'Welcome Back!'
                                : '$roleName Registration',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 25,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.darkText,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            isAdmin
                                ? 'Sign in with your authorized admin account'
                                : isLogin
                                ? 'Login to your $roleName account'
                                : isDoctor
                                ? 'Submit your professional details for verification'
                                : 'Create your patient account',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppTheme.mutedText,
                              fontSize: 13.5,
                            ),
                          ),
                          if (!isAdmin) ...[
                            const SizedBox(height: 18),
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: AppTheme.offWhite,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: AppTheme.borderColor),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: isLoading || isLogin
                                          ? null
                                          : () => setState(() {
                                              isLogin = true;
                                              _formKey.currentState?.reset();
                                            }),
                                      child: AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 180,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isLogin
                                              ? AppTheme.primaryGreen
                                              : Colors.transparent,
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: Text(
                                          'Login',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            color: isLogin
                                                ? AppTheme.white
                                                : AppTheme.mutedText,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: isLoading || !isLogin
                                          ? null
                                          : () => setState(() {
                                              isLogin = false;
                                              _formKey.currentState?.reset();
                                            }),
                                      child: AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 180,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: !isLogin
                                              ? AppTheme.primaryGreen
                                              : Colors.transparent,
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: Text(
                                          'Register',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            color: !isLogin
                                                ? AppTheme.white
                                                : AppTheme.mutedText,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 22),
                          if (!isLogin) ...[
                            buildField(
                              controller: _nameController,
                              label: 'Full Name',
                              icon: Icons.person_outline,
                              validator: (v) =>
                                  requiredValidator(v, 'your name'),
                            ),
                            buildField(
                              controller: _phoneController,
                              label: 'Mobile Number',
                              hint: 'e.g. +92 300 1234567',
                              icon: Icons.phone_android_outlined,
                              keyboardType: TextInputType.phone,
                              validator: (v) => PhoneHelper.validateRequired(
                                v,
                                label: 'your mobile number',
                              ),
                            ),
                            if (isDoctor) ...[
                              buildField(
                                controller: _specialtyController,
                                label: 'Medical Specialty',
                                hint: 'e.g. Cardiologist',
                                icon: Icons.medical_services_outlined,
                                validator: (v) =>
                                    requiredValidator(v, 'your specialty'),
                              ),
                              buildField(
                                controller: _qualificationController,
                                label: 'Professional Qualification',
                                hint: 'e.g. MBBS, FCPS',
                                icon: Icons.school_outlined,
                                validator: (v) =>
                                    requiredValidator(v, 'your qualification'),
                              ),
                              buildField(
                                controller: _pmdcController,
                                label: 'PMDC Registration Number',
                                icon: Icons.badge_outlined,
                                validator: (v) =>
                                    requiredValidator(v, 'your PMDC number'),
                              ),
                              buildField(
                                controller: _hospitalController,
                                label: 'Hospital / Clinic',
                                icon: Icons.local_hospital_outlined,
                                validator: (v) =>
                                    requiredValidator(v, 'your hospital'),
                              ),
                              buildField(
                                controller: _cityController,
                                label: 'City',
                                icon: Icons.location_city_outlined,
                                validator: (v) =>
                                    requiredValidator(v, 'your city'),
                              ),
                              buildField(
                                controller: _clinicPhoneController,
                                label: 'Clinic Contact Number',
                                hint: 'e.g. +92 300 1234567',
                                icon: Icons.phone_outlined,
                                keyboardType: TextInputType.phone,
                                validator: (v) => PhoneHelper.validateRequired(
                                  v,
                                  label: 'clinic contact number',
                                ),
                              ),
                              buildField(
                                controller: _emergencyContactController,
                                label: 'Emergency Contact Number (Optional)',
                                hint: 'e.g. +92 300 7654321',
                                icon: Icons.contact_phone_outlined,
                                keyboardType: TextInputType.phone,
                                validator: PhoneHelper.validateOptional,
                              ),
                              buildField(
                                controller: _experienceController,
                                label: 'Experience (Optional)',
                                hint: 'e.g. 8 years',
                                icon: Icons.work_history_outlined,
                              ),
                              buildField(
                                controller: _feeController,
                                label: 'Consultation Fee in PKR (Optional)',
                                hint: 'Leave blank to display "Contact Clinic"',
                                icon: Icons.payments_outlined,
                                keyboardType: TextInputType.number,
                                validator: (v) {
                                  if (v == null || v.trim().isEmpty) {
                                    return null;
                                  }
                                  final parsed = FeeHelper.parseNumericFee(v);
                                  if (parsed == null) {
                                    return 'Enter a valid positive amount or leave blank';
                                  }
                                  return null;
                                },
                              ),
                              Container(
                                margin: const EdgeInsets.only(bottom: 16),
                                padding: const EdgeInsets.all(13),
                                decoration: BoxDecoration(
                                  color: AppTheme.warningOrange.withValues(
                                    alpha: 0.10,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.info_outline,
                                      color: AppTheme.warningOrange,
                                    ),
                                    SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        'Doctor accounts require administrator verification before accessing the doctor dashboard.',
                                        style: TextStyle(
                                          fontSize: 12,
                                          height: 1.4,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                          buildField(
                            controller: _emailController,
                            label: 'Email Address',
                            icon: Icons.email_outlined,
                            keyboardType: TextInputType.emailAddress,
                            validator: (value) {
                              if (value == null ||
                                  !RegExp(r'^[^@]+@[^@]+\.[^@]+$')
                                      .hasMatch(value.trim())) {
                                return 'Enter a valid email address';
                              }
                              return null;
                            },
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 22),
                            child: TextFormField(
                              controller: _passwordController,
                              obscureText: obscurePassword,
                              decoration: InputDecoration(
                                labelText: 'Password',
                                prefixIcon: const Icon(Icons.lock_outline),
                                suffixIcon: IconButton(
                                  onPressed: () {
                                    setState(() {
                                      obscurePassword = !obscurePassword;
                                    });
                                  },
                                  icon: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 180),
                                    child: Icon(
                                      obscurePassword
                                          ? Icons.visibility_off
                                          : Icons.visibility,
                                      key: ValueKey(obscurePassword),
                                    ),
                                  ),
                                ),
                              ),
                              validator: (value) {
                                if (value == null || value.length < 6) {
                                  return 'Password must be at least 6 characters';
                                }
                                return null;
                              },
                            ),
                          ),
                          SizedBox(
                            height: 53,
                            child: FilledButton(
                              onPressed: isLoading ? null : submit,
                              child: isLoading
                                  ? const SizedBox(
                                      height: 23,
                                      width: 23,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(
                                      isAdmin
                                          ? 'Login as Admin'
                                          : isLogin
                                          ? 'Login as $roleName'
                                          : 'Create Account',
                                    ),
                            ),
                          ),
                          if (!isAdmin) ...[
                            const SizedBox(height: 15),
                            TextButton(
                              onPressed: isLoading
                                  ? null
                                  : () {
                                      setState(() {
                                        isLogin = !isLogin;
                                        _formKey.currentState?.reset();
                                      });
                                    },
                              child: Text(
                                isLogin
                                    ? "Don't have an account? Register"
                                    : 'Already have an account? Login',
                              ),
                            ),
                          ],
                        ],
                      ),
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
