import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meditation_timer/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

Finder _assetIcon(String assetName) => find.byWidgetPredicate(
  (widget) =>
      widget is SvgPicture &&
      (widget.bytesLoader as SvgAssetLoader).assetName == assetName,
);

Future<void> _pumpApp(WidgetTester tester) async {
  await tester.pumpWidget(const MeditationTimerApp());
  await tester.pump();
  await tester.pump();
}

void main() {
  setUpAll(() async {
    final loader = FontLoader('Nunito')
      ..addFont(rootBundle.load('assets/fonts/Nunito-Variable.ttf'));
    await loader.load();
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'settings icon replaces the old menu and About shows the version',
    (tester) async {
      await _pumpApp(tester);

      expect(find.byIcon(Icons.more_vert), findsNothing);
      expect(_assetIcon('assets/images/menu.svg'), findsOneWidget);
      final menuTarget = find.bySemanticsLabel('Open settings');
      expect(tester.getRect(menuTarget).size, const Size(48, 48));

      final menuRect = tester.getRect(menuTarget);
      await tester.tapAt(menuRect.centerRight - const Offset(1, 0));
      await tester.pumpAndSettle();

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Haptic feedback'), findsOneWidget);
      expect(find.text('Do Not Disturb'), findsOneWidget);
      expect(find.text('Feedback'), findsOneWidget);
      expect(find.text('About'), findsOneWidget);
      expect(find.byType(Switch), findsNWidgets(2));
      final backTarget = find.bySemanticsLabel('Back to Meditation Timer');
      expect(tester.getRect(backTarget).size, const Size(48, 48));
      final hapticSwitch = tester.widget<Switch>(find.byType(Switch).first);
      expect(hapticSwitch.activeTrackColor, const Color(0xFFB8BDD1));
      expect(hapticSwitch.activeThumbColor, const Color(0xFF25242A));

      await tester.tap(find.text('About'));
      await tester.pumpAndSettle();
      expect(find.textContaining('completely free'), findsOneWidget);
      final closeTarget = find.bySemanticsLabel('Close About');
      final closeRect = tester.getRect(closeTarget);
      expect(closeRect.size, const Size(48, 48));
      final version = tester.widget<Text>(find.text('version 0.4.2'));
      expect(version.style?.fontSize, 12);
      expect(version.style?.color, const Color(0xFFB7B7B7));

      await tester.tapAt(closeRect.centerLeft + const Offset(1, 0));
      await tester.pumpAndSettle();
      expect(find.textContaining('completely free'), findsNothing);

      await tester.tap(find.text('About'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ok'));
      await tester.pumpAndSettle();
      final backRect = tester.getRect(backTarget);
      await tester.tapAt(backRect.topRight + const Offset(-1, 1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final pageView = tester.widget<PageView>(find.byType(PageView));
      expect(pageView.controller!.page, greaterThan(0));
      expect(pageView.controller!.page, lessThan(1));
      await tester.pumpAndSettle();
      expect(pageView.controller!.page, 1);
    },
  );

  testWidgets(
    'haptic preference is saved and other switches stay independent',
    (tester) async {
      await _pumpApp(tester);
      await tester.tap(find.bySemanticsLabel('Open settings'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(Switch).first);
      await tester.pump();
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getBool('haptic_feedback'), isFalse);
      expect(preferences.getBool('do_not_disturb'), isFalse);
    },
  );

  testWidgets('slider drag does not swipe pages and restores them on release', (
    tester,
  ) async {
    await _pumpApp(tester);
    final pageFinder = find.byType(PageView);
    final slider = find.byWidgetPredicate(
      (widget) => widget.runtimeType.toString() == '_DiscreteSlider',
    );
    final gesture = await tester.startGesture(
      tester.getRect(slider.first).center,
    );
    await tester.pump();

    expect(
      tester.widget<PageView>(pageFinder).physics,
      isA<NeverScrollableScrollPhysics>(),
    );
    await gesture.moveBy(const Offset(80, 0));
    await tester.pump();
    expect(tester.widget<PageView>(pageFinder).controller!.page, 1);

    await gesture.up();
    await tester.pump();
    expect(
      tester.widget<PageView>(pageFinder).physics,
      isA<PageScrollPhysics>(),
    );
  });

  testWidgets(
    'swipes open both side screens and practice does not auto-start',
    (tester) async {
      await _pumpApp(tester);
      final pageFinder = find.byType(PageView);

      await tester.drag(pageFinder, const Offset(350, 0));
      await tester.pumpAndSettle();
      expect(tester.widget<PageView>(pageFinder).controller!.page, 0);

      await tester.drag(pageFinder, const Offset(-350, 0));
      await tester.pumpAndSettle();
      expect(tester.widget<PageView>(pageFinder).controller!.page, 1);

      await tester.drag(pageFinder, const Offset(-350, 0));
      await tester.pumpAndSettle();
      expect(tester.widget<PageView>(pageFinder).controller!.page, 2);
      expect(find.text('00:30'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      expect(find.text('00:30'), findsOneWidget);
      expect(find.bySemanticsLabel('Resume meditation'), findsOneWidget);
    },
  );
}
