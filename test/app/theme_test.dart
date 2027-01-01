import 'package:akarapps/app/app_theme.dart';
import 'package:akarapps/features/cash/screens/cash_home_screen.dart'
    show expenseColor, incomeColor;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('every theme has a unique id and keeps the no-snapshot transitions', () {
    final ids = appThemes.map((t) => t.id).toList();
    expect(ids.toSet().length, ids.length);
    expect(ids, containsAll(['wood', 'slate']));
    for (final t in appThemes) {
      for (final d in [t.light, t.dark]) {
        final b = d.pageTransitionsTheme.builders[TargetPlatform.android];
        expect(b, isA<PredictiveBackPageTransitionsBuilder>(), reason: t.id);
        expect(
          (b! as PredictiveBackPageTransitionsBuilder).allowSnapshotting,
          isFalse,
          reason: t.id,
        );
      }
    }
  });

  test('the chosen theme is remembered; an unknown one falls back', () async {
    SharedPreferences.setMockInitialValues({});
    await AppTheme.set('wood');
    AppTheme.current.value = 'slate';
    await AppTheme.load();
    expect(AppTheme.current.value, 'wood');
    expect(AppTheme.byId('gone').id, appThemes.first.id);
    SharedPreferences.setMockInitialValues({'app_theme': 'gone'});
    AppTheme.current.value = 'slate';
    await AppTheme.load();
    expect(AppTheme.current.value, 'slate');
  });

  testWidgets('picking a theme in the sheet switches it', (t) async {
    SharedPreferences.setMockInitialValues({});
    AppTheme.current.value = 'slate';
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () => pickTheme(c),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.text('Wood'));
    await t.pump();
    expect(AppTheme.current.value, 'wood');
  });

  test('money colours follow the theme: Slate green/coral, Wood blue/red', () {
    AppTheme.current.value = 'slate';
    expect(incomeColor, SlateColors.green);
    expect(expenseColor, SlateColors.coral);
    AppTheme.current.value = 'wood';
    expect(incomeColor, const Color(0xFF4A90E2));
    expect(expenseColor, const Color(0xFFE5534B));
  });
}
