import 'dart:io';

import 'package:akarapps/features/cash/models/cash_models.dart';
import 'package:akarapps/features/cash/screens/stats_screen.dart';
import 'package:akarapps/features/cash/services/cash_book.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Insights: search narrows the charts and lists matches', (
    t,
  ) async {
    final dir = Directory.systemTemp.createTempSync('akarcash');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => dir.path,
        );
    final book = (await t.runAsync(CashBook.open))!;
    final acc = book.accounts.first.id;
    final cat = book.categories(income: false).first.id;
    final now = DateTime.now();
    await t.runAsync(() async {
      for (final (note, sen) in [('Ngaji', 10000), ('Nasi lemak', 650)]) {
        await book.putEntry(
          CashEntry(
            type: EntryType.expense,
            amountSen: sen,
            accountId: acc,
            categoryId: cat,
            note: note,
            time: now,
          ),
        );
      }
    });
    await t.binding.setSurfaceSize(const Size(500, 2400));
    await t.pumpWidget(const MaterialApp(home: StatsScreen()));
    for (var i = 0; i < 20 && find.text('Ask AI').evaluate().isEmpty; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await t.pump();
    }
    expect(find.text('Insights'), findsOneWidget);
    expect(find.text('Ask AI'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'ngaji');
    await t.pump();
    expect(find.text('1 found in all months'), findsOneWidget);
    expect(find.textContaining('Ngaji'), findsWidgets);
    expect(find.textContaining('Nasi lemak'), findsNothing);
  });
}
