import 'package:geolocator/geolocator.dart';

class LocationResult {
  final double lat;
  final double lng;
  final double accuracyMeters;

  const LocationResult({
    required this.lat,
    required this.lng,
    this.accuracyMeters = 0,
  });
}

class LocationException implements Exception {
  final String message;

  LocationException(this.message);

  @override
  String toString() => message;
}

class LocationService {
  static Future<LocationResult> getCurrentPosition() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw LocationException('خدمة الموقع (GPS) مغلقة على الهاتف. يرجى تفعيلها ثم المحاولة مجدداً.');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw LocationException('تم رفض صلاحية الوصول إلى الموقع الجغرافي.');
      }
    }

    if (permission == LocationPermission.deniedForever) {
      throw LocationException('صلاحية الموقع مرفوضة بشكل دائم. يرجى تفعيلها من إعدادات التطبيق.');
    }

    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 12),
      ),
    );

    return LocationResult(
      lat: pos.latitude,
      lng: pos.longitude,
      accuracyMeters: pos.accuracy,
    );
  }
}
