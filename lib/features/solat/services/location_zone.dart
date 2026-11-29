import '../../../app/lang.dart';

import 'dart:convert';

import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

/// Result of looking up the user's location.
class LocatedZone {
  final String zone; // JAKIM zone, e.g. "SGR01"
  final String place; // town name for display, e.g. "Kajang"
  const LocatedZone(this.zone, this.place);
}

/// A problem the user can fix (location off, permission denied, ...).
class LocationProblem implements Exception {
  final String message; // shown to the user, in Malay
  LocationProblem(this.message);
  @override
  String toString() => message;
}

/// Finds the JAKIM zone and town name for where the phone is now.
///
/// [ask] = true may show Android's permission prompt (use when the user
/// tapped "use my location"). [ask] = false never prompts (use on app start).
Future<LocatedZone> locateZone({bool ask = true, http.Client? client}) async {
  // 1. Location must be on and allowed. City level (coarse) is enough.
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw LocationProblem(
      tr(
        'Location is off. Turn on location and try again.',
        'Lokasi telefon dimatikan. Hidupkan lokasi dan cuba lagi.',
      ),
    );
  }
  var perm = await Geolocator.checkPermission();
  if (perm == LocationPermission.denied && ask) {
    perm = await Geolocator.requestPermission();
  }
  if (perm == LocationPermission.denied ||
      perm == LocationPermission.deniedForever) {
    throw LocationProblem(
      tr('Location permission not given.', 'Kebenaran lokasi tidak diberi.'),
    );
  }

  // 2. Where are we? A recent last-known position is fine; otherwise ask GPS.
  final pos =
      await Geolocator.getLastKnownPosition() ??
      await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 20),
        ),
      );

  // 3. Which JAKIM zone? (waktusolat.app maps coordinates to zones.)
  final c = client ?? http.Client();
  final res = await c
      .get(
        Uri.parse(
          'https://api.waktusolat.app/zones/${pos.latitude}/${pos.longitude}',
        ),
      )
      .timeout(const Duration(seconds: 15));
  if (res.statusCode != 200) {
    throw LocationProblem(
      '${tr('Could not find the zone', 'Tidak dapat cari zon')} (HTTP ${res.statusCode}).',
    );
  }
  final (zone, district) = parseZoneResponse(res.body);

  // 4. Town name from the phone's own geocoder. Fall back to the district.
  var place = district;
  try {
    final marks = await Geocoding().placemarkFromCoordinates(
      pos.latitude,
      pos.longitude,
    );
    if (marks.isNotEmpty) place = pickPlaceName(marks.first) ?? district;
  } catch (_) {
    // No geocoder on this phone, or offline: keep the district name.
  }
  return LocatedZone(zone, place);
}

/// Reads {"zone":"SGR01","state":"SGR","district":"Hulu Langat"}.
(String, String) parseZoneResponse(String body) {
  final j = jsonDecode(body);
  if (j is! Map || j['zone'] is! String) {
    throw LocationProblem(
      tr(
        'This location is outside JAKIM zones.',
        'Lokasi ini di luar zon JAKIM.',
      ),
    );
  }
  return (
    j['zone'] as String,
    (j['district'] as String?) ?? j['zone'] as String,
  );
}

/// Town first ("Kajang"), then wider area names.
String? pickPlaceName(Placemark p) {
  for (final s in [p.locality, p.subAdministrativeArea, p.administrativeArea]) {
    if (s != null && s.trim().isNotEmpty) return s.trim();
  }
  return null;
}
