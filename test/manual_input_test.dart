import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meditation_timer/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

Finder _timerCard(String title) => find.byWidgetPredicate(
  (widget) =>
      widget.runtimeType.toString() == '_TimerSettingCard' &&
      (widget as dynamic).title == title,
);

Finder _intervalCard() => find.byWidgetPredicate(
  (widget) => widget.runtimeType.toString() == '_IntervalBellCard',
);

dynamic _slider(WidgetTester tester, Finder card) {
  final dynamic slider = tester.widget<Widget>(
    find.descendant(
      of: card,
      matching: find.byWidgetPredicate(
        (widget) => widget.runtimeType.toString() == '_DiscreteSlider',
      ),
    ),
  );
  return slider;
}

Finder _thumb(Finder card, String assetName) => find.descendant(
  of: card,
  matching: find.byWidgetPredicate(
    (widget) =>
        widget is SvgPicture &&
        (widget.bytesLoader as SvgAssetLoader).assetName == assetName,
  ),
);

Future<void> _pumpMainScreen(WidgetTester tester) async {
  tester.view.physicalSize = const Size(402, 874);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MeditationTimerApp());
  await tester.pump();
  await tester.pump();
}

Future<void> _enter(
  WidgetTester tester,
  Key key,
  String value, {
  bool submit = false,
}) async {
  await tester.enterText(find.byKey(key), value);
  await tester.pump();
  if (submit) {
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
  }
}

Future<void> _editPractice(
  WidgetTester tester,
  String current,
  String hours,
  String minutes,
) async {
  await tester.tap(find.text(current));
  await tester.pump();
  await _enter(tester, const ValueKey('Practice-input'), hours);
  await _enter(tester, const ValueKey('Practice-minutes'), minutes);
}

Future<void> _tapSlider(
  WidgetTester tester,
  Finder card,
  double fraction,
) async {
  final rect = tester.getRect(card);
  await tester.tapAt(
    Offset(rect.left + 20 + (rect.width - 40) * fraction, rect.top + 121),
  );
  await tester.pump();
}

void main() {
  setUpAll(() async {
    final loader = FontLoader('Nunito')
      ..addFont(rootBundle.load('assets/fonts/Nunito-Variable.ttf'));
    await loader.load();
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('untouched manual editors preserve values on outside tap', (
    tester,
  ) async {
    await _pumpMainScreen(tester);

    for (final value in ['30 sec', 'Off', '12 min']) {
      await tester.tap(find.text(value));
      await tester.pump();
      await tester.tapAt(const Offset(1, 1));
      await tester.pump();
      expect(find.text(value), findsOneWidget);
    }
  });

  testWidgets(
    'preparation confirms two digits, keyboard action and outside tap',
    (tester) async {
      await _pumpMainScreen(tester);

      await tester.tap(find.text('30 sec'));
      await tester.pump();
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('Preparation-input')),
      );
      expect(field.keyboardType, TextInputType.number);
      await _enter(tester, const ValueKey('Preparation-input'), '42');
      expect(find.text('42 sec'), findsOneWidget);
      expect(find.byKey(const ValueKey('Preparation-input')), findsNothing);

      await tester.tap(find.text('42 sec'));
      await tester.pump();
      await _enter(
        tester,
        const ValueKey('Preparation-input'),
        '7',
        submit: true,
      );
      expect(find.text('7 sec'), findsOneWidget);

      await tester.tap(find.text('7 sec'));
      await tester.pump();
      await _enter(tester, const ValueKey('Preparation-input'), '8');
      await tester.tapAt(const Offset(1, 1));
      await tester.pump();
      expect(find.text('8 sec'), findsOneWidget);

      await tester.tap(find.text('8 sec'));
      await tester.pump();
      await _enter(tester, const ValueKey('Preparation-input'), '999');
      expect(find.text('99 sec'), findsOneWidget);

      await tester.tap(find.text('99 sec'));
      await tester.pump();
      await _enter(tester, const ValueKey('Preparation-input'), '00');
      expect(
        find.descendant(
          of: _timerCard('Preparation'),
          matching: find.text('Off'),
        ),
        findsNWidgets(2),
      );
    },
  );

  testWidgets('interval is shorter than practice and zero turns it off', (
    tester,
  ) async {
    await _pumpMainScreen(tester);
    expect(_slider(tester, _intervalCard()).fraction, 0.0);

    await tester.tap(find.text('Off'));
    await tester.pump();
    await _enter(tester, const ValueKey('Interval Bell-input'), '61');
    expect((tester.widget(_intervalCard()) as dynamic).selectedValue, 11);

    await tester.tap(find.textContaining('11 min', findRichText: true));
    await tester.pump();
    await _enter(tester, const ValueKey('Interval Bell-input'), '00');
    expect((tester.widget(_intervalCard()) as dynamic).selectedValue, isNull);
    expect(find.text('Off'), findsOneWidget);

    await tester.tap(find.text('Off'));
    await tester.pump();
    await _enter(tester, const ValueKey('Interval Bell-input'), '5');
    await tester.tapAt(const Offset(1, 1));
    await tester.pump();
    expect((tester.widget(_intervalCard()) as dynamic).selectedValue, 5);

    await _editPractice(tester, '12 min', '00', '60');
    expect(find.text('60 min'), findsOneWidget);
    await tester.tap(find.text('Off'));
    await tester.pump();
    await _enter(tester, const ValueKey('Interval Bell-input'), '60');
    expect((tester.widget(_intervalCard()) as dynamic).selectedValue, 59);
  });

  testWidgets('practice uses hours and minutes and clamps the total duration', (
    tester,
  ) async {
    await _pumpMainScreen(tester);

    await _editPractice(tester, '12 min', '01', '30');
    expect(find.text('1 h 30 min'), findsOneWidget);

    await _editPractice(tester, '1 h 30 min', '00', '60');
    expect(find.text('60 min'), findsOneWidget);

    await _editPractice(tester, '60 min', '', '60');
    expect(find.text('60 min'), findsOneWidget);

    await _editPractice(tester, '60 min', '00', '00');
    expect(find.text('1 min'), findsOneWidget);

    await _editPractice(tester, '1 min', '99', '99');
    expect(find.text('12 h 0 min'), findsOneWidget);
  });

  testWidgets('Enter moves from hours to minutes and then confirms practice', (
    tester,
  ) async {
    await _pumpMainScreen(tester);

    await tester.tap(find.text('12 min'));
    await tester.pump();
    await _enter(tester, const ValueKey('Practice-input'), '2', submit: true);
    final minutes = tester.widget<TextField>(
      find.byKey(const ValueKey('Practice-minutes')),
    );
    expect(minutes.focusNode!.hasPrimaryFocus, isTrue);

    await _enter(tester, const ValueKey('Practice-minutes'), '3', submit: true);
    expect(find.text('2 h 3 min'), findsOneWidget);
  });

  testWidgets(
    'Backspace in empty minutes returns to hours and deletes a digit',
    (tester) async {
      await _pumpMainScreen(tester);

      await tester.tap(find.text('12 min'));
      await tester.pump();
      await _enter(tester, const ValueKey('Practice-input'), '12');
      final minutes = tester.widget<TextField>(
        find.byKey(const ValueKey('Practice-minutes')),
      );
      minutes.controller!.clear();
      minutes.focusNode!.requestFocus();
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      final hours = tester.widget<TextField>(
        find.byKey(const ValueKey('Practice-input')),
      );
      expect(hours.controller!.text, '1');
      expect(hours.focusNode!.hasPrimaryFocus, isTrue);
    },
  );

  testWidgets('Delete at the end of hours removes the first minute digit', (
    tester,
  ) async {
    await _pumpMainScreen(tester);

    await tester.tap(find.text('12 min'));
    await tester.pump();
    await _enter(tester, const ValueKey('Practice-input'), '12');
    final hours = tester.widget<TextField>(
      find.byKey(const ValueKey('Practice-input')),
    );
    final minutes = tester.widget<TextField>(
      find.byKey(const ValueKey('Practice-minutes')),
    );
    minutes.controller!.value = const TextEditingValue(
      text: '34',
      selection: TextSelection.collapsed(offset: 0),
    );
    hours.focusNode!.requestFocus();
    hours.controller!.selection = const TextSelection.collapsed(offset: 2);
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pump();
    expect(minutes.controller!.text, '3');
    expect(minutes.controller!.selection.start, 0);
    expect(minutes.focusNode!.hasPrimaryFocus, isTrue);
  });

  testWidgets('arrow keys move between hours and minutes at field boundaries', (
    tester,
  ) async {
    await _pumpMainScreen(tester);

    await tester.tap(find.text('12 min'));
    await tester.pump();
    await _enter(tester, const ValueKey('Practice-input'), '12');
    final hours = tester.widget<TextField>(
      find.byKey(const ValueKey('Practice-input')),
    );
    final minutes = tester.widget<TextField>(
      find.byKey(const ValueKey('Practice-minutes')),
    );
    minutes.controller!.value = const TextEditingValue(
      text: '34',
      selection: TextSelection.collapsed(offset: 0),
    );
    hours.focusNode!.requestFocus();
    hours.controller!.selection = const TextSelection.collapsed(offset: 2);
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(minutes.focusNode!.hasPrimaryFocus, isTrue);
    expect(minutes.controller!.selection.start, 0);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(hours.focusNode!.hasPrimaryFocus, isTrue);
    expect(hours.controller!.selection.start, 2);
  });

  testWidgets(
    'practice slider interpolates and tapping restores a hidden thumb',
    (tester) async {
      await _pumpMainScreen(tester);
      final card = _timerCard('Practice');

      await _editPractice(tester, '12 min', '00', '30');
      expect(_slider(tester, card).fraction, closeTo(2.5 / 6, 0.001));
      expect(_slider(tester, card).showThumb, isTrue);

      await _editPractice(tester, '30 min', '01', '30');
      expect(_slider(tester, card).fraction, 1.0);
      expect(_slider(tester, card).showThumb, isFalse);
      expect(_thumb(card, 'assets/images/slider_thumb.svg'), findsNothing);

      await _tapSlider(tester, card, 0.5);
      expect(find.text('36 min'), findsOneWidget);
      expect(_slider(tester, card).fraction, 0.5);
      expect(_slider(tester, card).showThumb, isTrue);
      expect(_thumb(card, 'assets/images/slider_thumb.svg'), findsOneWidget);
    },
  );

  testWidgets(
    'preparation and interval restore thumbs after values above the scale',
    (tester) async {
      await _pumpMainScreen(tester);
      final preparation = _timerCard('Preparation');

      await tester.tap(find.text('30 sec'));
      await tester.pump();
      await _enter(tester, const ValueKey('Preparation-input'), '90');
      expect(_slider(tester, preparation).showThumb, isFalse);
      expect(_slider(tester, preparation).fraction, 1.0);

      await _tapSlider(tester, preparation, 0);
      expect(
        find.descendant(of: preparation, matching: find.text('Off')),
        findsNWidgets(2),
      );
      expect(_slider(tester, preparation).showThumb, isTrue);

      await tester.tap(
        find.descendant(of: _intervalCard(), matching: find.text('Off')),
      );
      await tester.pump();
      await _enter(tester, const ValueKey('Interval Bell-input'), '30');
      expect(_slider(tester, _intervalCard()).showThumb, isFalse);

      await _tapSlider(tester, _intervalCard(), 0.97);
      expect((tester.widget(_intervalCard()) as dynamic).selectedValue, 6);
      expect(_slider(tester, _intervalCard()).showThumb, isTrue);

      await tester.tap(find.textContaining('6 min', findRichText: true));
      await tester.pump();
      await _enter(tester, const ValueKey('Interval Bell-input'), '03');
      expect(_slider(tester, _intervalCard()).fraction, 0.5);
      expect(_slider(tester, _intervalCard()).showThumb, isTrue);
    },
  );

  testWidgets('custom practice durations use generalized interval scales', (
    tester,
  ) async {
    await _pumpMainScreen(tester);

    await _editPractice(tester, '12 min', '00', '30');
    expect((tester.widget(_intervalCard()) as dynamic).values, [null, 12, 24]);

    await _editPractice(tester, '30 min', '01', '30');
    expect((tester.widget(_intervalCard()) as dynamic).values, [
      null,
      12,
      24,
      36,
      48,
      60,
    ]);
  });

  testWidgets('manual settings and their interval persist across restart', (
    tester,
  ) async {
    await _pumpMainScreen(tester);

    await tester.tap(find.text('30 sec'));
    await tester.pump();
    await _enter(tester, const ValueKey('Preparation-input'), '42');
    await _editPractice(tester, '12 min', '01', '30');
    await tester.tap(find.text('Off'));
    await tester.pump();
    await _enter(tester, const ValueKey('Interval Bell-input'), '30');

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getInt('preparation_seconds'), 42);
    expect(preferences.getInt('practice_minutes'), 90);
    expect(preferences.getInt('bell_minutes_90'), 30);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pumpWidget(const MeditationTimerApp());
    await tester.pump();
    await tester.pump();

    expect(find.text('42 sec'), findsOneWidget);
    expect(find.text('1 h 30 min'), findsOneWidget);
    expect((tester.widget(_intervalCard()) as dynamic).selectedValue, 30);
  });

  testWidgets('session receives manually entered settings', (tester) async {
    await _pumpMainScreen(tester);

    await tester.tap(find.text('30 sec'));
    await tester.pump();
    await _enter(
      tester,
      const ValueKey('Preparation-input'),
      '7',
      submit: true,
    );
    await _editPractice(tester, '12 min', '01', '01');
    await tester.tap(find.text('Off'));
    await tester.pump();
    await _enter(tester, const ValueKey('Interval Bell-input'), '03');

    await tester.tap(find.bySemanticsLabel('Start meditation'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final session = tester.widget<SessionScreen>(find.byType(SessionScreen));
    expect(session.preparationSeconds, 7);
    expect(session.practiceMinutes, 61);
    expect(session.intervalMinutes, 3);
    expect(find.text('1 hr 1 min'), findsOneWidget);
  });
}
