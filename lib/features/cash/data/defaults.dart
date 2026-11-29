import '../models/cash_models.dart';

/// Starting accounts and categories for a new AkarCash.
/// English names (data, not UI text: they don't change with the language).
/// The user can rename, add or delete them later (and an import from
/// another app brings its own).

List<CashAccount> defaultAccounts() => [
  CashAccount(name: 'Cash', group: 'Cash', order: 0),
  CashAccount(name: 'Bank', group: 'Bank', order: 1),
  CashAccount(name: 'Savings', group: 'Savings', order: 2),
];

List<CashCategory> defaultCategories() {
  var i = 0;
  CashCategory out(String name, String emoji, List<String> subs) =>
      CashCategory(name: name, emoji: emoji, subs: subs, order: i++);
  CashCategory inc(String name, String emoji) =>
      CashCategory(name: name, emoji: emoji, isIncome: true, order: i++);
  return [
    out('Food', '🍛', ['Breakfast', 'Lunch', 'Dinner', 'Snacks']),
    out('Groceries', '🛒', ['Supermarket', 'Shop', 'Online']),
    out('Car', '🚗', ['Fuel', 'Toll', 'Parking', 'Service']),
    out('Bills', '🧾', ['Electricity', 'Water', 'Internet', 'Phone']),
    out('Education', '🎒', []),
    out('Health', '💊', ['Clinic', 'Pharmacy', 'Insurance']),
    out('Clothing & Care', '👕', ['Clothes', 'Haircut', 'Laundry']),
    out('Home', '🏠', []),
    out('Charity', '🤲', []),
    out('Other', '💸', []),
    inc('Salary', '💰'),
    inc('Business', '🏪'),
    inc('Freelance', '💻'),
    inc('Gift', '🎁'),
    inc('Other', '📥'),
  ];
}
