import 'package:cloud_firestore/cloud_firestore.dart';
import '../mock/sample_spots.dart';
import '../models/spot_card.dart';
import 'spot_service.dart';

class CrowdCheckInResult {
  final bool success;
  final String message;
  final int updatedVisitors;

  const CrowdCheckInResult({
    required this.success,
    required this.message,
    required this.updatedVisitors,
  });
}

class CrowdService {
  final _spotsRef = FirebaseFirestore.instance.collection('spots');

  /// Atomically increments [currentVisitors] only if below [hourlyLimit].
  Future<CrowdCheckInResult> checkInToSpot(String spotId) async {
    if (SpotService.useMockData) {
      final index = mockSampleSpots.indexWhere((s) => s.id == spotId);
      if (index == -1) {
        return const CrowdCheckInResult(
          success: false,
          message: 'Spot not found.',
          updatedVisitors: 0,
        );
      }

      final current = mockSampleSpots[index];
      if (current.currentVisitors >= current.hourlyLimit) {
        return CrowdCheckInResult(
          success: false,
          message: 'Hourly crowd cap reached! Try Plan B for a quieter gem.',
          updatedVisitors: current.currentVisitors,
        );
      }

      final nextCount = current.currentVisitors + 1;
      mockSampleSpots[index] = SpotCard(
        id: current.id,
        mapsLink: current.mapsLink,
        infoParagraph: current.infoParagraph,
        photoUrls: current.photoUrls,
        spotName: current.spotName,
        openHours: current.openHours,
        practicalTips: current.practicalTips,
        greetingCard: current.greetingCard,
        isTouristTrap: current.isTouristTrap,
        hourlyLimit: current.hourlyLimit,
        currentVisitors: nextCount,
        vibeTags: current.vibeTags,
        isVerified: current.isVerified,
      );

      return CrowdCheckInResult(
        success: true,
        message: 'Checked in! ($nextCount/${current.hourlyLimit} slots filled)',
        updatedVisitors: nextCount,
      );
    }

    final docRef = _spotsRef.doc(spotId);

    try {
      return await FirebaseFirestore.instance.runTransaction((tx) async {
        final snapshot = await tx.get(docRef);
        if (!snapshot.exists || snapshot.data() == null) {
          return const CrowdCheckInResult(
            success: false,
            message: 'Spot no longer exists.',
            updatedVisitors: 0,
          );
        }

        final data = snapshot.data()!;
        final currentVisitors =
            (data['currentVisitors'] as num?)?.toInt() ?? 0;
        final hourlyLimit = (data['hourlyLimit'] as num?)?.toInt() ?? 6;

        if (currentVisitors >= hourlyLimit) {
          return CrowdCheckInResult(
            success: false,
            message:
            'Hourly crowd cap reached ($currentVisitors/$hourlyLimit)! Tap Plan B.',
            updatedVisitors: currentVisitors,
          );
        }

        final nextCount = currentVisitors + 1;
        tx.update(docRef, {'currentVisitors': nextCount});

        return CrowdCheckInResult(
          success: true,
          message: 'Checked in! ($nextCount/$hourlyLimit slots filled)',
          updatedVisitors: nextCount,
        );
      });
    } catch (e) {
      return CrowdCheckInResult(
        success: false,
        message: 'Check-in failed: $e',
        updatedVisitors: 0,
      );
    }
  }

  /// Restores baseline visitor counts across all spots for judge demos.
  Future<void> resetAllCrowdCounts() async {
    if (SpotService.useMockData) {
      for (int i = 0; i < mockSampleSpots.length; i++) {
        final s = mockSampleSpots[i];
        mockSampleSpots[i] = SpotCard(
          id: s.id,
          mapsLink: s.mapsLink,
          infoParagraph: s.infoParagraph,
          photoUrls: s.photoUrls,
          spotName: s.spotName,
          openHours: s.openHours,
          practicalTips: s.practicalTips,
          greetingCard: s.greetingCard,
          isTouristTrap: s.isTouristTrap,
          hourlyLimit: s.hourlyLimit,
          currentVisitors: s.isTouristTrap ? s.currentVisitors : 1,
          vibeTags: s.vibeTags,
          isVerified: s.isVerified,
        );
      }
      return;
    }

    final snapshot = await _spotsRef.get();
    final batch = FirebaseFirestore.instance.batch();

    for (final doc in snapshot.docs) {
      final isTrap = doc.data()['isTouristTrap'] == true;
      batch.update(doc.reference, {
        'currentVisitors': isTrap ? 45 : 1,
      });
    }

    await batch.commit();
  }
}