import 'package:material_ui/material_ui.dart';

import '../../core/data/app_repository.dart';
import '../../core/data/app_scope.dart';
import '../../core/models/models.dart';
import '../../core/models/order.dart';
import '../../core/theme/app_theme.dart';
import '../../core/services/places_service.dart';
import '../../core/services/routes_service.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/place_autocomplete_field.dart';

/// Book a Ride: pickup/dropoff, ride tiers, fare estimate and booking.
class RideScreen extends StatefulWidget {
  const RideScreen({super.key});

  @override
  State<RideScreen> createState() => _RideScreenState();
}

class _RideScreenState extends State<RideScreen> {
  final _pickup = TextEditingController(text: 'East Legon, Accra');
  final _dropoff = TextEditingController();
  RideOption _selected = AppRepository.rideOptions.first;
  double _distanceKm = 8.0;
  PlaceDetails? _pickupCoords;
  PlaceDetails? _dropoffCoords;

  final _routes = RoutesService.fromEnvironment();
  bool _resolvingRoute = false;

  /// True once a real road distance has been resolved from both coordinates.
  /// Until then the slider is shown so the customer can still get an estimate.
  bool _hasRealRoute = false;

  @override
  void dispose() {
    _pickup.dispose();
    _dropoff.dispose();
    _routes.dispose();
    super.dispose();
  }

  /// Resolves the road distance between pickup and drop-off.
  ///
  /// Falls back to the manual slider when the Routes API is unconfigured or
  /// returns no route, so a missing API key never blocks a booking.
  Future<void> _resolveRoute() async {
    final pickup = _pickupCoords;
    final dropoff = _dropoffCoords;
    if (pickup == null || dropoff == null) return;

    setState(() => _resolvingRoute = true);
    try {
      final route = await _routes.estimateRoute(
        originLat: pickup.latitude,
        originLng: pickup.longitude,
        destLat: dropoff.latitude,
        destLng: dropoff.longitude,
      );
      if (!mounted) return;
      if (route != null) {
        setState(() {
          _distanceKm = route.distanceKm;
          _hasRealRoute = true;
        });
      }
    } on RoutesException {
      // Keep the manual estimate rather than surfacing a hard error.
    } finally {
      if (mounted) setState(() => _resolvingRoute = false);
    }
  }

  Future<void> _book() async {
    if (_dropoff.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a destination first')),
      );
      return;
    }
    final repo = AppScope.of(context);
    final fare = _selected.fareFor(_distanceKm);
    final pickup = _pickupCoords;
    final dropoff = _dropoffCoords;
    final coordLabel = dropoff == null
        ? ''
        : ' • ${dropoff.latitude.toStringAsFixed(4)}, '
              '${dropoff.longitude.toStringAsFixed(4)}';
    final pickupLabel = pickup == null
        ? ''
        : ' • from ${pickup.latitude.toStringAsFixed(4)}, '
              '${pickup.longitude.toStringAsFixed(4)}';

    // placeOrder charges the wallet itself and publishes the order to the
    // dispatch feed — do not charge here as well, or the customer pays twice.
    final order = await repo.placeOrder(
      kind: OrderKind.ride,
      title: 'Ride to ${_dropoff.text.trim()}',
      pickup: _pickup.text.trim(),
      dropoff: '${_dropoff.text.trim()}$coordLabel$pickupLabel',
      fare: fare,
      optionId: _selected.name,
      distanceKm: _distanceKm,
    );
    if (!mounted) return;
    if (order == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Insufficient wallet balance')),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${_selected.name} booked — ${cedis(fare)}'),
        backgroundColor: AppColors.success,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Book a Ride',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          PlaceAutocompleteField(
            controller: _pickup,
            labelText: 'Pickup',
            prefixIcon: Icons.circle,
            onPlaceSelected: (place) {
              _pickupCoords = place;
              _resolveRoute();
            },
          ),
          const SizedBox(height: 12),
          PlaceAutocompleteField(
            controller: _dropoff,
            labelText: 'Where to?',
            hintText: 'e.g. Osu, Accra',
            prefixIcon: Icons.location_on_outlined,
            onPlaceSelected: (place) {
              _dropoffCoords = place;
              _resolveRoute();
            },
          ),
          const SizedBox(height: 20),
          const SectionHeader(
            title: 'Choose a ride',
            subtitle: 'Fares are estimates',
          ),
          ...AppRepository.rideOptions.map(
            (option) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _RideTile(
                option: option,
                distanceKm: _distanceKm,
                selected: option.id == _selected.id,
                onTap: () => setState(() => _selected = option),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_resolvingRoute)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 10),
                  Text(
                    'Calculating route…',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            )
          else if (_hasRealRoute)
            Row(
              children: [
                const Icon(
                  Icons.route_outlined,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 8),
                Text(
                  '${_distanceKm.toStringAsFixed(1)} km by road',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                const Text(
                  'Distance',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                Expanded(
                  child: Slider(
                    value: _distanceKm,
                    min: 1,
                    max: 40,
                    divisions: 39,
                    label: '${_distanceKm.toStringAsFixed(0)} km',
                    onChanged: (v) => setState(() => _distanceKm = v),
                  ),
                ),
                Text(
                  '${_distanceKm.toStringAsFixed(0)} km',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Text(
                  'Estimated fare',
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                ),
                const Spacer(),
                Text(
                  cedis(_selected.fareFor(_distanceKm)),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _book,
            icon: const Icon(Icons.local_taxi),
            label: Text('Book ${_selected.name}'),
          ),
        ],
      ),
    );
  }
}

class _RideTile extends StatelessWidget {
  const _RideTile({
    required this.option,
    required this.distanceKm,
    required this.selected,
    required this.onTap,
  });

  final RideOption option;
  final double distanceKm;
  final bool selected;
  final VoidCallback onTap;

  IconData get _icon => switch (option.icon) {
    'plane' => Icons.flight,
    'car_xl' => Icons.airport_shuttle,
    'car_comfort' => Icons.directions_car_filled,
    _ => Icons.local_taxi,
  };

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.surfaceAlt : AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.divider,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(_icon, color: AppColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      option.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      '${option.description} • ${option.etaMinutes} min away',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    cedis(option.fareFor(distanceKm)),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    '${option.capacity} seats',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
