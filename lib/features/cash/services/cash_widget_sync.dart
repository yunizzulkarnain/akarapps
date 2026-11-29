import 'dart:convert';

import 'package:home_widget/home_widget.dart';

import '../../../app/lang.dart';

import '../logic/cash_summary.dart';
import '../logic/money.dart';
import 'cash_book.dart';

/// Sends AkarCash totals to the home screen widget
/// (android/.../CashWidgetProvider.kt), saved under the key "cash_json".
class CashWidgetSync {
  static const provider = 'com.akarapps.hub.CashWidgetProvider';

  /// Never throws: a widget problem must not break the app.
  static Future<void> push(CashBook book) async {
    try {
      await HomeWidget.saveWidgetData<String>(
        'cash_json',
        buildJson(book, DateTime.now()),
      );
      await HomeWidget.updateWidget(qualifiedAndroidName: provider);
    } catch (_) {
      // No widget support (e.g. in tests): ignore.
    }
  }

  /// The JSON the widget reads. Totals are ready-made text, so Kotlin only
  /// shows them. "date" and "month" let the widget notice the data is from
  /// an earlier day and show RM 0.00 until the app saves again.
  static String buildJson(CashBook book, DateTime now) {
    final all = book.entries;
    final spending = book.categories(income: false);
    String two(int n) => n.toString().padLeft(2, '0');
    final quick = topCategoryIds(
      all,
      now,
      fallback: [for (final c in spending) c.id],
    );
    return jsonEncode({
      'date': '${now.year}-${two(now.month)}-${two(now.day)}',
      'month': '${now.year}-${two(now.month)}',
      'todayText': formatRm(totalsOf(onDay(all, now)).expenseSen),
      'monthText':
          '${tr('This month', 'Bulan ini')} ${formatRm(totalsOf(inMonth(all, now)).expenseSen)}',
      // Fixed widget texts in the app language (Kotlin has English defaults).
      'todayLabel': tr('Spent today', 'Belanja hari ini'),
      'addLabel': tr('Add', 'Tambah'),
      'monthZeroText': '${tr('This month', 'Bulan ini')} RM 0.00',
      'quick': [
        for (final id in quick)
          if (book.categoryById(id) case final c?)
            {'id': c.id, 'emoji': c.emoji, 'label': c.name},
      ],
    });
  }
}
