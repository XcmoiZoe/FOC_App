import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/app_config_service.dart';
import '../theme.dart';

/// Christmas decor: snow, lights, a Santa hat on the logo and a greeting.
/// On by itself from Dec 1 to Jan 6. The dashboard can turn it off with the
/// App Settings feature switch "christmas_decor" = false.
bool christmasOn() {
  if (!AppConfigService.instance.config.value.christmasDecor) return false;
  final d = DateTime.now();
  return d.month == 12 || (d.month == 1 && d.day <= 6);
}

/// True when the phone asks for less motion (accessibility setting).
bool _calm(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/* ---------------- falling snow (over everything, never takes taps) ---------------- */

class SnowOverlay extends StatefulWidget {
  final int flakes;
  const SnowOverlay({super.key, this.flakes = 36});

  @override
  State<SnowOverlay> createState() => _SnowOverlayState();
}

class _Flake {
  double x, y, r, speed, drift, phase;
  _Flake(this.x, this.y, this.r, this.speed, this.drift, this.phase);
}

class _SnowOverlayState extends State<SnowOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();
  final _rnd = Random();
  late final List<_Flake> _flakes = List.generate(widget.flakes, (_) => _make(_rnd.nextDouble()));
  Duration _last = Duration.zero;

  _Flake _make(double y) => _Flake(
        _rnd.nextDouble(),
        y,
        1.2 + _rnd.nextDouble() * 2.4,
        0.025 + _rnd.nextDouble() * 0.05, // screen heights per second
        0.01 + _rnd.nextDouble() * 0.02,
        _rnd.nextDouble() * pi * 2,
      );

  @override
  void initState() {
    super.initState();
    _c.addListener(_tick);
  }

  void _tick() {
    final now = _c.lastElapsedDuration ?? Duration.zero;
    var dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    if (dt <= 0 || dt > 0.1) dt = 1 / 60;
    for (var i = 0; i < _flakes.length; i++) {
      final f = _flakes[i];
      f.y += f.speed * dt;
      f.phase += dt * 1.2;
      if (f.y > 1.05) _flakes[i] = _make(-0.05);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_calm(context)) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _SnowPainter(_flakes, _c),
        ),
      ),
    );
  }
}

class _SnowPainter extends CustomPainter {
  final List<_Flake> flakes;
  _SnowPainter(this.flakes, Listenable repaint) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint();
    for (final f in flakes) {
      final x = (f.x + sin(f.phase) * f.drift) * size.width;
      p.color = Colors.white.withValues(alpha: 0.35 + f.r / 9);
      canvas.drawCircle(Offset(x, f.y * size.height), f.r, p);
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter old) => false;
}

/* ---------------- string of twinkling lights ---------------- */

class ChristmasLights extends StatefulWidget {
  final double height;
  const ChristmasLights({super.key, this.height = 26});

  @override
  State<ChristmasLights> createState() => _ChristmasLightsState();
}

class _ChristmasLightsState extends State<ChristmasLights> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final calm = _calm(context);
    return IgnorePointer(
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: CustomPaint(painter: _LightsPainter(calm ? null : _c)),
      ),
    );
  }
}

class _LightsPainter extends CustomPainter {
  final AnimationController? anim;
  _LightsPainter(this.anim) : super(repaint: anim);

  static const _colors = [Color(0xFFEF4444), AppColors.amber, Color(0xFF22C55E), Color(0xFF38BDF8), Color(0xFFF472B6)];

  @override
  void paint(Canvas canvas, Size size) {
    const sag = 7.0, span = 64.0, top = 3.0;
    final wire = Paint()
      ..color = const Color(0xFF14532D)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    // Wire hangs in loops
    final path = Path()..moveTo(0, top);
    for (double x = 0; x < size.width; x += span) {
      path.quadraticBezierTo(x + span / 2, top + sag * 2, x + span, top);
    }
    canvas.drawPath(path, wire);

    final t = anim?.value ?? 0.0;
    var i = 0;
    for (double x = span / 8; x < size.width; x += span / 4, i++) {
      // y on the loop at this x
      final u = ((x % span) / span);
      final y = top + sag * 2 * 2 * u * (1 - u);
      final color = _colors[i % _colors.length];
      final on = anim == null ? 1.0 : 0.45 + 0.55 * (0.5 + 0.5 * sin((t * 2 * pi) + i * 1.7));
      // cap
      canvas.drawRect(Rect.fromCenter(center: Offset(x, y + 2), width: 3.5, height: 3), Paint()..color = const Color(0xFF6B7280));
      // glow
      canvas.drawCircle(Offset(x, y + 9), 7, Paint()..color = color.withValues(alpha: 0.28 * on)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      // bulb
      final bulb = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, y + 8), width: 6.5, height: 10), const Radius.circular(4));
      canvas.drawRRect(bulb, Paint()..color = Color.lerp(color.withValues(alpha: 0.55), color, on)!);
      canvas.drawCircle(Offset(x - 1.2, y + 6), 1.1, Paint()..color = Colors.white.withValues(alpha: 0.7 * on));
    }
  }

  @override
  bool shouldRepaint(covariant _LightsPainter old) => old.anim != anim;
}

/* ---------------- Santa hat to sit on the logo ---------------- */

class SantaHat extends StatelessWidget {
  final double width;
  const SantaHat({super.key, this.width = 34});

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: CustomPaint(size: Size(width, width * 0.8), painter: _HatPainter()),
      );
}

class _HatPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    // red cone, flopping to the right
    final cone = Path()
      ..moveTo(w * 0.08, h * 0.78)
      ..quadraticBezierTo(w * 0.30, h * 0.05, w * 0.72, h * 0.12)
      ..quadraticBezierTo(w * 0.95, h * 0.18, w * 0.90, h * 0.42)
      ..quadraticBezierTo(w * 0.80, h * 0.30, w * 0.68, h * 0.32)
      ..quadraticBezierTo(w * 0.80, h * 0.55, w * 0.92, h * 0.78)
      ..close();
    canvas.drawPath(cone, Paint()..color = const Color(0xFFDC2626));
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.30, h * 0.70)
        ..quadraticBezierTo(w * 0.40, h * 0.30, w * 0.66, h * 0.18),
      Paint()
        ..color = const Color(0xFFB91C1C)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.05,
    );
    // white fur band
    final band = RRect.fromRectAndRadius(Rect.fromLTWH(0, h * 0.68, w, h * 0.24), Radius.circular(h * 0.12));
    canvas.drawRRect(band, Paint()..color = Colors.white);
    // pompom
    canvas.drawCircle(Offset(w * 0.90, h * 0.46), w * 0.11, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// The logo with a Santa hat on its top-left corner.
class ChristmasLogo extends StatelessWidget {
  final Widget logo;
  final double hatWidth;
  const ChristmasLogo({super.key, required this.logo, this.hatWidth = 30});

  @override
  Widget build(BuildContext context) => Stack(
        clipBehavior: Clip.none,
        children: [
          logo,
          // Sits on the "Y" of the YES! logo
          Positioned(left: hatWidth * 0.18, top: -hatWidth * 0.05, child: Transform.rotate(angle: -0.22, child: SantaHat(width: hatWidth))),
        ],
      );
}

/* ---------------- greeting card ---------------- */

class ChristmasGreeting extends StatelessWidget {
  const ChristmasGreeting({super.key});

  @override
  Widget build(BuildContext context) {
    final newYear = DateTime.now().month == 1 || DateTime.now().day >= 26;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.md),
          gradient: const LinearGradient(colors: [Color(0xFFB91C1C), Color(0xFF7F1D1D)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          border: Border.all(color: AppColors.amber.withValues(alpha: 0.55)),
          boxShadow: [BoxShadow(color: const Color(0xFFDC2626).withValues(alpha: 0.30), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: Row(
          children: [
            const Text('🎄', style: TextStyle(fontSize: 30)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    newYear ? 'Manigong Bagong Taon! 🎆' : 'Maligayang Pasko! ✨',
                    style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                  Text(
                    newYear ? 'Happy New Year from YES! Free WiFi.' : 'Merry Christmas from YES! Free WiFi. Keep earning points this season! 🎁',
                    style: GoogleFonts.poppins(fontSize: 12, color: Colors.white.withValues(alpha: 0.85)),
                  ),
                ],
              ),
            ),
            const Text('⭐', style: TextStyle(fontSize: 18)),
          ],
        ),
      ),
    );
  }
}
