import 'package:flutter/material.dart';

import '../../models/patient_profile.dart';
import '../../services/firestore_service.dart';
import '../../services/profile_image_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/profile_photo_picker.dart';

class PatientProfileEditScreen extends StatefulWidget {
  final PatientProfile profile;
  final FirestoreService firestoreService;
  final ProfileImageService? imageService;

  const PatientProfileEditScreen({
    super.key,
    required this.profile,
    required this.firestoreService,
    this.imageService,
  });

  @override
  State<PatientProfileEditScreen> createState() =>
      _PatientProfileEditScreenState();
}

class _PatientProfileEditScreenState extends State<PatientProfileEditScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _ageController;
  late final TextEditingController _bloodGroupController;
  late final TextEditingController _addressController;
  late final TextEditingController _emergencyContactController;
  late String _profileImageUrl;
  late String _gender;
  bool _saving = false;

  static const _genderOptions = ['', 'Male', 'Female', 'Other'];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.profile.name);
    _phoneController = TextEditingController(text: widget.profile.phone);
    _ageController = TextEditingController(text: widget.profile.age);
    _bloodGroupController = TextEditingController(
      text: widget.profile.bloodGroup,
    );
    _addressController = TextEditingController(text: widget.profile.address);
    _emergencyContactController = TextEditingController(
      text: widget.profile.emergencyContact,
    );
    _profileImageUrl = widget.profile.profileImageUrl;
    _gender = _genderOptions.contains(widget.profile.gender)
        ? widget.profile.gender
        : '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _ageController.dispose();
    _bloodGroupController.dispose();
    _addressController.dispose();
    _emergencyContactController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    try {
      await widget.firestoreService.updatePatientProfile(
        uid: widget.profile.uid,
        name: _nameController.text,
        phone: _phoneController.text,
        gender: _gender,
        age: _ageController.text,
        bloodGroup: _bloodGroupController.text,
        address: _addressController.text,
        emergencyContact: _emergencyContactController.text,
      );

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated successfully.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not update profile: $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Personal Information')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Center(
                    child: Column(
                      children: [
                        ProfilePhotoAvatar(
                          uid: widget.profile.uid,
                          initials: widget.profile.initials,
                          imageUrl: _profileImageUrl,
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
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'Please enter your full name'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    initialValue: widget.profile.email,
                    enabled: false,
                    decoration: const InputDecoration(
                      labelText: 'Email Address',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Phone Number',
                      hintText: 'e.g. +92 300 1234567',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                    validator: (v) => PhoneHelper.validateRequired(
                      v,
                      label: 'your phone number',
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _ageController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Age',
                            prefixIcon: Icon(Icons.cake_outlined),
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) return null;
                            final age = int.tryParse(v.trim());
                            if (age == null || age < 1 || age > 120) {
                              return 'Valid age (1–120)';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _gender,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Gender',
                            prefixIcon: Icon(Icons.wc_outlined),
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: '',
                              child: Text('Not specified'),
                            ),
                            DropdownMenuItem(
                              value: 'Male',
                              child: Text('Male'),
                            ),
                            DropdownMenuItem(
                              value: 'Female',
                              child: Text('Female'),
                            ),
                            DropdownMenuItem(
                              value: 'Other',
                              child: Text('Other'),
                            ),
                          ],
                          onChanged: (value) {
                            setState(() => _gender = value ?? '');
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _bloodGroupController,
                    decoration: const InputDecoration(
                      labelText: 'Blood Group (Optional)',
                      hintText: 'e.g. O+, A-, B+',
                      prefixIcon: Icon(Icons.bloodtype_outlined),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _addressController,
                    decoration: const InputDecoration(
                      labelText: 'Address (Optional)',
                      prefixIcon: Icon(Icons.home_outlined),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _emergencyContactController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Emergency Contact Phone (Optional)',
                      prefixIcon: Icon(Icons.contact_phone_outlined),
                    ),
                    validator: PhoneHelper.validateOptional,
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.primaryBlue,
                      ),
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
