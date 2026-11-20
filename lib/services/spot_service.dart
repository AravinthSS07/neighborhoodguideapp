import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/spot_card.dart';
import '../mock/sample_spots.dart';
import 'gemini_service.dart';

class SpotService {
  static const bool useMockData = false;

  final _spotsRef = FirebaseFirestore.instance.collection('spots');
  final _geminiService = GeminiService();

  Future<List<SpotCard>> getVerifiedSpots() async {
    if (useMockData) {
      return mockSampleSpots;
    }

    final snapshot = await _spotsRef
        .where('isTouristTrap', isEqualTo: false)
        .get();

    return snapshot.docs
        .map((doc) => SpotCard.fromMap(doc.id, doc.data()))
        .toList();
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