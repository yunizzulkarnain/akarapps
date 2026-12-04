import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// A small .xlsx reader: the first sheet as plain rows of
/// String, int, double, DateTime or null.
///
/// Our own instead of the "excel" package, which needs an old version of the
/// zip library that the PDF reader (pdfrx) cannot share.
///
/// An .xlsx file is a zip of XML files:
///   xl/workbook.xml (+ _rels)  which sheet is first and where it lives
///   xl/sharedStrings.xml       texts, referred to by number
///   xl/styles.xml              number formats (tells dates from numbers)
///   xl/worksheets/sheetN.xml   the cells
List<List<Object?>> readXlsxRows(Uint8List bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  XmlDocument? doc(String path) {
    final f = zip.findFile(path);
    if (f == null) return null;
    return XmlDocument.parse(utf8.decode(f.content));
  }

  // 1. First sheet's file.
  var sheetPath = 'xl/worksheets/sheet1.xml';
  final wb = doc('xl/workbook.xml');
  final rels = doc('xl/_rels/workbook.xml.rels');
  final first = wb?.findAllElements('sheet').firstOrNull;
  if (first != null && rels != null) {
    final rid = first.getAttribute('r:id') ?? first.getAttribute('id');
    for (final r in rels.findAllElements('Relationship')) {
      if (r.getAttribute('Id') == rid) {
        final t = r.getAttribute('Target') ?? '';
        sheetPath = t.startsWith('/') ? t.substring(1) : 'xl/$t';
      }
    }
  }

  // 2. Shared texts (a text may be split into rich-text runs).
  final shared = [
    for (final si
        in doc('xl/sharedStrings.xml')?.findAllElements('si') ?? <XmlElement>[])
      si.findAllElements('t').map((t) => t.innerText).join(),
  ];

  // 3. Which cell styles are dates.
  final dateStyles = <int>{};
  final styles = doc('xl/styles.xml');
  if (styles != null) {
    final custom = <int, String>{
      for (final f in styles.findAllElements('numFmt'))
        int.parse(f.getAttribute('numFmtId') ?? '0'):
            f.getAttribute('formatCode') ?? '',
    };
    final xfs = styles.findAllElements('cellXfs').firstOrNull;
    var i = 0;
    for (final xf in xfs?.findElements('xf') ?? <XmlElement>[]) {
      final id = int.parse(xf.getAttribute('numFmtId') ?? '0');
      if (_isDateFormat(id, custom[id])) dateStyles.add(i);
      i++;
    }
  }

  // 4. Cells.
  final sheet = doc(sheetPath);
  if (sheet == null) throw const FormatException('No sheet in this file');
  final rows = <List<Object?>>[];
  for (final row in sheet.findAllElements('row')) {
    final cells = <Object?>[];
    var next = 0;
    for (final c in row.findElements('c')) {
      final ref = c.getAttribute('r');
      final col = ref == null ? next : _column(ref);
      while (cells.length < col) {
        cells.add(null);
      }
      cells.add(_value(c, shared, dateStyles));
      next = col + 1;
    }
    // Rows can be skipped in the file (empty rows).
    final r = int.tryParse(row.getAttribute('r') ?? '');
    while (r != null && rows.length < r - 1) {
      rows.add([]);
    }
    rows.add(cells);
  }
  return rows;
}

Object? _value(XmlElement c, List<String> shared, Set<int> dateStyles) {
  final type = c.getAttribute('t');
  final v = c.getElement('v')?.innerText;
  switch (type) {
    case 's':
      return v == null ? null : shared[int.parse(v)];
    case 'inlineStr':
      return c.findAllElements('t').map((t) => t.innerText).join();
    case 'str':
      return v ?? '';
    case 'b':
      return v == '1';
    case 'e':
      return v;
  }
  if (v == null || v.isEmpty) return null;
  final n = num.tryParse(v);
  if (n == null) return v;
  final style = int.tryParse(c.getAttribute('s') ?? '');
  if (style != null && dateStyles.contains(style)) return _fromSerial(n);
  // Whole numbers as int (like the excel package did), others as double.
  return n == n.truncate() && n.abs() < 1e15 ? n.toInt() : n.toDouble();
}

/// "AB12" -> 27 (0-based column).
int _column(String ref) {
  var n = 0;
  for (final ch in ref.codeUnits) {
    if (ch < 65 || ch > 90) break;
    n = n * 26 + (ch - 64);
  }
  return n - 1;
}

/// Excel day number (days since 30 Dec 1899, fraction = time) -> local time,
/// read as the clock time written in the file.
DateTime _fromSerial(num serial) {
  final ms = (serial * 86400000).round();
  final utc = DateTime.utc(1899, 12, 30).add(Duration(milliseconds: ms));
  return DateTime(
    utc.year,
    utc.month,
    utc.day,
    utc.hour,
    utc.minute,
    utc.second,
    utc.millisecond,
  );
}

bool _isDateFormat(int id, String? code) {
  if ((id >= 14 && id <= 22) || (id >= 45 && id <= 47)) return true;
  if (code == null) return false;
  // Ignore quoted text and [colour]/[locale] parts, then look for d, m, y, h, s.
  final plain = code
      .replaceAll(RegExp(r'"[^"]*"'), '')
      .replaceAll(RegExp(r'\[[^\]]*\]'), '')
      .replaceAll(RegExp(r'\\.'), '');
  return RegExp(r'[dmyhs]', caseSensitive: false).hasMatch(plain) &&
      !RegExp(r'^[#0.,%\s]*$').hasMatch(plain);
}
