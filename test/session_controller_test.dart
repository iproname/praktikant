import 'package:flutter_test/flutter_test.dart';
import 'package:meditation_timer/session_controller.dart';

class _FakeClock {
  DateTime now = DateTime(2026, 11, 10, 12);

  DateTime call() => now;

  void advance(Duration duration) => now = now.add(duration);
}

void main() {
  test('notification counts preparation down and practice up', () async {
    final clock = _FakeClock();
    final session = SessionController(
      preparationSeconds: 30,
      practiceMinutes: 24,
      clock: clock.call,
    );

    expect(session.notificationText, '00:30');
    clock.advance(const Duration(seconds: 5));
    session.tick();
    expect(session.notificationText, '00:25');

    clock.advance(const Duration(seconds: 25));
    session.tick();
    expect(session.notificationText, '00:00 / 24:00');

    clock.advance(const Duration(minutes: 12));
    session.tick();
    expect(session.notificationText, '12:00 / 24:00');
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
    expect(session.notificationText, '06:00 / 06:00');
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

  test('60-minute notification keeps minutes on both sides', () async {
    final clock = _FakeClock();
    final session = SessionController(
      preparationSeconds: 0,
      practiceMinutes: 60,
      clock: clock.call,
    );

    expect(session.notificationText, '00:00 / 60:00');
    clock.advance(const Duration(minutes: 60));
    session.tick();
    expect(session.notificationText, '60:00 / 60:00');
    await session.dispose();
  });

  test('infinite notification switches to hours after one hour', () async {
    final clock = _FakeClock();
    final session = SessionController(
      preparationSeconds: 0,
      practiceMinutes: null,
      clock: clock.call,
    );

    clock.advance(const Duration(minutes: 61));
    session.tick();
    expect(session.notificationText, '01:01:00 / ∞');
    expect(session.running, isTrue);
    await session.dispose();
  });
}
