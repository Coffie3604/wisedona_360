import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wisedona_360/core/services/places_service.dart';

void main() {
  group('PlacesService.fetchSuggestions', () {
    test('returns empty list for blank input without a request', () async {
      var called = false;
      final service = PlacesService(
        apiKey: 'k',
        client: MockClient((_) async {
          called = true;
          return http.Response('{}', 200);
        }),
      );

      expect(await service.fetchSuggestions('   ', 'tok'), isEmpty);
      expect(called, isFalse, reason: 'blank input must not bill a request');
    });

    test('parses predictions and sends the session token', () async {
      late http.Request captured;
      final service = PlacesService(
        apiKey: 'test-key',
        client: MockClient((req) async {
          captured = req;
          return http.Response(
            jsonEncode({
              'suggestions': [
                {
                  'placePrediction': {
                    'placeId': 'abc123',
                    'text': {'text': 'Osu, Accra, Ghana'},
                  },
                },
                {'queryPrediction': {'text': {'text': 'ignored'}}},
              ],
            }),
            200,
          );
        }),
      );

      final results = await service.fetchSuggestions(
        'Osu',
        'session-1',
        regionCode: 'GH',
      );

      expect(results, hasLength(1));
      expect(results.single.placeId, 'abc123');
      expect(results.single.description, 'Osu, Accra, Ghana');

      final body = jsonDecode(captured.body) as Map<String, dynamic>;
      expect(body['input'], 'Osu');
      expect(body['sessionToken'], 'session-1');
      expect(body['includedRegionCodes'], ['GH']);
      expect(captured.headers['X-Goog-Api-Key'], 'test-key');
      expect(captured.url.path, '/v1/places:autocomplete');
    });

    test('throws PlacesException on non-200', () async {
      final service = PlacesService(
        apiKey: 'k',
        client: MockClient((_) async => http.Response('denied', 403)),
      );

      expect(
        () => service.fetchSuggestions('Osu', 'tok'),
        throwsA(isA<PlacesException>()),
      );
    });

    test('throws when API key is missing', () async {
      final service = PlacesService(apiKey: '');
      expect(service.isConfigured, isFalse);
      expect(
        () => service.fetchSuggestions('Osu', 'tok'),
        throwsA(isA<PlacesException>()),
      );
    });
  });

  group('PlacesService.fetchPlaceDetails', () {
    test('parses coordinates and formatted address', () async {
      late http.Request captured;
      final service = PlacesService(
        apiKey: 'k',
        client: MockClient((req) async {
          captured = req;
          return http.Response(
            jsonEncode({
              'id': 'abc123',
              'formattedAddress': 'Osu, Accra, Ghana',
              'location': {'latitude': 5.556, 'longitude': -0.1969},
            }),
            200,
          );
        }),
      );

      final details = await service.fetchPlaceDetails('abc123', 'session-1');

      expect(details, isNotNull);
      expect(details!.formattedAddress, 'Osu, Accra, Ghana');
      expect(details.latitude, closeTo(5.556, 1e-9));
      expect(details.longitude, closeTo(-0.1969, 1e-9));
      expect(captured.url.queryParameters['sessionToken'], 'session-1');
      expect(captured.url.path, '/v1/places/abc123');
    });

    test('returns null when location is absent', () async {
      final service = PlacesService(
        apiKey: 'k',
        client: MockClient(
          (_) async => http.Response(jsonEncode({'id': 'x'}), 200),
        ),
      );
      expect(await service.fetchPlaceDetails('x', 'tok'), isNull);
    });

    test('returns null on non-200', () async {
      final service = PlacesService(
        apiKey: 'k',
        client: MockClient((_) async => http.Response('nope', 500)),
      );
      expect(await service.fetchPlaceDetails('x', 'tok'), isNull);
    });
  });
}
