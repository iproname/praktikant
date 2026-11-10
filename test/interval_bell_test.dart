import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:meditation_timer/main.dart';

List<String> _bellCardTexts(WidgetTester tester) {
  final card = find.byWidgetPredicate(
    (w) => w.runtimeType.toString() == '_IntervalBellCard',
  );
  final texts = find.descendant(of: card, matching: find.byType(Text));
  return tester.widgetList<Text>(texts).map((t) => t.data ?? '').toList();
}

Future<void> _tapPractice(WidgetTester tester, double fraction) async {
  final card = find.byWidgetPredicate(
    (w) =>
        w.runtimeType.toString() == '_TimerSettingCard' &&
        (w as dynamic).title == 'Practice',
  );
  final rect = tester.getRect(card);
  // Тап по строке подписей слайдера; не ровно по краю — hit-test не включает границу.
  await tester.tapAt(Offset(rect.left + 20 + (rect.width - 40) * fraction, rect.top + 121));
  await tester.pump();
}

void main() {
  testWidgets('interval bell options depend on practice duration', (tester) async {
    await tester.pumpWidget(const MeditationTimerApp());
    await tester.pump();
    // В тестах не загружается шрифт Nunito, ширина текста шапки считается
    // по метрикам тестового шрифта и даёт ложное переполнение — снимаем его.
    tester.takeException();

    // По умолчанию Practice = 24 min.
    expect(_bellCardTexts(tester), containsAllInOrder(['off', '12', 'off']));

    await _tapPractice(tester, 5 / 6);
    expect(
      _bellCardTexts(tester),
      containsAllInOrder(['off', '12', '24', '36', '48', 'off']),
    );

    await _tapPractice(tester, 0.97);
    expect(
      _bellCardTexts(tester),
      containsAllInOrder(['off', '12', '24', '36', '48', '60', 'off']),
    );
  });
}
