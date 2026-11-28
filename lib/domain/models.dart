import 'dart:collection';

class DomainException implements Exception {
  const DomainException(this.message);
  final String message;

  @override
  String toString() => message;
}

class ValidationException extends DomainException {
  const ValidationException(super.message);
}

class ConflictException extends DomainException {
  const ConflictException(super.message);
}

class AuthException extends DomainException {
  const AuthException(super.message);
}

class TamperException extends DomainException {
  const TamperException(super.message);
}

enum ProductCode {
  galon19L('GALON_19L', 'Air RO Galon 19L'),
  lpg3Kg('LPG_3KG', 'Gas LPG 3 kg (Melon)'),
  lpg55Kg('LPG_5_5KG', 'Bright Gas 5.5 kg'),
  lpg12Kg('LPG_12KG', 'Gas LPG 12 kg');

  const ProductCode(this.code, this.defaultLabel);
  final String code;
  final String defaultLabel;

  static ProductCode fromCode(String raw) {
    for (final value in ProductCode.values) {
      if (value.code == raw) return value;
    }
    throw ValidationException('Kode wadah tidak dikenal: $raw');
  }
}

enum CustomerKind {
  warung('WARUNG', 'Warung'),
  rumahTangga('RUMAH_TANGGA', 'Rumah Tangga');

  const CustomerKind(this.code, this.label);
  final String code;
  final String label;

  static CustomerKind fromCode(String raw) {
    for (final value in CustomerKind.values) {
      if (value.code == raw) return value;
    }
    throw ValidationException('Tipe pelanggan tidak dikenal: $raw');
  }
}

enum ManifestStatus {
  draftMuat('DRAFT_MUAT', 'Draft Muat'),
  diJalan('DI_JALAN', 'Di Jalan'),
  setorRekon('SETOR_REKON', 'Setor & Rekon'),
  tutupShift('TUTUP_SHIFT', 'Tutup Shift'),
  dibatalkan('DIBATALKAN', 'Dibatalkan');

  const ManifestStatus(this.code, this.label);
  final String code;
  final String label;

  static ManifestStatus fromCode(String raw) {
    for (final value in ManifestStatus.values) {
      if (value.code == raw) return value;
    }
    throw ValidationException('Status manifest tidak dikenal: $raw');
  }
}

enum SaleMode {
  refillTukar('REFILL_TUKAR', 'Isi Ulang Tukar'),
  pinjamWadah('PINJAM_WADAH', 'Isi + Pinjam Wadah'),
  beliPerdana('BELI_PERDANA', 'Beli Perdana + Wadah');

  const SaleMode(this.code, this.label);
  final String code;
  final String label;

  static SaleMode fromCode(String raw) {
    for (final value in SaleMode.values) {
      if (value.code == raw) return value;
    }
    throw ValidationException('Mode penjualan tidak dikenal: $raw');
  }
}

enum PaymentMethod {
  tunai('TUNAI', 'Tunai'),
  qris('QRIS', 'QRIS'),
  transfer('TRANSFER', 'Transfer'),
  piutang('PIUTANG', 'Piutang');

  const PaymentMethod(this.code, this.label);
  final String code;
  final String label;

  static PaymentMethod fromCode(String raw) {
    for (final value in PaymentMethod.values) {
      if (value.code == raw) return value;
    }
    throw ValidationException('Metode bayar tidak dikenal: $raw');
  }
}

enum ActorRole {
  admin('ADMIN'),
  kurir('KURIR');

  const ActorRole(this.code);
  final String code;

  static ActorRole fromCode(String raw) {
    for (final value in ActorRole.values) {
      if (value.code == raw) return value;
    }
    throw ValidationException('Peran aktor tidak dikenal: $raw');
  }
}

enum OutboxStatus {
  pending('PENDING', 'Menunggu Sync'),
  acked('ACKED', 'Tersinkron');

  const OutboxStatus(this.code, this.label);
  final String code;
  final String label;

  static OutboxStatus fromCode(String raw) {
    for (final value in OutboxStatus.values) {
      if (value.code == raw) return value;
    }
    return OutboxStatus.pending;
  }
}

abstract final class WalEventType {
  static const depotInitialized = 'DEPOT_INITIALIZED';
  static const stockAssetAdded = 'STOCK_ASSET_ADDED';
  static const refillProduced = 'REFILL_PRODUCED';
  static const productPriceUpdated = 'PRODUCT_PRICE_UPDATED';
  static const customerUpserted = 'CUSTOMER_UPSERTED';
  static const manifestCreated = 'MANIFEST_CREATED';
  static const manifestDispatched = 'MANIFEST_DISPATCHED';
  static const deliveryRecorded = 'DELIVERY_RECORDED';
  static const containerReturned = 'CONTAINER_RETURNED';
  static const debtSettled = 'DEBT_SETTLED';
  static const manifestReconcilStarted = 'MANIFEST_RECONCIL_STARTED';
  static const manifestClosed = 'MANIFEST_CLOSED';
  static const manifestCancelled = 'MANIFEST_CANCELLED';
  static const adminPinChanged = 'ADMIN_PIN_CHANGED';
}

class PinRecord {
  const PinRecord({required this.salt, required this.hash});
  final String salt;
  final String hash;

  Map<String, dynamic> toJson() => {'salt': salt, 'hash': hash};

  factory PinRecord.fromJson(Map<String, dynamic> json) => PinRecord(
        salt: json['salt'] as String,
        hash: json['hash'] as String,
      );
}

class DepotConfig {
  const DepotConfig({
    required this.depotId,
    required this.depotName,
    required this.depotPhone,
    required this.pinRecord,
  });

  final String depotId;
  final String depotName;
  final String depotPhone;
  final PinRecord pinRecord;

  DepotConfig copyWith({
    String? depotName,
    String? depotPhone,
    PinRecord? pinRecord,
  }) =>
      DepotConfig(
        depotId: depotId,
        depotName: depotName ?? this.depotName,
        depotPhone: depotPhone ?? this.depotPhone,
        pinRecord: pinRecord ?? this.pinRecord,
      );

  Map<String, dynamic> toJson() => {
        'depotId': depotId,
        'depotName': depotName,
        'depotPhone': depotPhone,
        'pinRecord': pinRecord.toJson(),
      };

  factory DepotConfig.fromJson(Map<String, dynamic> json) => DepotConfig(
        depotId: json['depotId'] as String,
        depotName: json['depotName'] as String,
        depotPhone: json['depotPhone'] as String,
        pinRecord: PinRecord.fromJson(Map<String, dynamic>.from(json['pinRecord'] as Map)),
      );
}

class ContainerProduct {
  const ContainerProduct({
    required this.code,
    required this.name,
    required this.refillPriceIdr,
    required this.bundlePriceIdr,
    required this.emptyDepositIdr,
    required this.fullInStore,
    required this.emptyInStore,
    required this.minFullAlert,
    required this.totalOwnedAssets,
  });

  final ProductCode code;
  final String name;
  final int refillPriceIdr;
  final int bundlePriceIdr;
  final int emptyDepositIdr;
  final int fullInStore;
  final int emptyInStore;
  final int minFullAlert;
  final int totalOwnedAssets;

  bool get isLowStock => fullInStore <= minFullAlert;

  ContainerProduct copyWith({
    String? name,
    int? refillPriceIdr,
    int? bundlePriceIdr,
    int? emptyDepositIdr,
    int? fullInStore,
    int? emptyInStore,
    int? minFullAlert,
    int? totalOwnedAssets,
  }) =>
      ContainerProduct(
        code: code,
        name: name ?? this.name,
        refillPriceIdr: refillPriceIdr ?? this.refillPriceIdr,
        bundlePriceIdr: bundlePriceIdr ?? this.bundlePriceIdr,
        emptyDepositIdr: emptyDepositIdr ?? this.emptyDepositIdr,
        fullInStore: fullInStore ?? this.fullInStore,
        emptyInStore: emptyInStore ?? this.emptyInStore,
        minFullAlert: minFullAlert ?? this.minFullAlert,
        totalOwnedAssets: totalOwnedAssets ?? this.totalOwnedAssets,
      );

  Map<String, dynamic> toJson() => {
        'code': code.code,
        'name': name,
        'refillPriceIdr': refillPriceIdr,
        'bundlePriceIdr': bundlePriceIdr,
        'emptyDepositIdr': emptyDepositIdr,
        'fullInStore': fullInStore,
        'emptyInStore': emptyInStore,
        'minFullAlert': minFullAlert,
        'totalOwnedAssets': totalOwnedAssets,
      };

  factory ContainerProduct.fromJson(Map<String, dynamic> json) => ContainerProduct(
        code: ProductCode.fromCode(json['code'] as String),
        name: json['name'] as String,
        refillPriceIdr: (json['refillPriceIdr'] as num).toInt(),
        bundlePriceIdr: (json['bundlePriceIdr'] as num).toInt(),
        emptyDepositIdr: (json['emptyDepositIdr'] as num).toInt(),
        fullInStore: (json['fullInStore'] as num).toInt(),
        emptyInStore: (json['emptyInStore'] as num).toInt(),
        minFullAlert: (json['minFullAlert'] as num).toInt(),
        totalOwnedAssets: (json['totalOwnedAssets'] as num).toInt(),
      );
}

class CustomerAccount {
  CustomerAccount({
    required this.id,
    required this.name,
    required this.phone,
    required this.addressNote,
    required this.kind,
    required this.creditLimitIdr,
    required this.debtIdr,
    Map<ProductCode, int>? loanedContainers,
  }) : loanedContainers = Map.unmodifiable(loanedContainers ?? const {});

  final String id;
  final String name;
  final String phone;
  final String addressNote;
  final CustomerKind kind;
  final int creditLimitIdr;
  final int debtIdr;
  final Map<ProductCode, int> loanedContainers;

  int loanedOf(ProductCode code) => loanedContainers[code] ?? 0;

  int get totalLoanedCount =>
      loanedContainers.values.fold(0, (sum, count) => sum + count);

  int get remainingCreditIdr =>
      creditLimitIdr > debtIdr ? creditLimitIdr - debtIdr : 0;

  CustomerAccount copyWith({
    String? name,
    String? phone,
    String? addressNote,
    CustomerKind? kind,
    int? creditLimitIdr,
    int? debtIdr,
    Map<ProductCode, int>? loanedContainers,
  }) =>
      CustomerAccount(
        id: id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        addressNote: addressNote ?? this.addressNote,
        kind: kind ?? this.kind,
        creditLimitIdr: creditLimitIdr ?? this.creditLimitIdr,
        debtIdr: debtIdr ?? this.debtIdr,
        loanedContainers: loanedContainers ?? this.loanedContainers,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'addressNote': addressNote,
        'kind': kind.code,
        'creditLimitIdr': creditLimitIdr,
        'debtIdr': debtIdr,
        'loanedContainers': {
          for (final entry in loanedContainers.entries) entry.key.code: entry.value,
        },
      };

  factory CustomerAccount.fromJson(Map<String, dynamic> json) {
    final rawLoaned = Map<String, dynamic>.from(
      (json['loanedContainers'] as Map?) ?? const {},
    );
    return CustomerAccount(
      id: json['id'] as String,
      name: json['name'] as String,
      phone: json['phone'] as String,
      addressNote: (json['addressNote'] as String?) ?? '',
      kind: CustomerKind.fromCode(json['kind'] as String),
      creditLimitIdr: (json['creditLimitIdr'] as num).toInt(),
      debtIdr: (json['debtIdr'] as num).toInt(),
      loanedContainers: {
        for (final entry in rawLoaned.entries)
          ProductCode.fromCode(entry.key): (entry.value as num).toInt(),
      },
    );
  }
}

class CourierManifest {
  CourierManifest({
    required this.id,
    required this.manifestCode,
    required this.courierName,
    required this.courierPhone,
    required this.status,
    required Map<ProductCode, int> loadedQty,
    required Map<ProductCode, int> remainingFullQty,
    required Map<ProductCode, int> collectedEmptyQty,
    required this.reportedCashIdr,
    required this.reportedQrisIdr,
    required this.reportedTransferIdr,
    required this.createdAt,
    this.dispatchedAt,
    this.closedAt,
  })  : loadedQty = Map.unmodifiable(loadedQty),
        remainingFullQty = Map.unmodifiable(remainingFullQty),
        collectedEmptyQty = Map.unmodifiable(collectedEmptyQty);

  final String id;
  final String manifestCode;
  final String courierName;
  final String courierPhone;
  final ManifestStatus status;
  final Map<ProductCode, int> loadedQty;
  final Map<ProductCode, int> remainingFullQty;
  final Map<ProductCode, int> collectedEmptyQty;
  final int reportedCashIdr;
  final int reportedQrisIdr;
  final int reportedTransferIdr;
  final DateTime createdAt;
  final DateTime? dispatchedAt;
  final DateTime? closedAt;

  int get totalRemainingFull =>
      remainingFullQty.values.fold(0, (sum, count) => sum + count);

  int get totalCollectedEmpty =>
      collectedEmptyQty.values.fold(0, (sum, count) => sum + count);

  CourierManifest copyWith({
    ManifestStatus? status,
    Map<ProductCode, int>? loadedQty,
    Map<ProductCode, int>? remainingFullQty,
    Map<ProductCode, int>? collectedEmptyQty,
    int? reportedCashIdr,
    int? reportedQrisIdr,
    int? reportedTransferIdr,
    DateTime? dispatchedAt,
    DateTime? closedAt,
  }) =>
      CourierManifest(
        id: id,
        manifestCode: manifestCode,
        courierName: courierName,
        courierPhone: courierPhone,
        status: status ?? this.status,
        loadedQty: loadedQty ?? this.loadedQty,
        remainingFullQty: remainingFullQty ?? this.remainingFullQty,
        collectedEmptyQty: collectedEmptyQty ?? this.collectedEmptyQty,
        reportedCashIdr: reportedCashIdr ?? this.reportedCashIdr,
        reportedQrisIdr: reportedQrisIdr ?? this.reportedQrisIdr,
        reportedTransferIdr: reportedTransferIdr ?? this.reportedTransferIdr,
        createdAt: createdAt,
        dispatchedAt: dispatchedAt ?? this.dispatchedAt,
        closedAt: closedAt ?? this.closedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'manifestCode': manifestCode,
        'courierName': courierName,
        'courierPhone': courierPhone,
        'status': status.code,
        'loadedQty': encodeProductMap(loadedQty),
        'remainingFullQty': encodeProductMap(remainingFullQty),
        'collectedEmptyQty': encodeProductMap(collectedEmptyQty),
        'reportedCashIdr': reportedCashIdr,
        'reportedQrisIdr': reportedQrisIdr,
        'reportedTransferIdr': reportedTransferIdr,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'dispatchedAt': dispatchedAt?.toUtc().toIso8601String(),
        'closedAt': closedAt?.toUtc().toIso8601String(),
      };

  factory CourierManifest.fromJson(Map<String, dynamic> json) => CourierManifest(
        id: json['id'] as String,
        manifestCode: json['manifestCode'] as String,
        courierName: json['courierName'] as String,
        courierPhone: json['courierPhone'] as String,
        status: ManifestStatus.fromCode(json['status'] as String),
        loadedQty: decodeProductMap(json['loadedQty']),
        remainingFullQty: decodeProductMap(json['remainingFullQty']),
        collectedEmptyQty: decodeProductMap(json['collectedEmptyQty']),
        reportedCashIdr: (json['reportedCashIdr'] as num).toInt(),
        reportedQrisIdr: (json['reportedQrisIdr'] as num).toInt(),
        reportedTransferIdr: (json['reportedTransferIdr'] as num).toInt(),
        createdAt: DateTime.parse(json['createdAt'] as String),
        dispatchedAt: json['dispatchedAt'] == null
            ? null
            : DateTime.parse(json['dispatchedAt'] as String),
        closedAt: json['closedAt'] == null
            ? null
            : DateTime.parse(json['closedAt'] as String),
      );
}

class DeliveryOrder {
  const DeliveryOrder({
    required this.id,
    required this.manifestId,
    required this.customerId,
    required this.customerNameSnapshot,
    required this.productCode,
    required this.saleMode,
    required this.qty,
    required this.emptyReturnedQty,
    required this.unitPriceIdr,
    required this.totalIdr,
    required this.paidIdr,
    required this.debtAddedIdr,
    required this.paymentMethod,
    required this.createdAt,
  });

  final String id;
  final String manifestId;
  final String customerId;
  final String customerNameSnapshot;
  final ProductCode productCode;
  final SaleMode saleMode;
  final int qty;
  final int emptyReturnedQty;
  final int unitPriceIdr;
  final int totalIdr;
  final int paidIdr;
  final int debtAddedIdr;
  final PaymentMethod paymentMethod;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'manifestId': manifestId,
        'customerId': customerId,
        'customerNameSnapshot': customerNameSnapshot,
        'productCode': productCode.code,
        'saleMode': saleMode.code,
        'qty': qty,
        'emptyReturnedQty': emptyReturnedQty,
        'unitPriceIdr': unitPriceIdr,
        'totalIdr': totalIdr,
        'paidIdr': paidIdr,
        'debtAddedIdr': debtAddedIdr,
        'paymentMethod': paymentMethod.code,
        'createdAt': createdAt.toUtc().toIso8601String(),
      };

  factory DeliveryOrder.fromJson(Map<String, dynamic> json) => DeliveryOrder(
        id: json['id'] as String,
        manifestId: json['manifestId'] as String,
        customerId: json['customerId'] as String,
        customerNameSnapshot: json['customerNameSnapshot'] as String,
        productCode: ProductCode.fromCode(json['productCode'] as String),
        saleMode: SaleMode.fromCode(json['saleMode'] as String),
        qty: (json['qty'] as num).toInt(),
        emptyReturnedQty: (json['emptyReturnedQty'] as num).toInt(),
        unitPriceIdr: (json['unitPriceIdr'] as num).toInt(),
        totalIdr: (json['totalIdr'] as num).toInt(),
        paidIdr: (json['paidIdr'] as num).toInt(),
        debtAddedIdr: (json['debtAddedIdr'] as num).toInt(),
        paymentMethod: PaymentMethod.fromCode(json['paymentMethod'] as String),
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}

class WalEvent {
  WalEvent({
    required this.seq,
    required this.eventId,
    required this.eventType,
    required this.occurredAt,
    required this.actorRole,
    required Map<String, dynamic> payload,
    required this.prevHash,
    required this.hash,
  }) : payload = UnmodifiableMapView(Map<String, dynamic>.from(payload));

  final int seq;
  final String eventId;
  final String eventType;
  final DateTime occurredAt;
  final ActorRole actorRole;
  final Map<String, dynamic> payload;
  final String prevHash;
  final String hash;

  Map<String, dynamic> toJson() => {
        'seq': seq,
        'eventId': eventId,
        'eventType': eventType,
        'occurredAt': occurredAt.toUtc().toIso8601String(),
        'actorRole': actorRole.code,
        'payload': payload,
        'prevHash': prevHash,
        'hash': hash,
      };

  factory WalEvent.fromJson(Map<String, dynamic> json) => WalEvent(
        seq: (json['seq'] as num).toInt(),
        eventId: json['eventId'] as String,
        eventType: json['eventType'] as String,
        occurredAt: DateTime.parse(json['occurredAt'] as String),
        actorRole: ActorRole.fromCode(json['actorRole'] as String),
        payload: Map<String, dynamic>.from(json['payload'] as Map),
        prevHash: json['prevHash'] as String,
        hash: json['hash'] as String,
      );
}

class SyncOutboxEntry {
  const SyncOutboxEntry({
    required this.eventSeq,
    required this.collectionPath,
    required this.docId,
    required this.status,
    required this.queuedAt,
  });

  final int eventSeq;
  final String collectionPath;
  final String docId;
  final OutboxStatus status;
  final DateTime queuedAt;

  SyncOutboxEntry copyWith({OutboxStatus? status}) => SyncOutboxEntry(
        eventSeq: eventSeq,
        collectionPath: collectionPath,
        docId: docId,
        status: status ?? this.status,
        queuedAt: queuedAt,
      );

  Map<String, dynamic> toJson() => {
        'eventSeq': eventSeq,
        'collectionPath': collectionPath,
        'docId': docId,
        'status': status.code,
        'queuedAt': queuedAt.toUtc().toIso8601String(),
      };

  factory SyncOutboxEntry.fromJson(Map<String, dynamic> json) => SyncOutboxEntry(
        eventSeq: (json['eventSeq'] as num).toInt(),
        collectionPath: json['collectionPath'] as String,
        docId: json['docId'] as String,
        status: OutboxStatus.fromCode(json['status'] as String),
        queuedAt: DateTime.parse(json['queuedAt'] as String),
      );
}

class CashRecap {
  const CashRecap({
    this.tunaiIdr = 0,
    this.qrisIdr = 0,
    this.transferIdr = 0,
    this.debtIssuedIdr = 0,
    this.debtSettledIdr = 0,
  });

  final int tunaiIdr;
  final int qrisIdr;
  final int transferIdr;
  final int debtIssuedIdr;
  final int debtSettledIdr;

  int get totalCollectedIdr => tunaiIdr + qrisIdr + transferIdr;

  CashRecap addPayment(PaymentMethod method, int amount, {bool isDebtSettlement = false}) {
    return switch (method) {
      PaymentMethod.tunai => CashRecap(
          tunaiIdr: tunaiIdr + amount,
          qrisIdr: qrisIdr,
          transferIdr: transferIdr,
          debtIssuedIdr: debtIssuedIdr,
          debtSettledIdr: debtSettledIdr + (isDebtSettlement ? amount : 0),
        ),
      PaymentMethod.qris => CashRecap(
          tunaiIdr: tunaiIdr,
          qrisIdr: qrisIdr + amount,
          transferIdr: transferIdr,
          debtIssuedIdr: debtIssuedIdr,
          debtSettledIdr: debtSettledIdr + (isDebtSettlement ? amount : 0),
        ),
      PaymentMethod.transfer => CashRecap(
          tunaiIdr: tunaiIdr,
          qrisIdr: qrisIdr,
          transferIdr: transferIdr + amount,
          debtIssuedIdr: debtIssuedIdr,
          debtSettledIdr: debtSettledIdr + (isDebtSettlement ? amount : 0),
        ),
      PaymentMethod.piutang => CashRecap(
          tunaiIdr: tunaiIdr,
          qrisIdr: qrisIdr,
          transferIdr: transferIdr,
          debtIssuedIdr: debtIssuedIdr + amount,
          debtSettledIdr: debtSettledIdr,
        ),
    };
  }
}

class ConservationReport {
  const ConservationReport({
    required this.isBalanced,
    required this.discrepancies,
  });

  final bool isBalanced;
  final List<String> discrepancies;
}

class WalVerificationResult {
  const WalVerificationResult({
    required this.isValid,
    required this.totalEvents,
    required this.tailHash,
    this.brokenAtSeq,
    this.reason,
  });

  final bool isValid;
  final int totalEvents;
  final String tailHash;
  final int? brokenAtSeq;
  final String? reason;
}

class DepotSnapshot {
  DepotSnapshot({
    required this.config,
    required Map<ProductCode, ContainerProduct> products,
    required Map<String, CustomerAccount> customers,
    required Map<String, CourierManifest> manifests,
    required List<DeliveryOrder> deliveries,
    required this.cashRecap,
    required this.lastSeq,
    required this.tailHash,
  })  : products = Map.unmodifiable(products),
        customers = Map.unmodifiable(customers),
        manifests = Map.unmodifiable(manifests),
        deliveries = List.unmodifiable(deliveries);

  final DepotConfig config;
  final Map<ProductCode, ContainerProduct> products;
  final Map<String, CustomerAccount> customers;
  final Map<String, CourierManifest> manifests;
  final List<DeliveryOrder> deliveries;
  final CashRecap cashRecap;
  final int lastSeq;
  final String tailHash;

  factory DepotSnapshot.empty() => DepotSnapshot(
        config: const DepotConfig(
          depotId: 'uninitialized',
          depotName: 'TirtaGas Depot',
          depotPhone: '',
          pinRecord: PinRecord(salt: '', hash: ''),
        ),
        products: const {},
        customers: const {},
        manifests: const {},
        deliveries: const [],
        cashRecap: const CashRecap(),
        lastSeq: 0,
        tailHash: '0' * 64,
      );

  int onCourierFullOf(ProductCode code) {
    var total = 0;
    for (final manifest in manifests.values) {
      if (manifest.status != ManifestStatus.tutupShift &&
          manifest.status != ManifestStatus.dibatalkan) {
        total += manifest.remainingFullQty[code] ?? 0;
      }
    }
    return total;
  }

  int onCourierEmptyOf(ProductCode code) {
    var total = 0;
    for (final manifest in manifests.values) {
      if (manifest.status != ManifestStatus.tutupShift &&
          manifest.status != ManifestStatus.dibatalkan) {
        total += manifest.collectedEmptyQty[code] ?? 0;
      }
    }
    return total;
  }

  int loanedAtCustomersOf(ProductCode code) {
    var total = 0;
    for (final customer in customers.values) {
      total += customer.loanedOf(code);
    }
    return total;
  }

  List<DeliveryOrder> ordersForManifest(String manifestId) =>
      deliveries.where((o) => o.manifestId == manifestId).toList(growable: false);

  DepotSnapshot copyWith({
    DepotConfig? config,
    Map<ProductCode, ContainerProduct>? products,
    Map<String, CustomerAccount>? customers,
    Map<String, CourierManifest>? manifests,
    List<DeliveryOrder>? deliveries,
    CashRecap? cashRecap,
    int? lastSeq,
    String? tailHash,
  }) =>
      DepotSnapshot(
        config: config ?? this.config,
        products: products ?? this.products,
        customers: customers ?? this.customers,
        manifests: manifests ?? this.manifests,
        deliveries: deliveries ?? this.deliveries,
        cashRecap: cashRecap ?? this.cashRecap,
        lastSeq: lastSeq ?? this.lastSeq,
        tailHash: tailHash ?? this.tailHash,
      );
}

Map<String, int> encodeProductMap(Map<ProductCode, int> source) => {
      for (final entry in source.entries)
        if (entry.value != 0) entry.key.code: entry.value,
    };

Map<ProductCode, int> decodeProductMap(dynamic raw) {
  if (raw == null) return const {};
  final map = Map<String, dynamic>.from(raw as Map);
  return {
    for (final entry in map.entries)
      ProductCode.fromCode(entry.key): (entry.value as num).toInt(),
  };
}

String formatIdr(int amount) {
  final negative = amount < 0;
  final digits = amount.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(digits[i]);
  }
  return negative ? '-Rp ${buffer.toString()}' : 'Rp ${buffer.toString()}';
}

String normalizePhone(String raw) {
  final cleaned = raw.replaceAll(RegExp(r'[\s\-().]'), '');
  if (cleaned.isEmpty) {
    throw const ValidationException('Nomor HP wajib diisi.');
  }
  final normalized = cleaned.startsWith('+62')
      ? '0${cleaned.substring(3)}'
      : (cleaned.startsWith('62') && cleaned.length >= 11
          ? '0${cleaned.substring(2)}'
          : cleaned);
  if (!RegExp(r'^0[0-9]{8,14}$').hasMatch(normalized)) {
    throw const ValidationException('Nomor HP harus diawali 0 dan terdiri dari 9–15 digit angka.');
  }
  return normalized;
}

class OrderPaymentTotals {
  const OrderPaymentTotals({
    this.tunaiIdr = 0,
    this.qrisIdr = 0,
    this.transferIdr = 0,
    this.piutangIdr = 0,
  });

  final int tunaiIdr;
  final int qrisIdr;
  final int transferIdr;
  final int piutangIdr;

  int get totalPaidIdr => tunaiIdr + qrisIdr + transferIdr;
}

OrderPaymentTotals summarizeOrderPayments(Iterable<DeliveryOrder> orders) {
  var tunai = 0;
  var qris = 0;
  var transfer = 0;
  var piutang = 0;
  for (final order in orders) {
    switch (order.paymentMethod) {
      case PaymentMethod.tunai:
        tunai += order.paidIdr;
      case PaymentMethod.qris:
        qris += order.paidIdr;
      case PaymentMethod.transfer:
        transfer += order.paidIdr;
      case PaymentMethod.piutang:
        piutang += order.debtAddedIdr;
    }
  }
  return OrderPaymentTotals(
    tunaiIdr: tunai,
    qrisIdr: qris,
    transferIdr: transfer,
    piutangIdr: piutang,
  );
}
