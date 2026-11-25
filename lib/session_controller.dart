import 'dart:async';

enum SessionSound { practiceStart, interval, practiceEnd }

class SessionController {
  SessionController({
    required this.preparationSeconds,
    required this.practiceMinutes,
    this.intervalMinutes,
    this.volume = 10,
    this.onSound,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _anchor = _clock();
    _handleSoundEvents();
    _startTicker();
  }

  final int preparationSeconds;
  final int? practiceMinutes;
  final int? intervalMinutes;
  final int volume;
  final void Function(SessionSound sound, double volume)? onSound;
  final DateTime Function() _clock;
  final _changes = StreamController<void>.broadcast(sync: true);

  static const _tick = Duration(seconds: 1);

  Timer? _ticker;
  Duration _accumulated = Duration.zero;
  DateTime? _anchor;
  bool _running = true;
  bool _practiceStarted = false;
  int _lastIntervalNumber = 0;
  bool _endSoundPlayed = false;
  bool _disposed = false;

  Stream<void> get changes => _changes.stream;

  bool get running => _running;

  bool get completed {
    final total = practiceMinutes;
    return total != null && practiceElapsed >= Duration(minutes: total);
  }

  Duration get elapsed => _running && _anchor != null
      ? _accumulated + _clock().difference(_anchor!)
      : _accumulated;

  Duration get preparation => Duration(seconds: preparationSeconds);

  bool get inPreparation => preparationSeconds > 0 && elapsed < preparation;

  Duration get practiceElapsed => inPreparation
      ? Duration.zero
      : elapsed - (preparationSeconds > 0 ? preparation : Duration.zero);

  int get ringTotalMinutes => practiceMinutes ?? 60;

  double get progress {
    if (completed) return 0;
    if (practiceMinutes == null) {
      const hourMilliseconds = Duration.millisecondsPerHour;
      return (practiceElapsed.inMilliseconds % hourMilliseconds) / hourMilliseconds;
    }
    final fraction =
        practiceElapsed.inMilliseconds / (ringTotalMinutes * 60000);
    return fraction.clamp(0.0, 1.0);
  }

  List<double> get bellHoles {
    final bell = intervalMinutes;
    if (bell == null || bell <= 0) return const [];
    final total = ringTotalMinutes;
    final holes = <double>[];
    if (practiceMinutes == null) {
      const hourMilliseconds = Duration.millisecondsPerHour;
      final elapsedMilliseconds = practiceElapsed.inMilliseconds;
      final hourStart = elapsedMilliseconds == 0
          ? 0
          : ((elapsedMilliseconds - 1) ~/ hourMilliseconds) * hourMilliseconds;
      for (var minutes = bell;
          minutes * 60000 <= hourStart + hourMilliseconds;
          minutes += bell) {
        final eventMilliseconds = minutes * 60000;
        if (eventMilliseconds > hourStart) {
          holes.add((eventMilliseconds - hourStart) / hourMilliseconds);
        }
      }
      return holes;
    }
    for (var minutes = bell; minutes < total; minutes += bell) {
      holes.add(minutes / total);
    }
    return holes;
  }

  String get timeText {
    if (inPreparation) {
      final remainingMs = (preparation - elapsed).inMilliseconds;
      return formatClock(Duration(seconds: (remainingMs / 1000).ceil()));
    }
    if (practiceMinutes == 60) return formatNotificationClock(practiceElapsed);
    return formatClock(practiceElapsed);
  }

  /// Текст уведомления: фаза и общее время. Текущее время показывает
  /// системный хронометр в шапке уведомления, поэтому текст меняется
  /// только при смене фазы. На паузе хронометр скрыт — замершее время
  /// остаётся в теле, иначе оно пропало бы с экрана.
  String get notificationText {
    if (completed) return 'Finished (${practiceTotalLabel(practiceMinutes)})';
    if (inPreparation) {
      return running
          ? preparationLabel(preparationSeconds)
          : 'Paused $timeText (${formatClock(preparation)})';
    }
    return running
        ? practiceLabel(practiceMinutes)
        : 'Paused $timeText (${practiceTotalLabel(practiceMinutes)})';
  }

  static String preparationLabel(int preparationSeconds) =>
      'Preparation (${formatClock(Duration(seconds: preparationSeconds))})';

  static String practiceLabel(int? practiceMinutes) =>
      'Practice (${practiceTotalLabel(practiceMinutes)})';

  static String practiceTotalLabel(int? practiceMinutes) => practiceMinutes == null
      ? '∞'
      : formatNotificationClock(
          Duration(minutes: practiceMinutes),
          forceHours: practiceMinutes > 60,
        );

  /// Текст для фолбэка без нативного хронометра: текущее время в теле.
  String get textNotificationText {
    if (completed) return 'Finished (${practiceTotalLabel(practiceMinutes)})';
    if (inPreparation) {
      return running
          ? 'Preparation $timeText (${formatClock(preparation)})'
          : 'Paused $timeText (${formatClock(preparation)})';
    }
    final total = practiceTotalLabel(practiceMinutes);
    return running ? 'Practice $timeText ($total)' : 'Paused $timeText ($total)';
  }

  /// Ключ состояния уведомления. Меняется только при смене фазы, поэтому
  /// уведомление пересобирается 2–4 раза за практику, а не каждую секунду.
  String get notificationStateKey => '$running:$inPreparation:$completed';

  /// Опорное время нативного хронометра: система сама тикает от него
  /// раз в секунду. При подготовке счёт идёт вниз, в практике — вверх;
  /// на паузе и после завершения хронометр не нужен.
  DateTime? chronometerBase(DateTime now) {
    if (!running) return null;
    if (inPreparation) return now.add(preparation - elapsed);
    return now.subtract(practiceElapsed);
  }

  static String formatNotificationClock(
    Duration duration, {
    bool forceHours = false,
  }) {
    if (forceHours) return formatClock(duration, forceHours: true);
    final seconds = duration.inSeconds;
    final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
    final rest = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$rest';
  }

  static String formatClock(Duration duration, {bool forceHours = false}) {
    final seconds = duration.inSeconds;
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final rest = seconds % 60;
    String pad(int value) => value.toString().padLeft(2, '0');
    return hours > 0 || forceHours
        ? '${pad(hours)}:${pad(minutes)}:${pad(rest)}'
        : '${pad(minutes)}:${pad(rest)}';
  }

  void toggle() {
    if (completed) {
      restart();
      return;
    }
    if (_running) {
      _accumulated = elapsed;
      _anchor = null;
      _ticker?.cancel();
      _ticker = null;
      _running = false;
    } else {
      _anchor = _clock();
      _running = true;
      _startTicker();
    }
    _notify();
  }

  void restart() {
    _ticker?.cancel();
    _ticker = null;
    _accumulated = Duration.zero;
    _anchor = _clock();
    _running = true;
    _practiceStarted = false;
    _lastIntervalNumber = 0;
    _endSoundPlayed = false;
    _handleSoundEvents();
    _startTicker();
    _notify();
  }

  void _startTicker() {
    if (!_running || _disposed) return;
    _ticker = Timer.periodic(_tick, (_) => tick());
  }

  void tick() {
    if (_disposed || !_running) return;
    _handleSoundEvents();
    final total = practiceMinutes;
    if (total != null && practiceElapsed >= Duration(minutes: total)) {
      _accumulated = preparation + Duration(minutes: total);
      _anchor = null;
      _running = false;
      _ticker?.cancel();
      _ticker = null;
    }
    _notify();
  }

  void _handleSoundEvents() {
    if (inPreparation) return;

    final practiceSeconds = practiceElapsed.inSeconds;
    if (!_practiceStarted) {
      _practiceStarted = true;
      _playSound(SessionSound.practiceStart);
    }

    final interval = intervalMinutes;
    if (interval != null && interval > 0) {
      final intervalNumber = practiceSeconds ~/ (interval * 60);
      if (intervalNumber > _lastIntervalNumber) {
        _lastIntervalNumber = intervalNumber;
        final total = practiceMinutes;
        if (total == null || practiceSeconds < total * 60) {
          _playSound(SessionSound.interval);
        }
      }
    }

    final total = practiceMinutes;
    if (total != null && practiceSeconds >= total * 60 && !_endSoundPlayed) {
      _endSoundPlayed = true;
      _playSound(SessionSound.practiceEnd);
    }
  }

  void _playSound(SessionSound sound) {
    onSound?.call(sound, volume / 10);
  }

  void _notify() {
    if (!_disposed) _changes.add(null);
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _ticker?.cancel();
    await _changes.close();
  }
}
