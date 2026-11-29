import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:excel/excel.dart' as xl;
import 'package:flutter/foundation.dart' show kIsWeb;

import '../models/cash_models.dart';

/// Reads the Excel export of the "Money Manager" app
/// (More > Backup > Export to Excel) and turns it into AkarCash data.
///
/// Columns: Date, Account, Category, Subcategory, Note, MYR,
/// Income/Expense, Tag, Description, Amount, Currency, Account.
/// "Income/Expense" is Income, Expense or Transfer-Out. For transfers,
/// "Category" holds the account the money went TO.
class MoneyManagerImport {
  final List<CashAccount> accounts;
  final List<CashCategory> categories;
  final List<CashEntry> entries;
  final int skipped; // rows that could not be read
  MoneyManagerImport(
    this.accounts,
    this.categories,
    this.entries,
    this.skipped,
  );

  /// Excel file bytes -> plain rows (String, num, DateTime or null).
  static List<List<Object?>> rowsFromXlsx(Uint8List bytes) {
    final book = xl.Excel.decodeBytes(bytes);
    final sheet = book.tables.values.first;
    return [
      for (final row in sheet.rows)
        [
          for (final cell in row)
            switch (cell?.value) {
              null => null,
              xl.TextCellValue(:final value) => value.text ?? '',
              xl.IntCellValue(:final value) => value,
              xl.DoubleCellValue(:final value) => value,
              final xl.DateTimeCellValue v => v.asDateTimeLocal(),
              final xl.DateCellValue v => DateTime(v.year, v.month, v.day),
              final other => other.toString(),
            },
        ],
    ];
  }

  /// Plain rows (first row = headers) -> AkarCash data.
  /// [existing] accounts/categories are reused when the name matches,
  /// so importing twice does not make duplicates.
  static MoneyManagerImport parse(
    List<List<Object?>> rows, {
    List<CashAccount> existingAccounts = const [],
    List<CashCategory> existingCategories = const [],
  }) {
    if (rows.isEmpty) throw const FormatException('Empty file');
    final header = [for (final h in rows.first) '${h ?? ''}'.trim()];
    int col(String name) {
      final i = header.indexOf(name);
      if (i < 0) throw FormatException('Missing column "$name"');
      return i;
    }

    final cDate = col('Date'),
        cAcc = col('Account'),
        cCat = col('Category'),
        cSub = col('Subcategory'),
        cNote = col('Note'),
        cType = col('Income/Expense'),
        cDesc = col('Description');
    // Amount: the "MYR" number column (the "Amount" column is text).
    final cAmount = header.contains('MYR') ? col('MYR') : col('Amount');

    final accounts = <String, CashAccount>{
      for (final a in existingAccounts) a.name: a,
    };
    final categories = <String, CashCategory>{
      for (final c in existingCategories)
        '${c.isIncome ? 'in' : 'out'}:${c.name}': c,
    };
    final subs = <String, Set<String>>{}; // category key -> subcategories
    final entries = <CashEntry>[];
    final seenRows = <String, int>{}; // for rows that appear twice
    var skipped = 0;

    CashAccount account(String name) => accounts.putIfAbsent(
      name,
      () => CashAccount(
        name: name,
        group: guessGroup(name),
        order: accounts.length,
      ),
    );

    String text(List<Object?> r, int i) =>
        i < r.length ? '${r[i] ?? ''}'.trim() : '';

    for (final r in rows.skip(1)) {
      try {
        final time = r[cDate] is DateTime
            ? r[cDate] as DateTime
            : DateTime.parse(text(r, cDate));
        final raw = r[cAmount];
        final amount = raw is num ? raw : num.parse(text(r, cAmount));
        final sen = (amount * 100).round().abs();
        final typeText = text(r, cType);
        final from = account(text(r, cAcc));
        final id = stableId(r, seenRows);
        final note = text(r, cNote);
        final description = text(r, cDesc);

        if (typeText.startsWith('Transfer')) {
          final to = account(text(r, cCat));
          entries.add(
            CashEntry(
              id: id,
              type: EntryType.transfer,
              amountSen: sen,
              accountId: from.id,
              toAccountId: to.id,
              note: note,
              description: description,
              time: time,
            ),
          );
          continue;
        }
        final income = typeText == 'Income';
        final catName = text(r, cCat).isEmpty ? 'Other' : text(r, cCat);
        final key = '${income ? 'in' : 'out'}:$catName';
        final cat = categories.putIfAbsent(
          key,
          () => CashCategory(
            name: catName,
            isIncome: income,
            emoji: guessEmoji(catName),
            order: categories.length,
          ),
        );
        final sub = text(r, cSub);
        if (sub.isNotEmpty) subs.putIfAbsent(key, () => {}).add(sub);
        entries.add(
          CashEntry(
            id: id,
            type: income ? EntryType.income : EntryType.expense,
            amountSen: sen,
            accountId: from.id,
            categoryId: cat.id,
            sub: sub,
            note: note,
            description: description,
            time: time,
          ),
        );
      } catch (_) {
        skipped++;
      }
    }

    // Add newly found subcategories to their category.
    final cats = [
      for (final e in categories.entries)
        subs[e.key] == null
            ? e.value
            : e.value.copyWith(
                subs: {...e.value.subs, ...subs[e.key]!}.toList(),
              ),
    ];
    return MoneyManagerImport(accounts.values.toList(), cats, entries, skipped);
  }

  /// The same spreadsheet row always gets the same id, so importing the
  /// same file again replaces entries instead of adding them twice.
  /// Two identical rows (e.g. two RM 5 coffees at the same second) get
  /// "#1", "#2"... added so both are kept.
  static String stableId(List<Object?> row, Map<String, int> seen) {
    final base = jsonEncode([for (final c in row) '$c']);
    final n = seen[base] = (seen[base] ?? 0) + 1;
    return sha1
        .convert(utf8.encode(n == 1 ? base : '$base#$n'))
        .toString()
        .substring(0, 16);
  }

  static String guessGroup(String name) {
    final n = name.toLowerCase();
    if (n.contains('cash') || n.contains('tunai')) return 'Cash';
    if (n.contains('tabung') || n.contains('asb') || n.contains('asm')) {
      return 'Savings';
    }
    return 'Bank';
  }

  static String guessEmoji(String category) {
    const map = {
      'makan': '🍛',
      'food': '🍛',
      'grocer': '🛒',
      'car': '🚗',
      'health': '💊',
      'charity': '🤲',
      'runcit': '🛒',
      'bil': '🧾',
      'kereta': '🚗',
      'belajar': '🎒',
      'naksihat': '💊',
      'kesihatan': '💊',
      'segak': '👕',
      'amal': '🤲',
      'kewangan': '🏦',
      'households': '🏠',
      'rumah': '🏠',
      'social': '👥',
      'culture': '🎭',
      'transport': '🚌',
      'hibah': '🎁',
      'salary': '💰',
      'gaji': '💰',
      'bonus': '🎉',
      'allowance': '💵',
      'freelance': '💻',
      'niaga': '🏪',
      'invest': '📈',
      'kutu': '🫙',
      'petty': '🪙',
      'modified': '⚖️',
    };
    final n = category.toLowerCase();
    for (final e in map.entries) {
      if (n.contains(e.key)) return e.value;
    }
    return '💸';
  }
}

/// Reads and parses the Excel file in a background isolate, so the screen
/// does not freeze on 10,000+ rows.
///
/// Must stay a top-level function: the closure below may only capture these
/// three plain values. A closure written inside a screen's State also drags
/// the screen along, which cannot be sent to another isolate
/// ("object is unsendable").
Future<MoneyManagerImport> parseInBackground(
  Uint8List bytes,
  List<CashAccount> existingAccounts,
  List<CashCategory> existingCategories,
) => kIsWeb
    // The web has no isolates: parse on the page (it pauses for a moment).
    ? Future(
        () => MoneyManagerImport.parse(
          MoneyManagerImport.rowsFromXlsx(bytes),
          existingAccounts: existingAccounts,
          existingCategories: existingCategories,
        ),
      )
    : Isolate.run(
        () => MoneyManagerImport.parse(
          MoneyManagerImport.rowsFromXlsx(bytes),
          existingAccounts: existingAccounts,
          existingCategories: existingCategories,
        ),
      );
