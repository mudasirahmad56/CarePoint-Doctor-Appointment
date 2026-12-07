import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DoctorPersonalInfo {
  final String mobilePhone;
  final String emergencyContact;

  const DoctorPersonalInfo({this.mobilePhone = '', this.emergencyContact = ''});

  factory DoctorPersonalInfo.fromMap(Map<String, dynamic> map) {
    return DoctorPersonalInfo(
      mobilePhone: map['mobilePhone']?.toString() ?? '',
      emergencyContact: map['emergencyContact']?.toString() ?? '',
    );
  }

  Map<String, String> toMap() => {
    'mobilePhone': mobilePhone,
    'emergencyContact': emergencyContact,
  };
}

/// Stores doctor-only contact details on this device, partitioned by Firebase UID.
class DoctorPersonalInfoService {
  DoctorPersonalInfoService({FirebaseAuth? auth, this._preferencesLoader})
    : _authOverride = auth;

  static final ValueNotifier<int> revisionNotifier = ValueNotifier<int>(0);
  static const _keyPrefix = 'carepoint.doctorPersonalInfo.v1.';

  final FirebaseAuth? _authOverride;
  final Future<SharedPreferences> Function()? _preferencesLoader;

  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;

  Future<SharedPreferences> get _preferences async =>
      await (_preferencesLoader?.call() ?? SharedPreferences.getInstance());

  void _ensureOwner(String uid) {
    User? user;
    try {
      user = _auth.currentUser;
    } catch (_) {
      user = null;
    }
    if (user != null && user.uid != uid) {
      throw Exception('You can only access your own doctor contact details.');
    }
  }

  Future<DoctorPersonalInfo> load({
    required String uid,
    String fallbackMobilePhone = '',
    String fallbackEmergencyContact = '',
  }) async {
    final trimmedUid = uid.trim();
    if (trimmedUid.isEmpty) throw Exception('Doctor account is unavailable.');
    _ensureOwner(trimmedUid);

    final preferences = await _preferences;
    final key = '$_keyPrefix$trimmedUid';
    final stored = preferences.getString(key);
    if (stored == null) {
      final legacyInfo = DoctorPersonalInfo(
        mobilePhone: fallbackMobilePhone,
        emergencyContact: fallbackEmergencyContact,
      );
      final migrated = await preferences.setString(
        key,
        jsonEncode(legacyInfo.toMap()),
      );
      if (!migrated) {
        throw Exception('Could not save your contact details on this device.');
      }
      revisionNotifier.value++;
      return legacyInfo;
    }

    final decoded = jsonDecode(stored);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Saved doctor contact details are invalid.');
    }
    return DoctorPersonalInfo.fromMap(decoded);
  }

  Future<void> save({
    required String uid,
    required String mobilePhone,
    required String emergencyContact,
  }) async {
    final trimmedUid = uid.trim();
    if (trimmedUid.isEmpty) throw Exception('Doctor account is unavailable.');
    _ensureOwner(trimmedUid);

    final preferences = await _preferences;
    final saved = await preferences.setString(
      '$_keyPrefix$trimmedUid',
      jsonEncode(
        DoctorPersonalInfo(
          mobilePhone: mobilePhone.trim(),
          emergencyContact: emergencyContact.trim(),
        ).toMap(),
      ),
    );
    if (!saved) throw Exception('Device storage did not save your changes.');
    revisionNotifier.value++;
  }
}
