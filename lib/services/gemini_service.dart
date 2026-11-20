import 'dart:convert';
import 'dart:typed_data';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/foundation.dart';
import '../models/spot_card.dart';

class GeminiService {
  late final GenerativeModel _model;

  GeminiService() {
    _model = FirebaseAI.googleAI().generativeModel(
      model: 'gemini-3.5-flash-lite',
      generationConfig: GenerationConfig(
        responseMimeType: 'application/json',
        temperature: 0.2,
      ),
    );
  }

  Future<SpotCard> verifySpotWithGemini(SpotCard draft) async {
    final prompt = '''
You are a hyperlocal neighborhood travel verifier. Analyze the submitted Google Maps link and local resident description below.
Use Google Maps knowledge to verify the place, infer realistic operating hours, extract actionable street-level advice, write a polite local-language greeting or order phrase for the shopkeeper, assign up to 3 vibe tags, and flag whether it is a famous overcrowded tourist trap.

Google Maps Link: ${draft.mapsLink}
Resident Info Paragraph: ${draft.infoParagraph}

Allowed vibeTags: ["Street Food", "Local Coffee", "Local Crafts", "Heritage", "Quiet Walk", "Slow Pace"]

Return ONLY valid JSON with this exact schema:
{
  "spotName": "Short accurate name of the place",
  "openHours": "Typical hours e.g. 4:30 PM - 8:30 PM",
  "practicalTips": "One concise sentence on cash, timing, or entry tips",
  "greetingCard": "Short polite local-language phrase with English meaning",
  "vibeTags": ["Tag1", "Tag2"],
  "isTouristTrap": false,
  "hourlyLimit": 6
}
''';

    final List<Part> parts = [TextPart(prompt)];

    if (draft.photoUrls.isNotEmpty && !draft.photoUrls.first.startsWith('http')) {
      try {
        final rawBase64 = draft.photoUrls.first.contains(',')
            ? draft.photoUrls.first.split(',').last.trim()
            : draft.photoUrls.first.trim();
        final Uint8List imageBytes = base64Decode(rawBase64);
        parts.add(InlineDataPart('image/jpeg', imageBytes));
      } catch (_) {}
    }

    try {
      final response = await _model.generateContent([Content.multi(parts)]);
      final rawText = response.text ?? '{}';
      final cleanedJson = _extractJsonObject(rawText);
      final Map<String, dynamic> parsed = jsonDecode(cleanedJson);

      return SpotCard(
        id: draft.id,
        mapsLink: draft.mapsLink,
        infoParagraph: draft.infoParagraph,
        photoUrls: draft.photoUrls,
        spotName: parsed['spotName']?.toString().trim().isNotEmpty == true
            ? parsed['spotName'].toString().trim()
            : 'Verified Neighborhood Gem',
        openHours: parsed['openHours']?.toString() ?? 'Check Maps for hours',
        practicalTips: parsed['practicalTips']?.toString() ?? '',
        greetingCard: parsed['greetingCard']?.toString() ?? '',
        isTouristTrap: parsed['isTouristTrap'] == true,
        hourlyLimit: (parsed['hourlyLimit'] is int) ? parsed['hourlyLimit'] : 6,
        currentVisitors: 0,
        vibeTags: parsed['vibeTags'] is List
            ? List<String>.from(parsed['vibeTags'])
            : ['Quiet Walk'],
      );
    } catch (e) {
      debugPrint('Gemini verification error: $e');
      return SpotCard(
        id: draft.id,
        mapsLink: draft.mapsLink,
        infoParagraph: draft.infoParagraph,
        photoUrls: draft.photoUrls,
        spotName: 'Verified Local Spot',
        openHours: '9:00 AM - 7:00 PM',
        practicalTips: 'Carry small cash denominations. Best visited off-peak.',
        greetingCard: 'Vanakkam! / Namaste!',
        isTouristTrap: false,
        hourlyLimit: 6,
        currentVisitors: 0,
        vibeTags: ['Quiet Walk'],
      );
    }
  }

  String _extractJsonObject(String text) {
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start != -1 && end != -1 && end > start) {
      return text.substring(start, end + 1);
    }
    return '{}';
  }
}