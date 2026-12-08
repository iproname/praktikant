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
    required this.doNotDisturbEnabled,
  });

  final int preparationSeconds;
  final int? practiceMinutes;
  final int? intervalMinutes;
  final int volume;
  final Map<SoundEvent, int> soundSelections;
  final bool doNotDisturbEnabled;
}

Future<ForegroundSessionSettings?> getForegroundSessionSettings() async {
  final encoded = await FlutterForegroundTask.getData<String>(
    key: _settingsKey,
  );
  if (encoded == null) return null;
  final json = jsonDecode(encoded) as Map<String, dynamic>;
  return ForegroundSessionSettings(
    preparationSeconds: json['preparationSeconds'] as int,
    practiceMinutes: json['practiceMinutes'] as int?,
    intervalMinutes: json['intervalMinutes'] as int?,
    volume: json['volume'] as int,
    soundSelections: decodeSoundSelections(json),
    doNotDisturbEnabled: json['doNotDisturbEnabled'] == true,
  );
}

@pragma('vm:entry-point')
void meditationTaskCallback() {
  FlutterForegroundTask.setTaskHandler(MeditationTaskHandler());
}

class MeditationTaskHandler extends TaskHandler {
  static const _notificationChannel = MethodChannel(
    'meditation_timer/session_notification',
  );

  SessionController? _session;
  StreamSubscription<void>? _subscription;
  AudioPlayer? _audioPlayer;
  Map<SoundEvent, int> _soundSelections = defaultSoundSelectionMap();
  String? _notificationState;
  bool _nativeNotificationAvailable = true;
  bool _doNotDisturbEnabled = false;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    final settings = await getForegroundSessionSettings();
    if (settings == null) {
      await FlutterForegroundTask.stopService();
      return;
    }
    _soundSelections = Map.of(settings.soundSelections);
    _doNotDisturbEnabled = settings.doNotDisturbEnabled;

    final session = SessionController(
      preparationSeconds: settings.preparationSeconds,
      practiceMinutes: settings.practiceMinutes,
      intervalMinutes: settings.intervalMinutes,
      volume: settings.volume,
      onSound: (sound, volume) => unawaited(_playSound(sound, volume)),
    );
    _session = session;
    if (_doNotDisturbEnabled) {
      try {
        await _notificationChannel.invokeMethod<void>('startDnd', {
          'endAt': _dndEndAt(session),
        });
      } catch (error) {
        debugPrint('Do Not Disturb could not start: $error');
      }
    }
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

  int? _dndEndAt(SessionController session) {
    final total = session.practiceMinutes;
    if (total == null || !session.running || session.completed) return null;
    final remaining =
        session.preparation + Duration(minutes: total) - session.elapsed;
    return DateTime.now().add(remaining).millisecondsSinceEpoch;
  }

  Future<void> _syncDnd(SessionController session) async {
    if (!_doNotDisturbEnabled) return;
    try {
      if (session.completed) {
        await _notificationChannel.invokeMethod<void>('stopDnd');
      } else {
        await _notificationChannel.invokeMethod<void>('updateDnd', {
          'endAt': _dndEndAt(session),
        });
      }
    } catch (error) {
      debugPrint('Do Not Disturb synchronization is unavailable: $error');
    }
  }

  Future<void> _publish() async {
    final session = _session;
    if (session == null) return;

    FlutterForegroundTask.sendDataToMain({
      'elapsedMilliseconds': session.elapsed.inMilliseconds,
      'running': session.running,
      'completed': session.completed,
    });

    // Живое время показывает нативный хронометр, поэтому уведомление
    // пересобирается только при смене фазы, а не каждую секунду.
    // В фолбэке хронометра нет — там текст со временем обновляется по секундам.
    final state = _nativeNotificationAvailable
        ? session.notificationStateKey
        : '${session.notificationStateKey}:${session.elapsed.inSeconds}';
    if (_notificationState == state) return;
    _notificationState = state;
    await _syncDnd(session);
    try {
      if (_nativeNotificationAvailable) {
        await _updateNotification(session);
      } else {
        await _updatePluginNotification(session);
      }
    } catch (error) {
      debugPrint('Notification update is unavailable: $error');
      _nativeNotificationAvailable = false;
      try {
        await _updatePluginNotification(session);
      } catch (fallbackError) {
        debugPrint('Notification fallback is unavailable: $fallbackError');
      }
    }
  }

  Future<void> _updatePluginNotification(SessionController session) =>
      FlutterForegroundTask.updateService(
        foregroundTaskOptions: _taskOptions(session.running),
        notificationTitle: 'Meditation Timer',
        notificationText: session.textNotificationText,
        notificationButtons: [
          NotificationButton(
            id: 'toggle',
            text: session.running ? 'Pause' : 'Play',
          ),
        ],
      );

  Future<void> _updateNotification(SessionController session) async {
    final chronometerBase = session.chronometerBase(DateTime.now());

    await _notificationChannel.invokeMethod<void>('update', {
      'running': session.running,
      'inPreparation': session.inPreparation,
      'text': session.notificationText,
      'chronometerBase': chronometerBase?.millisecondsSinceEpoch,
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
    if (_doNotDisturbEnabled) {
      try {
        await _notificationChannel.invokeMethod<void>('stopDnd');
      } catch (error) {
        debugPrint('Do Not Disturb could not be restored: $error');
      }
    }
    await _subscription?.cancel();
    await _session?.dispose();
    await _audioPlayer?.dispose();
    _session = null;
  }
}

ForegroundTaskOptions _taskOptions(bool running) => ForegroundTaskOptions(
  eventAction: ForegroundTaskEventAction.nothing(),
  allowWakeLock: false,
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
  required bool doNotDisturbEnabled,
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
      'doNotDisturbEnabled': doNotDisturbEnabled,
      ...encodeSoundSelections(soundSelections),
    }),
  );

  final initialText = preparationSeconds > 0
      ? SessionController.preparationLabel(preparationSeconds)
      : SessionController.practiceLabel(practiceMinutes);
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
