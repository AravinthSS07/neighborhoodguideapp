import 'dart:convert';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:image_picker/image_picker.dart';
import '../models/spot_card.dart';
import 'gemini_service.dart';

class OfflineWalkSnapshot {
  final List<SpotCard> activeRoute;
  final List<SpotCard> backupPool;
  final DateTime savedAt;

  const OfflineWalkSnapshot({
    required this.activeRoute,
    required this.backupPool,
    required this.savedAt,
  });
}

class OfflineService {
  static const String boxName = 'offline_walk_vault';
  static const String _routeKey = 'saved_walk_snapshot';
  static const String _phrasesPrefix = 'spot_phrases_';

  final ImagePicker _picker = ImagePicker();

  Box get _box => Hive.box(boxName);

  Map<String, dynamic> _serializeSpot(SpotCard spot) {
    return {
      'id': spot.id,
      'state': spot.state,
      'mapsLink': spot.mapsLink,
      'infoParagraph': spot.infoParagraph,
      'photoUrls': spot.photoUrls,
      'spotName': spot.spotName,
      'openHours': spot.openHours,
      'practicalTips': spot.practicalTips,
      'greetingCard': spot.greetingCard,
      'isTouristTrap': spot.isTouristTrap,
      'hourlyLimit': spot.hourlyLimit,
      'currentVisitors': spot.currentVisitors,
      'vibeTags': spot.vibeTags,
      'isVerified': spot.isVerified,
    };
  }

  Future<void> saveWalkOffline({
    required List<SpotCard> activeRoute,
    required List<SpotCard> backupPool,
  }) async {
    final payload = {
      'savedAt': DateTime.now().toIso8601String(),
      'activeRoute': activeRoute.map(_serializeSpot).toList(),
      'backupPool': backupPool.map(_serializeSpot).toList(),
    };
    await _box.put(_routeKey, jsonEncode(payload));
  }

  Future<void> clearActiveWalk() async {
    await _box.delete(_routeKey);
  }

  Future<void> clearAllOfflineVault() async {
    await _box.clear();
  }

  OfflineWalkSnapshot? loadOfflineWalk() {
    final raw = _box.get(_routeKey);
    if (raw is! String || raw.isEmpty) return null;

    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final activeRaw = decoded['activeRoute'] as List<dynamic>? ?? [];
      final backupRaw = decoded['backupPool'] as List<dynamic>? ?? [];

      final active = activeRaw.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        return SpotCard.fromMap((map['id'] ?? '').toString(), map);
      }).toList();

      final backups = backupRaw.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        return SpotCard.fromMap((map['id'] ?? '').toString(), map);
      }).toList();

      final savedAt =
          DateTime.tryParse((decoded['savedAt'] ?? '').toString()) ??
              DateTime.now();

      return OfflineWalkSnapshot(
        activeRoute: active,
        backupPool: backups,
        savedAt: savedAt,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> cacheSpotPhrases(
      String spotId,
      List<StreetPhraseResult> phrases,
      ) async {
    if (phrases.isEmpty) return;
    final serialized = phrases
        .map(
          (p) => {
        'detectedLanguage': p.detectedLanguage,
        'localScript': p.localScript,
        'phoneticPronunciation': p.phoneticPronunciation,
        'englishMeaning': p.englishMeaning,
        'etiquetteNote': p.etiquetteNote,
      },
    )
        .toList();
    await _box.put('$_phrasesPrefix$spotId', jsonEncode(serialized));
  }

  List<StreetPhraseResult> loadCachedSpotPhrases(String spotId) {
    final raw = _box.get('$_phrasesPrefix$spotId');
    if (raw is! String || raw.isEmpty) return const [];

    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        return StreetPhraseResult(
          detectedLanguage: (map['detectedLanguage'] ?? '').toString(),
          localScript: (map['localScript'] ?? '').toString(),
          phoneticPronunciation:
          (map['phoneticPronunciation'] ?? '').toString(),
          englishMeaning: (map['englishMeaning'] ?? '').toString(),
          etiquetteNote: (map['etiquetteNote'] ?? '').toString(),
        );
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<String?> scanSignOrMenuOffline({
    required ImageSource source,
  }) async {
    final XFile? image = await _picker.pickImage(
      source: source,
      maxWidth: 1280,
      imageQuality: 85,
    );
    if (image == null) return null;

    final inputImage = InputImage.fromFilePath(image.path);
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);

    try {
      final recognized = await recognizer.processImage(inputImage);
      return recognized.text.trim();
    } finally {
      await recognizer.close();
    }
  }
}