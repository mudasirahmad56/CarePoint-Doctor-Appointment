import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../utils/formatters.dart';

/// Unified Doctor model backed by `doctors/{uid}` documents in Firestore.
class Doctor {
  final String id;
  final String name;
  final String email;
  final String specialty;
  final String experience;
  final String rating;
  final String rawFee;
  final String clinicPhone;
  final String initials;
  final IconData icon;
  final String qualification;
  final String pmdcNumber;
  final String hospital;
  final String city;
  final String clinicAddress;
  final String bio;
  final String verificationStatus;
  final List<String> availableDays;
  final List<String> availableTimeSlots;
  final List<String> blockedDates;
  final int ratingCount;
  final double averageRating;
  final DateTime? createdAt;

  const Doctor({
    this.id = '',
    required this.name,
    this.email = '',
    required this.specialty,
    this.experience = 'Not specified',
    this.rating = 'New',
    this.rawFee = '',
    this.clinicPhone = '',
    required this.initials,
    required this.icon,
    this.qualification = '',
    this.pmdcNumber = '',
    this.hospital = '',
    this.city = '',
    this.clinicAddress = '',
    this.bio = '',
    this.verificationStatus = 'pending',
    this.availableDays = ScheduleHelper.defaultAvailableDays,
    this.availableTimeSlots = ScheduleHelper.defaultAvailableSlots,
    this.blockedDates = const [],
    this.ratingCount = 0,
    this.averageRating = 0,
    this.createdAt,
  });

  bool get hasFee => FeeHelper.hasValidFee(rawFee);

  String get formattedFee => FeeHelper.formatFee(rawFee);

  /// Kept as [fee] getter for compatibility with widgets referencing `doctor.fee`.
  String get fee => formattedFee;

  bool get hasClinicPhone => PhoneHelper.isValid(clinicPhone);

  bool isDateBlocked(DateTime date) {
    final key = ScheduleHelper.toDateKey(date);
    return blockedDates.contains(key);
  }

  bool isAvailableOnDay(DateTime date) {
    final day = ScheduleHelper.weekdayShort(date);
    return availableDays.contains(day) && !isDateBlocked(date);
  }

  factory Doctor.fromFirestore(String id, Map<String, dynamic> data) {
    final name = _cleanString(data['name'], fallback: 'Doctor');
    final specialty = _cleanString(
      data['specialty'],
      fallback: 'General Physician',
    );

    final daysRaw = data['availableDays'];
    final parsedDays = daysRaw is List
        ? daysRaw.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : <String>[];

    final slotsRaw = data['availableTimeSlots'];
    final parsedSlots = slotsRaw is List
        ? slotsRaw.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : <String>[];

    final blockedRaw = data['blockedDates'];
    final parsedBlocked = blockedRaw is List
        ? blockedRaw
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : <String>[];

    final ratingCountRaw = data['ratingCount'];
    final ratingCount = ratingCountRaw is num ? ratingCountRaw.toInt() : 0;
    final avgRaw = data['averageRating'];
    final averageRating = avgRaw is num ? avgRaw.toDouble() : 0.0;

    final createdRaw = data['createdAt'];

    return Doctor(
      id: id,
      name: name,
      email: _cleanString(data['email']),
      specialty: specialty,
      experience: _cleanString(data['experience'], fallback: 'Not specified'),
      rating: _cleanString(data['rating'], fallback: 'New'),
      rawFee: data['fee']?.toString() ?? '',
      clinicPhone: _cleanString(data['clinicPhone']),
      initials: _buildInitials(name),
      icon: iconForSpecialty(specialty),
      qualification: _cleanString(data['qualification']),
      pmdcNumber: _cleanString(data['pmdcNumber']),
      hospital: _cleanString(data['hospital']),
      city: _cleanString(data['city']),
      clinicAddress: _cleanString(data['clinicAddress']),
      bio: _cleanString(data['bio']),
      verificationStatus: _cleanString(
        data['verificationStatus'],
        fallback: 'pending',
      ),
      availableDays: parsedDays.isNotEmpty
          ? parsedDays
          : ScheduleHelper.defaultAvailableDays,
      availableTimeSlots: parsedSlots.isNotEmpty
          ? parsedSlots
          : ScheduleHelper.defaultAvailableSlots,
      blockedDates: parsedBlocked,
      ratingCount: ratingCount,
      averageRating: averageRating,
      createdAt: createdRaw is Timestamp ? createdRaw.toDate() : null,
    );
  }

  static String _cleanString(dynamic value, {String fallback = ''}) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }

  static String _buildInitials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();
    return parts.isEmpty ? 'DR' : parts;
  }

  static IconData iconForSpecialty(String specialty) {
    final value = specialty.toLowerCase();
    if (value.contains('cardio') || value.contains('heart')) {
      return Icons.favorite;
    }
    if (value.contains('neuro') || value.contains('brain')) {
      return Icons.psychology;
    }
    if (value.contains('derma') || value.contains('skin')) {
      return Icons.face;
    }
    if (value.contains('dent')) return Icons.health_and_safety;
    if (value.contains('pediat') || value.contains('child')) {
      return Icons.child_care;
    }
    if (value.contains('ortho')) return Icons.accessibility_new;
    return Icons.medical_services;
  }
}
