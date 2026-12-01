import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'session_background.dart';
import 'session_controller.dart';
import 'sound_settings.dart';
import 'system_volume.dart';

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

class _MeditationTimerScreenState extends State<MeditationTimerScreen>
    with WidgetsBindingObserver {
  static const preparationValues = [0, 15, 30, 45, 60, 75];
  static const practiceValues = <int?>[6, 12, 24, 36, 48, 60, null];

  static const _preparationSecondsKey = 'preparation_seconds';
  static const _practiceMinutesKey = 'practice_minutes';
  static const _bellMinutesPrefix = 'bell_minutes_';
  static const _legacyPreparationKey = 'preparation_index';
  static const _legacyPracticeKey = 'practice_index';

  static String _bellPreferenceKey(int? practice) =>
      'bell_index_${practice ?? 'infinite'}';
  static String _bellMinutesKey(int? practice) =>
      '$_bellMinutesPrefix${practice ?? 'infinite'}';

  int _preparationSeconds = 30;
  int? _practiceMinutes = 12;
  final _bellSelections = <int?, int?>{
    for (final practice in practiceValues) practice: null,
  };
  final Map<SoundEvent, int> _soundSelections = defaultSoundSelectionMap();
  int _volume = 4;
  String _version = '0.2.4';

  late final Future<void> _settingsLoaded;
  final _menuLink = LayerLink();
  OverlayEntry? _menuEntry;

  int get _maxIntervalMinutes {
    final practice = _practiceMinutes;
    return practice == null ? 60 : (practice - 1).clamp(0, 60);
  }

  int? get _intervalMinutes {
    final minutes = _bellSelections[_practiceMinutes];
    if (minutes == null || minutes <= _maxIntervalMinutes) return minutes;
    return _maxIntervalMinutes == 0 ? null : _maxIntervalMinutes;
  }

  List<int?> get _bellValues => _bellValuesFor(_practiceMinutes);

  static List<int?> _bellValuesFor(int? practiceMinutes) {
    if (practiceMinutes == 12) return [null, 6];
    if (practiceMinutes == null || practiceMinutes > 60) {
      return [null, 12, 24, 36, 48, 60];
    }
    return [
      null,
      for (var minutes = 12; minutes < practiceMinutes; minutes += 12) minutes,
    ];
  }

  void _changePractice(int index) {
    setState(() => _practiceMinutes = practiceValues[index]);
    unawaited(_saveSettings());
  }

  void _changeManualPractice(int minutes) {
    setState(() => _practiceMinutes = minutes.clamp(1, 12 * 60));
    unawaited(_saveSettings());
  }

  bool _sessionVisible = false;
  bool _restoringSession = false;

  bool get _foregroundEnabled =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    _settingsLoaded = _loadSettings();
    if (_foregroundEnabled) {
      WidgetsBinding.instance.addObserver(this);
      setSystemVolumeListener((volume) {
        if (mounted) setState(() => _volume = volume);
      });
      unawaited(_loadSystemVolume());
      unawaited(_loadAppVersion());
      WidgetsBinding.instance.addPostFrameCallback((_) => _restoreActiveSession());
    }
  }

  Future<void> _loadSettings() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final preparationSeconds = preferences.getInt(_preparationSecondsKey);
      final practiceMinutes = preferences.getInt(_practiceMinutesKey);
      final preparationIndex = preferences.getInt(_legacyPreparationKey);
      final practiceIndex = preferences.getInt(_legacyPracticeKey);
      if (!mounted) return;
      setState(() {
        if (preparationSeconds != null && preparationSeconds >= 0 && preparationSeconds <= 99) {
          _preparationSeconds = preparationSeconds;
        } else if (preparationIndex != null &&
            preparationIndex >= 0 &&
            preparationIndex < preparationValues.length) {
          _preparationSeconds = preparationValues[preparationIndex];
        }
        if (practiceMinutes == -1) {
          _practiceMinutes = null;
        } else if (practiceMinutes != null && practiceMinutes >= 1 && practiceMinutes <= 720) {
          _practiceMinutes = practiceMinutes;
        } else if (practiceIndex != null &&
            practiceIndex >= 0 &&
            practiceIndex < practiceValues.length) {
          _practiceMinutes = practiceValues[practiceIndex];
        }
        for (final key in preferences.getKeys().where((key) => key.startsWith(_bellMinutesPrefix))) {
          final suffix = key.substring(_bellMinutesPrefix.length);
          final practice = suffix == 'infinite' ? null : int.tryParse(suffix);
          if (suffix != 'infinite' && (practice == null || practice < 1 || practice > 720)) {
            continue;
          }
          final minutes = preferences.getInt(key);
          if (minutes != null && minutes >= 0 && minutes <= 60) {
            _bellSelections[practice] = minutes == 0 ? null : minutes;
          }
        }
        for (final practice in practiceValues) {
          if (preferences.containsKey(_bellMinutesKey(practice))) continue;
          final bellIndex = preferences.getInt(_bellPreferenceKey(practice));
          if (bellIndex != null && bellIndex >= 0 && bellIndex < _bellValuesFor(practice).length) {
            _bellSelections[practice] = _bellValuesFor(practice)[bellIndex];
          }
        }
        for (final event in SoundEvent.values) {
          final soundIndex = preferences.getInt(event.preferenceKey);
          if (soundIndex != null) {
            _soundSelections[event] = normalizeSoundIndex(soundIndex);
          }
        }
      });
    } catch (error) {
      debugPrint('Settings could not be loaded: $error');
    }
  }

  Future<void> _saveSettings() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await Future.wait([
        preferences.setInt(_preparationSecondsKey, _preparationSeconds),
        preferences.setInt(_practiceMinutesKey, _practiceMinutes ?? -1),
        for (final entry in _bellSelections.entries)
          preferences.setInt(_bellMinutesKey(entry.key), entry.value ?? 0),
        for (final event in SoundEvent.values)
          preferences.setInt(
            event.preferenceKey,
            normalizeSoundIndex(_soundSelections[event]),
          ),
      ]);
    } catch (error) {
      debugPrint('Settings could not be saved: $error');
    }
  }

  Future<void> _loadAppVersion() async {
    try {
      final version = await getAppVersion();
      if (mounted && version != null) {
        setState(() => _version = version.replaceFirst(RegExp(r'\.0$'), ''));
      }
    } catch (error) {
      debugPrint('App version could not be loaded: $error');
    }
  }

  Future<void> _openSoundMenu(SoundEvent event) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => _SoundSelectionMenu(
        title: event.menuTitle,
        selectedIndex: normalizeSoundIndex(_soundSelections[event]),
        onConfirm: (index) {
          setState(() => _soundSelections[event] = index);
          unawaited(_saveSettings());
          Navigator.of(dialogContext).pop();
        },
      ),
    );
  }

  Future<void> _loadSystemVolume() async {
    try {
      final volume = await getSystemVolume();
      if (mounted) setState(() => _volume = volume);
    } catch (error) {
      debugPrint('System volume could not be loaded: $error');
    }
  }

  void _changeVolume(int value) {
    setState(() => _volume = value);
    if (!_foregroundEnabled) return;
    unawaited(_setSystemVolume(value));
  }

  Future<void> _setSystemVolume(int value) async {
    try {
      await setSystemVolume(value);
    } catch (error) {
      debugPrint('System volume could not be changed: $error');
      await _loadSystemVolume();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_loadSystemVolume());
      _restoreActiveSession();
    }
  }

  Future<void> _restoreActiveSession() async {
    if (!_foregroundEnabled || _sessionVisible || _restoringSession) return;
    _restoringSession = true;
    try {
      if (!await FlutterForegroundTask.isRunningService) return;
      final settings = await getForegroundSessionSettings();
      if (!mounted || settings == null || _sessionVisible) return;
      _openSession(
        preparationSeconds: settings.preparationSeconds,
        practiceMinutes: settings.practiceMinutes,
        intervalMinutes: settings.intervalMinutes,
        volume: settings.volume,
        soundSelections: settings.soundSelections,
        startNewSession: false,
      );
    } catch (error) {
      debugPrint('Active session could not be restored: $error');
    } finally {
      _restoringSession = false;
    }
  }

  Future<void> _startSession() async {
    await _settingsLoaded;
    if (!mounted) return;
    _openSession(
      preparationSeconds: _preparationSeconds,
      practiceMinutes: _practiceMinutes,
      intervalMinutes: _intervalMinutes,
      volume: _volume,
      soundSelections: _soundSelections,
    );
  }

  void _openSession({
    required int preparationSeconds,
    required int? practiceMinutes,
    required int? intervalMinutes,
    required int volume,
    required Map<SoundEvent, int> soundSelections,
    bool startNewSession = true,
  }) {
    if (_sessionVisible) return;
    _sessionVisible = true;
    unawaited(
      Navigator.of(context)
          .push(
            MaterialPageRoute<void>(
              builder: (_) => SessionScreen(
                preparationSeconds: preparationSeconds,
                practiceMinutes: practiceMinutes,
                intervalMinutes: intervalMinutes,
                volume: volume,
                soundSelections: soundSelections,
                useForegroundService: _foregroundEnabled,
                startNewSession: startNewSession,
              ),
            ),
          )
          .whenComplete(() => _sessionVisible = false),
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
            child: _AppMenu(version: _version, onExit: _exitApp),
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
    if (_foregroundEnabled) {
      WidgetsBinding.instance.removeObserver(this);
      setSystemVolumeListener(null);
    }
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
                preparationSeconds: _preparationSeconds,
                practiceMinutes: _practiceMinutes,
                intervalMinutes: _intervalMinutes,
                bellValues: _bellValues,
                soundSelections: _soundSelections,
                volume: _volume,
                compact: compact,
                onPreparationChanged: (value) {
                  setState(() => _preparationSeconds = preparationValues[value]);
                  unawaited(_saveSettings());
                },
                onManualPreparation: (value) {
                  setState(() => _preparationSeconds = value.clamp(0, 99));
                  unawaited(_saveSettings());
                },
                onPracticeChanged: _changePractice,
                onManualPractice: _changeManualPractice,
                onSoundMenuTap: _openSoundMenu,
                onBellChanged: (value) {
                  setState(() => _bellSelections[_practiceMinutes] = _bellValues[value]);
                  unawaited(_saveSettings());
                },
                onManualBell: (value) {
                  setState(() {
                    _bellSelections[_practiceMinutes] = value == 0 || _maxIntervalMinutes == 0
                        ? null
                        : value.clamp(1, _maxIntervalMinutes);
                  });
                  unawaited(_saveSettings());
                },
                onVolumeChanged: _changeVolume,
              );

              final settingsHeight = compact ? 676.0 : 502.0;
              final playAreaHeight = math.max(
                _AppSizes.roundButton,
                constraints.maxHeight - _AppSizes.headerHeight - settingsHeight,
              );
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 402),
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(horizontal: sidePadding),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Header(onMenuTap: _toggleMenu, menuLink: _menuLink),
                        settings,
                        SizedBox(
                          height: playAreaHeight,
                          child: Center(child: _PlayButton(onPressed: _startSession)),
                        ),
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
        height: _AppSizes.headerHeight,
        child: Padding(
          padding: const EdgeInsets.only(top: 20),
          child: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              height: 28.8,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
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
                        child: const SizedBox(
                          width: 48,
                          height: 48,
                          child: Icon(Icons.more_vert, size: 24, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _AppMenu extends StatelessWidget {
  const _AppMenu({required this.version, required this.onExit});

  final String version;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: Container(
          width: 140,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: _AppColors.card, width: 2),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Text('version $version', style: _TextStyles.menuVersion),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onExit,
                child: const Padding(
                  padding: EdgeInsets.fromLTRB(20, 10, 20, 20),
                  child: Text('Exit', style: _TextStyles.menuExit),
                ),
              ),
            ],
          ),
        ),
      );
}

class _SoundSelectionMenu extends StatefulWidget {
  const _SoundSelectionMenu({
    required this.title,
    required this.selectedIndex,
    required this.onConfirm,
  });

  final String title;
  final int selectedIndex;
  final ValueChanged<int> onConfirm;

  @override
  State<_SoundSelectionMenu> createState() => _SoundSelectionMenuState();
}

class _SoundSelectionMenuState extends State<_SoundSelectionMenu> {
  late int _selectedIndex;
  int? _playingIndex;
  AudioPlayer? _previewPlayer;

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.selectedIndex;
  }

  Future<void> _stopPreview() async {
    try {
      await _previewPlayer?.stop();
    } catch (error) {
      debugPrint('Sound preview could not stop: $error');
    }
    if (mounted) setState(() => _playingIndex = null);
  }

  Future<void> _togglePreview(int index) async {
    final assetName = soundOptionAssets[index];
    if (assetName.isEmpty) return;
    if (_playingIndex == index) {
      await _stopPreview();
      return;
    }
    await _stopPreview();
    if (!mounted) return;

    final player = _previewPlayer ??= AudioPlayer();
    setState(() => _playingIndex = index);
    try {
      await player.stop();
      await player.setVolume(1.0);
      await player.play(AssetSource('audio/$assetName'));
      await player.onPlayerComplete.first;
    } catch (error) {
      debugPrint('Sound preview could not play: $error');
    } finally {
      if (mounted && _playingIndex == index) {
        setState(() => _playingIndex = null);
      }
    }
  }

  @override
  void dispose() {
    unawaited(_previewPlayer?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height - 80;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: EdgeInsets.symmetric(
        horizontal: math.max(0, (MediaQuery.sizeOf(context).width - 300) / 2),
        vertical: 40,
      ),
      child: Container(
        width: 300,
        constraints: BoxConstraints(maxHeight: math.max(0, maxHeight)),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(15),
          boxShadow: _AppShadows.card,
        ),
        child: Stack(
          children: [
            ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(0, 90, 0, 70),
              itemCount: soundOptionLabels.length,
              itemBuilder: (context, index) => SizedBox(
                height: 40,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _selectedIndex = index),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 40,
                        height: 40,
                        child: index == _selectedIndex
                            ? Center(
                                child: SvgPicture.asset(
                                  'assets/images/check.svg',
                                  width: 10,
                                  height: 8,
                                ),
                              )
                            : null,
                      ),
                      Expanded(
                        child: Text(soundOptionLabels[index], style: _TextStyles.soundMenuItem),
                      ),
                      if (index == 0)
                        const SizedBox(width: 48, height: 40)
                      else
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => unawaited(_togglePreview(index)),
                          child: SizedBox(
                            width: 48,
                            height: 40,
                            child: Center(
                              child: _playingIndex == index
                                  ? SvgPicture.asset(
                                      'assets/images/stop.svg',
                                      width: 10,
                                      height: 10,
                                    )
                                  : SvgPicture.asset(
                                      'assets/images/sound_play.svg',
                                      width: 8,
                                      height: 10,
                                    ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: Container(
                height: 70,
                color: Colors.black.withValues(alpha: 0.9),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      widget.title,
                      textAlign: TextAlign.center,
                      style: _TextStyles.soundMenuTitle,
                    ),
                    const SizedBox(height: 10),
                    Container(height: 1.5, color: _AppColors.activeTrack),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                height: 70,
                color: Colors.black.withValues(alpha: 0.9),
              ),
            ),
            Positioned(
              right: 20,
              bottom: 17.5,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      height: 35,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      alignment: Alignment.center,
                      child: const Text('Cancel', style: _TextStyles.soundMenuCancel),
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => widget.onConfirm(_selectedIndex),
                    child: Container(
                      height: 35,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _AppColors.activeTrack,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: const Text('Select', style: _TextStyles.soundMenuSelect),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

double _sliderFraction(List<int?> values, int? value) {
  if (value == null) return 1;
  final numericValues = values.whereType<int>().toList();
  if (numericValues.isEmpty || value <= numericValues.first) return 0;
  if (value > numericValues.last) return 1;
  for (var index = 1; index < numericValues.length; index++) {
    final upper = numericValues[index];
    if (value > upper) continue;
    final lower = numericValues[index - 1];
    final localFraction = (value - lower) / (upper - lower);
    return (index - 1 + localFraction) / (values.length - 1);
  }
  return 1;
}

bool _sliderThumbVisible(List<int?> values, int? value) {
  if (value == null) return true;
  final numericValues = values.whereType<int>();
  return numericValues.isEmpty || value <= numericValues.last;
}

String _practiceLabel(int? value) {
  if (value == null) return '∞';
  if (value <= 60) return '$value min';
  return '${value ~/ 60} h ${value % 60} min';
}

class _Settings extends StatelessWidget {
  const _Settings({
    required this.preparationSeconds,
    required this.practiceMinutes,
    required this.intervalMinutes,
    required this.bellValues,
    required this.soundSelections,
    required this.volume,
    required this.compact,
    required this.onPreparationChanged,
    required this.onManualPreparation,
    required this.onPracticeChanged,
    required this.onManualPractice,
    required this.onSoundMenuTap,
    required this.onBellChanged,
    required this.onManualBell,
    required this.onVolumeChanged,
  });

  final int preparationSeconds;
  final int? practiceMinutes;
  final int? intervalMinutes;
  final List<int?> bellValues;
  final Map<SoundEvent, int> soundSelections;
  final int volume;
  final bool compact;
  final ValueChanged<int> onPreparationChanged;
  final ValueChanged<int> onManualPreparation;
  final ValueChanged<int> onPracticeChanged;
  final ValueChanged<int> onManualPractice;
  final void Function(SoundEvent event) onSoundMenuTap;
  final ValueChanged<int> onBellChanged;
  final ValueChanged<int> onManualBell;
  final ValueChanged<int> onVolumeChanged;

  @override
  Widget build(BuildContext context) {
    const preparationValues = _MeditationTimerScreenState.preparationValues;
    const practiceValues = _MeditationTimerScreenState.practiceValues;
    final preparation = _TimerSettingCard(
      title: 'Preparation',
      value: preparationSeconds == 0 ? 'Off' : '$preparationSeconds sec',
      labels: preparationValues.map((value) => value == 0 ? 'Off' : '$value').toList(),
      sliderFraction: _sliderFraction(preparationValues, preparationSeconds),
      showSliderThumb: _sliderThumbVisible(preparationValues, preparationSeconds),
      thumbAsset: 'assets/images/slider_thumb_preparation.svg',
      soundIndex: normalizeSoundIndex(soundSelections[SoundEvent.preparation]),
      onSoundMenuTap: () => onSoundMenuTap(SoundEvent.preparation),
      onChanged: onPreparationChanged,
      onManualSubmitted: onManualPreparation,
    );
    final interval = _IntervalBellCard(
      values: bellValues,
      selectedValue: intervalMinutes,
      soundIndex: normalizeSoundIndex(soundSelections[SoundEvent.intervalBell]),
      onSoundMenuTap: () => onSoundMenuTap(SoundEvent.intervalBell),
      onChanged: onBellChanged,
      onManualSubmitted: onManualBell,
    );
    final practice = _TimerSettingCard(
      title: 'Practice',
      value: _practiceLabel(practiceMinutes),
      labels: practiceValues.map((value) => value?.toString() ?? '∞').toList(),
      sliderFraction: _sliderFraction(practiceValues, practiceMinutes),
      showSliderThumb: _sliderThumbVisible(practiceValues, practiceMinutes),
      soundIndex: normalizeSoundIndex(soundSelections[SoundEvent.practice]),
      onSoundMenuTap: () => onSoundMenuTap(SoundEvent.practice),
      onChanged: onPracticeChanged,
      onManualSubmitted: onManualPractice,
      manualPractice: true,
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
                children: [preparation, const SizedBox(height: 20), interval],
              ),
            ),
            const SizedBox(width: 20),
            _VolumeCard(value: volume, onChanged: onVolumeChanged),
          ],
        ),
        const SizedBox(height: 20),
        practice,
      ],
    );
  }
}

class _TimerSettingCard extends StatefulWidget {
  const _TimerSettingCard({
    required this.title,
    required this.value,
    required this.labels,
    required this.sliderFraction,
    required this.onChanged,
    this.showSliderThumb = true,
    this.soundIndex,
    this.onSoundMenuTap,
    this.onManualSubmitted,
    this.manualPractice = false,
    this.thumbAsset = 'assets/images/slider_thumb.svg',
  });

  final String title;
  final String value;
  final List<String> labels;
  final double sliderFraction;
  final bool showSliderThumb;
  final ValueChanged<int> onChanged;
  final int? soundIndex;
  final VoidCallback? onSoundMenuTap;
  final ValueChanged<int>? onManualSubmitted;
  final bool manualPractice;
  final String thumbAsset;

  @override
  State<_TimerSettingCard> createState() => _TimerSettingCardState();
}

class _TimerSettingCardState extends State<_TimerSettingCard> {
  bool _editing = false;

  void _submit(int value) {
    setState(() => _editing = false);
    widget.onManualSubmitted!(value);
  }

  @override
  Widget build(BuildContext context) => _CardSurface(
        height: 154,
        child: Stack(
          children: [
            Positioned(top: 18, left: 20, right: 20, child: Text(widget.title, style: _TextStyles.label)),
            Positioned(
              top: 49,
              left: 20,
              right: 20,
              child: _editing
                  ? _ManualValueEditor(
                      title: widget.title,
                      practice: widget.manualPractice,
                      onSubmitted: _submit,
                    )
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onManualSubmitted == null
                          ? null
                          : () => setState(() => _editing = true),
                      child: Semantics(
                        button: widget.onManualSubmitted != null,
                        label: 'Edit ${widget.title}',
                        child: Text(widget.value, style: _TextStyles.value),
                      ),
                    ),
            ),
            if (widget.soundIndex != null && widget.onSoundMenuTap != null)
              Positioned(
                top: 6,
                right: 20,
                child: _SoundBellButton(
                  soundIndex: widget.soundIndex!,
                  onPressed: widget.onSoundMenuTap!,
                ),
              ),
            Positioned(
              top: 99,
              left: 9.5,
              right: 9.5,
              child: _DiscreteSlider(
                labels: widget.labels,
                fraction: widget.sliderFraction,
                showThumb: widget.showSliderThumb,
                thumbAsset: widget.thumbAsset,
                onChanged: widget.onChanged,
              ),
            ),
          ],
        ),
      );
}

class _IntervalBellCard extends StatefulWidget {
  const _IntervalBellCard({
    required this.values,
    required this.selectedValue,
    required this.soundIndex,
    required this.onSoundMenuTap,
    required this.onChanged,
    required this.onManualSubmitted,
  });

  final List<int?> values;
  final int? selectedValue;
  final int soundIndex;
  final VoidCallback onSoundMenuTap;
  final ValueChanged<int> onChanged;
  final ValueChanged<int> onManualSubmitted;

  @override
  State<_IntervalBellCard> createState() => _IntervalBellCardState();
}

class _IntervalBellCardState extends State<_IntervalBellCard> {
  bool _editing = false;

  void _submit(int value) {
    setState(() => _editing = false);
    widget.onManualSubmitted(value);
  }

  @override
  Widget build(BuildContext context) {
    final selectedValue = widget.selectedValue;
    return _CardSurface(
      height: 154,
      child: Stack(
        children: [
          Positioned(top: 18, left: 20, right: 20, child: Text('Interval Bell', style: _TextStyles.label)),
          Positioned(
            top: 49,
            left: 20,
            right: 20,
            child: _editing
                ? _ManualValueEditor(
                    title: 'Interval Bell',
                    unit: 'min',
                    onSubmitted: _submit,
                  )
                : GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _editing = true),
                    child: Semantics(
                      button: true,
                      label: 'Edit Interval Bell',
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
                  ),
          ),
          Positioned(
            top: 6,
            right: 20,
            child: _SoundBellButton(soundIndex: widget.soundIndex, onPressed: widget.onSoundMenuTap),
          ),
          Positioned(
            top: 99,
            left: 9.5,
            right: 9.5,
            child: _DiscreteSlider(
              labels: widget.values.map((value) => value == null ? 'off' : '$value').toList(),
              fraction: _sliderFraction(
                widget.values.map((value) => value ?? 0).toList(),
                selectedValue ?? 0,
              ),
              showThumb: _sliderThumbVisible(
                widget.values.map((value) => value ?? 0).toList(),
                selectedValue ?? 0,
              ),
              onChanged: widget.onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _SoundBellButton extends StatelessWidget {
  const _SoundBellButton({required this.soundIndex, required this.onPressed});

  final int soundIndex;
  final VoidCallback onPressed;

  // Сдвиг оборачивает кнопку целиком вместе с зоной нажатия: иначе зона
  // остаётся смещённой влево от пиктограммы.
  @override
  Widget build(BuildContext context) => Transform.translate(
        offset: Offset(soundIndex == 0 ? 15 : 17, 0),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: SvgPicture.asset(
                soundIndex == 0
                    ? 'assets/images/bell_off.svg'
                    : 'assets/images/bell.svg',
              ),
            ),
          ),
        ),
      );
}

class _ManualValueEditor extends StatefulWidget {
  const _ManualValueEditor({
    required this.title,
    required this.onSubmitted,
    this.unit = 'sec',
    this.practice = false,
  });

  final String title;
  final String unit;
  final bool practice;
  final ValueChanged<int> onSubmitted;

  @override
  State<_ManualValueEditor> createState() => _ManualValueEditorState();
}

class _ManualValueEditorState extends State<_ManualValueEditor> {
  late final TextEditingController _firstController;
  late final TextEditingController _secondController;
  late final FocusNode _firstFocus;
  late final FocusNode _secondFocus;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _firstController = TextEditingController();
    _secondController = TextEditingController();
    _firstFocus = FocusNode();
    _secondFocus = FocusNode();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _firstFocus.requestFocus();
    });
  }

  int _value(TextEditingController controller) => int.tryParse(controller.text) ?? 0;

  void _submit() {
    if (_submitted) return;
    _submitted = true;
    if (!widget.practice) {
      widget.onSubmitted(_value(_firstController));
      return;
    }
    final hours = _value(_firstController).clamp(0, 12);
    final minutes = _value(_secondController).clamp(0, hours == 0 ? 60 : 59);
    widget.onSubmitted((hours * 60 + minutes).clamp(1, 720));
  }

  void _onFirstChanged(String value) {
    if (value.length < 2) return;
    if (widget.practice) {
      _secondFocus.requestFocus();
    } else {
      _submit();
    }
  }

  @override
  void dispose() {
    _firstController.dispose();
    _secondController.dispose();
    _firstFocus.dispose();
    _secondFocus.dispose();
    super.dispose();
  }

  Widget _field({
    required Key key,
    required TextEditingController controller,
    required FocusNode focusNode,
    required ValueChanged<String> onChanged,
    required ValueChanged<String> onSubmitted,
  }) =>
      SizedBox(
        width: 54,
        height: 48,
        child: TextField(
          key: key,
          controller: controller,
          focusNode: focusNode,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          style: _TextStyles.value,
          cursorColor: Colors.white,
          cursorHeight: 30,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(2),
          ],
          decoration: const InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.only(bottom: 3),
            enabledBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: Colors.white),
            ),
            focusedBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: Colors.white),
            ),
          ),
          onChanged: onChanged,
          onSubmitted: onSubmitted,
        ),
      );

  @override
  Widget build(BuildContext context) => TapRegion(
        onTapOutside: (_) => _submit(),
        child: SizedBox(
          height: 48,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _field(
                key: ValueKey('${widget.title}-input'),
                controller: _firstController,
                focusNode: _firstFocus,
                onChanged: _onFirstChanged,
                onSubmitted: widget.practice
                    ? (_) => _secondFocus.requestFocus()
                    : (_) => _submit(),
              ),
              if (widget.practice) ...[
                const Text(' h ', style: _TextStyles.value),
                _field(
                  key: const ValueKey('Practice-minutes'),
                  controller: _secondController,
                  focusNode: _secondFocus,
                  onChanged: (value) {
                    if (value.length == 2) _submit();
                  },
                  onSubmitted: (_) => _submit(),
                ),
                const Text(' min', style: _TextStyles.value),
              ] else
                Text(' ${widget.unit}', style: _TextStyles.value),
            ],
          ),
        ),
      );
}

class _DiscreteSlider extends StatelessWidget {
  const _DiscreteSlider({
    required this.labels,
    required this.fraction,
    required this.onChanged,
    this.showThumb = true,
    this.thumbAsset = 'assets/images/slider_thumb.svg',
  });

  static const _thumbRadius = 10.5;

  final List<String> labels;
  final double fraction;
  final bool showThumb;
  final ValueChanged<int> onChanged;
  final String thumbAsset;

  void _select(Offset position, double width) {
    final fraction = ((position.dx - _thumbRadius) / width).clamp(0.0, 1.0);
    onChanged((fraction * (labels.length - 1)).round());
  }

  @override
  Widget build(BuildContext context) {
    final fraction = this.fraction.clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        final trackWidth = constraints.maxWidth - _thumbRadius * 2;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) => _select(details.localPosition, trackWidth),
          onHorizontalDragUpdate: (details) => _select(details.localPosition, trackWidth),
          child: SizedBox(
            height: 45,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  top: 9,
                  left: _thumbRadius,
                  right: _thumbRadius,
                  child: _HorizontalTrack(),
                ),
                Positioned(
                  top: 9,
                  left: _thumbRadius,
                  width: trackWidth * fraction,
                  child: const _HorizontalTrack(color: _AppColors.activeTrack),
                ),
                if (showThumb)
                  Positioned(
                    top: 0.5,
                    left: trackWidth * fraction,
                    child: ExcludeSemantics(child: SvgPicture.asset(thumbAsset)),
                  ),
                for (var i = 0; i < labels.length; i++)
                  Positioned(
                    top: 22,
                    left: _thumbRadius +
                        trackWidth * (labels.length == 1 ? 0.0 : i / (labels.length - 1)),
                    child: FractionalTranslation(
                      translation: const Offset(-0.5, 0),
                      child: Text(labels[i], style: _TextStyles.tick),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _VolumeCard extends StatelessWidget {
  const _VolumeCard({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  void _select(Offset position) {
    const trackTop = 52.0;
    const trackHeight = _AppSizes.volumeTrackHeight;
    final fraction = ((position.dy - trackTop) / trackHeight).clamp(0.0, 1.0);
    onChanged((10 - fraction * 10).round().clamp(0, 10));
  }

  @override
  Widget build(BuildContext context) {
    const trackTop = 52.0;
    const trackHeight = _AppSizes.volumeTrackHeight;
    final fillHeight = trackHeight * value / 10;
    return _CardSurface(
      width: 51,
      height: 328,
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
              top: 295,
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
        sliderFraction: value / 10,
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
    this.soundSelections = defaultSoundSelections,
    this.onSound,
    this.useForegroundService = false,
    this.startNewSession = true,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final int preparationSeconds;
  final int? practiceMinutes;
  final int? intervalMinutes;
  final int volume;
  final Map<SoundEvent, int> soundSelections;
  final void Function(SessionSound sound, double volume)? onSound;
  final bool useForegroundService;
  final bool startNewSession;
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
  bool _stopRequested = false;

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
    if (total == null) {
      const hourMilliseconds = Duration.millisecondsPerHour;
      return (_practiceElapsed.inMilliseconds % hourMilliseconds) / hourMilliseconds;
    }
    final fraction = _practiceElapsed.inMilliseconds / (_ringTotalMinutes * 60000);
    return fraction.clamp(0.0, 1.0);
  }

  List<double> get _bellHoles {
    final bell = widget.intervalMinutes;
    if (bell == null || bell <= 0) return const [];
    final total = _ringTotalMinutes;
    final holes = <double>[];
    if (widget.practiceMinutes == null) {
      const hourMilliseconds = Duration.millisecondsPerHour;
      final elapsedMilliseconds = _practiceElapsed.inMilliseconds;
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
      if (widget.startNewSession) unawaited(_startForegroundSession());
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
        soundSelections: widget.soundSelections,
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
    final event = switch (sound) {
      SessionSound.practiceStart => SoundEvent.preparation,
      SessionSound.interval => SoundEvent.intervalBell,
      SessionSound.practiceEnd => SoundEvent.practice,
    };
    final assetName = soundAssetFor(widget.soundSelections, event);
    if (assetName == null) return;
    final player = _audioPlayer ??= AudioPlayer();
    await player.stop();
    await player.setVolume(1.0);
    await player.play(AssetSource('audio/$assetName'));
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

  void _stopSession() {
    if (_stopRequested) return;
    _stopRequested = true;
    if (_usesRemote) unawaited(_stopForegroundSession());
  }

  void _leaveSession() {
    _stopSession();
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
    final totalMinutes = widget.practiceMinutes;
    final totalLabel = totalMinutes == null
        ? '∞'
        : totalMinutes <= 60
            ? '$totalMinutes min'
            : '${totalMinutes ~/ 60} hr ${totalMinutes % 60} min';
    return PopScope<void>(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _stopSession();
      },
      child: Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 360;
              final bottomMargin = _mainPlayBottomMargin(
                constraints.maxHeight,
                compact,
              );
              return Column(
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
                    padding: EdgeInsets.only(bottom: bottomMargin),
                    child: Center(
                      child: SizedBox(
                        width: _AppSizes.ringDiameter,
                        height: _AppSizes.roundButton,
                        child: OverflowBox(
                          maxWidth: _AppSizes.ringDiameter,
                          maxHeight: _AppSizes.ringDiameter,
                          child: _SessionControl(
                            running: _running,
                            progress: _progress,
                            bellHoles: _bellHoles,
                            onToggle: _toggleRunning,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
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
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 16),
              child: Icon(Icons.arrow_back, size: 24, color: Colors.white),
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
                  // сам круг ~145, поэтому для круга 90 полотно 102.54.
                  // OverflowBox позволяет свечению выйти за hit-область 90.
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

double _mainPlayBottomMargin(double height, bool compact) {
  final settingsHeight = compact ? 676.0 : 502.0;
  final freeSpace = height - _AppSizes.headerHeight - settingsHeight - _AppSizes.roundButton;
  return math.max(0.0, freeSpace) / 2;
}

class _AppColors {
  static const background = Color(0xFF1B1B20);
  static const card = Color(0xFF25242A);
  static const mutedText = Color(0xFFB7B7B7);
  static const activeTrack = Color(0xFFB8BDD1);
}

class _AppSizes {
  static const headerHeight = 68.8;
  static const volumeTrackHeight = 234.0;
  static const roundButton = 90.0;
  static const ringDiameter = 110.0;
  static const ringStrokeWidth = 5.0;
  static const bellHoleDiameter = 3.0;
  static const pauseSvg = 102.54;
}

class _TextStyles {
  static const title = TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700, height: 1.2);
  static const label = TextStyle(color: _AppColors.mutedText, fontSize: 20, height: 1.2);
  static const soundMenuItem = TextStyle(
    color: Colors.white,
    fontSize: 20,
    fontWeight: FontWeight.w400,
    height: 2.0,
  );
  static const soundMenuTitle = TextStyle(
    color: Colors.white,
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );
  static const soundMenuCancel = TextStyle(
    color: Colors.white,
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );  static const soundMenuSelect = TextStyle(
    color: Colors.black,
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );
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
