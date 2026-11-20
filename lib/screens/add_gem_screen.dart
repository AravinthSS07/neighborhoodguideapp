import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/spot_card.dart';
import '../services/location_service.dart';
import '../services/photo_helper.dart';
import '../services/spot_service.dart';

class AddGemScreen extends StatefulWidget {
  final VoidCallback? onOpenProfile;

  const AddGemScreen({super.key, this.onOpenProfile});

  @override
  State<AddGemScreen> createState() => _AddGemScreenState();
}

class _AddGemScreenState extends State<AddGemScreen> {
  final _formKey = GlobalKey<FormState>();
  final _spotNameController = TextEditingController();
  final _openHoursController = TextEditingController();
  final _mapsLinkController = TextEditingController();
  final _paragraphController = TextEditingController();

  String _selectedState = 'Dadra and Nagar Haveli and Daman and Diu';

  final List<String> _availableVibes = const [
    'Street Food',
    'Local Coffee',
    'Local Crafts',
    'Heritage',
    'Quiet Walk',
    'Slow Pace',
  ];

  final Set<String> _selectedVibes = {};
  final List<String> _encodedPhotos = [];
  bool _isSubmitting = false;
  SpotCard? _submittedPreview;

  bool _isValidMapsUrl(String input) {
    final uri = Uri.tryParse(input.trim());
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) return false;
    final host = uri.host.toLowerCase();
    return host.contains('google.') ||
        host.contains('goo.gl') ||
        host.contains('maps.app');
  }

  Future<void> _addPhoto(ImageSource source) async {
    if (_encodedPhotos.length >= 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Maximum 2 street photos allowed per spot.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    try {
      final base64Photo =
      await PhotoHelper.pickAndCompressPhoto(source: source);
      if (base64Photo != null && mounted) {
        setState(() {
          _encodedPhotos.add(base64Photo);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString()),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  Future<void> _submitSpot() async {
    if (!_formKey.currentState!.validate()) return;

    if (_selectedVibes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select at least 1 vibe for this place.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final draftSpot = SpotCard(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      state: _selectedState,
      mapsLink: _mapsLinkController.text.trim(),
      infoParagraph: _paragraphController.text.trim(),
      photoUrls: List<String>.from(_encodedPhotos),
      spotName: _spotNameController.text.trim(),
      openHours: _openHoursController.text.trim(),
      practicalTips: 'Verifying practical tips...',
      greetingCard: 'Namaste!',
      vibeTags: _selectedVibes.toList(),
    );

    try {
      final verifiedSpot = await SpotService().submitNewSpot(draftSpot);
      if (!mounted) return;

      _spotNameController.clear();
      _openHoursController.clear();
      _mapsLinkController.clear();
      _paragraphController.clear();
      setState(() {
        _selectedVibes.clear();
        _encodedPhotos.clear();
        _isSubmitting = false;
        _submittedPreview = verifiedSpot;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Verification & submission failed: $e'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  void _resetToForm() {
    setState(() {
      _submittedPreview = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Verified local gem saved!'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  void dispose() {
    _spotNameController.dispose();
    _openHoursController.dispose();
    _mapsLinkController.dispose();
    _paragraphController.dispose();
    super.dispose();
  }

  Widget _buildPreviewCard(SpotCard spot) {
    final localLang = LocationService.primaryLanguageForState(spot.state);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                spot.isTouristTrap
                    ? Icons.warning_amber_rounded
                    : Icons.verified,
                color: spot.isTouristTrap
                    ? Colors.orange.shade800
                    : Colors.teal.shade700,
                size: 24,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'AI-Verified Spot Card',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            clipBehavior: Clip.antiAlias,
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
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: spot.isTouristTrap
                                  ? Colors.orange.shade50
                                  : Colors.teal.shade50,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              spot.isTouristTrap
                                  ? 'Flagged as Tourist Trap'
                                  : 'Verified in ${spot.state}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: spot.isTouristTrap
                                    ? Colors.orange.shade900
                                    : Colors.teal.shade900,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade200,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Language: $localLang',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        spot.spotName,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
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
                              spot.openHours,
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        spot.infoParagraph,
                        style: const TextStyle(fontSize: 14),
                      ),
                      if (spot.practicalTips.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Tip: ${spot.practicalTips}',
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
                            borderRadius: BorderRadius.circular(8),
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
                                  spot.greetingCard,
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
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade200,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                tag,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          )
                              .toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _resetToForm,
            icon: const Icon(Icons.check),
            label: const Text('Done & Add Another'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mappedLanguage =
    LocationService.primaryLanguageForState(_selectedState);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Add a Local Gem'),
        actions: [
          if (widget.onOpenProfile != null)
            IconButton(
              icon: const Icon(Icons.account_circle),
              onPressed: widget.onOpenProfile,
              tooltip: 'Traveler Profile',
            ),
        ],
      ),
      body: _submittedPreview != null
          ? _buildPreviewCard(_submittedPreview!)
          : SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Region & Local Language',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _selectedState,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Select State / Union Territory',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.map_outlined),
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
                    setState(() => _selectedState = value);
                  }
                },
              ),
              const SizedBox(height: 6),
              Text(
                'Local phrases & greetings will automatically use: $mappedLanguage',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.teal.shade800,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Place Details',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _spotNameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Name of the Place',
                  hintText: 'e.g., Corner Filter Coffee & Bajji Stall',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.storefront_outlined),
                ),
                validator: (value) {
                  if (value == null || value.trim().length < 3) {
                    return 'Please enter the name of the place';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _openHoursController,
                decoration: const InputDecoration(
                  labelText: 'Working Hours',
                  hintText: 'e.g., 4:30 PM - 8:30 PM (Closed Sundays)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.access_time),
                ),
                validator: (value) {
                  if (value == null || value.trim().length < 4) {
                    return 'Please enter working hours';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _mapsLinkController,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Google Maps Link',
                  hintText: 'https://maps.app.goo.gl/...',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please paste a Google Maps link';
                  }
                  if (!_isValidMapsUrl(value)) {
                    return 'Enter a valid Google Maps URL';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _paragraphController,
                maxLines: 4,
                maxLength: 320,
                decoration: const InputDecoration(
                  labelText: 'Short Info Paragraph (3 to 4 lines)',
                  hintText:
                  'What makes this spot special, what to order, and best time to visit...',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
                validator: (value) {
                  if (value == null || value.trim().length < 20) {
                    return 'Add at least 20 characters describing this spot';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              const Text(
                'Kind of Vibe (Select up to 3)',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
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
                          if (_selectedVibes.length < 3) {
                            _selectedVibes.add(vibe);
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'You can pick up to 3 vibes.',
                                ),
                                duration: Duration(seconds: 2),
                              ),
                            );
                          }
                        } else {
                          _selectedVibes.remove(vibe);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Street Photos (${_encodedPhotos.length}/2)',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _addPhoto(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library, size: 18),
                        label: const Text('Gallery'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => _addPhoto(ImageSource.camera),
                        icon: const Icon(Icons.camera_alt, size: 18),
                        label: const Text('Camera'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_encodedPhotos.isNotEmpty)
                SizedBox(
                  height: 120,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _encodedPhotos.length,
                    separatorBuilder: (_, __) =>
                    const SizedBox(width: 12),
                    itemBuilder: (context, index) {
                      return Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: PhotoHelper.buildPhotoWidget(
                              _encodedPhotos[index],
                              height: 120,
                              width: 140,
                            ),
                          ),
                          Positioned(
                            top: 4,
                            right: 4,
                            child: GestureDetector(
                              onTap: () {
                                setState(
                                      () => _encodedPhotos.removeAt(index),
                                );
                              },
                              child: const CircleAvatar(
                                radius: 12,
                                backgroundColor: Colors.black54,
                                child: Icon(
                                  Icons.close,
                                  size: 14,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _isSubmitting ? null : _submitSpot,
                icon: _isSubmitting
                    ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : const Icon(Icons.verified_outlined),
                label: Text(
                  _isSubmitting
                      ? 'Verifying & Saving...'
                      : 'Verify & Submit Local Gem',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}