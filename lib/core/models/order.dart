/// Marketplace domain: orders, drivers, and the commission split.
///
/// These are the entities that make Wisedona a two-sided business rather than
/// a fare calculator: a rider places an [Order], a [Driver] accepts it, and
/// [CommissionSplit] records what the platform actually earns.
library;

/// What kind of work an order represents.
enum OrderKind { ride, delivery, mart, pharmacy }

/// What kind of work a worker is qualified to accept.
///
/// This is deliberately a *separate* enum from [OrderKind] even though the
/// values line up one-to-one. An order kind describes demand; a worker type
/// describes supply. Keeping them distinct means a future order kind (say,
/// `OrderKind.parcel`) does not silently become an assignable worker type,
/// and the mapping between them stays explicit in [workerTypeFor].
enum WorkerType {
  /// Drives passengers — fulfils [OrderKind.ride].
  rideDriver,

  /// Runs general deliveries — fulfils [OrderKind.delivery].
  courier,

  /// Shops and delivers mart orders — fulfils [OrderKind.mart].
  martRunner,

  /// Collects and delivers prescriptions — fulfils [OrderKind.pharmacy].
  pharmacyRunner,
}

/// The worker type that fulfils [kind].
///
/// Exhaustive by construction: adding an [OrderKind] without a case here is a
/// compile error, which is the point — it forces the dispatch mapping to be
/// updated rather than silently defaulting.
WorkerType workerTypeFor(OrderKind kind) {
  switch (kind) {
    case OrderKind.ride:
      return WorkerType.rideDriver;
    case OrderKind.delivery:
      return WorkerType.courier;
    case OrderKind.mart:
      return WorkerType.martRunner;
    case OrderKind.pharmacy:
      return WorkerType.pharmacyRunner;
  }
}

/// Lifecycle of an order, from placement to settlement.
///
/// The order is only settled (money moves to the driver) once it reaches
/// [completed]; anything before that can still be cancelled without a payout.
enum OrderStatus {
  /// Placed by the customer, waiting for a driver to accept.
  pending,

  /// A driver has accepted and is on the way.
  accepted,

  /// The trip/delivery is in progress.
  inProgress,

  /// Finished; commission has been taken and the driver is owed a payout.
  completed,

  /// Cancelled before completion; the customer is refunded in full.
  cancelled,
}

/// A single piece of work placed through the platform.
class Order {
  const Order({
    required this.id,
    required this.customerId,
    required this.kind,
    required this.title,
    required this.pickup,
    required this.dropoff,
    required this.fare,
    required this.status,
    required this.createdAt,
    this.driverId,
    this.driverName,
    this.optionId,
    this.distanceKm = 0,
    this.commissionRate = defaultCommissionRate,
    this.prescriptionUrls = const [],
    this.prescriptionNote,
  });

  /// Platform take rate. 18% is the mid-point of what Bolt and Glovo charge in
  /// Ghana; it is stored per-order so historical orders keep the rate they
  /// were placed under even if the platform changes its pricing.
  static const double defaultCommissionRate = 0.18;

  final String id;
  final String customerId;
  final OrderKind kind;
  final String title;
  final String pickup;
  final String dropoff;

  /// What the customer pays, in cedis.
  final double fare;

  final OrderStatus status;
  final DateTime createdAt;
  final String? driverId;
  final String? driverName;
  final String? optionId;
  final double distanceKm;
  final double commissionRate;

  /// Download URLs of prescription / medicine photos the customer attached.
  ///
  /// Empty for non-pharmacy orders. The pharmacy runner opens these to
  /// dispense; they are never shown on the public driver feed.
  final List<String> prescriptionUrls;

  /// Free-text instructions that accompany [prescriptionUrls] — e.g. dosage
  /// notes or "the blue box, not the red one".
  final String? prescriptionNote;

  /// True when this order carries a prescription the pharmacy must review
  /// before it can be dispensed.
  bool get hasPrescription => prescriptionUrls.isNotEmpty;

  /// The platform's cut of [fare].
  double get commission => _round(fare * commissionRate);

  /// What the driver is owed after commission.
  double get driverPayout => _round(fare - commission);

  bool get isOpen =>
      status == OrderStatus.pending ||
      status == OrderStatus.accepted ||
      status == OrderStatus.inProgress;

  bool get isSettled =>
      status == OrderStatus.completed || status == OrderStatus.cancelled;

  Order copyWith({
    OrderStatus? status,
    String? driverId,
    String? driverName,
    List<String>? prescriptionUrls,
    String? prescriptionNote,
  }) =>
      Order(
        id: id,
        customerId: customerId,
        kind: kind,
        title: title,
        pickup: pickup,
        dropoff: dropoff,
        fare: fare,
        status: status ?? this.status,
        createdAt: createdAt,
        driverId: driverId ?? this.driverId,
        driverName: driverName ?? this.driverName,
        optionId: optionId,
        distanceKm: distanceKm,
        commissionRate: commissionRate,
        prescriptionUrls: prescriptionUrls ?? this.prescriptionUrls,
        prescriptionNote: prescriptionNote ?? this.prescriptionNote,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'customerId': customerId,
        'kind': kind.name,
        'title': title,
        'pickup': pickup,
        'dropoff': dropoff,
        'fare': fare,
        'status': status.name,
        'createdAt': createdAt.toIso8601String(),
        'driverId': driverId,
        'driverName': driverName,
        'optionId': optionId,
        'distanceKm': distanceKm,
        'commissionRate': commissionRate,
        'prescriptionUrls': prescriptionUrls,
        'prescriptionNote': prescriptionNote,
      };

  factory Order.fromJson(Map<String, dynamic> json) => Order(
        id: json['id'] as String,
        customerId: json['customerId'] as String? ?? '',
        kind: OrderKind.values.firstWhere(
          (k) => k.name == json['kind'],
          orElse: () => OrderKind.ride,
        ),
        title: json['title'] as String? ?? '',
        pickup: json['pickup'] as String? ?? '',
        dropoff: json['dropoff'] as String? ?? '',
        fare: (json['fare'] as num?)?.toDouble() ?? 0,
        status: OrderStatus.values.firstWhere(
          (s) => s.name == json['status'],
          orElse: () => OrderStatus.pending,
        ),
        createdAt:
            DateTime.tryParse(json['createdAt'] as String? ?? '') ??
                DateTime.now(),
        driverId: json['driverId'] as String?,
        driverName: json['driverName'] as String?,
        optionId: json['optionId'] as String?,
        distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 0,
        commissionRate: (json['commissionRate'] as num?)?.toDouble() ??
            defaultCommissionRate,
        prescriptionUrls: (json['prescriptionUrls'] as List?)
                ?.whereType<String>()
                .toList(growable: false) ??
            const [],
        prescriptionNote: json['prescriptionNote'] as String?,
      );
}

/// A driver on the supply side of the marketplace.
class Driver {
  const Driver({
    required this.id,
    required this.name,
    required this.vehicle,
    required this.plate,
    this.uid,
    this.rating = 5.0,
    this.tripsCompleted = 0,
    this.isOnline = false,
    this.verified = false,
    this.types = const {WorkerType.rideDriver},
  });

  final String id;

  /// The Firebase uid that owns this driver document.
  ///
  /// Security rules authorise driver writes by comparing this field against
  /// `request.auth.uid`. Without it a driver document is unownable and every
  /// write is rejected. Nullable only for legacy seed documents that predate
  /// the field; anything written by either app sets it.
  final String? uid;

  final String name;
  final String vehicle;
  final String plate;
  final double rating;
  final int tripsCompleted;
  final bool isOnline;

  /// Whether the driver has passed KYC. Unverified drivers cannot be assigned
  /// orders — this is the compliance gate, not a cosmetic flag.
  final bool verified;

  /// The kinds of work this worker may accept.
  ///
  /// A set rather than a single value because one person can legitimately do
  /// more than one job — a courier who also runs mart orders is common. The
  /// worker app's job feed is filtered by this set.
  ///
  /// Defaults to `{rideDriver}` so existing driver documents (which predate
  /// this field) keep behaving exactly as they did before.
  final Set<WorkerType> types;

  /// Whether this worker may accept work of [kind].
  bool canFulfil(OrderKind kind) => types.contains(workerTypeFor(kind));

  /// The value stored in `orders.driverId` and `commissions.driverId`.
  ///
  /// This is the owning **auth uid**, not [id]. Security rules authorise the
  /// accept write with `request.resource.data.driverId == request.auth.uid`,
  /// so writing [id] here would be rejected with permission-denied. Falls back
  /// to [id] only for legacy seed documents that predate the `uid` field.
  String get ownerId => uid ?? id;

  Driver copyWith({
    bool? isOnline,
    int? tripsCompleted,
    Set<WorkerType>? types,
  }) =>
      Driver(
        id: id,
        name: name,
        vehicle: vehicle,
        plate: plate,
        uid: uid,
        rating: rating,
        tripsCompleted: tripsCompleted ?? this.tripsCompleted,
        isOnline: isOnline ?? this.isOnline,
        verified: verified,
        types: types ?? this.types,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        if (uid != null) 'uid': uid,
        'name': name,
        'vehicle': vehicle,
        'plate': plate,
        'rating': rating,
        'tripsCompleted': tripsCompleted,
        'isOnline': isOnline,
        'verified': verified,
        'types': types.map((t) => t.name).toList(growable: false),
      };

  factory Driver.fromJson(Map<String, dynamic> json) => Driver(
        id: json['id'] as String? ?? '',
        uid: json['uid'] as String?,
        name: json['name'] as String? ?? '',
        vehicle: json['vehicle'] as String? ?? '',
        plate: json['plate'] as String? ?? '',
        rating: (json['rating'] as num?)?.toDouble() ?? 5.0,
        tripsCompleted: (json['tripsCompleted'] as num?)?.toInt() ?? 0,
        isOnline: json['isOnline'] as bool? ?? false,
        verified: json['verified'] as bool? ?? false,
        // Documents written before `types` existed have no such field; they
        // fall back to the constructor default rather than losing dispatch.
        types: _parseTypes(json['types']),
      );

  /// Decodes a stored `types` list, dropping unknown values.
  ///
  /// Unknown names are skipped rather than throwing: a document written by a
  /// newer build (with a worker type this build does not know) must not make
  /// the whole driver unreadable.
  static Set<WorkerType> _parseTypes(Object? raw) {
    if (raw is! List) return const {WorkerType.rideDriver};
    final parsed = <WorkerType>{};
    for (final entry in raw) {
      for (final t in WorkerType.values) {
        if (t.name == entry) parsed.add(t);
      }
    }
    return parsed.isEmpty ? const {WorkerType.rideDriver} : parsed;
  }
}

/// The money split for one settled order.
///
/// Kept as its own record so the platform's earnings are auditable
/// independently of the order document.
class CommissionSplit {
  const CommissionSplit({
    required this.orderId,
    required this.driverId,
    required this.gross,
    required this.commission,
    required this.driverPayout,
    required this.rate,
    required this.settledAt,
  });

  final String orderId;

  /// The worker who fulfilled the order and receives [driverPayout].
  ///
  /// Nullable because commissions recorded before this field existed have no
  /// attribution — those rows simply never appear in a worker's earnings list.
  final String? driverId;

  final double gross;
  final double commission;
  final double driverPayout;
  final double rate;
  final DateTime settledAt;

  Map<String, dynamic> toJson() => {
        'orderId': orderId,
        if (driverId != null) 'driverId': driverId,
        'gross': gross,
        'commission': commission,
        'driverPayout': driverPayout,
        'rate': rate,
        'settledAt': settledAt.toIso8601String(),
      };

  factory CommissionSplit.fromJson(Map<String, dynamic> json) =>
      CommissionSplit(
        orderId: json['orderId'] as String,
        driverId: json['driverId'] as String?,
        gross: (json['gross'] as num?)?.toDouble() ?? 0,
        commission: (json['commission'] as num?)?.toDouble() ?? 0,
        driverPayout: (json['driverPayout'] as num?)?.toDouble() ?? 0,
        rate: (json['rate'] as num?)?.toDouble() ?? 0,
        settledAt:
            DateTime.tryParse(json['settledAt'] as String? ?? '') ??
                DateTime.now(),
      );
}

/// Rounds to whole pesewas, matching the wallet's rounding rule.
double _round(double value) => (value * 100).roundToDouble() / 100;
