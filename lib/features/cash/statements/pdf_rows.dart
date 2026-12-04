import 'dart:typed_data';

import 'package:pdfrx_engine/pdfrx_engine.dart';

/// Thrown when the PDF needs a password and the one given is wrong or missing.
class PdfNeedsPassword implements Exception {
  const PdfNeedsPassword();
}

/// A PDF's text as visual rows, top to bottom, one per printed line.
///
/// Characters are grouped by their height on the page, then sorted left to
/// right. A wide gap between two characters becomes two spaces, so table
/// columns stay apart: "02/10/26  IBK FUND TFR TO A/C  600.00+  741.55".
///
/// The PDF engine must be ready first (pdfrxFlutterInitialize in the app,
/// pdfrxInitialize in plain Dart).
Future<List<String>> pdfRows(Uint8List bytes, {String? password}) async {
  final PdfDocument doc;
  try {
    doc = await PdfDocument.openData(
      bytes,
      // Asked once only: a wrong password must fail, not loop.
      passwordProvider: createSimplePasswordProvider(password),
      firstAttemptByEmptyPassword: password == null,
    );
  } on PdfPasswordException {
    throw const PdfNeedsPassword();
  }
  try {
    final rows = <String>[];
    for (final page in doc.pages) {
      final t = await page.loadText();
      if (t != null) rows.addAll(rowsFromChars(t.fullText, t.charRects));
    }
    return rows;
  } finally {
    await doc.dispose();
  }
}

/// Marks table columns in the engine's text (see [pdfRows]). The engine
/// already gives lines in reading order; a gap much wider than a letter
/// between two characters becomes two spaces. Kept apart for tests.
List<String> rowsFromChars(String text, List<PdfRect> rects) {
  // Split into lines at line breaks, and also where the text jumps to
  // another height on the page (the engine sometimes joins two lines).
  final spans = <(int, int)>[];
  var start = 0;
  int? last; // last letter seen in this line
  for (var i = 0; i <= text.length; i++) {
    if (i == text.length || text[i] == '\n' || text[i] == '\r') {
      spans.add((start, i));
      start = i + 1;
      last = null;
      continue;
    }
    if (text[i].trim().isEmpty || i >= rects.length) continue;
    if (last != null && last < rects.length) {
      final a = rects[last], b = rects[i];
      final h = [
        a.top - a.bottom,
        b.top - b.bottom,
        4.0,
      ].reduce((x, y) => x > y ? x : y);
      final jump = ((a.top + a.bottom) / 2 - (b.top + b.bottom) / 2).abs();
      if (jump > h * 0.9) {
        spans.add((start, i));
        start = i;
      }
    }
    last = i;
  }
  return [
    for (final (a, b) in spans)
      if (_row(text, rects, a, b) case final r when r.isNotEmpty) r,
  ];
}

String _row(String text, List<PdfRect> rects, int from, int to) {
  final widths = <double>[
    for (var i = from; i < to && i < rects.length; i++)
      if (text[i].trim().isNotEmpty) (rects[i].right - rects[i].left).abs(),
  ]..sort();
  final w = widths.isEmpty ? 4.0 : widths[widths.length ~/ 2];
  final sb = StringBuffer();
  int? prev; // index of the last letter written
  var space = false;
  for (var i = from; i < to; i++) {
    final c = text[i];
    if (c.trim().isEmpty) {
      space = true;
      continue;
    }
    if (prev != null) {
      final gap = i < rects.length && prev < rects.length
          ? rects[i].left - rects[prev].right
          : 0.0;
      if (gap > w * 2.2) {
        sb.write('  '); // a column gap
      } else if (space) {
        sb.write(' ');
      }
    }
    sb.write(c);
    prev = i;
    space = false;
  }
  return sb.toString().trim();
}
