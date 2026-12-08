// Демо: расходящиеся волны вокруг кнопки Play/Pause.
// Вставить в dartpad.dev и нажать Run.
// Тап по кнопке — пауза/продолжение практики.

import 'dart:math' as math;
import 'package:flutter/material.dart';

void main() => runApp(const RippleDemoApp());

// ---- Настройки внешнего вида ----
const Color kBackground = Color(0xFF1B1B20); // фон
const Color kWave = Color(0xFFB8BDD1);       // цвет волн (светлее фона)
const Color kCard = Color(0xFF25242A);       // кнопка
const Color kTrack = Color(0xFF757782);      // дорожка кольца
const Color kElapsed = Color(0xFF4C4C4C);    // дуга пройденного времени

const Duration kWavePeriod = Duration(seconds: 6); // период одной волны
const double kStartRadius = 57;  // волна рождается на границе кнопки
const double kEndRadius = 165;   // и расходится наружу
const double kWaveAlpha = 0.30;  // максимальная яркость волны
const double kWaveWidth = 2.0;   // толщина линии
const double kWaveBlur = 6.0;    // мягкость края (0 = чёткая линия)
const List<double> kWaveOffsets = [0.0, 0.5]; // фазы: 2 волны через полпериода

class RippleDemoApp extends StatelessWidget {
  const RippleDemoApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: kBackground,
      useMaterial3: true,
    ),
    home: const DemoScreen(),
  );
}

class DemoScreen extends StatefulWidget {
  const DemoScreen({super.key});

  @override
  State<DemoScreen> createState() => _DemoScreenState();
}

class _DemoScreenState extends State<DemoScreen> with TickerProviderStateMixin {
  late final AnimationController _waves =
      AnimationController(vsync: this, duration: kWavePeriod)..repeat();
  late final AnimationController _presence = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
    value: 1,
  );
  bool _running = true;

  void _toggle() {
    setState(() {
      _running = !_running;
      if (_running) {
        _waves.repeat();
        _presence.forward();
      } else {
        _waves.stop();
        _presence.reverse();
      }
    });
  }

  @override
  void dispose() {
    _waves.dispose();
    _presence.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 340,
              height: 340,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: AnimatedBuilder(
                      animation: Listenable.merge([_waves, _presence]),
                      builder: (_, __) => CustomPaint(
                        painter: _RipplePainter(
                          cycle: _waves.value,
                          presence: _presence.value,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(
                    width: 110,
                    height: 110,
                    child: CustomPaint(painter: _ControlPainter()),
                  ),
                  GestureDetector(
                    onTap: _toggle,
                    child: Container(
                      width: 90,
                      height: 90,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: kCard,
                        boxShadow: [
                          BoxShadow(
                            color: Color(0x40FFFFFF),
                            blurRadius: 10,
                            blurStyle: BlurStyle.outer,
                          ),
                        ],
                      ),
                      child: Icon(
                        _running
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 48,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text(
              _running
                  ? 'Practice is running — waves expand'
                  : 'Paused — waves freeze and fade',
              style: const TextStyle(color: Color(0xFFB7B7B7), fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}

/// Волны: окружности растут от кнопки наружу, линия мягкая, яркость гаснет.
class _RipplePainter extends CustomPainter {
  _RipplePainter({required this.cycle, required this.presence});

  final double cycle;    // 0..1 — фаза цикла волн
  final double presence; // 1 = практика идёт, 0 = полностью погасли

  static final Curve _expansion = Curves.easeOut; // волна замедляется к краю

  @override
  void paint(Canvas canvas, Size size) {
    if (presence <= 0.01) return;
    final center = size.center(Offset.zero);
    for (final offset in kWaveOffsets) {
      final p = (cycle - offset + 1.0) % 1.0;
      // Плавное появление в первые 10% пути, чтобы волна не вспыхивала.
      final fadeIn = math.min(1.0, p / 0.10);
      final fadeOut = math.pow(1.0 - p, 1.8).toDouble();
      final alpha = kWaveAlpha * fadeIn * fadeOut * presence;
      if (alpha <= 0.004) continue;
      final radius =
          kStartRadius + (kEndRadius - kStartRadius) * _expansion.transform(p);
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = kWaveWidth
          ..color = Color.fromRGBO(0xB8, 0xBD, 0xD1, alpha)
          ..maskFilter = kWaveBlur > 0
              ? MaskFilter.blur(BlurStyle.normal, kWaveBlur)
              : null,
      );
    }
  }

  @override
  bool shouldRepaint(_RipplePainter old) =>
      old.cycle != cycle || old.presence != presence;
}

/// Кольцо прогресса с дугой и отметками Interval Bell — как в приложении.
class _ControlPainter extends CustomPainter {
  const _ControlPainter();

  // Paint не бывает const — создаём свежий на каждый вызов paint.
  Paint _stroke(Color color) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 5
    ..color = color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: center, radius: 55);

    canvas.drawCircle(center, 55, _stroke(kTrack));
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * 0.35, // условные 35% пройденного времени
      false,
      _stroke(kElapsed),
    );
    canvas.drawCircle(
      center + const Offset(55, -55),
      1.5,
      Paint()..color = kBackground, // отверстие Interval Bell
    );
  }

  @override
  bool shouldRepaint(_ControlPainter oldDelegate) => false;
}
