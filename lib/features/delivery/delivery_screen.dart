import 'package:material_ui/material_ui.dart';

import '../../core/data/app_repository.dart';
import '../../core/data/app_scope.dart';
import '../../core/models/models.dart';
import '../../core/models/order.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../core/services/places_service.dart';
import '../../core/services/routes_service.dart';
import '../../core/widgets/place_autocomplete_field.dart';

/// Book Delivery: parcel details, recipient, tier selection and booking.
class DeliveryScreen extends StatefulWidget {
  const DeliveryScreen({super.key});

  @override
  State<DeliveryScreen> createState() => _DeliveryScreenState();
}

class _DeliveryScreenState extends State<DeliveryScreen> {
  final _pickup = TextEditingController(text: 'East Legon, Accra');
  final _dropoff = TextEditingController();
  final _recipient = TextEditingController();
  final _phone = TextEditingController();
  DeliveryOption _selected = AppRepository.deliveryOptions.first;

  /// Coordinates resolved from the Places autocomplete selection, if any.
  PlaceDetails? _pickupCoords;
  PlaceDetails? _dropoffCoords;

  final _routes = RoutesService.fromEnvironment();

  /// Road distance in km, resolved from the Routes API. Zero until both
  /// endpoints are known, in which case the tier's base fare applies.
  double _distanceKm = 0;
  bool _resolvingRoute = false;

  @override
  void dispose() {
    _pickup.dispose();
    _dropoff.dispose();
    _recipient.dispose();
    _phone.dispose();
    _routes.dispose();
    super.dispose();
  }

  /// Resolves the road distance between pickup and drop-off.
  ///
  /// Falls back to the tier's base fare when the Routes API is unconfigured or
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
      if (route != null) setState(() => _distanceKm = route.distanceKm);
    } on RoutesException {
      // Keep the base fare rather than surfacing a hard error.
    } finally {
      if (mounted) setState(() => _resolvingRoute = false);
    }
  }

  Future<void> _book() async {
    if (_dropoff.text.trim().isEmpty || _recipient.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter destination and recipient')),
      );
      return;
    }
    final repo = AppScope.of(context);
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

    final fare = _selected.fareFor(_distanceKm);

    // placeOrder charges the wallet itself and publishes the order to the
    // dispatch feed — do not charge here as well, or the customer pays twice.
    final order = await repo.placeOrder(
      kind: OrderKind.delivery,
      title: 'Delivery to ${_dropoff.text.trim()}',
      pickup: _pickup.text.trim(),
      dropoff: '${_dropoff.text.trim()} • ${_recipient.text.trim()}'
          '$coordLabel$pickupLabel',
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
          'Book Delivery',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          const SectionHeader(
            title: 'Parcel details',
            subtitle: 'Where is it going?',
          ),
          PlaceAutocompleteField(
            controller: _pickup,
            labelText: 'Pickup address',
            prefixIcon: Icons.circle,
            onPlaceSelected: (place) {
              _pickupCoords = place;
              _resolveRoute();
            },
          ),
          const SizedBox(height: 12),
          PlaceAutocompleteField(
            controller: _dropoff,
            labelText: 'Delivery address',
            hintText: 'e.g. Osu, Accra',
            prefixIcon: Icons.location_on_outlined,
            onPlaceSelected: (place) {
              _dropoffCoords = place;
              _resolveRoute();
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _recipient,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Recipient name',
              prefixIcon: Icon(Icons.person_outline),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Recipient phone',
              prefixIcon: Icon(Icons.phone_outlined),
            ),
          ),
          const SizedBox(height: 24),
          const SectionHeader(
            title: 'Delivery type',
            subtitle: 'Pick the right vehicle',
          ),
          ...AppRepository.deliveryOptions.map(
            (option) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _DeliveryTile(
                option: option,
                selected: option.id == _selected.id,
                distanceKm: _distanceKm,
                onTap: () => setState(() => _selected = option),
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (_resolvingRoute)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 10),
                  Text(
                    'Calculating road distance…',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          FilledButton.icon(
            onPressed: _book,
            icon: const Icon(Icons.delivery_dining),
            // Show the fare that will actually be charged: distance-based once
            // the route resolves, otherwise the tier's base fare.
            label: Text(
              'Book ${_selected.name} — '
              '${cedis(_selected.fareFor(_distanceKm))}',
            ),
          ),
        ],
      ),
    );
  }
}

class _DeliveryTile extends StatelessWidget {
  const _DeliveryTile({
    required this.option,
    required this.selected,
    required this.onTap,
    this.distanceKm = 0,
  });

  final DeliveryOption option;
  final bool selected;
  final VoidCallback onTap;

  /// Road distance used to price this tier; zero falls back to base fare.
  final double distanceKm;

  IconData get _icon => switch (option.icon) {
    'bike' => Icons.two_wheeler,
    'van' => Icons.local_shipping,
    _ => Icons.directions_car,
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
              color: selected ? AppColors.highlight : AppColors.divider,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.highlight.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(_icon, color: AppColors.highlight),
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
                      '${option.description} • ~${option.etaMinutes} min',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                cedis(option.fareFor(distanceKm)),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
