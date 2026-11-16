import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:meditation_timer/main.dart';

Finder _menuIcon() => find.byWidgetPredicate(
      (w) =>
          w is SvgPicture &&
          (w.bytesLoader as SvgAssetLoader).assetName == 'assets/images/more_menu.svg',
    );

void main() {
  // В тестах шрифты из pubspec не подхватываются автоматически: без Nunito
  // ширина текста шапки считается по метрикам тестового шрифта, заголовок
  // выталкивает иконку меню за пределы экрана, и тап по ней промахивается.
  // Загружаем шрифт явно — как в реальном приложении.
  setUpAll(() async {
    final loader = FontLoader('Nunito')
      ..addFont(rootBundle.load('assets/fonts/Nunito-Variable.ttf'));
    await loader.load();
  });

  testWidgets('menu opens from the more icon and closes on outside tap', (tester) async {
    await tester.pumpWidget(const MeditationTimerApp());
    await tester.pump();

    expect(find.text('version 0.1.2'), findsNothing);
    expect(find.text('Exit'), findsNothing);

    await tester.tap(_menuIcon());
    await tester.pump();

    expect(find.text('version 0.1.2'), findsOneWidget);
    expect(find.text('Exit'), findsOneWidget);

    final versionText = tester.widget<Text>(find.text('version 0.1.2'));
    final exitText = tester.widget<Text>(find.text('Exit'));
    for (final text in [versionText, exitText]) {
      expect(text.style?.fontFamily, 'Nunito');
      expect(text.style?.fontWeight, FontWeight.w400);
      expect(text.style?.decoration, TextDecoration.none);
    }

    // Тап по пункту version ничего не делает — меню остаётся открытым.
    await tester.tap(find.text('version 0.1.2'));
    await tester.pump();
    expect(find.text('Exit'), findsOneWidget);

    // Тап вне меню закрывает его.
    await tester.tapAt(const Offset(400, 500));
    await tester.pump();
    expect(find.text('version 0.1.2'), findsNothing);
    expect(find.text('Exit'), findsNothing);
  });

  testWidgets('tapping the more icon again toggles the menu closed', (tester) async {
    await tester.pumpWidget(const MeditationTimerApp());
    await tester.pump();

    await tester.tap(_menuIcon());
    await tester.pump();
    expect(find.text('Exit'), findsOneWidget);

    // Повторный тап: пока меню открыто, барьер накрывает иконку, поэтому
    // тап попадает в барьер и тоже закрывает меню (штатное поведение).
    await tester.tap(_menuIcon(), warnIfMissed: false);
    await tester.pump();
    expect(find.text('Exit'), findsNothing);
  });
}
