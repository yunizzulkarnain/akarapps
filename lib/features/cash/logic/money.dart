/// Money helpers. All amounts are in sen (RM 1 = 100 sen).
library;

/// 123450 -> "RM 1,234.50". Negative numbers get a minus sign in front.
String formatRm(int sen, {bool withSymbol = true}) {
  final minus = sen < 0 ? '-' : '';
  final abs = sen.abs();
  final ringgit = (abs ~/ 100).toString();
  final cents = (abs % 100).toString().padLeft(2, '0');
  // Put a comma every 3 digits from the right.
  final buf = StringBuffer();
  for (var i = 0; i < ringgit.length; i++) {
    if (i > 0 && (ringgit.length - i) % 3 == 0) buf.write(',');
    buf.write(ringgit[i]);
  }
  return '$minus${withSymbol ? 'RM ' : ''}$buf.$cents';
}

/// What the user typed -> sen. Accepts "12", "12.5", "12.50", "1,200".
/// Returns null for empty, zero, negative or bad input.
int? parseRm(String text) {
  final t = text.trim().replaceAll(',', '').replaceAll('RM', '').trim();
  if (!RegExp(r'^\d+(\.\d{0,2})?$').hasMatch(t)) return null;
  final parts = t.split('.');
  final ringgit = int.parse(parts[0]);
  final cents = parts.length > 1 && parts[1].isNotEmpty
      ? int.parse(parts[1].padRight(2, '0'))
      : 0;
  final sen = ringgit * 100 + cents;
  return sen > 0 ? sen : null;
}

const _malayMonths = [
  'Jan',
  'Feb',
  'Mac',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Ogo',
  'Sep',
  'Okt',
  'Nov',
  'Dis',
];
const _malayDays = ['Isn', 'Sel', 'Rab', 'Kha', 'Jum', 'Sab', 'Ahd'];

/// DateTime(2026, 11) -> "Nov 2026".
String monthLabel(DateTime d) => '${_malayMonths[d.month - 1]} ${d.year}';

/// DateTime(2026, 11, 29) -> "Ahd" (short Malay day name).
String dayShort(DateTime d) => _malayDays[d.weekday - 1];
