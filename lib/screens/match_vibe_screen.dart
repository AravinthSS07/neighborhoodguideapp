import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/spot_card.dart';
import '../models/user_profile.dart';
import '../services/crowd_service.dart';
import '../services/gemini_service.dart';
import '../services/notification_service.dart';
import '../services/offline_service.dart';
import '../services/spot_service.dart';
import '../services/user_service.dart';
import '../theme/app_theme.dart';

class MatchVibeScreen extends StatefulWidget {
  final ValueChanged<List<SpotCard>>? onStartWalk;
  final VoidCallback? onOpenProfile;

  const MatchVibeScreen({super.key, this.onStartWalk, this.onOpenProfile});

  @override
  State<MatchVibeScreen> createState() => _MatchVibeScreenState();
}

class _MatchVibeScreenState extends State<MatchVibeScreen> {
  final List<String> _availableVibes = const [
    'Street Food',
    'Local Coffee',
    'Local Crafts',
    'Heritage',
    'Quiet Walk',
    'Slow Pace',
  ];

  final Set<String> _selectedVibes = {'Street Food', 'Heritage'};
  int _groupSize = 1;
  int _stopCount = 3;
  late final TextEditingController _stopCountController;
  List<SpotCard> _matchedRoute = [];
  List<SpotCard> _uncrowdedPool = [];
  List<SpotCard> _crowdedOrTrapSpots = [];
  bool _isLoading = false;
  bool _hasGenerated = false;
  bool _isStartingWalk = false;
  final CrowdService _crowdService = CrowdService();
  final GeminiService _geminiService = GeminiService();

  // Static in-memory session cache (persists across tab switches within app run)
  static List<SpotCard>? _cachedAiRoute;
  static String? _cachedAiRationale;
  static String? _cachedAiEngineSource;

  static const String _hiveAiRouteKey = 'cached_ai_match_vibe_route';
  static const String _hiveAiRationaleKey = 'cached_ai_match_vibe_rationale';
  static const String _hiveAiEngineKey = 'cached_ai_match_vibe_engine';

  // AI-suggested route state
  UserProfile? _userProfile;
  List<SpotCard> _aiSuggestedRoute = [];
  String _aiRationale = '';
  String _aiEngineSource = 'flash';
  bool _isLoadingAiRoute = false;
  bool _isStartingAiWalk = false;

  @override
  void initState() {
    super.initState();
    _stopCountController = TextEditingController(text: '$_stopCount');
    _userProfile = UserService().getProfile();
    _loadAiSuggestedRoute();
  }

  @override
  void dispose() {
    _stopCountController.dispose();
    super.dispose();
  }

  Future<void> _loadAiSuggestedRoute({bool isShuffle = false}) async {
    // 1. If not an explicit shuffle, serve directly from in-memory cache if available
    if (!isShuffle && _cachedAiRoute != null && _cachedAiRoute!.isNotEmpty) {
      if (!mounted) return;
      setState(() {
        _aiSuggestedRoute = _cachedAiRoute!;
        _aiRationale = _cachedAiRationale ?? '';
        _aiEngineSource = _cachedAiEngineSource ?? 'flash';
        _isLoadingAiRoute = false;
      });
      return;
    }

    // 2. If not an explicit shuffle, check persistent Hive storage next
    if (!isShuffle) {
      try {
        final box = Hive.box(OfflineService.boxName);
        final rawRoute = box.get(_hiveAiRouteKey);
        final rawRationale = box.get(_hiveAiRationaleKey);
        final rawEngine = box.get(_hiveAiEngineKey);

        if (rawRoute is String && rawRoute.isNotEmpty) {
          final List decoded = jsonDecode(rawRoute);
          final spots = decoded
              .map((e) => SpotCard.fromMap(
                    e['id']?.toString() ?? '',
                    Map<String, dynamic>.from(e),
                  ))
              .toList();

          if (spots.isNotEmpty) {
            _cachedAiRoute = spots;
            _cachedAiRationale = rawRationale is String ? rawRationale : '';
            _cachedAiEngineSource = rawEngine is String ? rawEngine : 'flash';

            if (!mounted) return;
            setState(() {
              _aiSuggestedRoute = spots;
              _aiRationale = _cachedAiRationale!;
              _aiEngineSource = _cachedAiEngineSource!;
              _isLoadingAiRoute = false;
            });
            return;
          }
        }
      } catch (e) {
        debugPrint('Cache read error: $e');
      }
    }

    // 3. Otherwise (isShuffle == true or cache miss), generate fresh AI suggestions
    if (!mounted) return;
    setState(() => _isLoadingAiRoute = true);

    try {
      final allSpots = await SpotService().getVerifiedSpots();
      // Filter candidates for single traveler (solo capacity >= 1 and not a tourist trap)
      final soloEligible = allSpots.where((s) {
        final remaining = s.hourlyLimit - s.currentVisitors;
        return !s.isTouristTrap && remaining >= 1;
      }).toList();

      if (soloEligible.isEmpty) {
        if (!mounted) return;
        setState(() {
          _aiSuggestedRoute = [];
          _aiRationale =
              'No uncrowded community spots currently available for solo trips.';
          _isLoadingAiRoute = false;
        });
        return;
      }

      final tags = _userProfile?.tags ?? ['Neighborhood Lover'];
      final name = _userProfile?.name ?? 'Traveler';

      final result = await _geminiService.generatePersonalizedCommunityRoute(
        spots: soloEligible,
        userTags: tags,
        userName: name,
      );

      final routeSpots = <SpotCard>[];
      for (final id in result.spotIds) {
        final match = soloEligible.firstWhere(
          (s) => s.id == id,
          orElse: () => soloEligible.first,
        );
        if (!routeSpots.any((s) => s.id == match.id)) {
          routeSpots.add(match);
        }
      }

      for (final s in soloEligible) {
        if (routeSpots.length >= 3) break;
        if (!routeSpots.any((existing) => existing.id == s.id)) {
          routeSpots.add(s);
        }
      }

      // Update in-memory session cache
      _cachedAiRoute = routeSpots;
      _cachedAiRationale = result.rationale;
      _cachedAiEngineSource = result.engineSource;

      // Update persistent Hive storage
      try {
        final box = Hive.box(OfflineService.boxName);
        final serialized = jsonEncode(
          routeSpots.map((s) => {'id': s.id, ...s.toMap()}).toList(),
        );
        await box.put(_hiveAiRouteKey, serialized);
        await box.put(_hiveAiRationaleKey, result.rationale);
        await box.put(_hiveAiEngineKey, result.engineSource);
      } catch (e) {
        debugPrint('Failed to save AI route to Hive: $e');
      }

      if (!mounted) return;
      setState(() {
        _aiSuggestedRoute = routeSpots;
        _aiRationale = result.rationale;
        _aiEngineSource = result.engineSource;
        _isLoadingAiRoute = false;
      });
    } catch (e) {
      debugPrint('Error loading AI route: $e');
      if (mounted) {
        setState(() => _isLoadingAiRoute = false);
      }
    }
  }

  void _swapRouteSpot(int index) {
    if (index < 0 || index >= _matchedRoute.length) return;
    final currentSpot = _matchedRoute[index];
    final activeIds = _matchedRoute.map((s) => s.id).toSet();

    var candidates = _uncrowdedPool.where((s) {
      final remainingCapacity = s.hourlyLimit - s.currentVisitors;
      return !activeIds.contains(s.id) &&
          !s.isTouristTrap &&
          remainingCapacity >= _groupSize;
    }).toList();

    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No other quiet spots matching your group size. You can pick from the crowded list below.',
          ),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    candidates.sort((a, b) {
      final overlapA =
          a.vibeTags.where((t) => _selectedVibes.contains(t)).length;
      final overlapB =
          b.vibeTags.where((t) => _selectedVibes.contains(t)).length;
      if (overlapB != overlapA) return overlapB.compareTo(overlapA);

      final ratioA =
          a.hourlyLimit > 0 ? a.currentVisitors / a.hourlyLimit : 1.0;
      final ratioB =
          b.hourlyLimit > 0 ? b.currentVisitors / b.hourlyLimit : 1.0;
      return ratioA.compareTo(ratioB);
    });

    final replacement = candidates.first;

    setState(() {
      _matchedRoute[index] = replacement;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Swapped stop ${index + 1} to ${replacement.spotName}'),
        duration: const Duration(seconds: 2),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            if (!mounted) return;
            setState(() {
              _matchedRoute[index] = currentSpot;
            });
          },
        ),
      ),
    );
  }

  Future<void> _startTripWithSpots(
    List<SpotCard> spots, {
    required bool isAiRoute,
  }) async {
    if (spots.isEmpty || widget.onStartWalk == null) return;
    if (isAiRoute && _isStartingAiWalk) return;
    if (!isAiRoute && _isStartingWalk) return;

    setState(() {
      if (isAiRoute) {
        _isStartingAiWalk = true;
      } else {
        _isStartingWalk = true;
      }
    });

    try {
      final updatedSpots = <SpotCard>[];
      for (final spot in spots) {
        final result = await _crowdService.checkInToSpot(spot.id);
        if (result.success) {
          updatedSpots.add(
            SpotCard(
              id: spot.id,
              state: spot.state,
              mapsLink: spot.mapsLink,
              infoParagraph: spot.infoParagraph,
              photoUrls: spot.photoUrls,
              spotName: spot.spotName,
              openHours: spot.openHours,
              practicalTips: spot.practicalTips,
              greetingCard: spot.greetingCard,
              isTouristTrap: spot.isTouristTrap,
              hourlyLimit: spot.hourlyLimit,
              currentVisitors: result.updatedVisitors,
              vibeTags: spot.vibeTags,
              isVerified: spot.isVerified,
            ),
          );
        } else {
          updatedSpots.add(spot);
        }
      }

      if (!mounted) return;

      NotificationService().showLiveWalkNotification(
        stopCount: updatedSpots.length,
        firstStopName:
            updatedSpots.isNotEmpty ? updatedSpots.first.spotName : 'First Stop',
      );

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Checked into ${updatedSpots.length} stops! Trip started in Pocket Guide.',
          ),
          duration: const Duration(seconds: 2),
          backgroundColor: Colors.teal.shade800,
        ),
      );

      widget.onStartWalk!(updatedSpots);
    } finally {
      if (mounted) {
        setState(() {
          if (isAiRoute) {
            _isStartingAiWalk = false;
          } else {
            _isStartingWalk = false;
          }
        });
      }
    }
  }

  Future<void> _handleStartWalk() async {
    await _startTripWithSpots(_matchedRoute, isAiRoute: false);
  }

  Future<void> _generateRankedRoute() async {
    setState(() {
      _isLoading = true;
      _hasGenerated = true;
      _matchedRoute = [];
      _crowdedOrTrapSpots = [];
    });

    final allSpots = await SpotService().getVerifiedSpots();

    final sortedSpots = List<SpotCard>.from(allSpots)
      ..sort((a, b) {
        final scoreA = _selectedVibes.isEmpty
            ? 0
            : a.vibeTags.where((tag) => _selectedVibes.contains(tag)).length;
        final scoreB = _selectedVibes.isEmpty
            ? 0
            : b.vibeTags.where((tag) => _selectedVibes.contains(tag)).length;

        if (scoreB != scoreA) {
          return scoreB.compareTo(scoreA);
        }

        final ratioA =
        a.hourlyLimit > 0 ? a.currentVisitors / a.hourlyLimit : 1.0;
        final ratioB =
        b.hourlyLimit > 0 ? b.currentVisitors / b.hourlyLimit : 1.0;
        return ratioA.compareTo(ratioB);
      });

    final uncrowdedValid = <SpotCard>[];
    final crowdedOrTraps = <SpotCard>[];

    for (final spot in sortedSpots) {
      final remainingCapacity = spot.hourlyLimit - spot.currentVisitors;
      if (spot.isTouristTrap || remainingCapacity < _groupSize) {
        crowdedOrTraps.add(spot);
      } else {
        uncrowdedValid.add(spot);
      }
    }

    if (!mounted) return;
    setState(() {
      _uncrowdedPool = uncrowdedValid;
      _matchedRoute = uncrowdedValid.take(_stopCount).toList();
      _crowdedOrTrapSpots = crowdedOrTraps;
      _isLoading = false;
    });
  }

  void _addCrowdedSpotToRoute(SpotCard spot) {
    setState(() {
      _crowdedOrTrapSpots.removeWhere((s) => s.id == spot.id);
      _matchedRoute.add(spot);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${spot.spotName} added to your route.'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String _crowdStatusLabel(SpotCard spot) {
    if (spot.isTouristTrap) {
      return 'Tourist Hotspot';
    }
    final slotsLeft = spot.hourlyLimit - spot.currentVisitors;
    if (slotsLeft <= 0) {
      return 'Full (${spot.currentVisitors}/${spot.hourlyLimit})';
    }
    return 'Only $slotsLeft slot(s) left';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Match Your Vibe'),
        actions: [
          if (widget.onOpenProfile != null)
            IconButton(
              icon: const Icon(Icons.account_circle),
              onPressed: widget.onOpenProfile,
              tooltip: 'Traveler Profile',
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              const Icon(Icons.tune, size: 20, color: Colors.teal),
              const SizedBox(width: 8),
              const Text(
                'Custom Route Builder',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Group Size (Crowd-Cap Check)',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [1, 2, 3, 4].map((count) {
              return ChoiceChip(
                label: Text(count == 1 ? 'Solo (1)' : '$count Travelers'),
                selected: _groupSize == count,
                onSelected: (_) {
                  setState(() => _groupSize = count);
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          const Text(
            'Select Your Interests',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _availableVibes.map((vibe) {
              final isSelected = _selectedVibes.contains(vibe);
              return FilterChip(
                label: Text(vibe),
                selected: isSelected,
                onSelected: (selected) {
                  setState(() {
                    if (selected) {
                      _selectedVibes.add(vibe);
                    } else {
                      _selectedVibes.remove(vibe);
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          const Text(
            'Number of Stops (1 - 5)',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Slider(
                  value: _stopCount.toDouble(),
                  min: 1,
                  max: 5,
                  divisions: 4,
                  label: '$_stopCount Stops',
                  onChanged: (val) {
                    final intValue = val.round();
                    setState(() {
                      _stopCount = intValue;
                      _stopCountController.text = '$intValue';
                    });
                  },
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 58,
                child: TextField(
                  controller: _stopCountController,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    isDense: true,
                  ),
                  onChanged: (text) {
                    final val = int.tryParse(text.trim());
                    if (val != null &&
                        val >= 1 &&
                        val <= 5 &&
                        val != _stopCount) {
                      setState(() {
                        _stopCount = val;
                      });
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _isLoading ? null : _generateRankedRoute,
            icon: const Icon(Icons.route),
            label: Text('Build $_stopCount-Stop Uncrowded Route'),
          ),
          const SizedBox(height: 20),
          if (_isLoading)
            const Center(child: CircularProgressIndicator())
          else if (_hasGenerated) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Text(
                    'Recommended Uncrowded Route',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
                if (_matchedRoute.isNotEmpty && widget.onStartWalk != null)
                  FilledButton.tonalIcon(
                    onPressed: _isStartingWalk ? null : _handleStartWalk,
                    icon: _isStartingWalk
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.directions_walk, size: 18),
                    label:
                        Text(_isStartingWalk ? 'Checking In...' : 'Start Trip'),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (_matchedRoute.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'No uncrowded spots fit this group size right now. You can still pick from the crowded spots below.',
                ),
              )
            else
              ..._matchedRoute.asMap().entries.map((entry) {
                final stopIndex = entry.key + 1;
                final spot = entry.value;
                final slotsLeft = spot.hourlyLimit - spot.currentVisitors;
                final isCrowdedChoice =
                    spot.isTouristTrap || slotsLeft < _groupSize;

                return Card(
                  margin: const EdgeInsets.only(bottom: 14),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              radius: 14,
                              backgroundColor: isCrowdedChoice
                                  ? Colors.orange.shade700
                                  : Colors.teal.shade700,
                              child: Text(
                                '$stopIndex',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                spot.spotName,
                                maxLines: 2,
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
                                color: isCrowdedChoice
                                    ? Colors.orange.shade50
                                    : Colors.teal.shade50,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                isCrowdedChoice
                                    ? _crowdStatusLabel(spot)
                                    : '$slotsLeft slots left',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isCrowdedChoice
                                      ? Colors.orange.shade900
                                      : Colors.teal.shade900,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          spot.infoParagraph,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: spot.vibeTags.map((tag) {
                            final isMatch = _selectedVibes.contains(tag);
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: isMatch
                                    ? Colors.teal.shade100
                                    : Colors.grey.shade200,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                tag,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: isMatch
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                  color: isMatch
                                      ? Colors.teal.shade900
                                      : Colors.black87,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.end,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => _swapRouteSpot(entry.key),
                              icon: const Icon(Icons.swap_horiz, size: 16),
                              label: const Text('Change Location'),
                            ),
                            TextButton.icon(
                              onPressed: () => _openMapsLink(spot.mapsLink),
                              icon: const Icon(Icons.directions, size: 18),
                              label: const Text('Preview in Maps'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
            if (_crowdedOrTrapSpots.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Divider(),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.groups_outlined,
                    size: 20,
                    color: Colors.orange.shade900,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Crowded & High-Footfall Areas',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'These spots exceed your group capacity or draw heavy tourist crowds. Tap "Add to Route" if you still want to include them.',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade700,
                ),
              ),
              const SizedBox(height: 12),
              ..._crowdedOrTrapSpots.map((spot) {
                return Card(
                  color: Colors.orange.shade50.withAlpha(90),
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                spot.spotName,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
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
                                color: Colors.orange.shade100,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                _crowdStatusLabel(spot),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.orange.shade900,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          spot.infoParagraph,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: spot.vibeTags.map((tag) {
                            final isMatch = _selectedVibes.contains(tag);
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: isMatch
                                    ? Colors.orange.shade200
                                    : Colors.grey.shade200,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                tag,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: isMatch
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                  color: Colors.black87,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.end,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => _addCrowdedSpotToRoute(spot),
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text('Add to Route'),
                            ),
                            TextButton.icon(
                              onPressed: () => _openMapsLink(spot.mapsLink),
                              icon: const Icon(Icons.directions, size: 18),
                              label: const Text('Preview in Maps'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ],
          const SizedBox(height: 24),
          const Divider(thickness: 1.5),
          const SizedBox(height: 16),
          _buildAiSuggestedSection(),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildAiSuggestedSection() {
    final travelerName = _userProfile?.name.trim().isNotEmpty == true
        ? _userProfile!.name
        : 'You';
    final userTags = _userProfile?.tags ?? [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'AI Suggested Route for $travelerName',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Curated community spots matched to your traveler profile',
                    style: TextStyle(fontSize: 13, color: Colors.black54),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.badgeBackground(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.badgeBorder(context)),
                  ),
                  child: Text(
                    'Solo Route (1 Traveler)',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.badgeText(context),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: _aiEngineSource == 'nano'
                        ? (AppTheme.isDark(context)
                            ? const Color(0xFF3E2723)
                            : Colors.amber.shade50)
                        : (AppTheme.isDark(context)
                            ? const Color(0xFF0D2538)
                            : Colors.blue.shade50),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _aiEngineSource == 'nano' ? 'Nano Edge' : 'Flash AI',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: _aiEngineSource == 'nano'
                          ? (AppTheme.isDark(context)
                              ? const Color(0xFFFFB74D)
                              : Colors.amber.shade900)
                          : (AppTheme.isDark(context)
                              ? const Color(0xFF90CAF9)
                              : Colors.blue.shade900),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        if (userTags.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: userTags.map((tag) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.badgeBackground(context),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '#$tag',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.badgeText(context),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
        if (_isLoadingAiRoute)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Column(
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 10),
                  Text('AI is matching community spots to your profile...'),
                ],
              ),
            ),
          )
        else if (_aiSuggestedRoute.isNotEmpty) ...[
          if (_aiRationale.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.highlightContainer(context),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.badgeBorder(context)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.auto_awesome, size: 18, color: AppTheme.badgeText(context)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _aiRationale,
                      style: TextStyle(
                        fontSize: 13,
                        fontStyle: FontStyle.italic,
                        color: AppTheme.highlightText(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          ..._aiSuggestedRoute.asMap().entries.map((entry) {
            final stopIndex = entry.key + 1;
            final spot = entry.value;
            final slotsLeft = spot.hourlyLimit - spot.currentVisitors;

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 13,
                          backgroundColor: Colors.teal.shade700,
                          child: Text(
                            '$stopIndex',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            spot.spotName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.teal.shade50,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '$slotsLeft slots left',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.teal.shade900,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      spot.infoParagraph,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                    if (spot.practicalTips.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Tip: ${spot.practicalTips}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: spot.vibeTags.map((tag) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade200,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            tag,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.black87,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () => _openMapsLink(spot.mapsLink),
                        icon: const Icon(Icons.directions, size: 16),
                        label: const Text('Preview in Maps'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _isStartingAiWalk
                      ? null
                      : () => _startTripWithSpots(
                            _aiSuggestedRoute,
                            isAiRoute: true,
                          ),
                  icon: _isStartingAiWalk
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.directions_walk, size: 18),
                  label: Text(
                    _isStartingAiWalk ? 'Checking In...' : 'Start Trip',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: _isLoadingAiRoute
                    ? null
                    : () => _loadAiSuggestedRoute(isShuffle: true),
                icon: const Icon(Icons.shuffle, size: 18),
                label: const Text('Shuffle'),
              ),
            ],
          ),
        ] else ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const Text(
                    'No community spots currently match your profile tags for a solo trip.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () => _loadAiSuggestedRoute(isShuffle: true),
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('Retry AI Matching'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}