import 'dart:io';

import 'package:akarapps/features/cash/screens/entry_edit_screen.dart';
import 'package:akarapps/features/cash/services/cash_book.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('categories can be dragged into a new order from the picker', (
    t,
  ) async {
    final dir = Directory.systemTemp.createTempSync('akarcash');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => dir.path,
        );
    final book = (await t.runAsync(CashBook.open))!;
    final before = book.categories(income: false);
    await t.binding.setSurfaceSize(const Size(500, 1400));
    await t.pumpWidget(const MaterialApp(home: EntryEditScreen()));
    for (var i = 0; i < 20 && find.text('Choose').evaluate().isEmpty; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await t.pump();
    }
    await t.tap(find.text('Choose'));
    await t.pumpAndSettle();
    await t.tap(find.text('Sort'));
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.drag_handle), findsWidgets);
    // Drag the second category above the first.
    final handle = find.byIcon(Icons.drag_handle).at(1);
    await t.timedDrag(
      handle,
      const Offset(0, -120),
      const Duration(milliseconds: 500),
    );
    await t.pumpAndSettle();
    // Saving writes a file: let it finish for real.
    // Saving writes files; wait until the new order is in the book (slow CI
    // machines need longer than a fixed pause).
    for (var i = 0; i < 100; i++) {
      final now = book.categories(income: false);
      if (now[0].id == before[1].id &&
          now.asMap().entries.every((e) => e.value.order == e.key)) {
        break;
      }
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await t.pump();
    }
    final after = book.categories(income: false);
    expect(after[0].id, before[1].id);
    expect(after[1].id, before[0].id);
    expect(after.map((c) => c.order), List.generate(after.length, (i) => i));
  });
}
