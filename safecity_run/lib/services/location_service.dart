import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

class LocationService {
  /// Centre de Tizi-Ouzou, utilisé si le GPS est indisponible ou refusé.
  static const fallback = LatLng(36.7118, 4.0459);

  static Future<LatLng> current() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return fallback;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return fallback;
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      return LatLng(p.latitude, p.longitude);
    } catch (_) {
      return fallback;
    }
  }
}
