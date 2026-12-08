import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meditation_timer/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

Finder _svg(String assetName) => find.byWidgetPredicate(
  (widget) =>
      widget is SvgPicture &&
      (widget.bytesLoader as SvgAssetLoader).assetName == assetName,
);

Finder _card(String title) => find.ancestor(
  of: find.text(title),
  matching: find.byWidgetPredicate(
    (widget) => widget.runtimeType.toString() == '_CardSurface',
  ),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'main screen spacing and session button position match the design',
    (tester) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const MeditationTimerApp());
      await tester.pump();
      tester.takeException();

      final title = tester.getRect(find.text('Meditation Timer'));
      final menu = tester.getRect(_svg('assets/images/menu.svg'));
      final preparation = tester.getRect(_card('Preparation'));
      final interval = tester.getRect(_card('Interval Bell'));
      final practice = tester.getRect(_card('Practice'));
      final volume = tester.getRect(
        find.byWidgetPredicate(
          (widget) => widget.runtimeType.toString() == '_VolumeCard',
        ),
      );

      expect(title.bottom, closeTo(menu.bottom, 0.001));
      expect(preparation.top - menu.bottom, closeTo(20, 0.001));
      expect(interval.top - preparation.bottom, closeTo(20, 0.001));
      expect(practice.top - interval.bottom, closeTo(20, 0.001));
      expect(volume.left - interval.right, closeTo(20, 0.001));

      final sliderFinder = find.byWidgetPredicate(
        (widget) => widget.runtimeType.toString() == '_DiscreteSlider',
      );
      for (final title in ['Preparation', 'Interval Bell', 'Practice']) {
        final card = _card(title);
        final sliderRect = tester.getRect(
          find.descendant(of: card, matching: sliderFinder),
        );
        final manualRect = tester.getRect(find.bySemanticsLabel('Edit $title'));
        final bellTarget = find.ancestor(
          of: find.descendant(
            of: card,
            matching: _svg('assets/images/bell.svg'),
          ),
          matching: find.byType(GestureDetector),
        );
        expect(sliderRect.height, 48);
        expect(sliderRect.top, greaterThanOrEqualTo(manualRect.bottom));
        expect(
          sliderRect.top,
          greaterThanOrEqualTo(tester.getRect(bellTarget).bottom),
        );
        expect(
          sliderRect.bottom,
          lessThanOrEqualTo(tester.getRect(card).bottom),
        );
      }

      final volumeTrack = tester.getRect(
        find
            .descendant(
              of: find.byWidgetPredicate(
                (widget) => widget.runtimeType.toString() == '_VolumeCard',
              ),
              matching: find.byWidgetPredicate(
                (widget) => widget.runtimeType.toString() == '_VerticalTrack',
              ),
            )
            .first,
      );
      final intervalTrack = tester.getRect(
        find
            .descendant(
              of: _card('Interval Bell'),
              matching: find.byWidgetPredicate(
                (widget) => widget.runtimeType.toString() == '_HorizontalTrack',
              ),
            )
            .first,
      );
      expect(volumeTrack.bottom, closeTo(intervalTrack.bottom, 0.001));

      final volumeValue = tester.getRect(
        find.descendant(
          of: find.byWidgetPredicate(
            (widget) => widget.runtimeType.toString() == '_VolumeCard',
          ),
          matching: find.text('4'),
        ),
      );
      final intervalValue = tester.getRect(
        find
            .descendant(of: _card('Interval Bell'), matching: find.text('Off'))
            .first,
      );
      expect(volumeValue.top, closeTo(intervalValue.top, 0.001));

      final volumeIcon = tester.getRect(_svg('assets/images/volume_icon.svg'));
      final preparationBell = tester.getRect(
        find.descendant(
          of: _card('Preparation'),
          matching: _svg('assets/images/bell.svg'),
        ),
      );
      expect(volumeIcon.center.dy, closeTo(preparationBell.center.dy, 0.001));

      final mainPlay = tester.getRect(
        find.bySemanticsLabel('Start meditation'),
      );
      expect(
        mainPlay.top - practice.bottom,
        closeTo(874 - mainPlay.bottom, 0.001),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: SessionScreen(preparationSeconds: 0, practiceMinutes: 24),
        ),
      );
      await tester.pump();
      final sessionControl = tester.getRect(
        find.bySemanticsLabel('Pause meditation'),
      );
      expect(
        874 - sessionControl.bottom,
        closeTo(874 - mainPlay.bottom, 0.001),
      );
    },
  );

  testWidgets('system back leaves the session screen', (tester) async {
    await tester.pumpWidget(const MeditationTimerApp());
    await tester.pump();
    tester.takeException();

    final play = find.bySemanticsLabel('Start meditation');
    await tester.ensureVisible(play);
    await tester.tap(play);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SessionScreen), findsOneWidget);

    final handled = await tester.binding.handlePopRoute();
    expect(handled, isTrue);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.byType(SessionScreen), findsNothing);
    expect(find.text('Meditation Timer'), findsOneWidget);
  });
}
