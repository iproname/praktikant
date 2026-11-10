import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'session_background.dart';
import 'session_controller.dart';

export 'session_controller.dart' show SessionSound;

void main() {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    FlutterForegroundTask.initCommunicationPort();
  }
  runApp(const MeditationTimerApp());
}

class MeditationTimerApp extends StatelessWidget {
  const MeditationTimerApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Meditation Timer',
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: _AppColors.background,
          fontFamily: 'Nunito',
          useMaterial3: true,
        ),
        home: const MeditationTimerScreen(),
      );
}

class MeditationTimerScreen extends StatefulWidget {
  const MeditationTimerScreen({super.key});

  @override
  State<MeditationTimerScreen> createState() => _MeditationTimerScreenState();
}

class _MeditationTimerScreenState extends State<MeditationTimerScreen> {
  static const preparationValues = [0, 15, 30, 45, 60, 75];
  static const practiceValues = <int?>[6, 12, 24, 36, 48, 60, null];

  int _preparationIndex = 2;
  int _practiceIndex = 2;
  int _bellIndex = 1;
  int _volume = 4;

  final _menuLink = LayerLink();
  OverlayEntry? _menuEntry;

  int? get _practiceMinutes => practiceValues[_practiceIndex];

  List<int?> get _bellValues {
    switch (_practiceMinutes) {
      case 6:
        return [null];
      case 12:
        return [null, 6, null];
      case 24:
        return [null, 12, null];
      case 36:
        return [null, 12, 24, null];
      case 48:
        return [null, 12, 24, 36, null];
      case 60:
        return [null, 12, 24, 36, 48, null];
      case null:
        return [null, 12, 24, 36, 48, 60, null];
      default:
        return [null];
    }
  }

  void _changePractice(int index) {
    final previousBell = _bellValues[_bellIndex];
    setState(() {
      _practiceIndex = index;
      final nextValues = _bellValues;
      final retainedIndex = previousBell == null ? -1 : nextValues.indexOf(previousBell);
      _bellIndex = retainedIndex >= 0
          ? retainedIndex
          : nextValues.length > 1
              ? 1
              : 0;
    });
  }

  void _startSession() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SessionScreen(
          preparationSeconds: preparationValues[_preparationIndex],
          practiceMinutes: practiceValues[_practiceIndex],
          intervalMinutes: _bellValues[_bellIndex],
          volume: _volume,
          useForegroundService: !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
        ),
      ),
    );
  }

  void _toggleMenu() {
    if (_menuEntry != null) {
      _closeMenu();
      return;
    }
    final entry = OverlayEntry(
      builder: (context) => Stack(
        children: [
          // Барьер: тап вне меню закрывает его.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _closeMenu,
            ),
          ),
          CompositedTransformFollower(
            link: _menuLink,
            followerAnchor: Alignment.topRight,
            targetAnchor: Alignment.bottomRight,
            offset: const Offset(0, 8),
            child: _AppMenu(onExit: _exitApp),
          ),
        ],
      ),
    );
    _menuEntry = entry;
    Overlay.of(context).insert(entry);
  }

  void _closeMenu() {
    _menuEntry?.remove();
    _menuEntry = null;
  }

  void _exitApp() {
    _closeMenu();
    SystemNavigator.pop();
  }

  @override
  void dispose() {
    _closeMenu();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 360;
              final sidePadding = compact ? 20.0 : 30.0;
              final settings = _Settings(
                preparationIndex: _preparationIndex,
                practiceIndex: _practiceIndex,
                bellIndex: _bellIndex,
                bellValues: _bellValues,
                volume: _volume,
                compact: compact,
                onPreparationChanged: (value) => setState(() => _preparationIndex = value),
                onPracticeChanged: _changePractice,
                onBellChanged: (value) => setState(() => _bellIndex = value),
                onVolumeChanged: (value) => setState(() => _volume = value),
              );

              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 402),
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(sidePadding, 0, sidePadding, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Header(onMenuTap: _toggleMenu, menuLink: _menuLink),
                        settings,
                        const SizedBox(height: 50),
                        _PlayButton(onPressed: _startSession),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
}

class _Header extends StatelessWidget {
  const _Header({required this.onMenuTap, required this.menuLink});

  final VoidCallback onMenuTap;
  final LayerLink menuLink;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 80,
        child: Padding(
          padding: const EdgeInsets.only(top: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Meditation Timer', style: _TextStyles.title),
              CompositedTransformTarget(
                link: menuLink,
                child: GestureDetector(
                  onTap: onMenuTap,
                  behavior: HitTestBehavior.opaque,
                  child: Semantics(
                    button: true,
                    label: 'More options',
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: Center(child: SvgPicture.asset('assets/images/more_menu.svg')),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}

class _AppMenu extends StatelessWidget {
  const _AppMenu({required this.onExit});

  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: Container(
          constraints: const BoxConstraints(minWidth: 140),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: _AppColors.card, width: 2),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('version 0.1', style: _TextStyles.menuVersion),
              const SizedBox(height: 10),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onExit,
                child: const Text('Exit', style: _TextStyles.menuExit),
              ),
            ],
          ),
        ),
      );
}

class _Settings extends StatelessWidget {
  const _Settings({
    required this.preparationIndex,
    required this.practiceIndex,
    required this.bellIndex,
    required this.bellValues,
    required this.volume,
    required this.compact,
    required this.onPreparationChanged,
    required this.onPracticeChanged,
    required this.onBellChanged,
    required this.onVolumeChanged,
  });

  final int preparationIndex;
  final int practiceIndex;
  final int bellIndex;
  final List<int?> bellValues;
  final int volume;
  final bool compact;
  final ValueChanged<int> onPreparationChanged;
  final ValueChanged<int> onPracticeChanged;
  final ValueChanged<int> onBellChanged;
  final ValueChanged<int> onVolumeChanged;

  @override
  Widget build(BuildContext context) {
    final preparation = _TimerSettingCard(
      title: 'Preparation',
      value: '${_MeditationTimerScreenState.preparationValues[preparationIndex]} sec',
      labels: _MeditationTimerScreenState.preparationValues.map((value) => '$value').toList(),
      selectedIndex: preparationIndex,
      thumbAsset: 'assets/images/slider_thumb_preparation.svg',
      onChanged: onPreparationChanged,
    );
    final interval = _IntervalBellCard(
      values: bellValues,
      selectedIndex: bellIndex,
      onChanged: onBellChanged,
    );
    final practice = _TimerSettingCard(
      title: 'Practice',
      value: _practiceLabel(practiceIndex),
      labels: _MeditationTimerScreenState.practiceValues
          .map((value) => value?.toString() ?? '∞')
          .toList(),
      selectedIndex: practiceIndex,
      onChanged: onPracticeChanged,
    );

    if (compact) {
      return Column(
        children: [
          preparation,
          const SizedBox(height: 20),
          interval,
          const SizedBox(height: 20),
          practice,
          const SizedBox(height: 20),
          _CompactVolumeCard(value: volume, onChanged: onVolumeChanged),
        ],
      );
    }

    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                children: [preparation, const SizedBox(height: 25), interval],
              ),
            ),
            const SizedBox(width: 20),
            _VolumeCard(value: volume, onChanged: onVolumeChanged),
          ],
        ),
        const SizedBox(height: 25),
        practice,
      ],
    );
  }

  String _practiceLabel(int index) {
    final value = _MeditationTimerScreenState.practiceValues[index];
    return value == null ? '∞' : '$value min';
  }
}

class _TimerSettingCard extends StatelessWidget {
  const _TimerSettingCard({
    required this.title,
    required this.value,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.thumbAsset = 'assets/images/slider_thumb.svg',
  });

  final String title;
  final String value;
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final String thumbAsset;

  @override
  Widget build(BuildContext context) => _CardSurface(
        height: 154,
        child: Stack(
          children: [
            Positioned(top: 18, left: 20, right: 20, child: Text(title, style: _TextStyles.label)),
            Positioned(top: 49, left: 20, right: 20, child: Text(value, style: _TextStyles.value)),
            Positioned(
              top: 99,
              left: 20,
              right: 20,
              child: _DiscreteSlider(
                labels: labels,
                selectedIndex: selectedIndex,
                thumbAsset: thumbAsset,
                onChanged: onChanged,
              ),
            ),
          ],
        ),
      );
}

class _IntervalBellCard extends StatelessWidget {
  const _IntervalBellCard({
    required this.values,
    required this.selectedIndex,
    required this.onChanged,
  });

  final List<int?> values;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final selectedValue = values[selectedIndex];
    return _CardSurface(
      height: 154,
      child: Stack(
        children: [
          Positioned(top: 18, left: 20, right: 20, child: Text('Interval Bell', style: _TextStyles.label)),
          Positioned(
            top: 49,
            left: 20,
            right: 20,
            child: selectedValue == null
                ? Text('Off', style: _TextStyles.value)
                : RichText(
                    text: TextSpan(
                      children: [
                        const TextSpan(text: 'every', style: _TextStyles.prefix),
                        TextSpan(text: ' $selectedValue min', style: _TextStyles.value),
                      ],
                    ),
                  ),
          ),
          Positioned(
            top: 99,
            left: 20,
            right: 20,
            child: _DiscreteSlider(
              labels: values.map((value) => value == null ? 'off' : '$value').toList(),
              selectedIndex: selectedIndex,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _DiscreteSlider extends StatelessWidget {
  const _DiscreteSlider({
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.thumbAsset = 'assets/images/slider_thumb.svg',
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final String thumbAsset;

  void _select(Offset position, double width) {
    final fraction = (position.dx / width).clamp(0.0, 1.0);
    onChanged((fraction * (labels.length - 1)).round());
  }

  @override
  Widget build(BuildContext context) {
    final fraction = labels.length == 1 ? 0.0 : selectedIndex / (labels.length - 1);
    return LayoutBuilder(
      builder: (context, constraints) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (details) => _select(details.localPosition, constraints.maxWidth),
        onHorizontalDragUpdate: (details) => _select(details.localPosition, constraints.maxWidth),
        child: SizedBox(
          height: 45,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(top: 9, left: 0, right: 0, child: _HorizontalTrack()),
              Positioned(
                top: 9,
                left: 0,
                width: constraints.maxWidth * fraction,
                child: const _HorizontalTrack(color: _AppColors.activeTrack),
              ),
              Positioned(
                top: 0.5,
                left: constraints.maxWidth * fraction - 10.5,
                child: ExcludeSemantics(child: SvgPicture.asset(thumbAsset)),
              ),
              for (var i = 0; i < labels.length; i++)
                Positioned(
                  top: 22,
                  left: constraints.maxWidth *
                      (labels.length == 1 ? 0.0 : i / (labels.length - 1)),
                  child: FractionalTranslation(
                    translation: const Offset(-0.5, 0),
                    child: Text(labels[i], style: _TextStyles.tick),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VolumeCard extends StatelessWidget {
  const _VolumeCard({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  void _select(Offset position) {
    const trackTop = 52.0;
    const trackHeight = 239.0;
    final fraction = ((position.dy - trackTop) / trackHeight).clamp(0.0, 1.0);
    onChanged((10 - fraction * 10).round().clamp(0, 10));
  }

  @override
  Widget build(BuildContext context) {
    const trackTop = 52.0;
    const trackHeight = 239.0;
    final fillHeight = trackHeight * value / 10;
    return _CardSurface(
      width: 51,
      height: 333,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (details) => _select(details.localPosition),
        onVerticalDragUpdate: (details) => _select(details.localPosition),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              top: 20,
              left: 0,
              right: 0,
              child: Center(
                child: SvgPicture.asset(
                  value == 0
                      ? 'assets/images/volume_muted.svg'
                      : 'assets/images/volume_icon.svg',
                ),
              ),
            ),
            const Positioned(top: trackTop, left: 23.5, child: _VerticalTrack(height: trackHeight)),
            Positioned(
              top: trackTop + trackHeight - fillHeight,
              left: 23.5,
              child: _VerticalTrack(height: fillHeight, color: _AppColors.activeTrack),
            ),
            Positioned(
              top: trackTop + trackHeight - fillHeight - 10.5,
              left: 15,
              child: Transform.rotate(
                angle: -1.5708,
                child: SvgPicture.asset('assets/images/slider_thumb.svg'),
              ),
            ),
            Positioned(
              top: 300,
              left: 0,
              right: 0,
              child: Text('$value', textAlign: TextAlign.center, style: _TextStyles.tick),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactVolumeCard extends StatelessWidget {
  const _CompactVolumeCard({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => _TimerSettingCard(
        title: 'Volume',
        value: '$value',
        labels: List.generate(11, (index) => '$index'),
        selectedIndex: value,
        onChanged: onChanged,
      );
}

class _HorizontalTrack extends StatelessWidget {
  const _HorizontalTrack({this.color = Colors.black});
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        height: 4,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
      );
}

class _VerticalTrack extends StatelessWidget {
  const _VerticalTrack({required this.height, this.color = Colors.black});
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        width: 4,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
      );
}

class _CardSurface extends StatelessWidget {
  const _CardSurface({required this.child, required this.height, this.width});
  final Widget child;
  final double height;
  final double? width;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: _AppColors.card,
          borderRadius: BorderRadius.circular(15),
          boxShadow: _AppShadows.card,
        ),
        child: child,
      );
}

class _AppShadows {
  static List<BoxShadow> get card => [
        BoxShadow(
          color: Colors.white.withValues(alpha: 0.25),
          blurRadius: 10,
          blurStyle: BlurStyle.outer,
        ),
      ];
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Start meditation',
        child: GestureDetector(
          onTap: onPressed,
          child: Container(
            width: _AppSizes.roundButton,
            height: _AppSizes.roundButton,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: _AppShadows.card,
            ),
            child: SvgPicture.asset('assets/images/play_button.svg'),
          ),
        ),
      );
}

/// Экран практики: открывается из главного экрана по нажатию Play.
///
/// [practiceMinutes] — длительность практики из виджета Practice, null = ∞.
/// [intervalMinutes] — интервал Interval Bell, null = Off; отметки колокола
/// показываются на кольце прогресса.
/// [clock] вынесен в параметр, чтобы таймер можно было тестировать.
class SessionScreen extends StatefulWidget {
  const SessionScreen({
    super.key,
    required this.preparationSeconds,
    required this.practiceMinutes,
    this.intervalMinutes,
    this.volume = 10,
    this.onSound,
    this.useForegroundService = false,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final int preparationSeconds;
  final int? practiceMinutes;
  final int? intervalMinutes;
  final int volume;
  final void Function(SessionSound sound, double volume)? onSound;
  final bool useForegroundService;
  final DateTime Function() _clock;

  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  SessionController? _localSession;
  StreamSubscription<void>? _localSubscription;
  AudioPlayer? _audioPlayer;
  Duration _remoteElapsed = Duration.zero;
  bool _remoteRunning = true;

  bool get _usesRemote => widget.useForegroundService && _localSession == null;

  Duration get _elapsed => _usesRemote ? _remoteElapsed : _localSession!.elapsed;

  Duration get _preparation => Duration(seconds: widget.preparationSeconds);

  bool get _inPreparation => widget.preparationSeconds > 0 && _elapsed < _preparation;

  Duration get _practiceElapsed => _inPreparation
      ? Duration.zero
      : _elapsed - (widget.preparationSeconds > 0 ? _preparation : Duration.zero);

  bool get _running => _usesRemote ? _remoteRunning : _localSession!.running;

  int get _ringTotalMinutes => widget.practiceMinutes ?? 60;

  double get _progress {
    final total = widget.practiceMinutes;
    if (total != null && _practiceElapsed >= Duration(minutes: total)) return 0;
    final fraction = _practiceElapsed.inMilliseconds / (_ringTotalMinutes * 60000);
    if (total == null) return fraction % 1.0;
    return fraction.clamp(0.0, 1.0);
  }

  List<double> get _bellHoles {
    final bell = widget.intervalMinutes;
    if (bell == null || bell <= 0) return const [];
    final total = _ringTotalMinutes;
    final holes = <double>[];
    for (var minutes = bell; minutes < total; minutes += bell) {
      holes.add(minutes / total);
    }
    if (widget.practiceMinutes == null && bell >= total) {
      holes.add(0);
    }
    return holes;
  }

  TextStyle get _timeStyle =>
      _practiceElapsed.inSeconds >= 3600 && widget.practiceMinutes != 60
          ? _TextStyles.sessionTimeCompact
          : _TextStyles.sessionTime;

  String get _timeText {
    if (_inPreparation) {
      final remainingMs = (_preparation - _elapsed).inMilliseconds;
      final remaining = Duration(seconds: (remainingMs / 1000).ceil());
      return SessionController.formatClock(remaining);
    }
    if (widget.practiceMinutes == 60) {
      return SessionController.formatNotificationClock(_practiceElapsed);
    }
    return SessionController.formatClock(_practiceElapsed);
  }

  @override
  void initState() {
    super.initState();
    if (widget.useForegroundService) {
      FlutterForegroundTask.addTaskDataCallback(_onReceiveTaskData);
      unawaited(_startForegroundSession());
    } else {
      _startLocalSession();
    }
  }

  void _startLocalSession() {
    final session = SessionController(
      preparationSeconds: widget.preparationSeconds,
      practiceMinutes: widget.practiceMinutes,
      intervalMinutes: widget.intervalMinutes,
      volume: widget.volume,
      onSound: _onLocalSound,
      clock: widget._clock,
    );
    _localSession = session;
    _localSubscription = session.changes.listen((_) {
      if (mounted) setState(() {});
    });
  }

  void _onLocalSound(SessionSound sound, double volume) {
    final onSound = widget.onSound;
    if (onSound != null) {
      onSound(sound, volume);
    } else {
      unawaited(_playSound(sound, volume));
    }
  }

  Future<void> _startForegroundSession() async {
    try {
      await startForegroundSession(
        preparationSeconds: widget.preparationSeconds,
        practiceMinutes: widget.practiceMinutes,
        intervalMinutes: widget.intervalMinutes,
        volume: widget.volume,
      );
    } catch (error) {
      debugPrint('Foreground session could not start: $error');
      if (!mounted) return;
      _startLocalSession();
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Background mode is unavailable. Keep the app open during practice.'),
        ),
      );
    }
  }

  void _onReceiveTaskData(Object data) {
    if (!mounted || data is! Map) return;
    final elapsedMilliseconds = data['elapsedMilliseconds'];
    final running = data['running'];
    if (elapsedMilliseconds is! int || running is! bool) return;
    setState(() {
      _remoteElapsed = Duration(milliseconds: elapsedMilliseconds);
      _remoteRunning = running;
    });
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

  void _toggleRunning() {
    if (_usesRemote) {
      final total = widget.practiceMinutes;
      final restarting = total != null && _practiceElapsed >= Duration(minutes: total);
      if (restarting) {
        setState(() {
          _remoteElapsed = Duration.zero;
          _remoteRunning = true;
        });
      }
      FlutterForegroundTask.sendDataToTask({
        'command': restarting ? 'restart' : 'toggle',
      });
    } else {
      _localSession!.toggle();
    }
  }

  void _leaveSession() {
    if (_usesRemote) unawaited(_stopForegroundSession());
    Navigator.of(context).pop();
  }

  Future<void> _stopForegroundSession() async {
    try {
      await FlutterForegroundTask.stopService();
    } catch (error) {
      debugPrint('Foreground session could not stop: $error');
    }
  }

  @override
  void dispose() {
    if (widget.useForegroundService) {
      FlutterForegroundTask.removeTaskDataCallback(_onReceiveTaskData);
    }
    unawaited(_localSubscription?.cancel());
    unawaited(_localSession?.dispose());
    unawaited(_audioPlayer?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final totalLabel = widget.practiceMinutes == null ? '∞' : '${widget.practiceMinutes} min';
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SessionBackButton(onPressed: _leaveSession),
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_timeText, style: _timeStyle),
                    const SizedBox(height: 4),
                    Text(totalLabel, style: _TextStyles.sessionTotal),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 25),
              child: Center(
                child: _SessionControl(
                  running: _running,
                  progress: _progress,
                  bellHoles: _bellHoles,
                  onToggle: _toggleRunning,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SessionBackButton extends StatelessWidget {
  const _SessionBackButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(left: 18, top: 12),
          child: GestureDetector(
            onTap: onPressed,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
              child: SvgPicture.asset('assets/images/back_arrow.svg'),
            ),
          ),
        ),
      );
}

/// Кнопка Пауза/Плей с кольцом прогресса.
class _SessionControl extends StatelessWidget {
  const _SessionControl({
    required this.running,
    required this.progress,
    required this.bellHoles,
    required this.onToggle,
  });

  final bool running;
  final double progress;
  final List<double> bellHoles;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: _AppSizes.ringDiameter,
        height: _AppSizes.ringDiameter,
        child: Stack(
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: const Size.square(_AppSizes.ringDiameter),
              painter: _SessionRingPainter(progress: progress, bellHoles: bellHoles),
            ),
            Semantics(
              button: true,
              label: running ? 'Pause meditation' : 'Resume meditation',
              child: GestureDetector(
                onTap: onToggle,
                child: SizedBox(
                  width: _AppSizes.roundButton,
                  height: _AppSizes.roundButton,
                  // В полотне SVG кнопки паузы круг со свечением: полотно 165,
                  // сам круг ~145, поэтому для круга ровно 150 полотно 170.9.
                  // OverflowBox позволяет свечению выйти за hit-область 150.
                  child: OverflowBox(
                    maxWidth: _AppSizes.ringDiameter,
                    maxHeight: _AppSizes.ringDiameter,
                    child: running
                        ? SvgPicture.asset(
                            'assets/images/pause_button.svg',
                            width: _AppSizes.pauseSvg,
                            height: _AppSizes.pauseSvg,
                          )
                        : SvgPicture.asset(
                            'assets/images/play_button.svg',
                            width: _AppSizes.roundButton,
                            height: _AppSizes.roundButton,
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}

/// Кольцо прогресса вокруг кнопки: полный круг [trackColor], поверх него дуга
/// пройденного времени [elapsedColor] от 12 часов по часовой стрелке,
/// отверстия Interval Bell вырезаются фоном.
class _SessionRingPainter extends CustomPainter {
  _SessionRingPainter({required this.progress, required this.bellHoles});

  final double progress;
  final List<double> bellHoles;

  static const _trackColor = Color(0xFF757782);
  static const _elapsedColor = Color(0xFF4C4C4C);
  static const _startAngle = -math.pi / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - _AppSizes.ringStrokeWidth / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final stroke = _AppSizes.ringStrokeWidth;

    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = _trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );

    final clamped = progress.clamp(0.0, 1.0);
    if (clamped > 0) {
      // Плоские торцы дуги: край всегда перпендикулярен направлению дуги.
      final elapsedPaint = Paint()
        ..color = _elapsedColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(rect, _startAngle, math.pi * 2 * clamped, false, elapsedPaint);
    }

    final holePaint = Paint()..color = _AppColors.background;
    for (final fraction in bellHoles) {
      final angle = _startAngle + math.pi * 2 * fraction;
      final offset = center + Offset(math.cos(angle), math.sin(angle)) * radius;
      canvas.drawCircle(offset, _AppSizes.bellHoleDiameter / 2, holePaint);
    }
  }

  @override
  bool shouldRepaint(_SessionRingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.bellHoles.toString() != bellHoles.toString();
}

class _AppColors {
  static const background = Color(0xFF1B1B20);
  static const card = Color(0xFF25242A);
  static const mutedText = Color(0xFFB7B7B7);
  static const activeTrack = Color(0xFFB8BDD1);
}

class _AppSizes {
  static const roundButton = 150.0;
  static const ringDiameter = 200.0;
  static const ringStrokeWidth = 15.0;
  static const bellHoleDiameter = 5.0;
  static const pauseSvg = 170.9;
}

class _TextStyles {
  static const title = TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700, height: 1.2);
  static const label = TextStyle(color: _AppColors.mutedText, fontSize: 20, height: 1.2);
  static const value = TextStyle(color: Colors.white, fontSize: 36, height: 1.2);
  static const prefix = TextStyle(color: _AppColors.mutedText, fontSize: 12, height: 1.2);
  static const tick = TextStyle(color: _AppColors.mutedText, fontSize: 12, height: 1.2);
  static const sessionTime = TextStyle(color: Colors.white, fontSize: 100, height: 1.0);
  static const sessionTimeCompact = TextStyle(color: Colors.white, fontSize: 90, height: 1.0);
  static const sessionTotal = TextStyle(color: _AppColors.mutedText, fontSize: 20, height: 1.2);
  static const menuVersion = TextStyle(
    color: _AppColors.mutedText,
    fontFamily: 'Nunito',
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.2,
    decoration: TextDecoration.none,
  );
  static const menuExit = TextStyle(
    color: Colors.white,
    fontFamily: 'Nunito',
    fontSize: 20,
    fontWeight: FontWeight.w400,
    height: 1.2,
    decoration: TextDecoration.none,
  );
}
