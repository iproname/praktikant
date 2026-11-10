// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';

import 'package:meditation_timer/main.dart';

void main() {
  testWidgets('shows the meditation settings screen', (WidgetTester tester) async {
    await tester.pumpWidget(const MeditationTimerApp());
    await tester.pump();
    // В тестах не загружается шрифт Nunito, ширина текста шапки считается
    // по метрикам тестового шрифта и даёт ложное переполнение — снимаем его.
    tester.takeException();

    expect(find.text('Meditation Timer'), findsOneWidget);
    expect(find.text('Preparation'), findsOneWidget);
    expect(find.text('Practice'), findsOneWidget);
  });
}
