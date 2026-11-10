import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import 'session_controller.dart';

const _settingsKey = 'active_session_settings';

@pragma('vm:entry-point')
void meditationTaskCallback() {
  FlutterForegroundTask.setTaskHandler(MeditationTaskHandler());
}

class MeditationTaskHandler extends TaskHandler {
  SessionController? _session;
  StreamSubscription<void>? _subscription;
  AudioPlayer? _audioPlayer;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    final encoded = await FlutterForegroundTask.getData<String>(
      key: _settingsKey,
    );
    if (encoded == null) {
      await FlutterForegroundTask.stopService();
      return;
    }

    final settings = jsonDecode(encoded) as Map<String, dynamic>;
    final session = SessionController(
      preparationSeconds: settings['preparationSeconds'] as int,
      practiceMinutes: settings['practiceMinutes'] as int?,
      intervalMinutes: settings['intervalMinutes'] as int?,
      volume: settings['volume'] as int,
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

  Future<void> _playSound(SessionSound sound, double volume) async {
    final assetName = switch (sound) {
      SessionSound.practiceStart => 'audio/1. High-Pitched Ding.mp3',
      SessionSound.interval => 'audio/2. Short Ding.mp3',
      SessionSound.practiceEnd => 'audio/3. Metallic Echo Ding.mp3',
    };
    final player = _audioPlayer ??= AudioPlayer();
    await player.stop();
    await player.setVolume(volume);
    await player.play(AssetSource(assetName));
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
