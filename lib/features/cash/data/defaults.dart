import '../models/cash_models.dart';

/// Starting accounts and categories for a new AkarCash.
/// The user can rename, add or delete them later (and an import from
/// another app brings its own).

List<CashAccount> defaultAccounts() => [
  CashAccount(name: 'Tunai', group: 'Tunai', order: 0),
  CashAccount(name: 'Bank', group: 'Bank', order: 1),
  CashAccount(name: 'Tabung', group: 'Simpanan', order: 2),
];

List<CashCategory> defaultCategories() {
  var i = 0;
  CashCategory out(String name, String emoji, List<String> subs) =>
      CashCategory(name: name, emoji: emoji, subs: subs, order: i++);
  CashCategory inc(String name, String emoji) =>
      CashCategory(name: name, emoji: emoji, isIncome: true, order: i++);
  return [
    out('Makan', '🍛', ['Sarapan', 'Tengah hari', 'Malam', 'Kudap']),
    out('Runcit', '🛒', ['Pasar raya', 'Kedai', 'Online']),
    out('Kereta', '🚗', ['Minyak', 'Tol', 'Parking', 'Servis']),
    out('Bil', '🧾', ['Elektrik', 'Air', 'Internet', 'Telefon']),
    out('Belajar', '🎒', []),
    out('Kesihatan', '💊', ['Klinik', 'Farmasi', 'Insurans']),
    out('Segak', '👕', ['Baju', 'Rambut', 'Dobi']),
    out('Rumah', '🏠', []),
    out('Amal Jariah', '🤲', []),
    out('Lain-lain', '💸', []),
    inc('Gaji', '💰'),
    inc('Niaga', '🏪'),
    inc('Freelance', '💻'),
    inc('Hibah', '🎁'),
    inc('Lain-lain', '📥'),
  ];
}
