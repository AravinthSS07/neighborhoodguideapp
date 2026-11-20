import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/spot_card.dart';
import '../services/crowd_service.dart';
import '../services/notification_service.dart';
import '../services/spot_service.dart';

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

  @override
  void initState() {
    super.initState();
    _stopCountController = TextEditingController(text: '$_stopCount');
  }

  @override
  void dispose() {
    _stopCountController.dispose();
    super.dispose();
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

  Future<void> _handleStartWalk() async {
    if (_matchedRoute.isEmpty || widget.onStartWalk == null || _isStartingWalk) return;

    setState(() => _isStartingWalk = true);

    try {
      final updatedSpots = <SpotCard>[];
      for (final spot in _matchedRoute) {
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
        setState(() => _isStartingWalk = false);
      }
    }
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
        ],
      ),
    );
  }
}