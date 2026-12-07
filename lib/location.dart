/// The phone's position and address lookup (geocoding), behind an interface so
/// tests run without GPS or network.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'data/repository.dart';

/// The pilot shop's pin. Approximate: replace with the shop's real position.
const kShopPoint = LatLng(1.8637, 103.1089);

class Place {
  const Place(this.point, this.address);

  final LatLng point;
  final String address;
}

/// Kilometres in a straight line, not by road.
double kmBetween(LatLng a, LatLng b) => const Distance().as(LengthUnit.Meter, a, b) / 1000;

abstract class LocationService {
  /// Asks for location permission if needed, then returns where the phone is.
  /// Throws [AppException] with the reason when it cannot.
  Future<LatLng> current();

  /// The first place in Malaysia matching [query], or null.
  Future<Place?> search(String query);

  /// The street address at [point], or null.
  Future<String?> addressAt(LatLng point);
}

/// GPS through the phone, geocoding through OpenStreetMap's Nominatim. Its
/// usage policy asks for an identifying User-Agent, at most one request a
/// second and no search-as-you-type, so lookups only run when the user asks.
class DeviceLocationService implements LocationService {
  DeviceLocationService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  DateTime _lastRequest = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  Future<LatLng> current() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const AppException('Turn on location on your phone first.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied) {
      throw const AppException('Location permission was not given. You can type the address instead.');
    }
    if (permission == LocationPermission.deniedForever) {
      throw const AppException('Location is blocked. Allow it for TrustFlow in your phone\'s settings.');
    }
    const limit = Duration(seconds: 20);
    try {
      final position = await Geolocator.getCurrentPosition(
        // Android's own location service. Google's asks the user to share
        // device data first, and gives no position if they say no.
        locationSettings: defaultTargetPlatform == TargetPlatform.android
            ? AndroidSettings(forceLocationManager: true, timeLimit: limit)
            : const LocationSettings(timeLimit: limit),
      );
      return LatLng(position.latitude, position.longitude);
    } catch (_) {
      throw const AppException('Could not find your position. Move near a window, or type the address.');
    }
  }

  Future<Object?> _get(String path, Map<String, String> query) async {
    final wait = const Duration(seconds: 1) - DateTime.now().difference(_lastRequest);
    if (wait > Duration.zero) await Future<void>.delayed(wait);
    _lastRequest = DateTime.now();
    final response = await _client
        .get(
          Uri.https('nominatim.openstreetmap.org', path, {...query, 'format': 'jsonv2'}),
          headers: const {'User-Agent': 'TrustFlow/1.0 (com.trustflow.trustflow)'},
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) throw const AppException('The map service is busy. Try again in a moment.');
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  @override
  Future<Place?> search(String query) async {
    final results = await _get('/search', {'q': query, 'countrycodes': 'my', 'limit': '1'}) as List<dynamic>;
    if (results.isEmpty) return null;
    final m = results.first as Map<String, dynamic>;
    return Place(LatLng(double.parse(m['lat'] as String), double.parse(m['lon'] as String)), m['display_name'] as String);
  }

  @override
  Future<String?> addressAt(LatLng point) async {
    final result = await _get('/reverse', {'lat': '${point.latitude}', 'lon': '${point.longitude}'});
    return (result as Map<String, dynamic>)['display_name'] as String?;
  }
}

LocationService locationService = DeviceLocationService();
