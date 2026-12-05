import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/spot_card.dart';
import '../mock/sample_spots.dart';
import 'gemini_service.dart';
import 'pilot_seed_service.dart';

class SpotService {
  static const bool useMockData = false;

  final _spotsRef = FirebaseFirestore.instance.collection('spots');
  final _geminiService = GeminiService();

  Future<List<SpotCard>> getVerifiedSpots() async {
    if (useMockData) {
      return mockSampleSpots;
    }

    try {
      final snapshot = await _spotsRef
          .where('isTouristTrap', isEqualTo: false)
          .get();

      final spots = snapshot.docs
          .map((doc) => SpotCard.fromMap(doc.id, doc.data()))
          .toList();

      if (spots.isNotEmpty) {
        return spots;
      }
    } catch (e) {
      debugPrint('Firestore spots fetch skipped or failed ($e), serving verified fallback.');
    }

    // Trigger background seed so Firestore gets populated if permissions/network are now open
    PilotSeedService.seedPilotSpots().catchError((e) {
      debugPrint('Background pilot seed skipped: $e');
    });

    // Resilient Fallback: If Firestore is empty or temporarily unreachable, serve verified sample spots
    return mockSampleSpots.where((s) => !s.isTouristTrap).toList();
  }

  Future<SpotCard> submitNewSpot(SpotCard draft) async {
    if (useMockData) {
      mockSampleSpots.add(draft);
      return draft;
    }

    final verifiedSpot = await _geminiService.verifySpotWithGemini(draft);
    await _spotsRef.add(verifiedSpot.toMap());
    return verifiedSpot;
  }
}