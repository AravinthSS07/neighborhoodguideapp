import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/spot_card.dart';
import '../services/location_service.dart';
import '../services/offline_service.dart';
import '../services/photo_helper.dart';
import '../services/spot_service.dart';

class DiscoverScreen extends StatefulWidget {
  final ValueChanged<List<SpotCard>> onOpenWalkWithSpots;

  const DiscoverScreen({super.key, required this.onOpenWalkWithSpots});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final LocationService _locationService = LocationService();
  final OfflineService _offlineService = OfflineService();

  List<SpotCard> _allSpots = [];
  String _activeState = 'Dadra and Nagar Haveli and Daman and Diu';
  String _locationStatus = 'Detecting your live GPS location...';
  bool _isGpsLocked = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _initLocationAndSpots();
  }

  Future<void> _initLocationAndSpots() async {
    setState(() => _isLoading = true);

    final locationFuture = _locationService.detectCurrentUserState();
    final spotsFuture = _fetchSpotsWithOfflineFallback();

    final results = await Future.wait([locationFuture, spotsFuture]);
    if (!mounted) return;

    final locResult = results[0] as UserLocationResult;
    final spots = results[1] as List<SpotCard>;

    setState(() {
      _activeState = locResult.state;
      _locationStatus = locResult.statusNote;
      _isGpsLocked = locResult.isFromGps;
      _allSpots = spots;
      _isLoading = false;
    });
  }

  Future<List<SpotCard>> _fetchSpotsWithOfflineFallback() async {
    try {
      return await SpotService()
          .getVerifiedSpots()
          .timeout(const Duration(seconds: 6));
    } catch (_) {
      final cached = _offlineService.loadOfflineWalk();
      if (cached != null) {
        return cached.backupPool.isNotEmpty
            ? cached.backupPool
            : cached.activeRoute;
      }
      return const [];
    }
  }

  Future<void> _refreshGpsOnly() async {
    setState(() => _locationStatus = 'Refreshing GPS location...');
    final loc = await _locationService.detectCurrentUserState();
    if (!mounted) return;
    setState(() {
      _activeState = loc.state;
      _locationStatus = loc.statusNote;
      _isGpsLocked = loc.isFromGps;
    });
  }

  Future<void> _openMapsLink(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open Google Maps link.'),
          duration: Duration(seconds: 5),
        ),
      );
    }
  }

  void _startWalkFromSpot(SpotCard featuredSpot, List<SpotCard> pool) {
    final companions = pool
        .where(
          (s) =>
      s.id != featuredSpot.id &&
          !s.isTouristTrap &&
          s.currentVisitors < s.hourlyLimit,
    )
        .take(2)
        .toList();

    widget.onOpenWalkWithSpots([featuredSpot, ...companions]);
  }

  Widget _buildSpotCard(SpotCard spot, List<SpotCard> walkPool) {
    final isFull = spot.currentVisitors >= spot.hourlyLimit;
    final lang = LocationService.primaryLanguageForState(spot.state);

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (spot.photoUrls.isNotEmpty)
            PhotoHelper.buildPhotoWidget(
              spot.photoUrls.first,
              height: 155,
            ),
          Padding(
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
                        color: isFull
                            ? Colors.orange.shade50
                            : Colors.teal.shade50,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        isFull
                            ? 'Full'
                            : '${spot.currentVisitors}/${spot.hourlyLimit}',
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
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.teal.shade50,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${spot.state} • $lang',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.teal.shade900,
                        ),
                      ),
                    ),
                    if (spot.openHours.isNotEmpty)
                      Text(
                        '• ${spot.openHours}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade700,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  spot.infoParagraph,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
                if (spot.vibeTags.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: spot.vibeTags
                        .map(
                          (tag) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade200,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          tag,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    )
                        .toList(),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () => _startWalkFromSpot(spot, walkPool),
                      icon: const Icon(Icons.directions_walk, size: 18),
                      label: const Text('Open in Pocket Guide'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _openMapsLink(spot.mapsLink),
                      icon: const Icon(Icons.directions, size: 18),
                      label: const Text('Maps'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nearbySpots = _allSpots
        .where(
          (s) =>
      LocationService.normalizeStateName(s.state) ==
          LocationService.normalizeStateName(_activeState),
    )
        .toList();

    final otherStateSpots = _allSpots
        .where(
          (s) =>
      LocationService.normalizeStateName(s.state) !=
          LocationService.normalizeStateName(_activeState),
    )
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Explore Local Gems'),
        actions: [
          IconButton(
            icon: const Icon(Icons.my_location),
            onPressed: _refreshGpsOnly,
            tooltip: 'Detect Live GPS State',
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _initLocationAndSpots,
            tooltip: 'Refresh Spots',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Active GPS / Region Selector Card
          Container(
            padding: const EdgeInsets.all(12),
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
                    Icon(
                      _isGpsLocked
                          ? Icons.gps_fixed
                          : Icons.location_searching,
                      size: 16,
                      color: Colors.teal.shade800,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _locationStatus,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.teal.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _activeState,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Current State / Region Filter',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: LocationService.indianStatesAndUTs.map((state) {
                    return DropdownMenuItem<String>(
                      value: state,
                      child: Text(
                        state,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() {
                        _activeState = value;
                        _isGpsLocked = false;
                        _locationStatus = 'Viewing region • $value';
                      });
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Section 1: Nearby / Within User's Current State
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Near You in $_activeState',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                '${nearbySpots.length} spots',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.teal.shade800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (nearbySpots.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'No local gems added in $_activeState yet. Tap "Add Gem" to submit the first spot here, or browse other states below!',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade800,
                ),
              ),
            )
          else
            ...nearbySpots.map(
                  (spot) => _buildSpotCard(spot, nearbySpots),
            ),

          // Section 2: Other Spots Across India
          if (otherStateSpots.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Text(
                    'Explore Other States',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  '${otherStateSpots.length} spots',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade700,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Hidden neighborhood spots curated by locals outside $_activeState.',
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 10),
            ...otherStateSpots.map(
                  (spot) => _buildSpotCard(spot, otherStateSpots),
            ),
          ],
        ],
      ),
    );
  }
}