import 'package:flutter_test/flutter_test.dart';
import 'package:meditation_timer/session_controller.dart';

class _FakeClock {
  DateTime now = DateTime(2026, 11, 10, 12);

  DateTime call() => now;

  void advance(Duration duration) => now = now.add(duration);
}

void main() {
  test('notification shows phase and total time', () async {
    final clock = _FakeClock();
    final session = SessionController(
      preparationSeconds: 30,
      practiceMinutes: 24,
      clock: clock.call,
    );

    expect(session.notificationText, 'Preparation (00:30)');

    clock.advance(const Duration(seconds: 30));
    session.tick();
    expect(session.notificationText, 'Practice (24:00)');
    await session.dispose();
  });

  test('notification state key changes only on phase transitions', () async {
    final clock = _FakeClock();
    final session = SessionController(
      preparationSeconds: 10,
      practiceMinutes: 60,
      clock: clock.call,
    );

    final keys = <String>{session.notificationStateKey};
    for (var second = 0; second < 3600; second++) {
      clock.advance(const Duration(seconds: 1));
      session.tick();
      keys.add(session.notificationStateKey);
    }

    // Подготовка → практика; далее до конца часа фаза не меняется.
    expect(keys, hasLength(2));
    await session.dispose();
  });

  test('chronometer base counts preparation down and practice up', () async {
    final clock = _FakeClock();
    final session = SessionController(
      preparationSeconds: 30,
      practiceMinutes: 24,
      clock: clock.call,
    );

    expect(session.chronometerBase(clock.now), clock.now.add(const Duration(seconds: 30)));

    clock.advance(const Duration(seconds: 40));
    session.tick();
    expect(session.chronometerBase(clock.now), clock.now.subtract(const Duration(seconds: 10)));
    await session.dispose();
  });

  test('chronometer base is absent while paused or completed', () async {
    final clock = _FakeClock();
    final session = SessionController(
      preparationSeconds: 0,
      practiceMinutes: 6,
      clock: clock.call,
    );

    session.toggle();
    expect(session.chronometerBase(clock.now), isNull);

    session.toggle();
    clock.advance(const Duration(minutes: 6));
    session.tick();
    expect(session.completed, isTrue);
    expect(session.chronometerBase(clock.now), isNull);
    await session.dispose();
  });

  test('finished session stops at total time and Play restarts it', () async {
    final clock = _FakeClock();
    final sounds = <SessionSound>[];
    final session = SessionController(
      preparationSeconds: 15,
      practiceMinutes: 6,
      intervalMinutes: 12,
      volume: 4,
      onSound: (sound, _) => sounds.add(sound),
      clock: clock.call,
    );

    clock.advance(const Duration(minutes: 6, seconds: 16));
    session.tick();

    expect(session.running, isFalse);
    expect(session.completed, isTrue);
    expect(session.practiceElapsed, const Duration(minutes: 6));
    expect(session.notificationText, 'Finished (06:00)');
    expect(sounds, [SessionSound.practiceStart, SessionSound.practiceEnd]);

    session.toggle();
    expect(session.running, isTrue);
    expect(session.completed, isFalse);
    expect(session.practiceElapsed, Duration.zero);
    expect(session.preparationSeconds, 15);
    expect(session.practiceMinutes, 6);
    expect(session.intervalMinutes, 12);
    expect(session.volume, 4);
    expect(sounds, [SessionSound.practiceStart, SessionSound.practiceEnd]);
    await session.dispose();
  });

  test('60 minutes stays in minutes and longer practices use hours', () async {
    expect(SessionController.practiceLabel(60), 'Practice (60:00)');
    expect(SessionController.practiceLabel(120), 'Practice (02:00:00)');
    expect(SessionController.practiceLabel(null), 'Practice (∞)');
  });

  test('paused practice keeps the frozen time in the notification text', () async {
    final clock = _FakeClock();
    final session = SessionController(
      preparationSeconds: 0,
      practiceMinutes: 24,
      clock: clock.call,
    );

    clock.advance(const Duration(minutes: 7));
    session.toggle();
    expect(session.notificationText, 'Paused 07:00 (24:00)');

    clock.advance(const Duration(minutes: 30));
    session.tick();
    expect(session.notificationText, 'Paused 07:00 (24:00)');
    await session.dispose();
  });
}
