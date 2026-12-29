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

/// A page's text as printed lines, rebuilt from where each character sits
/// (some PDFs, e.g. CIMB Clicks, store text out of order: "15." here, its
/// cents "60" and "MYR" elsewhere). Kept apart for tests.
///
/// - Lines: characters whose boxes overlap in height form one line (dots and
///   dashes are small boxes, so they join the line around them).
/// - Spaces: where the engine's text had one, or the gap is wider than about
///   a third of the font size; a gap over about 1.5 font sizes is a table
///   column, written as two spaces.
/// - A blank line ('') marks a bigger gap between lines than usual: the
///   edge of a table cell, so the parser can keep each transaction's lines
///   together.
List<String> rowsFromChars(String text, List<PdfRect> rects) {
  final chars = <_Ch>[];
  for (var i = 0; i < text.length && i < rects.length; i++) {
    if (text[i].trim().isEmpty) continue;
    final b = rects[i];
    if (b.top - b.bottom <= 0) continue;
    chars.add(_Ch(i, text[i], b.left, b.right, b.bottom, b.top));
  }
  if (chars.isEmpty) return [];
  // Top of the page first (PDF y grows upwards).
  chars.sort((a, b) => b.mid.compareTo(a.mid));
  final lines = <_Line>[];
  for (final c in chars) {
    _Line? hit;
    for (final l in lines.reversed.take(3)) {
      final overlap =
          (c.top < l.top ? c.top : l.top) -
          (c.bottom > l.bottom ? c.bottom : l.bottom);
      final smaller = (c.top - c.bottom) < (l.top - l.bottom)
          ? (c.top - c.bottom)
          : (l.top - l.bottom);
      if (overlap > smaller * 0.4) {
        hit = l;
        break;
      }
    }
    if (hit == null) {
      lines.add(_Line()..add(c));
    } else {
      hit.add(c);
    }
  }
  lines.sort((a, b) => b.mid.compareTo(a.mid));
  // Usual distance between lines, to spot the bigger gaps between cells.
  final steps = <double>[
    for (var i = 1; i < lines.length; i++) lines[i - 1].mid - lines[i].mid,
  ]..sort();
  final usual = steps.isEmpty ? 0.0 : steps[steps.length ~/ 3];
  final out = <String>[];
  for (var i = 0; i < lines.length; i++) {
    if (i > 0 && usual > 0 && lines[i - 1].mid - lines[i].mid > usual * 1.8) {
      out.add('');
    }
    final r = lines[i].render(text);
    if (r.isNotEmpty) out.add(r);
  }
  return out;
}

class _Ch {
  final int index;
  final String c;
  final double left, right, bottom, top;
  _Ch(this.index, this.c, this.left, this.right, this.bottom, this.top);
  double get mid => (top + bottom) / 2;
}

class _Line {
  final chars = <_Ch>[];
  double top = -1e9, bottom = 1e9;
  void add(_Ch c) {
    chars.add(c);
    if (c.top > top) top = c.top;
    if (c.bottom < bottom) bottom = c.bottom;
  }

  double get mid => (top + bottom) / 2;

  String render(String text) {
    chars.sort((a, b) => a.left.compareTo(b.left));
    // Font size from the tallest letters (capitals are ~0.7 of it).
    final hs = chars.map((c) => c.top - c.bottom).toList()..sort();
    final em = hs[(hs.length * 0.8).floor().clamp(0, hs.length - 1)] / 0.7;
    final sb = StringBuffer();
    _Ch? prev;
    for (final c in chars) {
      if (prev != null) {
        final gap = c.left - prev.right;
        final textSpace =
            c.index > prev.index + 1 &&
            c.index - prev.index < 4 &&
            text.substring(prev.index + 1, c.index).trim().isEmpty;
        if (gap > em * 1.5) {
          sb.write('  ');
        } else if (textSpace || gap > em * 0.3) {
          sb.write(' ');
        }
      }
      sb.write(c.c);
      prev = c;
    }
    return sb.toString().trim();
  }
}
