import 'dart:convert';

import 'package:home_widget/home_widget.dart';

import '../data/categories.dart';
import '../logic/cash_summary.dart';
import '../logic/money.dart';
import '../models/cash_entry.dart';

/// Sends AkarCash totals to the home screen widget
/// (android/.../CashWidgetProvider.kt), saved under the key "cash_json".
class CashWidgetSync {
  static const provider = 'com.akarapps.hub.CashWidgetProvider';

  /// Never throws: a widget problem must not break the app.
  static Future<void> push(List<CashEntry> all, int? budgetSen) async {
    try {
      await HomeWidget.saveWidgetData<String>(
        'cash_json',
        buildJson(all, budgetSen, DateTime.now()),
      );
      await HomeWidget.updateWidget(qualifiedAndroidName: provider);
    } catch (_) {
      // No widget support (e.g. in tests): ignore.
    }
  }

  /// The JSON the widget reads. Totals are ready-made text, so Kotlin only
  /// has to show them. "date" and "month" let the widget see the data is
  /// from an older day and show RM 0.00 until the app runs again.
  static String buildJson(List<CashEntry> all, int? budgetSen, DateTime now) {
    final month = spentInMonth(all, now);
    String two(int n) => n.toString().padLeft(2, '0');
    return jsonEncode({
      'date': '${now.year}-${two(now.month)}-${two(now.day)}',
      'month': '${now.year}-${two(now.month)}',
      'todayText': formatRm(spentOnDay(all, now)),
      // Second line: what is left of the budget, or the month's total.
      'monthText': budgetSen == null
          ? 'Bulan ini ${formatRm(month)}'
          : 'Baki ${formatRm(budgetSen - month)}',
      'monthLeftNegative': budgetSen != null && month > budgetSen,
      'quick': [
        for (final id in topCategories(all, now))
          {
            'id': id,
            'emoji': categoryById(id).emoji,
            'label': categoryById(id).label,
          },
      ],
    });
  }
}
