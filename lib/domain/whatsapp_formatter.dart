import 'models.dart';

class WhatsappFormatter {
  static String formatCustomerReminder({
    required String depotName,
    required CustomerAccount customer,
  }) {
    final lines = <String>[
      '*$depotName — Rekap Pelanggan*',
      'Pelanggan: ${customer.name}',
      'Sisa Piutang: ${formatIdr(customer.debtIdr)}',
    ];
    if (customer.totalLoanedCount > 0) {
      final items = customer.loanedContainers.entries
          .where((e) => e.value > 0)
          .map((e) => '${e.value}x ${e.key.defaultLabel}')
          .join(', ');
      lines.add('Wadah Titipan/Pinjam: $items');
    } else {
      lines.add('Wadah Titipan/Pinjam: Nihil (0)');
    }
    lines.add('Terima kasih telah berlangganan.');
    return lines.join('\n');
  }

  static String formatManifestSummary({
    required String depotName,
    required CourierManifest manifest,
    required List<DeliveryOrder> orders,
  }) {
    var totalCash = 0;
    var totalQris = 0;
    var totalTransfer = 0;
    var totalDebt = 0;
    for (final o in orders) {
      switch (o.paymentMethod) {
        case PaymentMethod.tunai:
          totalCash += o.paidIdr;
        case PaymentMethod.qris:
          totalQris += o.paidIdr;
        case PaymentMethod.transfer:
          totalTransfer += o.paidIdr;
        case PaymentMethod.piutang:
          totalDebt += o.debtAddedIdr;
      }
    }
    return [
      '*$depotName — Ringkasan ${manifest.manifestCode}*',
      'Kurir: ${manifest.courierName} (${manifest.status.label})',
      'Jumlah Antar: ${orders.length} transaksi',
      'Tunai: ${formatIdr(totalCash)} | QRIS: ${formatIdr(totalQris)} | Transfer: ${formatIdr(totalTransfer)}',
      'Piutang Baru: ${formatIdr(totalDebt)}',
    ].join('\n');
  }
}
