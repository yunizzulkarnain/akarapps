import 'package:akarapps/features/cash/statements/screenshot_rows.dart';
import 'package:akarapps/features/cash/statements/statement_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TextBox box(
    String t,
    double left,
    double top, {
    double w = 300,
    double h = 40,
  }) => (text: t, left: left, top: top, right: left + w, bottom: top + h);

  test('rows from text boxes: same height joins, big gaps split items', () {
    final rows = rowsFromBoxes([
      box('20 Dec 2026', 50, 480),
      box('CASH WITHDRAWAL', 50, 590),
      box('-RM 51.00', 640, 592, w: 140),
      box('MBB CT- SAMPLE NAME*', 50, 700),
      box('RM 100.00', 640, 725, w: 140),
      box('Fund Transfer', 50, 750),
    ]);
    expect(rows, [
      '20 Dec 2026',
      '',
      'CASH WITHDRAWAL  -RM 51.00',
      '',
      'MBB CT- SAMPLE NAME*',
      'RM 100.00',
      'Fund Transfer',
    ]);
  });

  test('Maybank app: date headings, -RM out, RM in, overlap counted once', () {
    final shot1 = [
      'Transactions',
      '',
      '20 Dec 2026',
      '',
      'CASH WITHDRAWAL  -RM 51.00',
      '',
      'MBB CT- SAMPLE NAME*',
      'RM 100.00',
      'Fund Transfer',
      '',
      '10 Dec 2026',
      '',
      'DUITNOW QR CUBEBISTRO *',
      '-RM 6.00',
      'QR82574161',
    ];
    final shot2 = [
      'Transactions',
      '',
      '10 Dec 2026',
      '',
      'DUITNOW QR CUBEBISTRO *',
      '-RM 6.00',
      'QR82574161',
      '',
      '8 Dec 2026',
      '',
      'DUITNOW QR FARMASI SAMPLE*  -RM 4.00',
      'QR70826846',
    ];
    final st = parseScreenshotRows([...shot1, '', ...shot2]);
    expect(st.lines.map((l) => l.amountSen), [-400, -600, -5100, 10000]);
    expect(st.lines.map((l) => l.date.day), [8, 10, 20, 20]);
    expect(st.lines[1].merchant, 'Cubebistro');
    expect(st.balancesAddUp, isTrue); // no balances to check
  });

  test('TnG app: date line inside each item', () {
    final st = parseScreenshotRows([
      'TNG Card',
      '',
      'Card Reload  -RM30.00',
      '16/12/2026 18:22:27',
      '',
      'Card Reload  -RM20.00',
      '14/12/2026 19:52:59',
    ]);
    expect(st.bank, 'TnG');
    expect(st.lines.map((l) => (l.date.day, l.amountSen)), [
      (14, -2000),
      (16, -3000),
    ]);
    expect(st.lines.first.desc, 'Card Reload');
  });
}
