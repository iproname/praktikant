import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import 'session_controller.dart';
import 'sound_settings.dart';

const _settingsKey = 'active_session_settings';

class ForegroundSessionSettings {
  const ForegroundSessionSettings({
    required this.preparationSeconds,
    required this.practiceMinutes,
    required this.intervalMinutes,
    required this.volume,
    required this.soundSelections,
  });

  final int preparationSeconds;
  final int? practiceMinutes;
  final int? intervalMinutes;
  final int volume;
  final Map<SoundEvent, int> soundSelections;
}

Future<ForegroundSessionSettings?> getForegroundSessionSettings() async {
  final encoded = await FlutterForegroundTask.getData<String>(key: _settingsKey);
  if (encoded == null) return null;
  final json = jsonDecode(encoded) as Map<String, dynamic>;
  return ForegroundSessionSettings(
    preparationSeconds: json['preparationSeconds'] as int,
    practiceMinutes: json['practiceMinutes'] as int?,
    intervalMinutes: json['intervalMinutes'] as int?,
    volume: json['volume'] as int,
    soundSelections: decodeSoundSelections(json),
  );
}

@pragma('vm:entry-point')
void meditationTaskCallback() {
  FlutterForegroundTask.setTaskHandler(MeditationTaskHandler());
}

class MeditationTaskHandler extends TaskHandler {
  static const _notificationChannel = MethodChannel('meditation_timer/session_notification');

  SessionController? _session;
  StreamSubscription<void>? _subscription;
  AudioPlayer? _audioPlayer;
  Map<SoundEvent, int> _soundSelections = defaultSoundSelectionMap();
  String? _notificationState;
  bool? _lastRunning;
  bool _nativeNotificationAvailable = true;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    final settings = await getForegroundSessionSettings();
    if (settings == null) {
      await FlutterForegroundTask.stopService();
      return;
    }
    _soundSelections = Map.of(settings.soundSelections);

    final session = SessionController(
      preparationSeconds: settings.preparationSeconds,
      practiceMinutes: settings.practiceMinutes,
      intervalMinutes: settings.intervalMinutes,
      volume: settings.volume,
      onSound: (sound, volume) => unawaited(_playSound(sound, volume)),
    );
    _session = session;
    _subscription = session.changes.listen((_) => unawaited(_publish()));
    await _publish();
  }

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  void onReceiveData(Object data) {
    if (data is! Map) return;
    if (data['command'] == 'restart') {
      _session?.restart();
    } else if (data['command'] == 'toggle') {
      _toggle();
    }
  }

  @override
  void onNotificationButtonPressed(String id) {
    if (id == 'toggle') _toggle();
  }

  @override
  void onNotificationDismissed() {
    final session = _session;
    if (session == null || !session.running) return;
    _notificationState = null;
    unawaited(_publish());
  }

  void _toggle() {
    final session = _session;
    if (session == null) return;
    session.toggle();
  }

  Future<void> _publish() async {
    final session = _session;
    if (session == null) return;

    FlutterForegroundTask.sendDataToMain({
      'elapsedMilliseconds': session.elapsed.inMilliseconds,
      'running': session.running,
      'completed': session.completed,
    });

    final state = '${session.running}:${session.inPreparation}:${session.elapsed.inSeconds}';
    if (_nativeNotificationAvailable && _notificationState != state) {
      try {
        if (_lastRunning != null && _lastRunning != session.running) {
          await FlutterForegroundTask.updateService(
            foregroundTaskOptions: _taskOptions(session.running),
          );
        }
        await _updateChronometer(session, reset: _notificationState == null);
        _notificationState = state;
        _lastRunning = session.running;
        return;
      } catch (error) {
        debugPrint('Notification update is unavailable: $error');
        _nativeNotificationAvailable = false;
      }
    }

    if (!_nativeNotificationAvailable) {
      await FlutterForegroundTask.updateService(
        foregroundTaskOptions: _taskOptions(session.running),
        notificationTitle: 'Meditation Timer',
        notificationText: session.notificationText,
        notificationButtons: [
          NotificationButton(
            id: 'toggle',
            text: session.running ? 'Pause' : 'Play',
          ),
        ],
      );
    }
  }

  Future<void> _updateChronometer(SessionController session, {required bool reset}) async {
    final total = session.practiceMinutes;
    final practiceElapsed = session.practiceElapsed;
    final inPreparation = session.inPreparation;
    final completed = !inPreparation && session.completed;
    final timerMilliseconds = inPreparation
        ? (session.preparation - session.elapsed).inMilliseconds
        : practiceElapsed.inMilliseconds % Duration.millisecondsPerHour;
    final useHours = !completed && !inPreparation &&
        (total == null ? practiceElapsed.inSeconds >= 3600 : total > 60);
    final hoursPrefix = useHours ? '${practiceElapsed.inHours.toString().padLeft(2, '0')}:' : '';
    final initialTime = inPreparation
        ? SessionController.formatClock(Duration(seconds: (timerMilliseconds / 1000).ceil()))
        : completed && total != null
            ? SessionController.formatNotificationClock(Duration(minutes: total))
            : SessionController.formatNotificationClock(Duration(milliseconds: timerMilliseconds));
    final totalText = total == null
        ? '∞'
        : SessionController.formatNotificationClock(
            Duration(minutes: total),
            forceHours: total > 60,
          );

    await _notificationChannel.invokeMethod<void>('update', {
      'running': session.running,
      'completed': completed,
      'inPreparation': inPreparation,
      'timerMilliseconds': timerMilliseconds,
      'initialTime': initialTime,
      'hoursPrefix': hoursPrefix,
      'totalText': totalText,
      'reset': reset,
    });
  }

  Future<void> _playSound(SessionSound sound, double volume) async {
    final event = switch (sound) {
      SessionSound.practiceStart => SoundEvent.preparation,
      SessionSound.interval => SoundEvent.intervalBell,
      SessionSound.practiceEnd => SoundEvent.practice,
    };
    final assetName = soundAssetFor(_soundSelections, event);
    if (assetName == null) return;
    final player = _audioPlayer ??= AudioPlayer();
    await player.stop();
    await player.setVolume(1.0);
    await player.play(AssetSource('audio/$assetName'));
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    await _subscription?.cancel();
    await _session?.dispose();
    await _audioPlayer?.dispose();
    _session = null;
  }
}

ForegroundTaskOptions _taskOptions(bool running) => ForegroundTaskOptions(
  eventAction: ForegroundTaskEventAction.nothing(),
  allowWakeLock: running,
  allowWifiLock: false,
  allowAutoRestart: false,
  stopWithTask: false,
);

Future<void> startForegroundSession({
  required int preparationSeconds,
  required int? practiceMinutes,
  required int? intervalMinutes,
  required int volume,
  required Map<SoundEvent, int> soundSelections,
}) async {
  if (await FlutterForegroundTask.checkNotificationPermission() !=
      NotificationPermission.granted) {
    await FlutterForegroundTask.requestNotificationPermission();
  }

  FlutterForegroundTask.init(
    androidNotificationOptions: AndroidNotificationOptions(
      channelId: 'meditation_session',
      channelName: 'Meditation session',
      channelDescription: 'Elapsed time and controls for the active meditation',
      onlyAlertOnce: true,
    ),
    iosNotificationOptions: const IOSNotificationOptions(
      showNotification: false,
      playSound: false,
    ),
    foregroundTaskOptions: _taskOptions(true),
  );

  await FlutterForegroundTask.saveData(
    key: _settingsKey,
    value: jsonEncode({
      'preparationSeconds': preparationSeconds,
      'practiceMinutes': practiceMinutes,
      'intervalMinutes': intervalMinutes,
      'volume': volume,
      ...encodeSoundSelections(soundSelections),
    }),
  );

  final totalText = practiceMinutes == null
      ? '∞'
      : SessionController.formatNotificationClock(
          Duration(minutes: practiceMinutes),
          forceHours: practiceMinutes > 60,
        );
  final initialText = preparationSeconds > 0
      ? SessionController.formatClock(Duration(seconds: preparationSeconds))
      : '00:00 / $totalText';
  final isRunning = await FlutterForegroundTask.isRunningService;
  final result = await (isRunning
      ? FlutterForegroundTask.restartService()
      : FlutterForegroundTask.startService(
          serviceId: 1001,
          serviceTypes: [ForegroundServiceTypes.mediaPlayback],
          notificationTitle: 'Meditation Timer',
          notificationText: initialText,
          notificationButtons: const [
            NotificationButton(id: 'toggle', text: 'Pause'),
          ],
          callback: meditationTaskCallback,
        ));
  if (result is ServiceRequestFailure) {
    throw StateError(result.error.toString());
  }
}
