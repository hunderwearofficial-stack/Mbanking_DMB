/// Shared mutable state passed across each separate new-account onboarding page.
class NewAccountFlowData {
  Map<String, dynamic>? selectedProduct;

  String phone = '';
  String email = '';
  String sessionId = '';

  String ktpBase64 = '';
  String nikOcr = '';
  String ocrName = '';

  String kycJob = 'Karyawan Swasta';
  String kycIncome = 'Rp 3 - 5 Juta / bln';
  String kycSource = 'Gaji / Penghasilan';
  String kycPurpose = 'Tabungan & Transaksi Harian';

  String selfieBase64 = '';
  bool livenessPassed = false;
  String livenessPrompt = '';

  String selectedBranch = '';
  DateTime visitDate = _initialVisitDate();
  String visitSlot = 'Pagi (08:30 - 11:30 WIB)';

  String get productName =>
      (selectedProduct?['nama_produk'] ?? selectedProduct?['nama'] ?? 'Tabungan Bank DMB').toString();

  String get productCode =>
      (selectedProduct?['kode_produk'] ?? selectedProduct?['kode'] ?? '').toString();

  static DateTime _initialVisitDate() {
    var d = DateTime.now().add(const Duration(days: 1));
    if (d.weekday == DateTime.sunday) {
      d = d.add(const Duration(days: 1));
    }
    return d;
  }
}
