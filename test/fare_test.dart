import 'package:flutter_test/flutter_test.dart';
import 'package:wisedona_360/core/models/models.dart';

void main() {
  group('RideOption.fareFor', () {
    const option = RideOption(
      id: 'standard',
      name: 'Standard',
      description: 'Everyday rides',
      baseFare: 10,
      perKm: 3,
      etaMinutes: 4,
      icon: 'car',
      capacity: 4,
    );

    test('charges base fare plus per-km rate', () {
      expect(option.fareFor(8), 34);
    });

    test('zero distance falls back to base fare only', () {
      expect(option.fareFor(0), 10);
    });

    test('fare scales linearly with distance', () {
      expect(option.fareFor(20) - option.fareFor(10), option.fareFor(10) - option.fareFor(0));
    });
  });

  group('DeliveryOption.fareFor', () {
    const option = DeliveryOption(
      id: 'bike',
      name: 'Bike',
      description: 'Small parcels',
      baseFare: 12,
      perKm: 2.5,
      etaMinutes: 20,
      icon: 'bike',
    );

    test('charges base fare plus per-km rate', () {
      expect(option.fareFor(4), 22);
    });

    test('zero distance falls back to base fare only', () {
      expect(option.fareFor(0), 12);
    });
  });
}
