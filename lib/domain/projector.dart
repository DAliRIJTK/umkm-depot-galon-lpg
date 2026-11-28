import 'models.dart';
import 'wal_chain.dart';

class LedgerProjector {
  static DepotSnapshot replay(List<WalEvent> events) {
    final verification = WalHashChain.verifyChain(events);
    if (!verification.isValid) {
      throw TamperException(verification.reason ?? 'Rantai WAL rusak.');
    }
    var state = DepotSnapshot.empty();
    for (final event in events) {
      state = apply(state, event);
    }
    return state;
  }

  static DepotSnapshot apply(DepotSnapshot current, WalEvent event) {
    final next = switch (event.eventType) {
      WalEventType.depotInitialized => _applyDepotInitialized(event),
      WalEventType.stockAssetAdded => _applyStockAssetAdded(current, event),
      WalEventType.refillProduced => _applyRefillProduced(current, event),
      WalEventType.productPriceUpdated => _applyProductPriceUpdated(current, event),
      WalEventType.customerUpserted => _applyCustomerUpserted(current, event),
      WalEventType.manifestCreated => _applyManifestCreated(current, event),
      WalEventType.manifestDispatched => _applyManifestDispatched(current, event),
      WalEventType.deliveryRecorded => _applyDeliveryRecorded(current, event),
      WalEventType.containerReturned => _applyContainerReturned(current, event),
      WalEventType.debtSettled => _applyDebtSettled(current, event),
      WalEventType.manifestReconcilStarted => _applyManifestReconcilStarted(current, event),
      WalEventType.manifestClosed => _applyManifestClosed(current, event),
      WalEventType.manifestCancelled => _applyManifestCancelled(current, event),
      WalEventType.adminPinChanged => _applyAdminPinChanged(current, event),
      _ => throw ValidationException('Tipe event WAL tidak dikenal: ${event.eventType}'),
    };
    return next.copyWith(lastSeq: event.seq, tailHash: event.hash);
  }

  static DepotSnapshot _applyDepotInitialized(WalEvent event) {
    final p = event.payload;
    final config = DepotConfig.fromJson(Map<String, dynamic>.from(p['config'] as Map));
    final rawProducts = p['products'] as List;
    final products = <ProductCode, ContainerProduct>{};
    for (final item in rawProducts) {
      final prod = ContainerProduct.fromJson(Map<String, dynamic>.from(item as Map));
      products[prod.code] = prod;
    }
    return DepotSnapshot.empty().copyWith(config: config, products: products);
  }

  static DepotSnapshot _applyStockAssetAdded(DepotSnapshot current, WalEvent event) {
    final p = event.payload;
    final code = ProductCode.fromCode(p['productCode'] as String);
    final qty = (p['qty'] as num).toInt();
    final asFull = p['asFull'] as bool? ?? false;
    if (qty <= 0) {
      throw const ValidationException('Jumlah penambahan aset harus > 0.');
    }
    final product = current.products[code];
    if (product == null) {
      throw ValidationException('Produk ${code.code} tidak ditemukan.');
    }
    final updated = product.copyWith(
      fullInStore: product.fullInStore + (asFull ? qty : 0),
      emptyInStore: product.emptyInStore + (asFull ? 0 : qty),
      totalOwnedAssets: product.totalOwnedAssets + qty,
    );
    return current.copyWith(
      products: {...current.products, code: updated},
    );
  }

  static DepotSnapshot _applyProductPriceUpdated(DepotSnapshot current, WalEvent event) {
    final p = event.payload;
    final code = ProductCode.fromCode(p['productCode'] as String);
    final refillPriceIdr = (p['refillPriceIdr'] as num).toInt();
    final bundlePriceIdr = (p['bundlePriceIdr'] as num).toInt();
    final emptyDepositIdr = (p['emptyDepositIdr'] as num).toInt();
    if (refillPriceIdr <= 0 || bundlePriceIdr <= 0 || emptyDepositIdr < 0) {
      throw const ValidationException(
        'Harga isi ulang & perdana harus > 0, deposit wadah >= 0.',
      );
    }
    final product = current.products[code];
    if (product == null) {
      throw ValidationException('Produk ${code.code} tidak ditemukan.');
    }
    return current.copyWith(
      products: {
        ...current.products,
        code: product.copyWith(
          refillPriceIdr: refillPriceIdr,
          bundlePriceIdr: bundlePriceIdr,
          emptyDepositIdr: emptyDepositIdr,
        ),
      },
    );
  }

  static DepotSnapshot _applyRefillProduced(DepotSnapshot current, WalEvent event) {
    final p = event.payload;
    final code = ProductCode.fromCode(p['productCode'] as String);
    final qty = (p['qty'] as num).toInt();
    if (qty <= 0) {
      throw const ValidationException('Jumlah isi ulang / tukar agen harus > 0.');
    }
    final product = current.products[code];
    if (product == null) {
      throw ValidationException('Produk ${code.code} tidak ditemukan.');
    }
    if (qty > product.emptyInStore) {
      throw ConflictException(
        'Wadah kosong ${product.name} tidak cukup (${product.emptyInStore} tersedia, butuh $qty).',
      );
    }
    final updated = product.copyWith(
      emptyInStore: product.emptyInStore - qty,
      fullInStore: product.fullInStore + qty,
    );
    return current.copyWith(
      products: {...current.products, code: updated},
    );
  }

  static DepotSnapshot _applyCustomerUpserted(DepotSnapshot current, WalEvent event) {
    final p = event.payload;
    final customer = CustomerAccount.fromJson(Map<String, dynamic>.from(p['customer'] as Map));
    return current.copyWith(
      customers: {...current.customers, customer.id: customer},
    );
  }

  static DepotSnapshot _applyManifestCreated(DepotSnapshot current, WalEvent event) {
    final p = event.payload;
    final id = p['id'] as String;
    final manifestCode = (p['manifestCode'] as String).trim().toUpperCase();
    final courierName = (p['courierName'] as String).trim();
    final courierPhone = normalizePhone(p['courierPhone'] as String);
    final loadedQty = decodeProductMap(p['loadedQty']);

    if (courierName.isEmpty) {
      throw const ValidationException('Nama kurir wajib diisi.');
    }
    if (loadedQty.isEmpty || loadedQty.values.every((q) => q <= 0)) {
      throw const ValidationException('Manifest minimal memuat 1 wadah isi.');
    }
    if (current.manifests.containsKey(id)) {
      throw ConflictException('Manifest $id sudah tercatat.');
    }

    final updatedProducts = {...current.products};
    for (final entry in loadedQty.entries) {
      if (entry.value <= 0) {
        throw const ValidationException('Jumlah muatan setiap produk harus > 0.');
      }
      final prod = updatedProducts[entry.key];
      if (prod == null) {
        throw ValidationException('Produk ${entry.key.code} tidak ada.');
      }
      if (entry.value > prod.fullInStore) {
        throw ConflictException(
          'Stok isi ${prod.name} kurang (${prod.fullInStore} tersedia, diminta ${entry.value}).',
        );
      }
      updatedProducts[entry.key] = prod.copyWith(fullInStore: prod.fullInStore - entry.value);
    }

    final manifest = CourierManifest(
      id: id,
      manifestCode: manifestCode,
      courierName: courierName,
      courierPhone: courierPhone,
      status: ManifestStatus.draftMuat,
      loadedQty: loadedQty,
      remainingFullQty: Map<ProductCode, int>.from(loadedQty),
      collectedEmptyQty: const {},
      reportedCashIdr: 0,
      reportedQrisIdr: 0,
      reportedTransferIdr: 0,
      createdAt: event.occurredAt,
    );

    return current.copyWith(
      products: updatedProducts,
      manifests: {...current.manifests, id: manifest},
    );
  }

  static DepotSnapshot _applyManifestDispatched(DepotSnapshot current, WalEvent event) {
    final id = event.payload['manifestId'] as String;
    final manifest = current.manifests[id];
    if (manifest == null) {
      throw ConflictException('Manifest $id tidak ditemukan.');
    }
    if (manifest.status != ManifestStatus.draftMuat) {
      throw ConflictException('Hanya manifest DRAFT_MUAT yang dapat diberangkatkan.');
    }
    if (manifest.totalRemainingFull <= 0) {
      throw const ConflictException('Manifest kosong tidak dapat diberangkatkan.');
    }
    return current.copyWith(
      manifests: {
        ...current.manifests,
        id: manifest.copyWith(
          status: ManifestStatus.diJalan,
          dispatchedAt: event.occurredAt,
        ),
      },
    );
  }

  static DepotSnapshot _applyDeliveryRecorded(DepotSnapshot current, WalEvent event) {
    final p = event.payload;
    final orderId = p['orderId'] as String;
    final manifestId = p['manifestId'] as String;
    final customerId = p['customerId'] as String;
    final productCode = ProductCode.fromCode(p['productCode'] as String);
    final saleMode = SaleMode.fromCode(p['saleMode'] as String);
    final qty = (p['qty'] as num).toInt();
    final emptyReturnedQty = (p['emptyReturnedQty'] as num).toInt();
    final paymentMethod = PaymentMethod.fromCode(p['paymentMethod'] as String);

    if (qty <= 0) {
      throw const ValidationException('Jumlah pengiriman harus > 0.');
    }
    if (emptyReturnedQty < 0) {
      throw const ValidationException('Jumlah wadah kosong kembali tidak boleh negatif.');
    }
    if (saleMode == SaleMode.beliPerdana && emptyReturnedQty != 0) {
      throw const ValidationException('Mode Beli Perdana tidak menerima wadah kosong tukaran.');
    }
    if (saleMode == SaleMode.refillTukar && emptyReturnedQty != qty) {
      throw const ValidationException(
        'Mode Isi Ulang Tukar wajib mengembalikan wadah kosong sama dengan jumlah isi (atau pilih Pinjam Wadah).',
      );
    }
    if (saleMode == SaleMode.pinjamWadah && emptyReturnedQty >= qty) {
      throw const ValidationException(
        'Mode Pinjam Wadah hanya digunakan jika wadah kosong kembali lebih sedikit dari qty isi.',
      );
    }

    final manifest = current.manifests[manifestId];
    if (manifest == null) {
      throw ConflictException('Manifest $manifestId tidak ditemukan.');
    }
    if (manifest.status != ManifestStatus.diJalan) {
      throw ConflictException('Transaksi antar hanya boleh pada manifest berstatus DI_JALAN.');
    }
    final courierFull = manifest.remainingFullQty[productCode] ?? 0;
    if (qty > courierFull) {
      throw ConflictException(
        'Sisa muatan ${productCode.defaultLabel} di kurir hanya $courierFull (diminta $qty).',
      );
    }

    final customer = current.customers[customerId];
    if (customer == null) {
      throw ConflictException('Pelanggan $customerId tidak ditemukan.');
    }
    final product = current.products[productCode]!;

    final unreturnedQty = saleMode == SaleMode.beliPerdana ? 0 : (qty - emptyReturnedQty);
    if ((saleMode == SaleMode.pinjamWadah || unreturnedQty > 0) &&
        customer.creditLimitIdr <= 0) {
      throw ConflictException(
        'Pelanggan ${customer.name} (limit Rp 0) wajib menukar seluruh wadah kosong tanpa pinjam.',
      );
    }

    final unitPriceIdr = saleMode == SaleMode.beliPerdana
        ? product.bundlePriceIdr
        : product.refillPriceIdr;
    final totalIdr = unitPriceIdr * qty;
    final isCredit = paymentMethod == PaymentMethod.piutang;
    final paidIdr = isCredit ? 0 : totalIdr;
    final debtAddedIdr = isCredit ? totalIdr : 0;

    if (isCredit && customer.debtIdr + debtAddedIdr > customer.creditLimitIdr) {
      throw ConflictException(
        'Piutang ${customer.name} (${formatIdr(customer.debtIdr + debtAddedIdr)}) melebihi batas limit ${formatIdr(customer.creditLimitIdr)}.',
      );
    }

    final nextRemainingFull = Map<ProductCode, int>.from(manifest.remainingFullQty);
    final leftover = courierFull - qty;
    if (leftover == 0) {
      nextRemainingFull.remove(productCode);
    } else {
      nextRemainingFull[productCode] = leftover;
    }

    final nextCollectedEmpty = Map<ProductCode, int>.from(manifest.collectedEmptyQty);
    if (emptyReturnedQty > 0) {
      nextCollectedEmpty[productCode] = (nextCollectedEmpty[productCode] ?? 0) + emptyReturnedQty;
    }

    final nextLoaned = Map<ProductCode, int>.from(customer.loanedContainers);
    if (unreturnedQty > 0) {
      nextLoaned[productCode] = (nextLoaned[productCode] ?? 0) + unreturnedQty;
    }

    final nextProducts = {...current.products};
    if (saleMode == SaleMode.beliPerdana) {
      nextProducts[productCode] = product.copyWith(
        totalOwnedAssets: product.totalOwnedAssets - qty,
      );
    }

    final order = DeliveryOrder(
      id: orderId,
      manifestId: manifestId,
      customerId: customerId,
      customerNameSnapshot: customer.name,
      productCode: productCode,
      saleMode: saleMode,
      qty: qty,
      emptyReturnedQty: emptyReturnedQty,
      unitPriceIdr: unitPriceIdr,
      totalIdr: totalIdr,
      paidIdr: paidIdr,
      debtAddedIdr: debtAddedIdr,
      paymentMethod: paymentMethod,
      createdAt: event.occurredAt,
    );

    return current.copyWith(
      products: nextProducts,
      customers: {
        ...current.customers,
        customer.id: customer.copyWith(
          debtIdr: customer.debtIdr + debtAddedIdr,
          loanedContainers: nextLoaned,
        ),
      },
      manifests: {
        ...current.manifests,
        manifest.id: manifest.copyWith(
          remainingFullQty: nextRemainingFull,
          collectedEmptyQty: nextCollectedEmpty,
        ),
      },
      deliveries: [...current.deliveries, order],
      cashRecap: current.cashRecap.addPayment(paymentMethod, totalIdr),
    );
  }

  static DepotSnapshot _applyContainerReturned(DepotSnapshot current, WalEvent event) {
    final p = event.payload;
    final customerId = p['customerId'] as String;
    final productCode = ProductCode.fromCode(p['productCode'] as String);
    final qty = (p['qty'] as num).toInt();
    final manifestId = p['manifestId'] as String?;

    if (qty <= 0) {
      throw const ValidationException('Jumlah wadah dikembalikan harus > 0.');
    }
    final customer = current.customers[customerId];
    if (customer == null) {
      throw ConflictException('Pelanggan $customerId tidak ditemukan.');
    }
    final currentLoaned = customer.loanedOf(productCode);
    if (qty > currentLoaned) {
      throw ConflictException(
        '${customer.name} hanya meminjam $currentLoaned ${productCode.defaultLabel}.',
      );
    }

    final nextLoaned = Map<ProductCode, int>.from(customer.loanedContainers);
    final remainingLoan = currentLoaned - qty;
    if (remainingLoan == 0) {
      nextLoaned.remove(productCode);
    } else {
      nextLoaned[productCode] = remainingLoan;
    }

    final updatedCustomer = customer.copyWith(loanedContainers: nextLoaned);

    if (manifestId != null && manifestId.isNotEmpty) {
      final manifest = current.manifests[manifestId];
      if (manifest == null || manifest.status != ManifestStatus.diJalan) {
        throw const ConflictException('Manifest kurir tidak aktif (harus DI_JALAN).');
      }
      final nextEmpty = Map<ProductCode, int>.from(manifest.collectedEmptyQty);
      nextEmpty[productCode] = (nextEmpty[productCode] ?? 0) + qty;
      return current.copyWith(
        customers: {...current.customers, customer.id: updatedCustomer},
        manifests: {
          ...current.manifests,
          manifest.id: manifest.copyWith(collectedEmptyQty: nextEmpty),
        },
      );
    }

    final prod = current.products[productCode]!;
    return current.copyWith(
      customers: {...current.customers, customer.id: updatedCustomer},
      products: {
        ...current.products,
        productCode: prod.copyWith(emptyInStore: prod.emptyInStore + qty),
      },
    );
  }

  static DepotSnapshot _applyDebtSettled(DepotSnapshot current, WalEvent event) {
    final p = event.payload;
    final customerId = p['customerId'] as String;
    final amountIdr = (p['amountIdr'] as num).toInt();
    final method = PaymentMethod.fromCode(p['paymentMethod'] as String);

    if (method == PaymentMethod.piutang) {
      throw const ValidationException('Pelunasan utang wajib memakai Tunai, QRIS, atau Transfer.');
    }
    if (amountIdr <= 0) {
      throw const ValidationException('Nominal pelunasan harus > 0.');
    }
    final customer = current.customers[customerId];
    if (customer == null) {
      throw ConflictException('Pelanggan $customerId tidak ditemukan.');
    }
    if (amountIdr > customer.debtIdr) {
      throw ConflictException(
        'Nominal ${formatIdr(amountIdr)} melebihi sisa piutang ${formatIdr(customer.debtIdr)}.',
      );
    }

    return current.copyWith(
      customers: {
        ...current.customers,
        customer.id: customer.copyWith(debtIdr: customer.debtIdr - amountIdr),
      },
      cashRecap: current.cashRecap.addPayment(method, amountIdr, isDebtSettlement: true),
    );
  }

  static DepotSnapshot _applyManifestReconcilStarted(DepotSnapshot current, WalEvent event) {
    final id = event.payload['manifestId'] as String;
    final manifest = current.manifests[id];
    if (manifest == null) {
      throw ConflictException('Manifest $id tidak ditemukan.');
    }
    if (manifest.status != ManifestStatus.diJalan) {
      throw const ConflictException('Hanya manifest DI_JALAN yang dapat masuk fase SETOR_REKON.');
    }
    return current.copyWith(
      manifests: {
        ...current.manifests,
        id: manifest.copyWith(status: ManifestStatus.setorRekon),
      },
    );
  }

  static DepotSnapshot _applyManifestClosed(DepotSnapshot current, WalEvent event) {
    final p = event.payload;
    final id = p['manifestId'] as String;
    final manifest = current.manifests[id];
    if (manifest == null) {
      throw ConflictException('Manifest $id tidak ditemukan.');
    }
    if (manifest.status != ManifestStatus.setorRekon) {
      throw const ConflictException('Tutup shift hanya dapat dilakukan dari status SETOR_REKON.');
    }

    final reportedFull = decodeProductMap(p['reportedReturnFull']);
    final reportedEmpty = decodeProductMap(p['reportedReturnEmpty']);
    final reportedCash = (p['reportedCashIdr'] as num).toInt();
    final reportedQris = (p['reportedQrisIdr'] as num).toInt();
    final reportedTransfer = (p['reportedTransferIdr'] as num).toInt();

    if (reportedCash < 0 || reportedQris < 0 || reportedTransfer < 0) {
      throw const ValidationException('Nominal setoran tidak boleh negatif.');
    }

    for (final code in ProductCode.values) {
      final expectedFull = manifest.remainingFullQty[code] ?? 0;
      final actualFull = reportedFull[code] ?? 0;
      if (actualFull != expectedFull) {
        throw ConflictException(
          'Selisih fisik sisa ISI ${code.defaultLabel}: catatan sistem $expectedFull, laporan kurir $actualFull.',
        );
      }
      final expectedEmpty = manifest.collectedEmptyQty[code] ?? 0;
      final actualEmpty = reportedEmpty[code] ?? 0;
      if (actualEmpty != expectedEmpty) {
        throw ConflictException(
          'Selisih fisik wadah KOSONG ${code.defaultLabel}: catatan sistem $expectedEmpty, laporan kurir $actualEmpty.',
        );
      }
    }

    final totals = summarizeOrderPayments(current.ordersForManifest(id));
    final expectedCash = totals.tunaiIdr;
    final expectedQris = totals.qrisIdr;
    final expectedTransfer = totals.transferIdr;

    if (reportedCash != expectedCash ||
        reportedQris != expectedQris ||
        reportedTransfer != expectedTransfer) {
      throw ConflictException(
        'Selisih setoran kas: Sistem Tunai ${formatIdr(expectedCash)} / QRIS ${formatIdr(expectedQris)} / TF ${formatIdr(expectedTransfer)} '
        'vs Laporan ${formatIdr(reportedCash)} / ${formatIdr(reportedQris)} / ${formatIdr(reportedTransfer)}.',
      );
    }

    final nextProducts = {...current.products};
    for (final code in ProductCode.values) {
      final retFull = manifest.remainingFullQty[code] ?? 0;
      final retEmpty = manifest.collectedEmptyQty[code] ?? 0;
      if (retFull > 0 || retEmpty > 0) {
        final prod = nextProducts[code]!;
        nextProducts[code] = prod.copyWith(
          fullInStore: prod.fullInStore + retFull,
          emptyInStore: prod.emptyInStore + retEmpty,
        );
      }
    }

    return current.copyWith(
      products: nextProducts,
      manifests: {
        ...current.manifests,
        id: manifest.copyWith(
          status: ManifestStatus.tutupShift,
          remainingFullQty: const {},
          collectedEmptyQty: const {},
          reportedCashIdr: reportedCash,
          reportedQrisIdr: reportedQris,
          reportedTransferIdr: reportedTransfer,
          closedAt: event.occurredAt,
        ),
      },
    );
  }

  static DepotSnapshot _applyManifestCancelled(DepotSnapshot current, WalEvent event) {
    final id = event.payload['manifestId'] as String;
    final manifest = current.manifests[id];
    if (manifest == null) {
      throw ConflictException('Manifest $id tidak ditemukan.');
    }
    if (manifest.status != ManifestStatus.draftMuat) {
      throw const ConflictException('Hanya manifest berstatus DRAFT_MUAT yang dapat dibatalkan.');
    }

    final nextProducts = {...current.products};
    for (final entry in manifest.remainingFullQty.entries) {
      final prod = nextProducts[entry.key]!;
      nextProducts[entry.key] = prod.copyWith(fullInStore: prod.fullInStore + entry.value);
    }

    return current.copyWith(
      products: nextProducts,
      manifests: {
        ...current.manifests,
        id: manifest.copyWith(
          status: ManifestStatus.dibatalkan,
          remainingFullQty: const {},
          collectedEmptyQty: const {},
          closedAt: event.occurredAt,
        ),
      },
    );
  }

  static DepotSnapshot _applyAdminPinChanged(DepotSnapshot current, WalEvent event) {
    final pinRecord = PinRecord.fromJson(
      Map<String, dynamic>.from(event.payload['pinRecord'] as Map),
    );
    return current.copyWith(
      config: current.config.copyWith(pinRecord: pinRecord),
    );
  }

  static ConservationReport verifyConservation(DepotSnapshot snapshot) {
    final discrepancies = <String>[];
    for (final entry in snapshot.products.entries) {
      final code = entry.key;
      final prod = entry.value;
      final accounted = prod.fullInStore +
          prod.emptyInStore +
          snapshot.onCourierFullOf(code) +
          snapshot.onCourierEmptyOf(code) +
          snapshot.loanedAtCustomersOf(code);
      if (accounted != prod.totalOwnedAssets) {
        discrepancies.add(
          '${code.code}: terhitung $accounted != totalOwnedAssets ${prod.totalOwnedAssets}',
        );
      }
    }
    return ConservationReport(
      isBalanced: discrepancies.isEmpty,
      discrepancies: List.unmodifiable(discrepancies),
    );
  }
}
