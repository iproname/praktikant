import 'package:flutter/services.dart';

const _channel = MethodChannel('meditation_timer/session_notification');

Future<String?> getAppVersion() => _channel.invokeMethod<String>('getVersion');

Future<int> getSystemVolume() async {
  final volume = await _channel.invokeMethod<int>('getVolume');
  if (volume == null) throw StateError('System volume was not returned');
  return volume;
}

Future<void> setSystemVolume(int value) async {
  await _channel.invokeMethod<void>('setVolume', {'value': value});
}

void setSystemVolumeListener(ValueChanged<int>? listener) {
  _channel.setMethodCallHandler(
    listener == null
        ? null
        : (call) async {
            if (call.method == 'volumeChanged' && call.arguments is int) {
              listener(call.arguments as int);
            }
          },
  );
}

Future<bool> isDoNotDisturbAccessGranted() async =>
    await _channel.invokeMethod<bool>('isDndAccessGranted') ?? false;

Future<void> openDoNotDisturbAccessSettings() =>
    _channel.invokeMethod<void>('openDndAccessSettings');

Future<bool> startDoNotDisturb({int? endAtMilliseconds}) async =>
    await _channel.invokeMethod<bool>('startDnd', {
      'endAt': endAtMilliseconds,
    }) ??
    false;

Future<void> updateDoNotDisturbDeadline({int? endAtMilliseconds}) =>
    _channel.invokeMethod<void>('updateDnd', {'endAt': endAtMilliseconds});

Future<void> stopDoNotDisturb() => _channel.invokeMethod<void>('stopDnd');

Future<void> sendFeedbackEmail() => _channel.invokeMethod<void>('sendFeedback');
