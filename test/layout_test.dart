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

  testWidgets('main screen spacing and session button position match the design', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MeditationTimerApp());
    await tester.pump();
    tester.takeException();

    final title = tester.getRect(find.text('Meditation Timer'));
    final menu = tester.getRect(_svg('assets/images/more_menu.svg'));
    final preparation = tester.getRect(_card('Preparation'));
    final interval = tester.getRect(_card('Interval Bell'));
    final practice = tester.getRect(_card('Practice'));
    final volume = tester.getRect(find.byWidgetPredicate(
      (widget) => widget.runtimeType.toString() == '_VolumeCard',
    ));

    expect(title.bottom, closeTo(menu.bottom, 0.001));
    expect(preparation.top - menu.bottom, closeTo(20, 0.001));
    expect(interval.top - preparation.bottom, closeTo(20, 0.001));
    expect(practice.top - interval.bottom, closeTo(20, 0.001));
    expect(volume.left - interval.right, closeTo(20, 0.001));

    final volumeTrack = tester.getRect(find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget.runtimeType.toString() == '_VolumeCard',
      ),
      matching: find.byWidgetPredicate(
        (widget) => widget.runtimeType.toString() == '_VerticalTrack',
      ),
    ).first);
    final intervalTrack = tester.getRect(find.descendant(
      of: _card('Interval Bell'),
      matching: find.byWidgetPredicate(
        (widget) => widget.runtimeType.toString() == '_HorizontalTrack',
      ),
    ).first);
    expect(volumeTrack.bottom, closeTo(intervalTrack.bottom, 0.001));

    final volumeValue = tester.getRect(find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget.runtimeType.toString() == '_VolumeCard',
      ),
      matching: find.text('4'),
    ));
    final intervalValue = tester.getRect(find.descendant(
      of: _card('Interval Bell'),
      matching: find.text('off'),
    ).first);
    expect(volumeValue.top, closeTo(intervalValue.top, 0.001));

    final mainPlay = tester.getRect(_svg('assets/images/play_button.svg'));
    expect(mainPlay.top - practice.bottom, closeTo(874 - mainPlay.bottom, 0.001));

    await tester.pumpWidget(
      const MaterialApp(
        home: SessionScreen(preparationSeconds: 0, practiceMinutes: 24),
      ),
    );
    await tester.pump();
    final sessionControl = tester.getRect(find.bySemanticsLabel('Pause meditation'));
    expect(874 - sessionControl.bottom, closeTo(874 - mainPlay.bottom, 0.001));
  });

  testWidgets('system back leaves the session screen', (tester) async {
    await tester.pumpWidget(const MeditationTimerApp());
    await tester.pump();
    tester.takeException();

    final play = _svg('assets/images/play_button.svg');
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
