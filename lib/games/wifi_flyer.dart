import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'game_shell.dart';
import 'game_sound.dart';
import 'ranking_view.dart';

/* WiFi Flyer: fly the YES! logo through the gaps between signal towers.
   Tap to fly up. Score = towers passed. Gaps get tighter and faster.
   Same rules as the web game (yes-games/app/wifi-flyer). */

const double _w = 400;
const double _h = 600;
const double _ground = 548;
const double _logoX = 110;
const double _logoW = 58;
const double _logoH = 35;
const double _gravity = 1500;
const double _flap = -430;
const double _maxFall = 620;
const double _towerW = 62;
const double _towerSpacing = 230;

double _gapFor(int score) => max(140, 175 - score * 1.2);
double _speedFor(int score) => min(240, 160 + score * 2.5);

enum _Phase { ready, playing, dead, over }

class _Tower {
  double x;
  final double gapY;
  final double gap;
  bool passed = false;
  _Tower(this.x, this.gapY, this.gap);
}

class _State extends ChangeNotifier {
  final rnd = Random();
  _Phase phase = _Phase.ready;
  double y = _h / 2 - 40, vy = 0, t = 0, scroll = 0, flash = 0;
  int score = 0;
  List<_Tower> towers = [];
  ui.Image? logo;
  late final stars = List.generate(45, (_) => (x: rnd.nextDouble() * _w, y: rnd.nextDouble() * 360, r: rnd.nextDouble() * 1.4 + 0.3));
  late final city = List.generate(14, (i) => (x: i * 34.0, h: 40 + rnd.nextDouble() * 90, w: 26 + rnd.nextDouble() * 14));

  void tick() => notifyListeners();
}

class WifiFlyerGame extends StatefulWidget {
  const WifiFlyerGame({super.key});

  @override
  State<WifiFlyerGame> createState() => _WifiFlyerGameState();
}

class _WifiFlyerGameState extends State<WifiFlyerGame> with SingleTickerProviderStateMixin {
  final s = _State();
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  int best = 0;
  bool newBest = false;
  String note = '';
  DateTime _startedAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_frame)..start();
    GameSound.instance.preload(const ['flap', 'coin', 'crash']);
    GameScores.best('wifi-flyer').then((b) => mounted ? setState(() => best = b) : null);
    rootBundle.load('assets/games/yes_logo.png').then((d) async {
      final codec = await ui.instantiateImageCodec(d.buffer.asUint8List());
      s.logo = (await codec.getNextFrame()).image;
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    s.dispose();
    super.dispose();
  }

  bool _hit() {
    const hx = 22.0, hy = 13.0;
    if (s.y + hy >= _ground) return true;
    for (final tw in s.towers) {
      if (_logoX + hx > tw.x - 5 && _logoX - hx < tw.x + _towerW + 5) {
        final top = tw.gapY - tw.gap / 2, bottom = tw.gapY + tw.gap / 2;
        if (s.y - hy < top || s.y + hy > bottom) return true;
      }
    }
    return false;
  }

  Future<void> _die() async {
    s.phase = _Phase.dead;
    s.flash = 0.8;
    HapticFeedback.heavyImpact();
    GameSound.instance.crash();
    if (s.score > 0) setState(() => note = 'Saving...');
    final r = await GameSave.finish('wifi-flyer', s.score, s.score, DateTime.now().difference(_startedAt).inMilliseconds);
    if (mounted) {
      setState(() {
        newBest = r.newBest;
        best = r.best;
        note = r.note;
      });
    }
  }

  void _frame(Duration now) {
    final dt = min(0.033, (now - _last).inMicroseconds / 1e6);
    _last = now;
    s.t += dt;
    if (s.flash > 0) s.flash = max(0, s.flash - dt * 2.5);

    if (s.phase == _Phase.ready) {
      s.y = _h / 2 - 40 + sin(s.t * 3) * 8;
      s.scroll += 90 * dt;
    } else if (s.phase == _Phase.playing) {
      final speed = _speedFor(s.score);
      s.scroll += speed * dt;
      s.vy = min(_maxFall, s.vy + _gravity * dt);
      s.y = max(_logoH / 2, s.y + s.vy * dt);
      for (final tw in s.towers) {
        tw.x -= speed * dt;
      }
      s.towers.removeWhere((tw) => tw.x + _towerW <= -20);
      final last = s.towers.isEmpty ? null : s.towers.last;
      if (last == null || last.x < _w + 40 - _towerSpacing) {
        final gap = _gapFor(s.score);
        final prev = last?.gapY ?? _h / 2 - 40;
        final gapY = max(90 + gap / 2 - 40, min(_ground - 50 - gap / 2, prev + (s.rnd.nextDouble() - 0.5) * 260));
        s.towers.add(_Tower(_w + 40, gapY, gap));
      }
      for (final tw in s.towers) {
        if (!tw.passed && tw.x + _towerW < _logoX - 22) {
          tw.passed = true;
          s.score += 1;
          GameSound.instance.coin();
          HapticFeedback.selectionClick();
        }
      }
      if (_hit()) _die();
    } else {
      // Falling after a crash
      if (s.y + 13 < _ground) {
        s.vy = min(_maxFall * 1.3, s.vy + _gravity * dt);
        s.y = min(_ground - 13, s.y + s.vy * dt);
      } else if (s.phase == _Phase.dead) {
        setState(() => s.phase = _Phase.over);
      }
    }
    s.tick();
  }

  void _tap() {
    if (s.phase == _Phase.over || s.phase == _Phase.dead) return;
    if (s.phase == _Phase.ready) {
      setState(() {
        s.phase = _Phase.playing;
        s.score = 0;
        s.towers = [];
        note = '';
      });
      _startedAt = DateTime.now();
    }
    s.vy = _flap;
    GameSound.instance.flap();
  }

  void _ranking() => showRanking(context, game: 'wifi-flyer', title: 'WiFi Flyer');

  void _restart() {
    setState(() {
      s.phase = _Phase.ready;
      s.y = _h / 2 - 40;
      s.vy = 0;
      s.towers = [];
      s.score = 0;
      newBest = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return GameShell(
      title: 'WiFi Flyer',
      actions: [GameBarButton(icon: Icons.leaderboard_rounded, tooltip: 'Ranking', onTap: _ranking)],
      child: Stack(fit: StackFit.expand, children: [
        Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (_) => _tap(),
          child: CustomPaint(painter: _Painter(s)),
        ),
        if (s.phase == _Phase.ready)
          const Align(alignment: Alignment(0, 0.25), child: IgnorePointer(child: GameHint('Tap to start'))),
        if (s.phase == _Phase.over)
          GameOverCard(
            title: newBest ? 'New personal best!' : 'Signal lost!',
            big: '${s.score}',
            small: s.score == 1 ? 'tower passed' : 'towers passed',
            best: best,
            note: note,
            onAgain: _restart,
            onRanking: _ranking,
          ),
      ]),
    );
  }
}

class _Painter extends CustomPainter {
  final _State s;
  _Painter(this.s) : super(repaint: s);

  @override
  void paint(Canvas canvas, Size size) {
    // Letterbox: sky above, ground below
    canvas.drawRect(Offset.zero & Size(size.width, size.height / 2), Paint()..color = const Color(0xFF200F46));
    canvas.drawRect(Rect.fromLTWH(0, size.height / 2, size.width, size.height / 2), Paint()..color = const Color(0xFF1A0B3B));
    final f = fitWorld(size, _w, _h);
    canvas.save();
    canvas.translate(f.o.dx, f.o.dy);
    canvas.scale(f.k);
    canvas.clipRect(const Rect.fromLTWH(0, 0, _w, _h));

    // Night sky
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, _w, _h),
      Paint()
        ..shader = ui.Gradient.linear(const Offset(0, 0), const Offset(0, _ground),
            const [Color(0xFF200F46), Color(0xFF3B1A7A), Color(0xFF5B2A9A)], const [0, 0.6, 1]),
    );
    for (final st in s.stars) {
      final a = (0.5 + 0.5 * sin(s.t * 2 + st.x)).clamp(0.0, 1.0);
      canvas.drawCircle(Offset(st.x, st.y), st.r, Paint()..color = Colors.white.withValues(alpha: a));
    }

    // City skyline (slow parallax) with lit windows
    final cityShift = (s.scroll * 0.25) % (34 * 14);
    final bld = Paint()..color = const Color(0xFF1A0B3B);
    final win = Paint()..color = const Color(0x8CFFC107);
    for (var rep = 0; rep < 2; rep++) {
      for (final b in s.city) {
        final x = b.x - cityShift + rep * 34 * 14;
        if (x > _w || x + b.w < 0) continue;
        canvas.drawRect(Rect.fromLTWH(x, _ground - b.h, b.w, b.h), bld);
        for (var wy = _ground - b.h + 8; wy < _ground - 8; wy += 14) {
          for (var wx = x + 5; wx < x + b.w - 6; wx += 9) {
            if ((wx * 7 + wy * 3).floor() % 5 == 0) canvas.drawRect(Rect.fromLTWH(wx, wy, 3, 5), win);
          }
        }
      }
    }

    // Signal towers
    for (final tw in s.towers) {
      final top = tw.gapY - tw.gap / 2, bottom = tw.gapY + tw.gap / 2;
      final body = Paint()
        ..shader = ui.Gradient.linear(Offset(tw.x, 0), Offset(tw.x + _towerW, 0),
            const [Color(0xFFD97706), Color(0xFFFFC107), Color(0xFFB45309)], const [0, 0.45, 1]);
      canvas.drawRect(Rect.fromLTWH(tw.x, 0, _towerW, top), body);
      canvas.drawRect(Rect.fromLTWH(tw.x, bottom, _towerW, _ground - bottom), body);
      final lattice = Paint()
        ..color = Colors.white.withValues(alpha: 0.18)
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke;
      for (final seg in [(0.0, top), (bottom, _ground)]) {
        canvas.save();
        canvas.clipRect(Rect.fromLTWH(tw.x, seg.$1, _towerW, seg.$2 - seg.$1));
        final p = Path();
        for (var y = seg.$1 - _towerW; y < seg.$2; y += 26) {
          p.moveTo(tw.x, y);
          p.lineTo(tw.x + _towerW, y + _towerW);
          p.moveTo(tw.x + _towerW, y);
          p.lineTo(tw.x, y + _towerW);
        }
        canvas.drawPath(p, lattice);
        canvas.restore();
      }
      final cap = Paint()..color = const Color(0xFF92400E);
      canvas.drawRect(Rect.fromLTWH(tw.x - 5, top - 16, _towerW + 10, 16), cap);
      canvas.drawRect(Rect.fromLTWH(tw.x - 5, bottom, _towerW + 10, 16), cap);
      final arc = Paint()
        ..color = tw.passed ? Colors.white : const Color(0xFFFDE68A)
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke;
      final cx = tw.x + _towerW / 2;
      for (double r = 6; r <= 18; r += 6) {
        canvas.drawArc(Rect.fromCircle(center: Offset(cx, bottom - 2), radius: r), pi * 1.2, pi * 0.6, false, arc);
      }
    }

    // Ground with moving stripes
    canvas.drawRect(const Rect.fromLTWH(0, _ground, _w, _h - _ground), Paint()..color = const Color(0xFF1A0B3B));
    canvas.drawRect(const Rect.fromLTWH(0, _ground, _w, 4), Paint()..color = const Color(0xFFFFC107));
    final stripe = s.scroll % 40;
    final sp = Paint()..color = const Color(0x40FFC107);
    for (var x = -stripe; x < _w; x += 40) {
      canvas.drawPath(
        Path()
          ..moveTo(x, _ground + 4)
          ..lineTo(x + 20, _ground + 4)
          ..lineTo(x + 8, _h)
          ..lineTo(x - 12, _h)
          ..close(),
        sp,
      );
    }

    // The logo
    final angle = (s.vy / 650).clamp(-0.45, 1.1);
    canvas.save();
    canvas.translate(_logoX, s.y);
    canvas.rotate(angle);
    final img = s.logo;
    if (img != null) {
      final dst = const Rect.fromLTWH(-_logoW / 2, -_logoH / 2, _logoW, _logoH);
      canvas.drawRect(dst.deflate(4), Paint()
        ..color = const Color(0xCCFB923C)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
      canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), dst,
          Paint()..filterQuality = FilterQuality.medium);
    } else {
      canvas.drawCircle(Offset.zero, 16, Paint()..color = const Color(0xFFF97316));
    }
    canvas.restore();

    if (s.phase != _Phase.ready) {
      drawGameText(canvas, '${s.score}', const Offset(_w / 2, 72), size: 46, stroke: 6);
    }
    if (s.flash > 0) {
      canvas.drawRect(const Rect.fromLTWH(0, 0, _w, _h), Paint()..color = Colors.white.withValues(alpha: s.flash.clamp(0.0, 1.0)));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
