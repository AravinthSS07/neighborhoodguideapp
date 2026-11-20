import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

class UserLocationResult {
  final String state;
  final String? city;
  final bool isFromGps;
  final String statusNote;

  const UserLocationResult({
    required this.state,
    this.city,
    required this.isFromGps,
    required this.statusNote,
  });
}

class LocationService {
  static const List<String> indianStatesAndUTs = [
    'Andhra Pradesh',
    'Arunachal Pradesh',
    'Assam',
    'Bihar',
    'Chhattisgarh',
    'Dadra and Nagar Haveli and Daman and Diu',
    'Delhi',
    'Goa',
    'Gujarat',
    'Haryana',
    'Himachal Pradesh',
    'Jammu and Kashmir',
    'Jharkhand',
    'Karnataka',
    'Kerala',
    'Ladakh',
    'Madhya Pradesh',
    'Maharashtra',
    'Manipur',
    'Meghalaya',
    'Mizoram',
    'Nagaland',
    'Odisha',
    'Puducherry',
    'Punjab',
    'Rajasthan',
    'Sikkim',
    'Tamil Nadu',
    'Telangana',
    'Tripura',
    'Uttar Pradesh',
    'Uttarakhand',
    'West Bengal',
  ];

  /// Deterministic State -> Primary Local Language mapping.
  static String primaryLanguageForState(String state) {
    final normalized = normalizeStateName(state);
    switch (normalized) {
      case 'Tamil Nadu':
      case 'Puducherry':
        return 'Tamil';
      case 'Delhi':
      case 'Uttar Pradesh':
      case 'Rajasthan':
      case 'Madhya Pradesh':
      case 'Bihar':
      case 'Haryana':
      case 'Himachal Pradesh':
      case 'Uttarakhand':
      case 'Jharkhand':
      case 'Chhattisgarh':
        return 'Hindi';
      case 'Gujarat':
        return 'Gujarati';
      case 'Dadra and Nagar Haveli and Daman and Diu':
        return 'Gujarati & Hindi';
      case 'Maharashtra':
        return 'Marathi';
      case 'Goa':
        return 'Konkani & Marathi';
      case 'Kerala':
        return 'Malayalam';
      case 'Karnataka':
        return 'Kannada';
      case 'Andhra Pradesh':
      case 'Telangana':
        return 'Telugu';
      case 'West Bengal':
      case 'Tripura':
        return 'Bengali';
      case 'Odisha':
        return 'Odia';
      case 'Punjab':
        return 'Punjabi';
      case 'Assam':
        return 'Assamese';
      default:
        return 'Hindi';
    }
  }

  /// Normalizes Android/iOS reverse-geocoded administrativeArea strings to our dropdown list.
  static String normalizeStateName(String raw) {
    final cleaned = raw.trim().toLowerCase();
    if (cleaned.isEmpty) return 'Tamil Nadu';

    if (cleaned.contains('dadra') ||
        cleaned.contains('nagar haveli') ||
        cleaned.contains('daman') ||
        cleaned.contains('diu')) {
      return 'Dadra and Nagar Haveli and Daman and Diu';
    }
    if (cleaned.contains('delhi')) return 'Delhi';
    if (cleaned.contains('pondicherry') || cleaned.contains('puducherry')) {
      return 'Puducherry';
    }
    if (cleaned.contains('orissa') || cleaned.contains('odisha')) {
      return 'Odisha';
    }
    if (cleaned.contains('uttaranchal') || cleaned.contains('uttarakhand')) {
      return 'Uttarakhand';
    }

    for (final state in indianStatesAndUTs) {
      if (state.toLowerCase() == cleaned ||
          cleaned.contains(state.toLowerCase())) {
        return state;
      }
    }
    return 'Tamil Nadu';
  }

  /// Fetches live GPS coordinates and resolves the user's current Indian State/UT.
  Future<UserLocationResult> detectCurrentUserState() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const UserLocationResult(
          state: 'Dadra and Nagar Haveli and Daman and Diu',
          isFromGps: false,
          statusNote: 'GPS off • Showing selected state',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return const UserLocationResult(
          state: 'Dadra and Nagar Haveli and Daman and Diu',
          isFromGps: false,
          statusNote: 'Location permission denied • Select state manually',
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 8),
        ),
      );

      final geocoding = Geocoding();
      final placemarks = await geocoding.placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );

      if (placemarks.isNotEmpty) {
        final place = placemarks.first;
        final rawAdmin = place.administrativeArea ?? '';
        final city = (place.locality?.isNotEmpty == true)
            ? place.locality
            : place.subAdministrativeArea;
        final matchedState = normalizeStateName(rawAdmin);

        return UserLocationResult(
          state: matchedState,
          city: city,
          isFromGps: true,
          statusNote: city != null && city.isNotEmpty
              ? 'Live GPS • $city, $matchedState'
              : 'Live GPS • $matchedState',
        );
      }
    } catch (_) {}

    return const UserLocationResult(
      state: 'Dadra and Nagar Haveli and Daman and Diu',
      isFromGps: false,
      statusNote: 'Using default region • Tap to switch state',
    );
  }
}