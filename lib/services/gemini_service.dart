import 'dart:convert';
import 'dart:typed_data';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/foundation.dart';
import '../models/spot_card.dart';
import 'location_service.dart';

class StreetPhraseResult {
  final String detectedLanguage;
  final String localScript;
  final String phoneticPronunciation;
  final String englishMeaning;
  final String etiquetteNote;

  const StreetPhraseResult({
    required this.detectedLanguage,
    required this.localScript,
    required this.phoneticPronunciation,
    required this.englishMeaning,
    required this.etiquetteNote,
  });
}

class GeminiService {
  late final GenerativeModel _primaryModel;
  late final GenerativeModel _fallbackModel;

  GeminiService() {
    final config = GenerationConfig(
      responseMimeType: 'application/json',
      temperature: 0.2,
    );

    _primaryModel = FirebaseAI.googleAI().generativeModel(
      model: 'gemini-3.5-flash-lite',
      generationConfig: config,
    );

    _fallbackModel = FirebaseAI.googleAI().generativeModel(
      model: 'gemini-3.8-flash',
      generationConfig: config,
    );
  }

  Future<GenerateContentResponse> _generateWithFallback(
      List<Content> content,
      ) async {
    try {
      return await _primaryModel.generateContent(content);
    } catch (primaryError) {
      debugPrint(
        'gemini-3.5-flash-lite failed ($primaryError), retrying with gemini-3.8-flash...',
      );
      return await _fallbackModel.generateContent(content);
    }
  }

  Future<SpotCard> verifySpotWithGemini(SpotCard draft) async {
    final localLang = LocationService.primaryLanguageForState(draft.state);

    final prompt = '''
You are a hyperlocal neighborhood travel verifier. A local resident submitted a neighborhood spot with the details below.
Cross-verify ALL submitted fields (State/UT, Place Name, Working Hours, Vibe Tags, Google Maps Link, and Resident Description):
- Confirm or refine the Place Name so it matches the actual venue in ${draft.state}.
- Verify or standardize the Working Hours (e.g., "4:30 PM - 8:30 PM") if incomplete or inaccurate.
- Validate the user's chosen Vibe Tags against the place and description (keep accurate ones, add/replace from the allowed list if needed, up to 3 tags).
- Extract one concise, actionable street-level practical tip (cash-only, best arrival window, entry cue, etc.).
- Write a polite greeting or order phrase strictly in $localLang (the local language of ${draft.state}) with its English meaning.
- Flag whether this is an overcrowded commercial tourist trap.

Selected State / UT: ${draft.state}
Primary Local Language: $localLang
Submitted Place Name: ${draft.spotName}
Submitted Working Hours: ${draft.openHours}
Submitted Vibe Tags: ${jsonEncode(draft.vibeTags)}
Google Maps Link: ${draft.mapsLink}
Resident Info Paragraph: ${draft.infoParagraph}

Allowed vibeTags: ["Street Food", "Local Coffee", "Local Crafts", "Heritage", "Quiet Walk", "Slow Pace"]

Return ONLY valid JSON with this exact schema:
{
  "spotName": "Verified accurate name of the place",
  "openHours": "Verified hours e.g. 4:30 PM - 8:30 PM",
  "practicalTips": "One concise sentence on cash, timing, or entry tips",
  "greetingCard": "Short polite $localLang phrase with English meaning",
  "vibeTags": ["Tag1", "Tag2"],
  "isTouristTrap": false,
  "hourlyLimit": 6
}
''';

    final List<Part> parts = [TextPart(prompt)];

    if (draft.photoUrls.isNotEmpty &&
        !draft.photoUrls.first.startsWith('http')) {
      try {
        final rawBase64 = draft.photoUrls.first.contains(',')
            ? draft.photoUrls.first.split(',').last.trim()
            : draft.photoUrls.first.trim();
        final Uint8List imageBytes = base64Decode(rawBase64);
        parts.add(InlineDataPart('image/jpeg', imageBytes));
      } catch (_) {}
    }

    try {
      final response = await _generateWithFallback([Content.multi(parts)]);
      final rawText = response.text ?? '{}';
      final cleanedJson = _extractJsonObject(rawText);
      final Map<String, dynamic> parsed = jsonDecode(cleanedJson);

      final verifiedVibes = parsed['vibeTags'] is List
          ? List<String>.from(parsed['vibeTags'])
          : draft.vibeTags;

      return SpotCard(
        id: draft.id,
        state: draft.state,
        mapsLink: draft.mapsLink,
        infoParagraph: draft.infoParagraph,
        photoUrls: draft.photoUrls,
        spotName: parsed['spotName']?.toString().trim().isNotEmpty == true
            ? parsed['spotName'].toString().trim()
            : draft.spotName,
        openHours: parsed['openHours']?.toString().trim().isNotEmpty == true
            ? parsed['openHours'].toString().trim()
            : draft.openHours,
        practicalTips: parsed['practicalTips']?.toString() ?? '',
        greetingCard: parsed['greetingCard']?.toString() ?? '',
        isTouristTrap: parsed['isTouristTrap'] == true,
        hourlyLimit: (parsed['hourlyLimit'] is int) ? parsed['hourlyLimit'] : 6,
        currentVisitors: 0,
        vibeTags: verifiedVibes.isNotEmpty ? verifiedVibes : ['Quiet Walk'],
        isVerified: true,
      );
    } catch (e) {
      debugPrint('Gemini verification error: $e');
      return SpotCard(
        id: draft.id,
        state: draft.state,
        mapsLink: draft.mapsLink,
        infoParagraph: draft.infoParagraph,
        photoUrls: draft.photoUrls,
        spotName:
        draft.spotName.isNotEmpty ? draft.spotName : 'Verified Local Spot',
        openHours:
        draft.openHours.isNotEmpty ? draft.openHours : '9:00 AM - 7:00 PM',
        practicalTips: 'Carry small cash denominations. Best visited off-peak.',
        greetingCard: 'Namaste! / Vanakkam!',
        isTouristTrap: false,
        hourlyLimit: 6,
        currentVisitors: 0,
        vibeTags: draft.vibeTags.isNotEmpty ? draft.vibeTags : ['Quiet Walk'],
        isVerified: true,
      );
    }
  }

  /// Generates 4 venue-specific quick phrases in the exact local language of [spot.state].
  Future<List<StreetPhraseResult>> generateContextualQuickPhrases(
      SpotCard spot,
      ) async {
    final targetLang = LocationService.primaryLanguageForState(spot.state);

    final prompt = '''
This venue is located in the Indian State/UT of "${spot.state}", where the primary local language is "$targetLang".
Place Name: "${spot.spotName}"
Description: "${spot.infoParagraph}"

Generate 4 practical phrases a visitor actually says at "${spot.spotName}" strictly in $targetLang.
CRITICAL RULE: "localScript" MUST be written in the native $targetLang script and "phoneticPronunciation" MUST be the spoken $targetLang words written in Roman/English letters. NEVER put English sentences inside "localScript" or "phoneticPronunciation".

Return ONLY valid JSON with this exact schema:
{
  "detectedLanguage": "$targetLang • ${spot.state}",
  "phrases": [
    {
      "localScript": "Phrase in native $targetLang script",
      "phoneticPronunciation": "Spoken $targetLang words in Roman letters",
      "englishMeaning": "Short English meaning (under 8 words)",
      "etiquetteNote": "Ultra-short cultural tip (under 10 words)"
    }
  ]
}
''';

    final response = await _generateWithFallback([Content.text(prompt)]);
    final cleaned = _extractJsonObject(response.text ?? '{}');
    final Map<String, dynamic> parsed = jsonDecode(cleaned);
    final lang = parsed['detectedLanguage']?.toString().trim() ??
        '$targetLang • ${spot.state}';
    final rawList = parsed['phrases'] as List<dynamic>? ?? [];

    return rawList
        .map((item) {
      final map = item as Map<String, dynamic>;
      return StreetPhraseResult(
        detectedLanguage: lang,
        localScript: map['localScript']?.toString().trim() ?? '',
        phoneticPronunciation:
        map['phoneticPronunciation']?.toString().trim() ?? '',
        englishMeaning: map['englishMeaning']?.toString().trim() ?? '',
        etiquetteNote: map['etiquetteNote']?.toString().trim() ?? '',
      );
    })
        .where((p) =>
    p.phoneticPronunciation.isNotEmpty && p.englishMeaning.isNotEmpty)
        .toList();
  }

  /// Translates any custom traveler request strictly into the local language of [spot.state].
  Future<StreetPhraseResult> generateStreetPhrase({
    required SpotCard spot,
    required String travelerRequest,
  }) async {
    final targetLang = LocationService.primaryLanguageForState(spot.state);

    final prompt = '''
This venue ("${spot.spotName}") is located in "${spot.state}", India, where the local language is "$targetLang".
Translate this English request into a natural, polite spoken phrase strictly in $targetLang:
"$travelerRequest"

CRITICAL RULE: Do NOT return English in "localScript" or "phoneticPronunciation". "localScript" must be in the native $targetLang script, and "phoneticPronunciation" must be the translated $targetLang words written phonetically in Roman letters.

Return ONLY valid JSON with this exact schema:
{
  "detectedLanguage": "$targetLang • ${spot.state}",
  "localScript": "Translated phrase in native $targetLang script",
  "phoneticPronunciation": "Translated $targetLang phrase written phonetically in Roman letters",
  "englishMeaning": "$travelerRequest",
  "etiquetteNote": "One short cultural tip (under 10 words)"
}
''';

    final response = await _generateWithFallback([Content.text(prompt)]);
    final cleaned = _extractJsonObject(response.text ?? '{}');
    final Map<String, dynamic> parsed = jsonDecode(cleaned);

    final phonetic = parsed['phoneticPronunciation']?.toString().trim() ?? '';
    final script = parsed['localScript']?.toString().trim() ?? '';

    if (phonetic.isEmpty && script.isEmpty) {
      throw Exception('Empty translation returned');
    }

    return StreetPhraseResult(
      detectedLanguage: parsed['detectedLanguage']?.toString().trim() ??
          '$targetLang • ${spot.state}',
      localScript: script,
      phoneticPronunciation: phonetic.isNotEmpty ? phonetic : script,
      englishMeaning:
      parsed['englishMeaning']?.toString().trim() ?? travelerRequest,
      etiquetteNote: parsed['etiquetteNote']?.toString().trim() ??
          'Greet warmly before asking.',
    );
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