import 'package:cloud_firestore/cloud_firestore.dart';

/// User / Patient profile stored in `users/{uid}`.
class PatientProfile {
  final String uid;
  final String name;
  final String email;
  final String phone;
  final String gender;
  final String age;
  final String bloodGroup;
  final String address;
  final String emergencyContact;
  final String role;
  final bool isActive;
  final bool notificationsEnabled;
  final DateTime? createdAt;

  const PatientProfile({
    required this.uid,
    required this.name,
    required this.email,
    this.phone = '',
    this.gender = '',
    this.age = '',
    this.bloodGroup = '',
    this.address = '',
    this.emergencyContact = '',
    this.role = 'patient',
    this.isActive = true,
    this.notificationsEnabled = true,
    this.createdAt,
  });

  String get initials {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'U';
    return trimmed
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();
  }

  factory PatientProfile.fromFirestore(
    String uid,
    Map<String, dynamic> data, {
    String fallbackName = 'User',
    String fallbackEmail = '',
  }) {
    final createdRaw = data['createdAt'];
    return PatientProfile(
      uid: uid,
      name: _str(data['name'], fallback: fallbackName),
      email: _str(data['email'], fallback: fallbackEmail),
      phone: _str(data['phone']),
      gender: _str(data['gender']),
      age: _str(data['age']),
      bloodGroup: _str(data['bloodGroup']),
      address: _str(data['address']),
      emergencyContact: _str(data['emergencyContact']),
      role: _str(data['role'], fallback: 'patient'),
      isActive: data['isActive'] is bool ? data['isActive'] as bool : true,
      notificationsEnabled: data['notificationsEnabled'] is bool
          ? data['notificationsEnabled'] as bool
          : true,
      createdAt: createdRaw is Timestamp ? createdRaw.toDate() : null,
    );
  }

  static String _str(dynamic value, {String fallback = ''}) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }
}
