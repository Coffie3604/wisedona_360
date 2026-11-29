import 'dart:convert';

import 'package:http/http.dart' as http;

/// A single autocomplete prediction from Places API (New).
class PlaceSuggestion {
  const PlaceSuggestion({required this.placeId, required this.description});

  final String placeId;
  final String description;
}

/// Resolved coordinates and formatted address for a selected place.
class PlaceDetails {
  const PlaceDetails({
    required this.placeId,
    required this.formattedAddress,
    required this.latitude,
    required this.longitude,
  });

  final String placeId;
  final String formattedAddress;
  final double latitude;
  final double longitude;
}

/// Thrown when the Places API returns a non-200 response.
class PlacesException implements Exception {
  PlacesException(this.message);
  final String message;

  @override
  String toString() => 'PlacesException: $message';
}

/// Text-based place autocomplete backed by Places API (New).
///
/// Deliberately uses **no device location permissions**. Predictions are driven
/// entirely by the user's typed query, which keeps the app compliant with the
/// Google Play minimum-location-scope policy (enforced 27 Jan 2027). The app
/// manifest declares only `android.permission.INTERNET`.
///
/// Billing: autocomplete keystrokes and the follow-up details lookup share one
/// [sessionToken], so a full search bills as a single session rather than per
/// keystroke. Callers must pass a fresh token after each completed selection.
class PlacesService {
  PlacesService({required this.apiKey, http.Client? client})
    : _client = client ?? http.Client();

  /// Supplied at build time via
  /// `--dart-define=PLACES_API_KEY=...` so the key never lands in source.
  factory PlacesService.fromEnvironment({http.Client? client}) =>
      PlacesService(
        apiKey: const String.fromEnvironment('PLACES_API_KEY'),
        client: client,
      );

  final String apiKey;
  final http.Client _client;

  static const _autocompleteUrl =
      'https://places.googleapis.com/v1/places:autocomplete';

  /// Only the fields we render. A tight field mask lowers latency and keeps
  /// the request on the cheapest billing SKU.
  static const _autocompleteMask =
      'suggestions.placePrediction.placeId,'
      'suggestions.placePrediction.text.text';

  static const _detailsMask = 'id,displayName,formattedAddress,location';

  bool get isConfigured => apiKey.isNotEmpty;

  /// Fetches predictions for [input].
  ///
  /// [regionCode] is an ISO-3166-1 alpha-2 code (e.g. `GH`) that biases results
  /// toward that country. Returns an empty list for blank input without
  /// spending a request.
  Future<List<PlaceSuggestion>> fetchSuggestions(
    String input,
    String sessionToken, {
    String? regionCode,
  }) async {
    final query = input.trim();
    if (query.isEmpty) return const [];
    if (!isConfigured) {
      throw PlacesException(
        'PLACES_API_KEY is not set. Build with '
        '--dart-define=PLACES_API_KEY=<your key>.',
      );
    }

    final response = await _client.post(
      Uri.parse(_autocompleteUrl),
      headers: {
        'Content-Type': 'application/json',
        'X-Goog-Api-Key': apiKey,
        'X-Goog-FieldMask': _autocompleteMask,
      },
      body: jsonEncode({
        'input': query,
        'sessionToken': sessionToken,
        if (regionCode != null) 'includedRegionCodes': [regionCode],
      }),
    );

    if (response.statusCode != 200) {
      throw PlacesException(
        'Autocomplete failed (${response.statusCode}): ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final suggestions = data['suggestions'] as List<dynamic>? ?? const [];

    return suggestions
        .whereType<Map<String, dynamic>>()
        .map((s) => s['placePrediction'])
        .whereType<Map<String, dynamic>>()
        .map((p) {
          final text = p['text'] as Map<String, dynamic>?;
          return PlaceSuggestion(
            placeId: p['placeId'] as String? ?? '',
            description: text?['text'] as String? ?? '',
          );
        })
        .where((s) => s.placeId.isNotEmpty && s.description.isNotEmpty)
        .toList(growable: false);
  }

  /// Resolves [placeId] to coordinates and a formatted address.
  ///
  /// Passing the same [sessionToken] used for autocomplete closes the billing
  /// session. Returns `null` when the place cannot be resolved.
  Future<PlaceDetails?> fetchPlaceDetails(
    String placeId,
    String sessionToken,
  ) async {
    if (!isConfigured) {
      throw PlacesException(
        'PLACES_API_KEY is not set. Build with '
        '--dart-define=PLACES_API_KEY=<your key>.',
      );
    }

    final uri = Uri.parse(
      'https://places.googleapis.com/v1/places/$placeId',
    ).replace(queryParameters: {'sessionToken': sessionToken});

    final response = await _client.get(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'X-Goog-Api-Key': apiKey,
        'X-Goog-FieldMask': _detailsMask,
      },
    );

    if (response.statusCode != 200) return null;

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final location = data['location'] as Map<String, dynamic>?;
    if (location == null) return null;

    final lat = (location['latitude'] as num?)?.toDouble();
    final lng = (location['longitude'] as num?)?.toDouble();
    if (lat == null || lng == null) return null;

    return PlaceDetails(
      placeId: data['id'] as String? ?? placeId,
      formattedAddress: data['formattedAddress'] as String? ?? '',
      latitude: lat,
      longitude: lng,
    );
  }

  void dispose() => _client.close();
}
