import 'package:flutter/material.dart';
import '../models/spot_card.dart';
import '../services/spot_service.dart';

class MatchVibeScreen extends StatefulWidget {
  const MatchVibeScreen({super.key});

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

  final Set<String> _selectedVibes = {'Street Food', 'Local Crafts'};
  List<SpotCard> _matchedSpots = [];
  bool _isLoading = false;
  bool _hasSearched = false;

  Future<void> _generateRoute() async {
    setState(() {
      _isLoading = true;
      _hasSearched = true;
    });

    final allSpots = await SpotService().getVerifiedSpots();
    final filtered = allSpots.where((spot) {
      if (spot.currentVisitors >= spot.hourlyLimit) return false;
      if (_selectedVibes.isEmpty) return true;
      return spot.vibeTags.any((tag) => _selectedVibes.contains(tag));
    }).toList();

    if (!mounted) return;
    setState(() {
      _matchedSpots = (filtered.isNotEmpty ? filtered : allSpots).take(3).toList();
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Match Your Vibe')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Pick your travel interests',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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
          FilledButton.icon(
            onPressed: _isLoading ? null : _generateRoute,
            icon: const Icon(Icons.route),
            label: const Text('Generate Uncrowded Route'),
          ),
          const SizedBox(height: 20),
          if (_isLoading)
            const Center(child: CircularProgressIndicator())
          else if (_hasSearched && _matchedSpots.isEmpty)
            const Center(
              child: Text('No spots matched right now. Try selecting more vibes.'),
            )
          else
            ..._matchedSpots.asMap().entries.map((entry) {
              final stopNumber = entry.key + 1;
              final spot = entry.value;
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 14,
                            backgroundColor: Colors.teal.shade100,
                            child: Text(
                              '$stopNumber',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: Colors.teal.shade900,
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
                          Text(
                            '${spot.currentVisitors}/${spot.hourlyLimit}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.teal.shade800,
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
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}