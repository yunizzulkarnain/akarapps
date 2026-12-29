/// Bank-app screenshots: lines of text (from on-phone text recognition) with
/// their boxes in screen pixels (y grows downwards) -> printed rows, the same
/// shape pdfRows gives, so one parser handles both.
///
/// - Pieces whose boxes overlap in height form one row, left to right; a wide
///   gap between them becomes two spaces (a column).
/// - A gap between rows clearly bigger than usual gives a blank row: the
///   edge between two items in the app's list.
library;

typedef TextBox = ({
  String text,
  double left,
  double top,
  double right,
  double bottom,
});

List<String> rowsFromBoxes(List<TextBox> boxes) {
  final items = [
    for (final b in boxes)
      if (b.text.trim().isNotEmpty && b.bottom > b.top) b,
  ]..sort((a, b) => (a.top + a.bottom).compareTo(b.top + b.bottom));
  if (items.isEmpty) return [];
  final rows = <List<TextBox>>[];
  for (final b in items) {
    final h = b.bottom - b.top;
    List<TextBox>? hit;
    if (rows.isNotEmpty) {
      final r = rows.last;
      final top = r.map((x) => x.top).reduce((a, c) => a < c ? a : c);
      final bottom = r.map((x) => x.bottom).reduce((a, c) => a > c ? a : c);
      final overlap =
          (b.bottom < bottom ? b.bottom : bottom) - (b.top > top ? b.top : top);
      if (overlap > h * 0.5) hit = r;
    }
    if (hit == null) {
      rows.add([b]);
    } else {
      hit.add(b);
    }
  }
  double mid(List<TextBox> r) =>
      r.map((x) => (x.top + x.bottom) / 2).reduce((a, c) => a + c) / r.length;
  double height(List<TextBox> r) =>
      r.map((x) => x.bottom - x.top).reduce((a, c) => a > c ? a : c);
  // Usual distance between rows (lines inside one item), to spot the
  // bigger gaps between items.
  final steps = <double>[
    for (var i = 1; i < rows.length; i++) mid(rows[i]) - mid(rows[i - 1]),
  ]..sort();
  final usual = steps.isEmpty ? 0.0 : steps[steps.length ~/ 3];
  final out = <String>[];
  for (var i = 0; i < rows.length; i++) {
    final r = rows[i]..sort((a, b) => a.left.compareTo(b.left));
    if (i > 0) {
      final gap = mid(r) - mid(rows[i - 1]);
      if (gap > usual * 1.6 && gap > height(r) * 1.8) out.add('');
    }
    final sb = StringBuffer();
    for (var j = 0; j < r.length; j++) {
      if (j > 0) sb.write(r[j].left - r[j - 1].right > height(r) ? '  ' : ' ');
      sb.write(r[j].text.trim());
    }
    out.add(sb.toString());
  }
  return out;
}
