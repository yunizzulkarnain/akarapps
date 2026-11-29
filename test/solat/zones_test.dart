import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:akarapps/features/solat/data/zones.dart';
import 'package:akarapps/features/solat/screens/zone_picker_screen.dart';
import 'package:akarapps/features/solat/services/zone_store.dart';

void main() {
  test('60 zones, unique codes', () {
    expect(zones.length, 60);
    expect(zones.map((z) => z.code).toSet().length, 60);
    expect(zoneByCode('WLY01')!.areas, contains('Kuala Lumpur'));
    expect(zoneByCode('XXX99'), isNull);
  });

  test('ZoneStore saves and loads', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await ZoneStore.load(), isNull);
    await ZoneStore.save('SGR01');
    expect(await ZoneStore.load(), 'SGR01');
  });

  testWidgets('picker search filters and returns the code', (tester) async {
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked = await Navigator.push<String>(
              context,
              MaterialPageRoute(builder: (_) => const ZonePickerScreen()),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Use current location'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'shah alam');
    await tester.pumpAndSettle();
    expect(find.text('SGR01'), findsOneWidget);
    expect(find.text('WLY01'), findsNothing);

    await tester.tap(find.text('SGR01'));
    await tester.pumpAndSettle();
    expect(picked, 'SGR01');
  });
}
