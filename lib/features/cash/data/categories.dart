import 'package:material_ui/material_ui.dart';

/// A spending or income type. [emoji] is also shown on the home screen
/// widget (Android widgets can show emoji as plain text, no icon files needed).
class CashCategory {
  final String id; // saved in each entry; never change an existing id
  final String label; // Malay name shown to the user
  final String emoji;
  final IconData icon;
  final bool isIncome;
  const CashCategory(
    this.id,
    this.label,
    this.emoji,
    this.icon, {
    this.isIncome = false,
  });
}

/// All categories. To add one, add a line (keep old ids as they are).
const cashCategories = <CashCategory>[
  CashCategory('makan', 'Makan', '🍛', Icons.restaurant),
  CashCategory('minum', 'Minum', '☕', Icons.local_cafe),
  CashCategory('minyak', 'Minyak', '⛽', Icons.local_gas_station),
  CashCategory('transport', 'Tol & Parking', '🚗', Icons.directions_car),
  CashCategory('runcit', 'Barang Dapur', '🛒', Icons.shopping_cart),
  CashCategory('bil', 'Bil', '🧾', Icons.receipt_long),
  CashCategory('rumah', 'Rumah', '🏠', Icons.home),
  CashCategory('anak', 'Anak & Sekolah', '🎒', Icons.child_care),
  CashCategory('kesihatan', 'Kesihatan', '💊', Icons.medical_services),
  CashCategory('belanja', 'Shopping', '🛍️', Icons.shopping_bag),
  CashCategory('sedekah', 'Sedekah', '🤲', Icons.volunteer_activism),
  CashCategory('lain', 'Lain-lain', '💸', Icons.more_horiz),
  CashCategory('gaji', 'Gaji', '💰', Icons.payments, isIncome: true),
  CashCategory('masuk_lain', 'Duit Masuk', '📥', Icons.savings, isIncome: true),
];

/// Unknown ids (e.g. from a newer version) fall back to "Lain-lain".
CashCategory categoryById(String id) => cashCategories.firstWhere(
  (c) => c.id == id,
  orElse: () => cashCategories.firstWhere((c) => c.id == 'lain'),
);

List<CashCategory> categoriesFor({required bool income}) =>
    cashCategories.where((c) => c.isIncome == income).toList();
