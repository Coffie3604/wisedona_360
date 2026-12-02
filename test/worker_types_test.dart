import 'package:flutter_test/flutter_test.dart';

import 'package:wisedona_360/core/models/order.dart';

void main() {
  group('workerTypeFor', () {
    test('maps every order kind to a worker type', () {
      // Exhaustive by construction — if an OrderKind is added without a
      // mapping, workerTypeFor fails to compile rather than defaulting.
      expect(workerTypeFor(OrderKind.ride), WorkerType.rideDriver);
      expect(workerTypeFor(OrderKind.delivery), WorkerType.courier);
      expect(workerTypeFor(OrderKind.mart), WorkerType.martRunner);
      expect(workerTypeFor(OrderKind.pharmacy), WorkerType.pharmacyRunner);
    });

    test('covers every OrderKind value', () {
      for (final kind in OrderKind.values) {
        expect(() => workerTypeFor(kind), returnsNormally);
      }
    });
  });

  group('Driver.types', () {
    const base = Driver(
      id: 'd1',
      name: 'Kwame Mensah',
      vehicle: 'Toyota Corolla',
      plate: 'GT 4821-24',
    );

    test('defaults to rideDriver so legacy docs keep dispatching', () {
      expect(base.types, {WorkerType.rideDriver});
    });

    test('canFulfil is true only for the worker\'s own types', () {
      const courier = Driver(
        id: 'd2',
        name: 'Ama Boateng',
        vehicle: 'Van',
        plate: 'GE 1190-23',
        types: {WorkerType.courier},
      );
      expect(courier.canFulfil(OrderKind.delivery), isTrue);
      expect(courier.canFulfil(OrderKind.ride), isFalse);
      expect(courier.canFulfil(OrderKind.mart), isFalse);
      expect(courier.canFulfil(OrderKind.pharmacy), isFalse);
    });

    test('a multi-type worker fulfils each of their kinds', () {
      const multi = Driver(
        id: 'd3',
        name: 'Yaw Owusu',
        vehicle: 'Van',
        plate: 'GR 7734-25',
        types: {WorkerType.courier, WorkerType.martRunner},
      );
      expect(multi.canFulfil(OrderKind.delivery), isTrue);
      expect(multi.canFulfil(OrderKind.mart), isTrue);
      expect(multi.canFulfil(OrderKind.ride), isFalse);
    });

    test('copyWith preserves types when not overridden', () {
      const courier = Driver(
        id: 'd2',
        name: 'Ama',
        vehicle: 'Van',
        plate: 'GE 1',
        types: {WorkerType.courier},
      );
      final online = courier.copyWith(isOnline: true);
      expect(online.types, {WorkerType.courier});
      expect(online.isOnline, isTrue);
    });

    test('copyWith can replace types', () {
      final widened = base.copyWith(
        types: {WorkerType.rideDriver, WorkerType.courier},
      );
      expect(widened.types, {WorkerType.rideDriver, WorkerType.courier});
    });
  });

  group('Driver serialisation', () {
    test('round-trips types through JSON', () {
      const driver = Driver(
        id: 'd4',
        name: 'Kofi',
        vehicle: 'Van',
        plate: 'GT 9',
        types: {WorkerType.courier, WorkerType.pharmacyRunner},
      );
      final restored = Driver.fromJson(driver.toJson());
      expect(restored.types, {WorkerType.courier, WorkerType.pharmacyRunner});
    });

    test('a document without types falls back to rideDriver', () {
      // Simulates a driver doc written before this field existed.
      final restored = Driver.fromJson({
        'id': 'legacy',
        'name': 'Legacy Driver',
        'vehicle': 'Corolla',
        'plate': 'GT 1',
        'verified': true,
      });
      expect(restored.types, {WorkerType.rideDriver});
      expect(restored.canFulfil(OrderKind.ride), isTrue);
    });

    test('unknown type names are dropped, not fatal', () {
      // A newer build may write a type this build does not know. The driver
      // must still be readable, keeping only the recognised types.
      final restored = Driver.fromJson({
        'id': 'future',
        'name': 'Future Worker',
        'vehicle': 'Bike',
        'plate': 'GT 2',
        'types': ['courier', 'dronePilot'],
      });
      expect(restored.types, {WorkerType.courier});
    });

    test('an all-unknown types list falls back to rideDriver', () {
      final restored = Driver.fromJson({
        'id': 'future',
        'name': 'Future Worker',
        'vehicle': 'Bike',
        'plate': 'GT 2',
        'types': ['dronePilot'],
      });
      expect(restored.types, {WorkerType.rideDriver});
    });
  });
}
