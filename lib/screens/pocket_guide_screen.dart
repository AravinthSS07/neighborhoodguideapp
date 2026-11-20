import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/spot_card.dart';
import '../services/gemini_service.dart';
import '../services/notification_service.dart';
import '../services/offline_service.dart';
import '../services/photo_helper.dart';
import '../services/spot_service.dart';

class PocketGuideScreen extends StatefulWidget {
  final List<SpotCard>? initialRoute;
  final VoidCallback? onClearRoute;
  final VoidCallback? onNavigateToMatchVibe;
  final VoidCallback? onOpenProfile;

  const PocketGuideScreen({
    super.key,
    this.initialRoute,
    this.onClearRoute,
    this.onNavigateToMatchVibe,
    this.onOpenProfile,
  });

  @override
  State<PocketGuideScreen> createState() => _PocketGuideScreenState();
}

class _PocketGuideScreenState extends State<PocketGuideScreen> {
  final FlutterTts _tts = FlutterTts();
  final GeminiService _geminiService = GeminiService();
  final OfflineService _offlineService = OfflineService();

  List<SpotCard> _allVerifiedSpots = [];
  List<SpotCard> _displayedSpots = [];
  final Set<String> _swappedOutIds = {};

  bool _isLoading = true;
  bool _isOfflineMode = false;
  String? _errorMessage;
  int _phraseSessionCounter = 0;

  @override
  void initState() {
    super.initState();
    _initTts();
    _loadSpots();
  }

  Future<void> _initTts() async {
    await _tts.setLanguage('en-IN');
    await _tts.setSpeechRate(0.45);
    await _tts.setPitch(1.0);
    await _tts.setVolume(1.0);
  }

  @override
  void didUpdateWidget(covariant PocketGuideScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialRoute != oldWidget.initialRoute) {
      if (widget.initialRoute != null && widget.initialRoute!.isNotEmpty) {
        final updated = List<SpotCard>.from(widget.initialRoute!);
        setState(() {
          _swappedOutIds.clear();
          _displayedSpots = updated;
        });
        _offlineService.saveWalkOffline(
          activeRoute: updated,
          backupPool: _allVerifiedSpots,
        );
      } else {
        setState(() {
          _swappedOutIds.clear();
          _displayedSpots.clear();
        });
      }
    }
  }

  @override
  void dispose() {
    _tts.stop();
    super.dispose();
  }

  Future<void> _loadSpots() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final spots = await SpotService()
          .getVerifiedSpots()
          .timeout(const Duration(seconds: 6));
      if (!mounted) return;

      final activeRoute = (widget.initialRoute != null &&
              widget.initialRoute!.isNotEmpty)
          ? List<SpotCard>.from(widget.initialRoute!)
          : <SpotCard>[];

      if (activeRoute.isNotEmpty) {
        await _offlineService.saveWalkOffline(
          activeRoute: activeRoute,
          backupPool: spots,
        );
      }

      setState(() {
        _allVerifiedSpots = spots;
        _swappedOutIds.clear();
        _displayedSpots = activeRoute;
        _isOfflineMode = false;
        _isLoading = false;
      });
    } catch (e) {
      final cached = _offlineService.loadOfflineWalk();
      if (!mounted) return;

      if (cached != null && cached.activeRoute.isNotEmpty) {
        setState(() {
          _allVerifiedSpots = cached.backupPool;
          _displayedSpots = cached.activeRoute;
          _swappedOutIds.clear();
          _isOfflineMode = true;
          _isLoading = false;
        });
      } else {
        setState(() {
          _allVerifiedSpots = cached?.backupPool ?? [];
          _displayedSpots = [];
          _isOfflineMode = true;
          _isLoading = false;
        });
      }
    }
  }

  String _safeText(String input, {int maxLength = 300}) {
    final trimmed = input.trim();
    if (trimmed.length <= maxLength) return trimmed;
    return '${trimmed.substring(0, maxLength)}...';
  }

  bool _isSafeMapsUrl(Uri uri) {
    if (uri.scheme != 'https' && uri.scheme != 'http') return false;
    final host = uri.host.toLowerCase();
    return host.contains('google.') ||
        host.contains('goo.gl') ||
        host.contains('maps.app');
  }

  Future<void> _openMapsLink(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !_isSafeMapsUrl(uri)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Invalid or unsupported Google Maps link.'),
            duration: Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open Google Maps link.'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _playAudioCue(SpotCard spot) async {
    await _tts.stop();
    await _tts.setSpeechRate(0.45);
    final cueText =
        '${_safeText(spot.spotName, maxLength: 80)}. ${_safeText(spot.infoParagraph, maxLength: 250)}. ${_safeText(spot.practicalTips, maxLength: 150)}';
    await _tts.speak(cueText);
  }

  Future<void> _speakText(String text) async {
    await _tts.stop();
    await _tts.setSpeechRate(0.42);
    await _tts.speak(text);
  }

  void _openSignAndMenuReader() {
    final picker = ImagePicker();
    SignMenuResult? geminiResult;
    String? fallbackText;
    String? scanError;
    bool isScanning = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            Future<void> runScan(ImageSource source) async {
              setModalState(() {
                isScanning = true;
                scanError = null;
                geminiResult = null;
                fallbackText = null;
              });

              try {
                final image = await picker.pickImage(
                  source: source,
                  maxWidth: 1280,
                  imageQuality: 85,
                );
                if (image == null) {
                  setModalState(() => isScanning = false);
                  return;
                }

                final bytes = await image.readAsBytes();

                try {
                  final activeState = _displayedSpots.isNotEmpty
                      ? _displayedSpots.first.state
                      : null;
                  final result = await _geminiService
                      .readSignOrMenuWithGemini(
                        imageBytes: bytes,
                        currentState: activeState,
                      )
                      .timeout(const Duration(seconds: 12));

                  if (!context.mounted) return;
                  setModalState(() {
                    isScanning = false;
                    geminiResult = result;
                  });
                } catch (_) {
                  // Fallback to on-device edge OCR
                  final ocrText = await _offlineService.scanSignOrMenuOffline(
                    source: source,
                  );
                  if (!context.mounted) return;
                  setModalState(() {
                    isScanning = false;
                    fallbackText = ocrText;
                  });
                }
              } catch (e) {
                if (!context.mounted) return;
                setModalState(() {
                  isScanning = false;
                  scanError = 'Scan failed: $e';
                });
              }
            }

            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Scan and Menu Reader',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.teal.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.teal.shade200),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.auto_awesome,
                                size: 12,
                                color: Colors.teal.shade800,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Gemini Multilingual',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.teal.shade900,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Snap or pick any street sign, price board, or local-language menu to translate and explain it.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: isScanning
                                ? null
                                : () => runScan(ImageSource.camera),
                            icon: const Icon(Icons.camera_alt, size: 18),
                            label: const Text('Take Photo'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: isScanning
                                ? null
                                : () => runScan(ImageSource.gallery),
                            icon: const Icon(Icons.photo_library, size: 18),
                            label: const Text('From Gallery'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (isScanning)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Column(
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(height: 12),
                            Text(
                              'Analyzing sign and translating with Gemini...',
                              style: TextStyle(fontSize: 13),
                            ),
                          ],
                        ),
                      )
                    else if (scanError != null)
                      Text(
                        scanError!,
                        style: TextStyle(color: Colors.orange.shade900),
                      )
                    else if (geminiResult != null)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.teal.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.teal.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.teal.shade100,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    geminiResult!.detectedLanguage,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.teal.shade900,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'English Translation:',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            SelectableText(
                              geminiResult!.englishTranslation,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.teal.shade900,
                              ),
                            ),
                            if (geminiResult!.originalText.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              const Text(
                                'Original Text:',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              SelectableText(
                                geminiResult!.originalText,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ],
                            if (geminiResult!.practicalNotes.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              const Text(
                                'Dish, Price & Travel Notes:',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                geminiResult!.practicalNotes,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.grey.shade800,
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: () =>
                                  _speakText(geminiResult!.readAloudText),
                              icon: const Icon(Icons.volume_up, size: 18),
                              label: const Text('Read Aloud'),
                            ),
                          ],
                        ),
                      )
                    else if (fallbackText != null)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Offline Text Detected:',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            SelectableText(
                              fallbackText!.isEmpty
                                  ? 'No readable text detected.'
                                  : fallbackText!,
                              style: const TextStyle(fontSize: 14),
                            ),
                            if (fallbackText!.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: () => _speakText(fallbackText!),
                                icon: const Icon(Icons.volume_up, size: 18),
                                label: const Text('Read Aloud'),
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _saveWalkOfflineAction() async {
    if (_displayedSpots.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No active walk to save. Build a route in Match Vibe first.',
          ),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    await _offlineService.saveWalkOffline(
      activeRoute: _displayedSpots,
      backupPool: _allVerifiedSpots,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Walk, photos & greeting cards saved for Airplane Mode!'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _clearOfflineDownloadsAction() async {
    await _offlineService.clearAllOfflineVault();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Offline vault downloads cleared from device storage.'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _showToolsModal() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text(
                    'Pocket Guide Tools',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.teal.shade50,
                    child: Icon(
                      Icons.document_scanner_outlined,
                      color: Colors.teal.shade800,
                    ),
                  ),
                  title: const Text('Scan and Menu Reader'),
                  subtitle: const Text(
                    'Translate signs & menus in various languages with Gemini AI',
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _openSignAndMenuReader();
                  },
                ),
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.teal.shade50,
                    child: Icon(
                      Icons.download,
                      color: Colors.teal.shade800,
                    ),
                  ),
                  title: const Text('Save Walk Offline'),
                  subtitle: const Text(
                    'Download active route & cards for Airplane Mode',
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _saveWalkOfflineAction();
                  },
                ),
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.red.shade50,
                    child: Icon(
                      Icons.delete_outline,
                      color: Colors.red.shade700,
                    ),
                  ),
                  title: const Text('Clear Offline Downloads'),
                  subtitle:
                      const Text('Purge all offline cached data from device'),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _clearOfflineDownloadsAction();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openStreetPhraseSheet(SpotCard spot) {
    final currentSession = ++_phraseSessionCounter;
    final requestController = TextEditingController();

    const fallbackPrompts = [
      'Where is the main entrance?',
      'May I take a photo here?',
      'How much does this cost?',
      'Not too spicy, please',
    ];

    List<StreetPhraseResult> contextualPhrases = [];
    StreetPhraseResult? activePhrase;
    String detectedLanguage = 'Detecting local language...';
    String? translationError;
    bool isLoadingPresets = true;
    bool isTranslating = false;
    bool startedFetch = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          key: ValueKey('phrase_sheet_${spot.id}_$currentSession'),
          builder: (context, setModalState) {
            Future<void> loadFreshSpotPhrases() async {
              setModalState(() {
                isLoadingPresets = true;
                translationError = null;
                contextualPhrases = [];
                activePhrase = null;
                detectedLanguage = 'Detecting local language...';
              });

              try {
                final phrases = await _geminiService
                    .generateContextualQuickPhrases(spot)
                    .timeout(const Duration(seconds: 8));
                if (!context.mounted ||
                    currentSession != _phraseSessionCounter) {
                  return;
                }

                await _offlineService.cacheSpotPhrases(spot.id, phrases);

                setModalState(() {
                  isLoadingPresets = false;
                  contextualPhrases = phrases;
                  if (phrases.isNotEmpty) {
                    detectedLanguage = phrases.first.detectedLanguage;
                    activePhrase = phrases.first;
                  } else {
                    detectedLanguage = 'Location Translator';
                  }
                });
              } catch (e) {
                if (!context.mounted ||
                    currentSession != _phraseSessionCounter) {
                  return;
                }
                final cachedPhrases =
                _offlineService.loadCachedSpotPhrases(spot.id);
                setModalState(() {
                  isLoadingPresets = false;
                  if (cachedPhrases.isNotEmpty) {
                    contextualPhrases = cachedPhrases;
                    activePhrase = cachedPhrases.first;
                    detectedLanguage =
                    '${cachedPhrases.first.detectedLanguage} (Offline)';
                  } else {
                    detectedLanguage = 'Offline Mode';
                    translationError =
                    'Offline: Show the spot greeting card on the main screen, or reconnect for live translation.';
                  }
                });
              }
            }

            if (!startedFetch) {
              startedFetch = true;
              loadFreshSpotPhrases();
            }

            Future<void> translateCustom(String query) async {
              final cleaned = query.trim();
              if (cleaned.isEmpty) return;
              setModalState(() {
                isTranslating = true;
                translationError = null;
              });

              try {
                final result = await _geminiService
                    .generateStreetPhrase(
                  spot: spot,
                  travelerRequest: cleaned,
                )
                    .timeout(const Duration(seconds: 8));

                if (!context.mounted ||
                    currentSession != _phraseSessionCounter) {
                  return;
                }
                setModalState(() {
                  activePhrase = result;
                  detectedLanguage = result.detectedLanguage;
                  isTranslating = false;
                });
              } catch (e) {
                if (!context.mounted ||
                    currentSession != _phraseSessionCounter) {
                  return;
                }
                setModalState(() {
                  isTranslating = false;
                  translationError =
                  'Live custom translation requires internet. Use cached phrases above in Airplane Mode.';
                });
              }
            }

            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 4,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            spot.spotName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.teal.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.teal.shade200),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.location_pin,
                                size: 13,
                                color: Colors.teal.shade800,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                detectedLanguage,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.teal.shade900,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.refresh, size: 18),
                          tooltip: 'Reload Spot Phrases',
                          onPressed:
                          isLoadingPresets ? null : loadFreshSpotPhrases,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Suggested Phrases for This Spot',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (isLoadingPresets)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Loading phrases for this location...',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (contextualPhrases.isNotEmpty)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: contextualPhrases.map((phrase) {
                          final isSelected = activePhrase == phrase;
                          return ChoiceChip(
                            label: Text(
                              phrase.englishMeaning,
                              style: const TextStyle(fontSize: 12),
                            ),
                            selected: isSelected,
                            onSelected: (_) {
                              setModalState(() {
                                activePhrase = phrase;
                                translationError = null;
                              });
                            },
                          );
                        }).toList(),
                      )
                    else
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: fallbackPrompts.map((promptText) {
                          return ActionChip(
                            label: Text(
                              promptText,
                              style: const TextStyle(fontSize: 12),
                            ),
                            onPressed: isTranslating
                                ? null
                                : () {
                              requestController.text = promptText;
                              translateCustom(promptText);
                            },
                          );
                        }).toList(),
                      ),
                    const SizedBox(height: 14),
                    const Text(
                      'Quick Custom Translation',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: requestController,
                            decoration: const InputDecoration(
                              hintText: 'Type anything to translate locally...',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            onSubmitted: translateCustom,
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: isTranslating
                              ? null
                              : () => translateCustom(requestController.text),
                          child: const Text('Translate'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (translationError != null)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.orange.shade200),
                        ),
                        child: Text(
                          translationError!,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.orange.shade900,
                          ),
                        ),
                      )
                    else if (isTranslating)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 18),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (activePhrase != null)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.teal.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.teal.shade200),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (activePhrase!.localScript.isNotEmpty) ...[
                                Text(
                                  activePhrase!.localScript,
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.teal.shade900,
                                  ),
                                ),
                                const SizedBox(height: 6),
                              ],
                              Text(
                                'Say: "${activePhrase!.phoneticPronunciation}"',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Meaning: ${activePhrase!.englishMeaning}',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.grey.shade800,
                                ),
                              ),
                              if (activePhrase!.etiquetteNote.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  'Tip: ${activePhrase!.etiquetteNote}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.teal.shade800,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: () => _speakText(
                                  activePhrase!.phoneticPronunciation,
                                ),
                                icon: const Icon(Icons.volume_up, size: 18),
                                label: const Text('Speak Aloud'),
                              ),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _triggerPlanBSwap(int index) {
    final currentSpot = _displayedSpots[index];
    final activeIds = _displayedSpots.map((s) => s.id).toSet();

    var candidates = _allVerifiedSpots.where((s) {
      final hasCapacity = s.currentVisitors < s.hourlyLimit;
      return !s.isTouristTrap &&
          hasCapacity &&
          !activeIds.contains(s.id) &&
          !_swappedOutIds.contains(s.id);
    }).toList();

    if (candidates.isEmpty) {
      candidates = _allVerifiedSpots.where((s) {
        final hasCapacity = s.currentVisitors < s.hourlyLimit;
        return !s.isTouristTrap &&
            hasCapacity &&
            !activeIds.contains(s.id);
      }).toList();
    }

    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No backup spots left! Add a new gem or reset crowd counts.',
          ),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    candidates.sort((a, b) {
      final overlapA =
          a.vibeTags.where((t) => currentSpot.vibeTags.contains(t)).length;
      final overlapB =
          b.vibeTags.where((t) => currentSpot.vibeTags.contains(t)).length;
      if (overlapB != overlapA) return overlapB.compareTo(overlapA);

      final ratioA = a.hourlyLimit > 0 ? a.currentVisitors / a.hourlyLimit : 1.0;
      final ratioB = b.hourlyLimit > 0 ? b.currentVisitors / b.hourlyLimit : 1.0;
      return ratioA.compareTo(ratioB);
    });

    final replacement = candidates.first;

    setState(() {
      _swappedOutIds.add(currentSpot.id);
      _displayedSpots[index] = replacement;
    });

    _offlineService.saveWalkOffline(
      activeRoute: _displayedSpots,
      backupPool: _allVerifiedSpots,
    );

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Plan B: Swapped to ${replacement.spotName}'),
        duration: const Duration(seconds: 2),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            if (!mounted) return;
            setState(() {
              _swappedOutIds.remove(currentSpot.id);
              _displayedSpots[index] = currentSpot;
            });
            _offlineService.saveWalkOffline(
              activeRoute: _displayedSpots,
              backupPool: _allVerifiedSpots,
            );
          },
        ),
      ),
    );
  }

  Future<void> _confirmAndStopRoute() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Stop Trip?'),
        content: const Text(
          'Are you sure you want to stop this trip? Your active trip will be ended.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade700,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Stop Trip'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      NotificationService().cancelWalkNotification();
      await _offlineService.clearActiveWalk();
      widget.onClearRoute?.call();
      setState(() {
        _displayedSpots.clear();
        _swappedOutIds.clear();
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Trip ended. Hope you enjoyed exploring the neighborhood!',
          ),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final backupCount = _allVerifiedSpots
        .where(
          (s) =>
              !s.isTouristTrap &&
              s.currentVisitors < s.hourlyLimit &&
              !_displayedSpots.any((active) => active.id == s.id),
        )
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Street Pocket Guide'),
        actions: [
          if (widget.onOpenProfile != null)
            IconButton(
              icon: const Icon(Icons.account_circle),
              onPressed: widget.onOpenProfile,
              tooltip: 'Traveler Profile',
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showToolsModal,
        tooltip: 'Pocket Guide Tools',
        child: const Icon(Icons.offline_bolt_outlined),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(_errorMessage!),
                  ),
                )
              : _displayedSpots.isEmpty
                  ? Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 32,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.explore_outlined,
                              size: 72,
                              color: Colors.teal.shade300,
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'No Active Trip',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Pick your vibes and group size in Match Vibe to build your tailored neighborhood walk. It will automatically check in and appear right here.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.grey.shade700,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 24),
                            FilledButton.icon(
                              onPressed: widget.onNavigateToMatchVibe,
                              icon: const Icon(Icons.tune),
                              label: const Text('Build Route in Match Vibe'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _displayedSpots.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_isOfflineMode)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Colors.amber.shade300,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.airplanemode_active,
                          size: 16,
                          color: Colors.amber.shade900,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Offline Mode • Loaded saved walk & photos from device vault',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.amber.shade900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Active Trip (${_displayedSpots.length} Stops)',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '$backupCount Plan B backups ready',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.teal.shade800,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red.shade700,
                          side: BorderSide(color: Colors.red.shade300),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                        ),
                        onPressed: _confirmAndStopRoute,
                        icon: const Icon(Icons.stop_circle, size: 16),
                        label: const Text(
                          'Stop Trip',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }

          final spotIndex = index - 1;
          final spot = _displayedSpots[spotIndex];
          final isFull =
              spot.currentVisitors >= spot.hourlyLimit;

          return Card(
            clipBehavior: Clip.antiAlias,
            margin: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (spot.photoUrls.isNotEmpty)
                  PhotoHelper.buildPhotoWidget(
                    spot.photoUrls.first,
                    height: 170,
                  ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment:
                        CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              'Stop ${spotIndex + 1}: ${_safeText(spot.spotName, maxLength: 80)}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isFull
                                  ? Colors.orange.shade50
                                  : Colors.teal.shade50,
                              borderRadius:
                              BorderRadius.circular(12),
                              border: Border.all(
                                color: isFull
                                    ? Colors.orange.shade300
                                    : Colors.teal.shade200,
                              ),
                            ),
                            child: Text(
                              isFull
                                  ? 'Full (${spot.currentVisitors}/${spot.hourlyLimit})'
                                  : '${spot.currentVisitors}/${spot.hourlyLimit}',
                              maxLines: 1,
                              softWrap: false,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: isFull
                                    ? Colors.orange.shade900
                                    : Colors.teal.shade900,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (spot.openHours.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(
                              Icons.access_time,
                              size: 15,
                              color: Colors.grey,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _safeText(
                                  spot.openHours,
                                  maxLength: 60,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        _safeText(
                          spot.infoParagraph,
                          maxLength: 350,
                        ),
                        maxLines: 5,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (spot.practicalTips.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Tip: ${_safeText(spot.practicalTips, maxLength: 150)}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.teal.shade800,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                      if (spot.greetingCard.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.teal.shade50,
                            borderRadius:
                            BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.translate,
                                size: 18,
                                color: Colors.teal.shade800,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _safeText(
                                    spot.greetingCard,
                                    maxLength: 150,
                                  ),
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.teal.shade900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (spot.vibeTags.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: spot.vibeTags
                              .map(
                                (tag) => Container(
                              padding:
                              const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade200,
                                borderRadius:
                                BorderRadius.circular(12),
                              ),
                              child: Text(
                                _safeText(tag, maxLength: 30),
                                style: const TextStyle(
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          )
                              .toList(),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: () =>
                                _openMapsLink(spot.mapsLink),
                            icon: const Icon(
                              Icons.directions,
                              size: 18,
                            ),
                            label: const Text('Open in Maps'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _playAudioCue(spot),
                            icon: const Icon(
                              Icons.headphones,
                              size: 18,
                            ),
                            label: const Text('Audio Cue'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () =>
                                _openStreetPhraseSheet(spot),
                            icon: const Icon(
                              Icons.record_voice_over,
                              size: 18,
                            ),
                            label: const Text('Local Phrase'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () =>
                                _triggerPlanBSwap(spotIndex),
                            icon: const Icon(
                              Icons.swap_horiz,
                              size: 18,
                            ),
                            label: const Text('Plan B'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}