import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meditation_timer/main.dart';
import 'package:meditation_timer/sound_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

Finder _bellIcon({bool muted = false}) => find.byWidgetPredicate(
      (widget) =>
          widget is SvgPicture &&
          (widget.bytesLoader as SvgAssetLoader).assetName ==
              (muted ? 'assets/images/bell_off.svg' : 'assets/images/bell.svg'),
    );

Finder _assetIcon(String assetName) => find.byWidgetPredicate(
      (widget) =>
          widget is SvgPicture &&
          (widget.bytesLoader as SvgAssetLoader).assetName == assetName,
    );

Future<void> _pumpMainScreen(WidgetTester tester) async {
  await tester.pumpWidget(const MeditationTimerApp());
  await tester.pump();
  await tester.pump();
  tester.takeException();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  setUpAll(() async {
    final loader = FontLoader('Nunito')
      ..addFont(rootBundle.load('assets/fonts/Nunito-Variable.ttf'));
    await loader.load();
  });

  test('default sound selections map to the required audio files', () {
    expect(soundAssetFor(defaultSoundSelections, SoundEvent.preparation), 'Ding 2.mp3');
    expect(soundAssetFor(defaultSoundSelections, SoundEvent.intervalBell), 'Ding 4.mp3');
    expect(soundAssetFor(defaultSoundSelections, SoundEvent.practice), 'Gong 1.mp3');

    final silent = Map.of(defaultSoundSelections)..[SoundEvent.practice] = 0;
    expect(soundAssetFor(silent, SoundEvent.practice), isNull);
  });

  testWidgets('sound menu keeps the selection open and saves it by Select', (tester) async {
    await _pumpMainScreen(tester);

    expect(_bellIcon(), findsNWidgets(3));
    expect(_bellIcon(muted: true), findsNothing);

    await tester.tap(_bellIcon().first);
    await tester.pumpAndSettle();

    for (final label in soundOptionLabels.take(10)) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Select'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(_assetIcon('assets/images/check.svg'), findsOneWidget);
    expect(_assetIcon('assets/images/sound_play.svg'), findsWidgets);

    final cancelLabel = tester.getRect(find.text('Cancel'));
    final selectButton = tester.getRect(
      find.ancestor(
        of: find.text('Select'),
        matching: find.byWidgetPredicate(
          (widget) => widget is Container && widget.decoration is BoxDecoration,
        ),
      ).first,
    );
    expect(selectButton.left - cancelLabel.right, closeTo(20, 0.1));

    final checkIcon = tester.getRect(_assetIcon('assets/images/check.svg'));
    final noneLabelLeft = tester.getRect(find.text('None')).left;
    expect(checkIcon.center.dx, closeTo(noneLabelLeft - 20, 0.1));

    await tester.tap(find.text('Gong 2'));
    await tester.pumpAndSettle();

    expect(find.text('Gong 2'), findsOneWidget);
    expect(
      (await SharedPreferences.getInstance()).getInt(SoundEvent.preparation.preferenceKey),
      isNull,
    );

    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getInt(SoundEvent.preparation.preferenceKey), 9);
    expect(find.text('Gong 2'), findsNothing);

    await tester.tap(_bellIcon().first);
    await tester.pumpAndSettle();
    expect(find.text('Electro 3'), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('Electro 3'), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(find.text('None'), findsOneWidget);
  });

  testWidgets('each bell opens its own menu title with a guard area', (tester) async {
    await _pumpMainScreen(tester);

    const titles = ['Start sound', 'Interval sound', 'End sound'];
    for (var index = 0; index < titles.length; index++) {
      await tester.tap(_bellIcon().at(index));
      await tester.pumpAndSettle();

      final list = tester.getRect(find.byType(ListView));
      final title = tester.getRect(find.text(titles[index]));
      final firstItem = tester.getRect(find.text('None'));

      expect(title.center.dy - list.top, closeTo(29.25, 1));
      expect(firstItem.top - list.top, closeTo(90, 0.5));

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('None switches the card icon to a muted bell only after Select', (tester) async {
    await _pumpMainScreen(tester);

    await tester.tap(_bellIcon().at(1));
    await tester.pumpAndSettle();
    expect(find.text('Select'), findsOneWidget);
    await tester.tap(find.text('None'), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(find.text('Select'), findsOneWidget);
    expect(_bellIcon(muted: true), findsNothing);
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getInt(SoundEvent.intervalBell.preferenceKey), 0);
    expect(_bellIcon(muted: true), findsOneWidget);
  });

  testWidgets('Cancel closes the menu without saving a new selection', (tester) async {
    await _pumpMainScreen(tester);

    await tester.tap(_bellIcon().last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ding 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getInt(SoundEvent.practice.preferenceKey), isNull);
    expect(_bellIcon(muted: true), findsNothing);
  });

  testWidgets('last sound item remains selectable above the bottom safe area', (tester) async {
    await _pumpMainScreen(tester);

    await tester.tap(_bellIcon().first);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -1000));
    await tester.pumpAndSettle();

    expect(find.text('Instrumental 3'), findsOneWidget);
    await tester.tap(find.text('Instrumental 3'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getInt(SoundEvent.preparation.preferenceKey), 18);
  });

  testWidgets('tap outside closes the sound menu', (tester) async {
    await _pumpMainScreen(tester);

    await tester.tap(_bellIcon().last);
    await tester.pumpAndSettle();
    expect(find.text('None'), findsOneWidget);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('None'), findsNothing);
  });
}
