import 'package:akarapps/app/about_screen.dart';
import 'package:akarapps/app/home_screen.dart';
import 'package:akarapps/app/modules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('home screen shows a tile for each module', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    expect(find.text('AkarApps'), findsOneWidget);
    for (final m in modules) {
      expect(find.text(m.title), findsOneWidget);
    }
  });

  test('widget links find their module', () {
    expect(
      moduleById(Uri.parse('akarapps://solat').host)!.title,
      'Prayer Times',
    );
    expect(moduleById('nope'), isNull);
    expect(moduleById(null), isNull);
  });

  testWidgets('About shows the changelog from the asset', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AboutScreen()));
    // Loading the asset is real I/O: let it finish outside fake time.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pump();
    expect(find.text('Changelog'), findsOneWidget);
    expect(find.textContaining('AkarCash'), findsWidgets);
  });
}
