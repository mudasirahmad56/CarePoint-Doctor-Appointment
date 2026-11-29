import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

const Color authBlue = Color(0xFF2376E8);

class RoleSelectionScreen extends StatelessWidget {
  const RoleSelectionScreen({super.key});

  void openAuth(BuildContext context, String role) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AuthScreen(accountType: role)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F8FD),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Icon(
                  Icons.health_and_safety_rounded,
                  size: 85,
                  color: authBlue,
                ),
                const SizedBox(height: 18),
                const Text(
                  'Welcome to CarePoint',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF172B4D),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Your healthcare, made simpler.',
                  style: TextStyle(color: Colors.grey, fontSize: 15),
                ),
                const SizedBox(height: 45),

                _RoleCard(
                  icon: Icons.person_rounded,
                  title: 'Continue as Patient',
                  description: 'Find doctors, explore hospitals and request appointments.',
                  onTap: () => openAuth(context, 'patient'),
                ),

                const SizedBox(height: 18),

                _RoleCard(
                  icon: Icons.medical_services_rounded,
                  title: 'Continue as Doctor',
                  description: 'Register your professional profile and manage appointment requests.',
                  onTap: () => openAuth(context, 'doctor'),
                ),

                const SizedBox(height: 18),

                _RoleCard(
                  icon: Icons.admin_panel_settings_rounded,
                  title: 'Admin Login',
                  description: 'Access the administration dashboard and manage doctor verification.',
                  onTap: () => openAuth(context, 'admin'),
                ),

                const SizedBox(height: 30),

                const Text(
                  'Trusted healthcare appointment management',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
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
  final VoidCallback onTap;

  const _RoleCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE5ECF5)),
          ),
          child: Row(
            children: [
              Container(
                height: 58,
                width: 58,
                decoration: BoxDecoration(
                  color: authBlue.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: authBlue, size: 30),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF172B4D),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      description,
                      style: const TextStyle(
                        color: Colors.grey,
                        height: 1.4,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios, size: 16, color: authBlue),
            ],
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
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  final _specialtyController = TextEditingController();
  final _qualificationController = TextEditingController();
  final _pmdcController = TextEditingController();
  final _hospitalController = TextEditingController();
  final _cityController = TextEditingController();
  final _feeController = TextEditingController();

  bool isLogin = true;
  bool isLoading = false;
  bool obscurePassword = true;

  bool get isDoctor => widget.accountType == 'doctor';

  bool get isAdmin => widget.accountType == 'admin';

  @override
  void initState() {
    super.initState();

    // Admin accounts are login-only.
    if (isAdmin) {
      isLogin = true;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _specialtyController.dispose();
    _qualificationController.dispose();
    _pmdcController.dispose();
    _hospitalController.dispose();
    _cityController.dispose();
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
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 15),
      child: TextFormField(
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
          filled: true,
          fillColor: Colors.white,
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

        final userSnapshot = await firestore
            .collection('users')
            .doc(user.uid)
            .get();

        // Do not automatically assign a role to an account.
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

        final savedRole = userSnapshot.data()!['role'];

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

        // The selected login type must match the Firestore role.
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
        // Only Patient and Doctor registration is allowed.
        if (isAdmin) {
          throw Exception('Admin registration is not allowed.');
        }

        final credential = await auth.createUserWithEmailAndPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );

        final user = credential.user!;
        final name = _nameController.text.trim();

        await user.updateDisplayName(name);

        // Save main account information.
        await firestore.collection('users').doc(user.uid).set({
          'name': name,
          'email': user.email,
          'role': widget.accountType,
          'createdAt': FieldValue.serverTimestamp(),
        });

        // Save additional doctor information.
        if (isDoctor) {
          await firestore.collection('doctors').doc(user.uid).set({
            'name': name,
            'email': user.email,
            'specialty': _specialtyController.text.trim(),
            'qualification': _qualificationController.text.trim(),
            'pmdcNumber': _pmdcController.text.trim(),
            'hospital': _hospitalController.text.trim(),
            'fee': _feeController.text.trim(),
            'city': _cityController.text.trim(),
            'verificationStatus': 'pending',
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      }

      // Return to AuthGate after successful authentication.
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
      backgroundColor: const Color(0xFFF5F8FD),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF5F8FD),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: isLoading ? null : () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 5, 24, 25),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    isAdmin
                        ? Icons.admin_panel_settings_rounded
                        : Icons.health_and_safety_rounded,
                    color: authBlue,
                    size: 70,
                  ),
                  const SizedBox(height: 18),

                  Text(
                    isAdmin
                        ? 'Admin Login'
                        : isLogin
                        ? 'Welcome Back!'
                        : '$roleName Registration',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 27,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF172B4D),
                    ),
                  ),

                  const SizedBox(height: 8),

                  Text(
                    isAdmin
                        ? 'Sign in to manage CarePoint'
                        : isLogin
                        ? 'Login to your $roleName account'
                        : isDoctor
                        ? 'Submit your professional details for verification'
                        : 'Create your patient account',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.grey),
                  ),

                  const SizedBox(height: 30),

                  if (!isLogin) ...[
                    buildField(
                      controller: _nameController,
                      label: 'Full Name',
                      icon: Icons.person_outline,
                      validator: (v) => requiredValidator(v, 'your name'),
                    ),

                    if (isDoctor) ...[
                      buildField(
                        controller: _specialtyController,
                        label: 'Medical Specialty',
                        icon: Icons.medical_services_outlined,
                        validator: (v) =>
                            requiredValidator(v, 'your specialty'),
                      ),
                      buildField(
                        controller: _qualificationController,
                        label: 'Professional Qualification',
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
                        validator: (v) => requiredValidator(v, 'your hospital'),
                      ),
                      buildField(
                        controller: _cityController,
                        label: 'City',
                        icon: Icons.location_city_outlined,
                        validator: (v) => requiredValidator(v, 'your city'),
                      ),
                      // Consultation Fee field
                      buildField(
                        controller: _feeController,
                        label: 'Consultation Fee (PKR)',
                        icon: Icons.payments_outlined,
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return 'Please enter consultation fee';
                          }

                          if (double.tryParse(v.trim()) == null ||
                              double.parse(v.trim()) <= 0) {
                            return 'Enter a valid fee';
                          }

                          return null;
                        },
                      ),

                      Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: Colors.orange.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline, color: Colors.orange),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Doctor accounts require administrator verification before accessing the doctor dashboard.',
                                style: TextStyle(fontSize: 12, height: 1.4),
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
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        suffixIcon: IconButton(
                          onPressed: () {
                            setState(() {
                              obscurePassword = !obscurePassword;
                            });
                          },
                          icon: Icon(
                            obscurePassword
                                ? Icons.visibility_off
                                : Icons.visibility,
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
                      style: FilledButton.styleFrom(
                        backgroundColor: authBlue,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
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
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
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
    );
  }
}
