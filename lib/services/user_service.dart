import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/user_profile.dart';
import 'offline_service.dart';

class UserService {
  static final UserService _instance = UserService._internal();
  factory UserService() => _instance;
  UserService._internal();

  static const String _onboardingCompleteKey = 'user_onboarding_completed';
  static const String _userProfileKey = 'user_profile_cached';

  Box get _box => Hive.box(OfflineService.boxName);

  /// Checks if the user has completed the first-time onboarding.
  bool hasCompletedOnboarding() {
    return _box.get(_onboardingCompleteKey, defaultValue: false) == true;
  }

  /// Loads the cached profile from Hive for immediate zero-latency display.
  UserProfile? getProfile() {
    final raw = _box.get(_userProfileKey);
    if (raw is! String || raw.isEmpty) return null;
    try {
      return UserProfile.fromJson(raw);
    } catch (_) {
      return null;
    }
  }

  /// Saves the profile to local Hive cache and syncs to Firestore under the user's UID.
  Future<void> saveProfile(UserProfile profile) async {
    await _box.put(_onboardingCompleteKey, true);
    await _box.put(_userProfileKey, profile.toJson());

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .set(profile.toMap(), SetOptions(merge: true));
      }
    } catch (e) {
      debugPrint('Cloud profile sync skipped or failed: $e');
    }
  }

  /// Syncs the device's App Check debug token to Firestore so the developer can whitelist it.
  Future<bool> syncDeviceDebugToken(String token) async {
    try {
      var user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        final cred = await FirebaseAuth.instance.signInAnonymously();
        user = cred.user;
      }
      if (user != null && token.isNotEmpty) {
        final profile = getProfile();
        final data = <String, dynamic>{
          'debugToken': token,
          'deviceSyncAt': FieldValue.serverTimestamp(),
          if (profile != null) ...profile.toMap(),
        };
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .set(data, SetOptions(merge: true));
        return true;
      }
    } catch (e) {
      debugPrint('Debug token cloud sync skipped: $e');
    }
    return false;
  }

  /// Resets the onboarding flag and profile for development or demo presentation.
  Future<void> resetOnboarding() async {
    await _box.put(_onboardingCompleteKey, false);
    await _box.delete(_userProfileKey);
  }
}
