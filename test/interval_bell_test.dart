import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:meditation_timer/main.dart';

List<String> _bellCardTexts(WidgetTester tester) {
  final card = find.byWidgetPredicate(
    (w) => w.runtimeType.toString() == '_IntervalBellCard',
  );
  final texts = find.descendant(of: card, matching: find.byType(Text));
  return tester.widgetList<Text>(texts).map((t) => t.data ?? '').toList();
}

int? _selectedBell(WidgetTester tester) {
  final dynamic card = tester.widget<Widget>(
    find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_IntervalBellCard',
    ),
  );
  return card.selectedValue as int?;
}

Future<void> _tapPractice(WidgetTester tester, double fraction) async {
  final card = find.byWidgetPredicate(
    (w) =>
        w.runtimeType.toString() == '_TimerSettingCard' &&
        (w as dynamic).title == 'Practice',
  );
  await _tapCardSlider(tester, card, fraction);
}

Future<void> _tapBell(WidgetTester tester, double fraction) async {
  final card = find.byWidgetPredicate(
    (w) => w.runtimeType.toString() == '_IntervalBellCard',
  );
  await _tapCardSlider(tester, card, fraction);
}

Future<void> _tapCardSlider(
  WidgetTester tester,
  Finder card,
  double fraction,
) async {
  final rect = tester.getRect(card);
  // Тап по строке подписей слайдера; не ровно по краю — hit-test не включает границу.
  await tester.tapAt(
    Offset(rect.left + 20 + (rect.width - 40) * fraction, rect.top + 121),
  );
  await tester.pump();
}

Future<void> _pumpMainScreen(WidgetTester tester) async {
  await tester.pumpWidget(const MeditationTimerApp());
  await tester.pump();
  await tester.pump();
  tester.takeException();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'default settings and interval bell options match practice duration',
    (tester) async {
      await _pumpMainScreen(tester);

      expect(find.text('30 sec'), findsOneWidget);
      expect(find.text('12 min'), findsOneWidget);
      expect(_bellCardTexts(tester), containsAllInOrder(['Off', '6']));

      await _tapPractice(tester, 0);
      expect(_bellCardTexts(tester), containsAllInOrder(['Off']));

      await _tapPractice(tester, 2 / 6);
      expect(_bellCardTexts(tester), containsAllInOrder(['Off', '12']));

      await _tapPractice(tester, 3 / 6);
      expect(_bellCardTexts(tester), containsAllInOrder(['Off', '12', '24']));

      await _tapPractice(tester, 4 / 6);
      expect(
        _bellCardTexts(tester),
        containsAllInOrder(['Off', '12', '24', '36']),
      );

      await _tapPractice(tester, 5 / 6);
      expect(
        _bellCardTexts(tester),
        containsAllInOrder(['Off', '12', '24', '36', '48']),
      );

      await _tapPractice(tester, 0.97);
      expect(
        _bellCardTexts(tester),
        containsAllInOrder(['Off', '12', '24', '36', '48', '60']),
      );
    },
  );

  testWidgets('each practice duration retains its own selected interval', (
    tester,
  ) async {
    await _pumpMainScreen(tester);

    await _tapPractice(tester, 2 / 6);
    expect(_selectedBell(tester), isNull);

    await _tapBell(tester, 0.97);
    await _tapPractice(tester, 3 / 6);
    expect(_selectedBell(tester), isNull);

    await _tapPractice(tester, 1 / 6);
    expect(_selectedBell(tester), isNull);

    await _tapPractice(tester, 2 / 6);
    expect(_selectedBell(tester), 12);

    await _tapPractice(tester, 0);
    expect(_selectedBell(tester), isNull);

    await _tapPractice(tester, 2 / 6);
    expect(_selectedBell(tester), 12);
  });

  testWidgets('selected settings are restored after restarting the app', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'preparation_index': 3,
      'practice_index': 3,
      'bell_index_36': 2,
      'volume': 7,
    });
    await _pumpMainScreen(tester);

    expect(find.text('45 sec'), findsOneWidget);
    expect(find.text('36 min'), findsOneWidget);
    expect(_selectedBell(tester), 24);
  });
}
