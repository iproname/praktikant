import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:meditation_timer/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeClock {
  _FakeClock() : now = DateTime(2026, 11, 6, 12);
  DateTime now;
  DateTime call() => now;
  void advance(Duration duration) => now = now.add(duration);
}

Finder _svg(String assetName) => find.byWidgetPredicate(
  (w) =>
      w is SvgPicture &&
      (w.bytesLoader as SvgAssetLoader).assetName == assetName,
);

dynamic _ringPainter(WidgetTester tester) {
  final customPaint = tester.firstWidget(
    find.byWidgetPredicate(
      (w) =>
          w is CustomPaint &&
          w.painter.runtimeType.toString() == '_SessionRingPainter',
    ),
  ) as CustomPaint;
  return customPaint.painter;
}

Future<void> _pumpSession(
  WidgetTester tester,
  _FakeClock clock, {
  int preparationSeconds = 0,
  int? practiceMinutes = 24,
  int? intervalMinutes,
  int volume = 10,
  void Function(SessionSound sound, double volume)? onSound,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: SessionScreen(
        preparationSeconds: preparationSeconds,
        practiceMinutes: practiceMinutes,
        intervalMinutes: intervalMinutes,
        volume: volume,
        onSound: onSound ?? (_, _) {},
        clock: clock.call,
      ),
    ),
  );
  await tester.pump();
}

Future<void> _advance(
  WidgetTester tester,
  _FakeClock clock,
  Duration duration,
) async {
  clock.advance(duration);
  await tester.pump(duration);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('counts down preparation, then counts practice up', (
    tester,
  ) async {
    final clock = _FakeClock();
    await _pumpSession(
      tester,
      clock,
      preparationSeconds: 30,
      practiceMinutes: 24,
      intervalMinutes: 12,
    );

    expect(find.text('00:30'), findsOneWidget);
    expect(find.text('24 min'), findsOneWidget);

    await _advance(tester, clock, const Duration(seconds: 5));
    expect(find.text('00:25'), findsOneWidget);

    await _advance(tester, clock, const Duration(seconds: 26));
    expect(find.text('00:01'), findsOneWidget);
  });

  testWidgets('preparation off starts practice immediately', (tester) async {
    final clock = _FakeClock();
    await _pumpSession(tester, clock, practiceMinutes: 24);

    expect(find.text('00:00'), findsOneWidget);

    await _advance(tester, clock, const Duration(seconds: 65));
    expect(find.text('01:05'), findsOneWidget);
  });

  testWidgets('infinite practice uses a one-hour ring and restarts each hour', (
    tester,
  ) async {
    final clock = _FakeClock();
    await _pumpSession(tester, clock, practiceMinutes: null);

    expect(find.text('∞'), findsOneWidget);
    expect(_ringPainter(tester).progress, 0);

    await _advance(tester, clock, const Duration(minutes: 6));
    expect(find.text('06:00'), findsOneWidget);
    expect(_ringPainter(tester).progress, closeTo(0.1, 0.001));

    await _advance(tester, clock, const Duration(minutes: 61));
    expect(find.text('01:07:00'), findsOneWidget);
    expect(_ringPainter(tester).progress, closeTo(7 / 60, 0.001));

    await _advance(tester, clock, const Duration(minutes: 60));
    expect(find.text('02:07:00'), findsOneWidget);
    expect(_ringPainter(tester).progress, closeTo(7 / 60, 0.001));
  });

  testWidgets('60-minute practice stops at 60:00 with the initial ring', (
    tester,
  ) async {
    final clock = _FakeClock();
    await _pumpSession(tester, clock, practiceMinutes: 60);

    await _advance(tester, clock, const Duration(minutes: 59, seconds: 59));
    expect(find.text('59:59'), findsOneWidget);

    await _advance(tester, clock, const Duration(seconds: 1));
    final after = tester.widget<Text>(find.text('60:00'));
    expect(after.style!.fontSize, 100);
    expect(_svg('assets/images/play_button.svg'), findsOneWidget);
    expect(_svg('assets/images/pause_button.svg'), findsNothing);
    expect(_ringPainter(tester).progress, 0);

    await _advance(tester, clock, const Duration(minutes: 5));
    expect(find.text('60:00'), findsOneWidget);
    expect(_ringPainter(tester).progress, 0);
  });

  testWidgets('Play after completion restarts with the same settings', (
    tester,
  ) async {
    final clock = _FakeClock();
    await _pumpSession(
      tester,
      clock,
      preparationSeconds: 15,
      practiceMinutes: 6,
    );

    await _advance(tester, clock, const Duration(minutes: 6, seconds: 15));
    expect(find.text('06:00'), findsOneWidget);
    expect(_ringPainter(tester).progress, 0);

    await tester.tap(_svg('assets/images/play_button.svg'));
    await tester.pump();
    expect(find.text('00:15'), findsOneWidget);
    expect(find.text('6 min'), findsOneWidget);
    expect(_svg('assets/images/pause_button.svg'), findsOneWidget);
    expect(_ringPainter(tester).progress, 0);

    await _advance(tester, clock, const Duration(seconds: 16));
    expect(find.text('00:01'), findsOneWidget);

    await _advance(tester, clock, const Duration(seconds: 59));
    expect(find.text('01:00'), findsOneWidget);
    expect(_ringPainter(tester).progress, closeTo(1 / 6, 0.001));
  });

  testWidgets(
    'interval bell holes on the infinite ring follow the one-hour scale',
    (tester) async {
      final clock = _FakeClock();
      await _pumpSession(
        tester,
        clock,
        practiceMinutes: null,
        intervalMinutes: 12,
      );
      expect(_ringPainter(tester).bellHoles, [0.2, 0.4, 0.6, 0.8, 1.0]);
    },
  );

  testWidgets('infinite ring with a one-hour bell gets a hole at the top', (
    tester,
  ) async {
    final clock = _FakeClock();
    await _pumpSession(
      tester,
      clock,
      practiceMinutes: null,
      intervalMinutes: 60,
    );
    expect(_ringPainter(tester).bellHoles, [1.0]);
  });

  testWidgets('infinite ring shifts bell holes to the current hour', (
    tester,
  ) async {
    final clock = _FakeClock();
    await _pumpSession(
      tester,
      clock,
      practiceMinutes: null,
      intervalMinutes: 24,
    );
    expect(_ringPainter(tester).bellHoles, [0.4, 0.8]);

    await _advance(tester, clock, const Duration(minutes: 61));
    expect(_ringPainter(tester).bellHoles, [0.2, 0.6, 1.0]);
  });

  testWidgets(
    'pause freezes countdown and resume continues from the same point',
    (tester) async {
      final clock = _FakeClock();
      await _pumpSession(tester, clock, practiceMinutes: 24);

      await _advance(tester, clock, const Duration(seconds: 10));
      expect(find.text('00:10'), findsOneWidget);

      await tester.tap(_svg('assets/images/pause_button.svg'));
      await tester.pump();
      expect(_svg('assets/images/play_button.svg'), findsOneWidget);
      expect(_svg('assets/images/pause_button.svg'), findsNothing);

      await _advance(tester, clock, const Duration(seconds: 100));
      expect(find.text('00:10'), findsOneWidget);

      await tester.tap(_svg('assets/images/play_button.svg'));
      await tester.pump();
      expect(_svg('assets/images/pause_button.svg'), findsOneWidget);

      await _advance(tester, clock, const Duration(seconds: 5));
      expect(find.text('00:15'), findsOneWidget);
    },
  );

  testWidgets('ring shows elapsed fraction and interval bell holes', (
    tester,
  ) async {
    final clock = _FakeClock();
    await _pumpSession(tester, clock, practiceMinutes: 24, intervalMinutes: 12);

    expect(_ringPainter(tester).bellHoles, [0.5]);
    expect(_ringPainter(tester).progress, 0);

    await _advance(tester, clock, const Duration(minutes: 6));
    expect(_ringPainter(tester).progress, closeTo(0.25, 0.001));
  });

  testWidgets('several interval bells produce a hole per ring', (tester) async {
    final clock = _FakeClock();
    await _pumpSession(tester, clock, practiceMinutes: 48, intervalMinutes: 12);
    expect(_ringPainter(tester).bellHoles, [0.25, 0.5, 0.75]);

    await _pumpSession(tester, clock, practiceMinutes: 24);
    expect(_ringPainter(tester).bellHoles, isEmpty);
  });

  testWidgets(
    'plays start, interval and end sounds once at practice boundaries',
    (tester) async {
      final clock = _FakeClock();
      final sounds = <SessionSound>[];
      final volumes = <double>[];
      await _pumpSession(
        tester,
        clock,
        preparationSeconds: 30,
        practiceMinutes: 24,
        intervalMinutes: 12,
        volume: 4,
        onSound: (sound, volume) {
          sounds.add(sound);
          volumes.add(volume);
        },
      );

      expect(sounds, isEmpty);
      await _advance(tester, clock, const Duration(seconds: 30));
      expect(sounds, [SessionSound.practiceStart]);
      expect(volumes, [0.4]);

      await _advance(tester, clock, const Duration(minutes: 12));
      expect(sounds, [SessionSound.practiceStart, SessionSound.interval]);

      await _advance(tester, clock, const Duration(minutes: 12));
      expect(sounds, [
        SessionSound.practiceStart,
        SessionSound.interval,
        SessionSound.practiceEnd,
      ]);

      await _advance(tester, clock, const Duration(minutes: 1));
      expect(sounds, [
        SessionSound.practiceStart,
        SessionSound.interval,
        SessionSound.practiceEnd,
      ]);
    },
  );

  testWidgets(
    'sound events still fire at zero so current system volume applies',
    (tester) async {
      final clock = _FakeClock();
      final sounds = <SessionSound>[];
      await _pumpSession(
        tester,
        clock,
        practiceMinutes: 24,
        intervalMinutes: 12,
        volume: 0,
        onSound: (sound, _) => sounds.add(sound),
      );

      await _advance(tester, clock, const Duration(minutes: 12));
      await _advance(tester, clock, const Duration(minutes: 12));
      await _advance(tester, clock, const Duration(minutes: 1));
      expect(sounds, [
        SessionSound.practiceStart,
        SessionSound.interval,
        SessionSound.practiceEnd,
      ]);
    },
  );

  testWidgets('Start, Pause, Play and Stop invoke the haptic callback', (
    tester,
  ) async {
    var hapticCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: SessionScreen(
          preparationSeconds: 0,
          practiceMinutes: 24,
          onHaptic: () => hapticCalls++,
        ),
      ),
    );
    await tester.pump();
    expect(hapticCalls, 1);

    await tester.tap(_svg('assets/images/pause_button.svg'));
    await tester.pump();
    expect(hapticCalls, 2);

    await tester.tap(_svg('assets/images/play_button.svg'));
    await tester.pump();
    expect(hapticCalls, 3);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pump();
    expect(hapticCalls, 4);
  });

  testWidgets('main Play starts timer and back arrow animates return', (
    tester,
  ) async {
    await tester.pumpWidget(const MeditationTimerApp());
    await tester.pump();
    // Ложное переполнение шапки из-за метрик тестового шрифта (Ahem) — снимаем.
    tester.takeException();

    final playButton = find.bySemanticsLabel('Start meditation');
    await tester.ensureVisible(playButton);
    await tester.pump();
    await tester.tap(playButton);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // По умолчанию Preparation = 30 sec, Practice = 12 min.
    final session = find.byType(SessionScreen);
    expect(
      find.descendant(of: session, matching: find.text('00:30')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: session, matching: find.text('12 min')),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Pause meditation'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    expect(
      find.descendant(of: session, matching: find.text('00:28')),
      findsOneWidget,
    );

    final backTarget = find.ancestor(
      of: find.byIcon(Icons.arrow_back),
      matching: find.byType(GestureDetector),
    );
    final backRect = tester.getRect(backTarget);
    expect(backRect.size, const Size(48, 48));
    await tester.tapAt(backRect.topLeft + const Offset(1, 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final pageView = tester.widget<PageView>(find.byType(PageView));
    expect(pageView.controller!.page, greaterThan(1));
    expect(pageView.controller!.page, lessThan(2));
    await tester.pumpAndSettle();
    expect(find.text('Meditation Timer'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-350, 0));
    await tester.pumpAndSettle();
    expect(find.text('00:30'), findsOneWidget);
    expect(find.bySemanticsLabel('Resume meditation'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('00:30'), findsOneWidget);
    expect(find.bySemanticsLabel('Resume meditation'), findsOneWidget);
  });
}
