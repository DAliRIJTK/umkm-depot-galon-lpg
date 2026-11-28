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
    final totals = summarizeOrderPayments(orders);
    return [
      '*$depotName — Ringkasan ${manifest.manifestCode}*',
      'Kurir: ${manifest.courierName} (${manifest.status.label})',
      'Jumlah Antar: ${orders.length} transaksi',
      'Tunai: ${formatIdr(totals.tunaiIdr)} | QRIS: ${formatIdr(totals.qrisIdr)} | Transfer: ${formatIdr(totals.transferIdr)}',
      'Piutang Baru: ${formatIdr(totals.piutangIdr)}',
    ].join('\n');
  }
}
