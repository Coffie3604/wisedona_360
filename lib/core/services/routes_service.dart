import 'dart:convert';

import 'package:http/http.dart' as http;

/// A road route between two coordinates, as returned by the Routes API.
class RouteEstimate {
  const RouteEstimate({
    required this.distanceKm,
    required this.durationMinutes,
  });

  final double distanceKm;
  final double durationMinutes;
}

/// Thrown when the Routes API returns a non-200 response or no route.
class RoutesException implements Exception {
  RoutesException(this.message);
  final String message;

  @override
  String toString() => 'RoutesException: $message';
}

/// Road distance and travel time backed by the Google Routes API.
///
/// This is what makes a fare honest: the customer is charged for the trip they
/// actually booked, not a distance they picked from a slider. The pricing
/// formula itself lives in [RideOption.fareFor] / [DeliveryOption] so it stays
/// unit-testable without a network call.
///
/// The API key is supplied at build time via
/// `--dart-define=PLACES_API_KEY=...` and shared with [PlacesService]; both
/// APIs must be enabled on the same Google Cloud project.
class RoutesService {
  RoutesService({required this.apiKey, http.Client? client})
    : _client = client ?? http.Client();

  factory RoutesService.fromEnvironment({http.Client? client}) =>
      RoutesService(
        apiKey: const String.fromEnvironment('PLACES_API_KEY'),
        client: client,
      );

  final String apiKey;
  final http.Client _client;

  static const _computeRoutesUrl =
      'https://routes.googleapis.com/directions/v2:computeRoutes';

  /// Only distance and duration are requested — a tight field mask keeps the
  /// response small and the request on the cheapest billing SKU.
  static const _fieldMask = 'routes.distanceMeters,routes.duration';

  bool get isConfigured => apiKey.isNotEmpty;

  /// Computes the road route between two coordinate pairs.
  ///
  /// [travelMode] is one of `DRIVE`, `TWO_WHEELER`, `BICYCLE`, `WALK`.
  /// Returns `null` when the API is unconfigured or no route exists, so callers
  /// can fall back to a manual distance instead of blocking the booking.
  Future<RouteEstimate?> estimateRoute({
    required double originLat,
    required double originLng,
    required double destLat,
    required double destLng,
    String travelMode = 'DRIVE',
  }) async {
    if (!isConfigured) return null;

    final response = await _client.post(
      Uri.parse(_computeRoutesUrl),
      headers: {
        'Content-Type': 'application/json',
        'X-Goog-Api-Key': apiKey,
        'X-Goog-FieldMask': _fieldMask,
      },
      body: jsonEncode({
        'origin': {
          'location': {
            'latLng': {'latitude': originLat, 'longitude': originLng},
          },
        },
        'destination': {
          'location': {
            'latLng': {'latitude': destLat, 'longitude': destLng},
          },
        },
        'travelMode': travelMode,
      }),
    );

    if (response.statusCode != 200) {
      throw RoutesException(
        'Route calculation failed (${response.statusCode}): ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final routes = data['routes'] as List<dynamic>? ?? const [];
    if (routes.isEmpty) return null;

    final route = routes.first as Map<String, dynamic>;
    final meters = (route['distanceMeters'] as num?)?.toDouble() ?? 0;

    // The Routes API returns duration as a protobuf duration string, e.g. "420s".
    final durationStr = (route['duration'] as String? ?? '0s').replaceAll(
      's',
      '',
    );
    final seconds = double.tryParse(durationStr) ?? 0;

    return RouteEstimate(
      distanceKm: meters / 1000.0,
      durationMinutes: seconds / 60.0,
    );
  }

  void dispose() => _client.close();
}
