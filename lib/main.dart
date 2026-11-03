import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

void main() => runApp(const MeditationTimerApp());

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
        return [null, 12, 24, 36, 48, 60, null];
      case null:
        return [null];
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
                        const _Header(),
                        settings,
                        const SizedBox(height: 50),
                        const _PlayButton(),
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
  const _Header();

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
              Semantics(
                label: 'More options',
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: Center(child: SvgPicture.asset('assets/images/more_menu.svg')),
                ),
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
            Positioned(top: 43, left: 20, right: 20, child: Text(value, style: _TextStyles.value)),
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
            top: 43,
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
                top: 4.5,
                left: constraints.maxWidth * fraction - 6.5,
                child: ExcludeSemantics(child: SvgPicture.asset(thumbAsset)),
              ),
              Positioned(
                top: 22,
                left: 0,
                right: 0,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: labels.map((label) => Text(label, style: _TextStyles.tick)).toList(),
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
    const trackHeight = 228.0;
    final fraction = ((position.dy - trackTop) / trackHeight).clamp(0.0, 1.0);
    onChanged((10 - fraction * 9).round().clamp(1, 10));
  }

  @override
  Widget build(BuildContext context) {
    const trackTop = 52.0;
    const trackHeight = 228.0;
    final fillHeight = trackHeight * (value - 1) / 9;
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
              child: Center(child: SvgPicture.asset('assets/images/volume_icon.svg')),
            ),
            const Positioned(top: trackTop, left: 23.5, child: _VerticalTrack(height: trackHeight)),
            Positioned(
              top: trackTop + trackHeight - fillHeight,
              left: 23.5,
              child: _VerticalTrack(height: fillHeight, color: _AppColors.activeTrack),
            ),
            Positioned(
              top: trackTop + trackHeight - fillHeight - 6.5,
              left: 19,
              child: Transform.rotate(
                angle: -1.5708,
                child: SvgPicture.asset('assets/images/slider_thumb.svg'),
              ),
            ),
            Positioned(
              top: 292,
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
        labels: List.generate(10, (index) => '${index + 1}'),
        selectedIndex: value - 1,
        onChanged: (index) => onChanged(index + 1),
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
          boxShadow: [BoxShadow(color: Colors.white.withValues(alpha: 0.25), blurRadius: 10)],
        ),
        child: child,
      );
}

class _PlayButton extends StatelessWidget {
  const _PlayButton();

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Start meditation',
        child: Center(
          child: SizedBox(
            width: 189,
            height: 189,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SvgPicture.asset('assets/images/play_ring.svg'),
                SvgPicture.asset('assets/images/play_icon.svg'),
              ],
            ),
          ),
        ),
      );
}

class _AppColors {
  static const background = Color(0xFF1B1B20);
  static const card = Color(0xFF25242A);
  static const mutedText = Color(0xFFB7B7B7);
  static const activeTrack = Color(0xFFB8BDD1);
}

class _TextStyles {
  static const title = TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700, height: 1.2);
  static const label = TextStyle(color: _AppColors.mutedText, fontSize: 20, height: 1.2);
  static const value = TextStyle(color: Colors.white, fontSize: 36, height: 1.2);
  static const prefix = TextStyle(color: _AppColors.mutedText, fontSize: 12, height: 1.2);
  static const tick = TextStyle(color: _AppColors.mutedText, fontSize: 12, height: 1.2);
}
