import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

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
  final String profileImageUrl;
  final String role;
  final bool isActive;
  final bool notificationsEnabled;
  final bool existsInFirestore;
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
    this.profileImageUrl = '',
    this.role = 'patient',
    this.isActive = true,
    this.notificationsEnabled = true,
    this.existsInFirestore = true,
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
    bool existsInFirestore = true,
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
      profileImageUrl: _str(data['profileImageUrl']),
      role: _str(data['role'], fallback: 'patient'),
      isActive: data['isActive'] is bool ? data['isActive'] as bool : true,
      notificationsEnabled: data['notificationsEnabled'] is bool
          ? data['notificationsEnabled'] as bool
          : true,
      existsInFirestore: existsInFirestore,
      createdAt: createdRaw is Timestamp ? createdRaw.toDate() : null,
    );
  }

  /// Creates a minimal [PatientProfile] from a Firebase Auth [User] when
  /// the Firestore document is unavailable (e.g. permission error or missing).
  static PatientProfile fromAuthUser(User user) {
    final displayName = user.displayName?.trim() ?? '';
    return PatientProfile(
      uid: user.uid,
      name: displayName.isNotEmpty ? displayName : 'Patient',
      email: user.email ?? '',
      phone: user.phoneNumber?.trim() ?? '',
      profileImageUrl: user.photoURL?.trim() ?? '',
      role: 'patient',
      existsInFirestore: false,
    );
  }

  static String _str(dynamic value, {String fallback = ''}) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }
}
