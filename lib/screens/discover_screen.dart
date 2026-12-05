import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/spot_card.dart';
import '../models/user_profile.dart';
import '../mock/sample_spots.dart';
import '../services/gemini_service.dart';
import '../services/location_service.dart';
import '../services/offline_service.dart';
import '../services/photo_helper.dart';
import '../services/spot_service.dart';
import '../services/user_service.dart';
import '../theme/app_theme.dart';

class DiscoverScreen extends StatefulWidget {
  final ValueChanged<List<SpotCard>> onOpenWalkWithSpots;
  final VoidCallback? onOpenProfile;

  const DiscoverScreen({
    super.key,
    required this.onOpenWalkWithSpots,
    this.onOpenProfile,
  });

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen>
    with WidgetsBindingObserver {
  final LocationService _locationService = LocationService();
  final OfflineService _offlineService = OfflineService();
  final GeminiService _geminiService = GeminiService();

  /// Volatile in-memory session cache for AI suggestions. Cleared immediately on app close/detach.
  static final Map<String, List<SpotCard>> _sessionAiSpotsCache = {};

  List<SpotCard> _allSpots = [];
  List<SpotCard> _aiSuggestedSpots = [];
  UserProfile? _userProfile;
  String _activeState = 'Dadra and Nagar Haveli and Daman and Diu';
  String _locationStatus = 'Detecting your live GPS location...';
  bool _isGpsLocked = false;
  bool _isLoading = true;
  bool _isLoadingAiSpots = false;
  int _shuffleSeed = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadUserProfile();
    _initLocationAndSpots();
  }

  void _loadUserProfile() {
    _userProfile = UserService().getProfile();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // When the application is detached, closing, or quitting, release RAM immediately
    if (state == AppLifecycleState.detached) {
      _sessionAiSpotsCache.clear();
    }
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

    _fetchAiSpotsForState(_activeState);
  }

  Future<void> _fetchAiSpotsForState(
    String state, {
    bool isShuffle = false,
  }) async {
    _loadUserProfile();
    final userTags = _userProfile?.tags ?? const <String>[];
    final tagsKey = userTags.join('_');
    final cacheKey = '${LocationService.normalizeStateName(state)}_$tagsKey';

    // If not explicitly shuffling, serve directly from RAM cache if already present
    if (!isShuffle &&
        _sessionAiSpotsCache.containsKey(cacheKey) &&
        _sessionAiSpotsCache[cacheKey]!.isNotEmpty) {
      setState(() {
        _aiSuggestedSpots = _sessionAiSpotsCache[cacheKey]!;
        _isLoadingAiSpots = false;
      });
      return;
    }

    if (_isLoadingAiSpots) return;
    setState(() {
      _isLoadingAiSpots = true;
      if (isShuffle) _shuffleSeed++;
    });

    try {
      final aiSpots = await _geminiService.generateTouristSpotsForState(
        state: state,
        count: 4,
        seed: _shuffleSeed,
        userTags: userTags,
        userName: _userProfile?.name,
      );
      if (!mounted) return;

      // Store in volatile session RAM cache
      _sessionAiSpotsCache[cacheKey] = aiSpots;

      setState(() {
        _aiSuggestedSpots = aiSpots;
        _isLoadingAiSpots = false;
      });
    } catch (_) {
      if (!mounted) return;
      // Resilient fallback: Provide verified community spots if AI cloud service times out or is offline
      final fallbackSpots = mockSampleSpots
          .where((s) => !s.isTouristTrap)
          .take(4)
          .toList();
      setState(() {
        _aiSuggestedSpots = _aiSuggestedSpots.isNotEmpty
            ? _aiSuggestedSpots
            : fallbackSpots;
        _isLoadingAiSpots = false;
      });
    }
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
                            ? (AppTheme.isDark(context)
                                ? const Color(0xFF3E2723)
                                : Colors.orange.shade50)
                            : AppTheme.badgeBackground(context),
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
                              ? (AppTheme.isDark(context)
                                  ? const Color(0xFFFFB74D)
                                  : Colors.orange.shade900)
                              : AppTheme.badgeText(context),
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
                        color: AppTheme.badgeBackground(context),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${spot.state} • $lang',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.badgeText(context),
                        ),
                      ),
                    ),
                    if (spot.openHours.isNotEmpty)
                      Text(
                        '• ${spot.openHours}',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.subtleText(context),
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
                          color: AppTheme.softContainer(context),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          tag,
                          style: TextStyle(
                            fontSize: 11,
                            color: AppTheme.isDark(context)
                                ? const Color(0xFFD4E0E0)
                                : Colors.black87,
                          ),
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Explore Local Gems'),
        actions: [
          if (widget.onOpenProfile != null)
            IconButton(
              icon: const Icon(Icons.account_circle),
              onPressed: widget.onOpenProfile,
              tooltip: 'Traveler Profile',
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
                    color: AppTheme.badgeBackground(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.badgeBorder(context)),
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
                            color: AppTheme.badgeText(context),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _locationStatus,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.badgeText(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: _activeState,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'Current State / Region Filter',
                          filled: true,
                          fillColor: AppTheme.isDark(context)
                              ? const Color(0xFF1E2A2A)
                              : Colors.white,
                          border: const OutlineInputBorder(),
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
                              _aiSuggestedSpots = [];
                            });
                            _fetchAiSpotsForState(value);
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // Section 1: Local Verified Gems in Current State
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Local Gems in $_activeState',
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
                if (nearbySpots.isNotEmpty)
                  ...nearbySpots.map(
                    (spot) => _buildSpotCard(spot, nearbySpots),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.softContainer(context),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'No community gems submitted for $_activeState yet. Be the first to add one in "Add Gem"!',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.subtleText(context),
                      ),
                    ),
                  ),

                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 12),

                // Section 2: AI Highlights in Current State (Personalized to User Tags)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Icon(
                            Icons.auto_awesome,
                            size: 18,
                            color: Colors.teal.shade800,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _userProfile?.name.isNotEmpty == true
                                  ? 'Curated for ${_userProfile!.name} in $_activeState'
                                  : 'AI Highlights in $_activeState',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _isLoadingAiSpots
                          ? null
                          : () => _fetchAiSpotsForState(
                                _activeState,
                                isShuffle: true,
                              ),
                      icon: const Icon(Icons.shuffle, size: 16),
                      label: const Text('Shuffle Spots'),
                    ),
                  ],
                ),
                if (_userProfile != null && _userProfile!.tags.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          'Matched to:',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade700,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                      ..._userProfile!.tags.map(
                        (tag) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.badgeBackground(context),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppTheme.badgeBorder(context)),
                          ),
                          child: Text(
                            '#$tag',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.badgeText(context),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                if (_isLoadingAiSpots)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 36),
                    child: Column(
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 12),
                        Text(
                          'Gemini is discovering tourist highlights in $_activeState...',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ],
                    ),
                  )
                else if (_aiSuggestedSpots.isNotEmpty)
                  ..._aiSuggestedSpots.map(
                    (spot) => _buildSpotCard(spot, _aiSuggestedSpots),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: OutlinedButton.icon(
                        onPressed: () => _fetchAiSpotsForState(_activeState),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Load AI Highlights'),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}