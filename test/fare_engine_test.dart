import 'package:flutter_test/flutter_test.dart';
import 'package:wisedona_360/core/models/models.dart';

/// Pins the distance-based fare formula shared by ride and delivery.
///
/// `fareFor(km) == baseFare + perKm * km`. These tests exist because the
/// booking screens previously charged a flat base fare (delivery) or a
/// slider-chosen distance (ride), so the price shown and the price charged
/// could diverge from the real road distance.
void main() {
  const ride = RideOption(
    id: 'standard',
    name: 'Standard',
    description: 'Everyday ride',
    icon: 'car',
    baseFare: 10,
    perKm: 3.5,
    etaMinutes: 5,
    capacity: 4,
  );

  const delivery = DeliveryOption(
    id: 'bike',
    name: 'Bike',
    description: 'Fast small parcel',
    icon: 'bike',
    baseFare: 8,
    perKm: 2.5,
    etaMinutes: 20,
  );

  group('RideOption.fareFor', () {
    test('charges base fare at zero distance', () {
      expect(ride.fareFor(0), 10);
    });

    test('adds per-km charge on top of base fare', () {
      // 10 + 3.5 * 8 = 38
      expect(ride.fareFor(8), 38);
    });

    test('scales linearly with distance', () {
      expect(ride.fareFor(2), 17);
      expect(ride.fareFor(4), 24);
      expect(ride.fareFor(20), 80);
    });
  });

  group('DeliveryOption.fareFor', () {
    test('charges base fare at zero distance', () {
      expect(delivery.fareFor(0), 8);
    });

    test('adds per-km charge on top of base fare', () {
      // 8 + 2.5 * 4 = 18
      expect(delivery.fareFor(4), 18);
    });

    test('is strictly cheaper than ride for the same distance', () {
      // Guards the tier ordering: a courier trip must not outprice a car.
      for (final km in [0.0, 1.0, 5.0, 12.0, 30.0]) {
        expect(delivery.fareFor(km), lessThan(ride.fareFor(km)));
      }
    });
  });

  test('fractional distances are priced proportionally', () {
    // 10 + 3.5 * 2.5 = 18.75
    expect(ride.fareFor(2.5), closeTo(18.75, 1e-9));
  });
}
