import 'package:akarapps/app/app_theme.dart';
import 'package:akarapps/app/look.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(String theme, Widget child) => MaterialApp(
  theme: AppTheme.byId(theme).light,
  darkTheme: AppTheme.byId(theme).dark,
  themeMode: AppTheme.byId(theme).mode,
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('Slate: pill tabs switch, sunk card and ring draw', (t) async {
    var picked = 'a';
    await t.pumpWidget(
      StatefulBuilder(
        builder: (c, set) => _app(
          'slate',
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PillTabs<String>(
                segments: const [
                  ButtonSegment(value: 'a', label: Text('Expense')),
                  ButtonSegment(value: 'b', label: Text('Income')),
                ],
                selected: {picked},
                onSelectionChanged: (s) => set(() => picked = s.first),
              ),
              const SunkCard(child: Text('inside')),
              const ProgressRing(value: 0.5, center: '5'),
            ],
          ),
        ),
      ),
    );
    expect(find.byType(SegmentedButton<String>), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(Card), findsNothing);
    await t.tap(find.text('Income'));
    await t.pumpAndSettle();
    expect(picked, 'b');
  });

  testWidgets('Wood keeps the plain Material widgets', (t) async {
    await t.pumpWidget(
      _app(
        'wood',
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PillTabs<String>(
              segments: const [ButtonSegment(value: 'a', label: Text('A'))],
              selected: const {'a'},
              onSelectionChanged: (_) {},
            ),
            const SunkCard(child: Text('inside')),
            const ProgressRing(value: 0.5, center: '5'),
          ],
        ),
      ),
    );
    expect(find.byType(SegmentedButton<String>), findsOneWidget);
    expect(find.byType(Card), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });
}
