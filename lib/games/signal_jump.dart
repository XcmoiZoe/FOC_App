import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'game_shell.dart';
import 'game_sound.dart';
import 'ranking_view.dart';

/* Signal Jump: the YES cube runs on its own. Tap (hold to keep jumping) to
   jump over spikes, onto blocks and up stairs. Yellow pads launch you high;
   touch a yellow ring in the air while holding to jump again. It gets faster
   every metre. Score = metres run. Same rules as the web game. */

const double _w = 800;
const double _h = 400;
const double _ground = 320;
const double _u = 40; // one block = one metre
const double _s = 36; // cube size
const double _playerX = 200;
const double _g = 3600;
const double _jumpV = 800;
const double _padV = 1180;
const double _orbV = 820;
const double _startSpeed = 320;
const double _maxSpeed = 520;
const int _substeps = 4;

enum _Ob { spike, block, pad, orb }

enum _Phase { ready, playing, dead, over }

class _Obstacle {
  final _Ob t;
  final double x, y;
  final int chunk;
  bool used = false;
  _Obstacle(this.t, this.x, this.y, this.chunk);
}

class _Particle {
  double x, y, vx, vy, life;
  final double max, size;
  final Color color;
  _Particle(this.x, this.y, this.vx, this.vy, this.life, this.color, this.size) : max = life;
}

// Patterns in blocks: (type, x, y). `min` = level needed.
const _patterns = <(int, List<(_Ob, double, double)>)>[
  (0, [(_Ob.spike, 0, 0)]),
  (0, [(_Ob.spike, 0, 0), (_Ob.spike, 1, 0)]),
  (0, [(_Ob.block, 0, 0)]),
  (0, [(_Ob.block, 0, 0), (_Ob.block, 1, 0), (_Ob.spike, 2, 0)]),
  (0, [(_Ob.block, 0, 0), (_Ob.block, 1, 0), (_Ob.block, 2, 0), (_Ob.spike, 3, 0), (_Ob.spike, 4, 0), (_Ob.block, 5, 0), (_Ob.block, 6, 0), (_Ob.block, 7, 0)]),
  (1, [(_Ob.spike, 0, 0), (_Ob.spike, 1, 0), (_Ob.spike, 2, 0)]),
  (1, [(_Ob.block, 0, 0), (_Ob.block, 2, 0), (_Ob.block, 2, 1), (_Ob.block, 4, 0), (_Ob.block, 4, 1), (_Ob.block, 4, 2)]),
  (1, [(_Ob.pad, 0, 0), (_Ob.spike, 2, 0), (_Ob.spike, 3, 0), (_Ob.spike, 4, 0)]),
  (1, [(_Ob.block, 0, 0), (_Ob.block, 1, 0), (_Ob.spike, 1, 1), (_Ob.block, 2, 0), (_Ob.block, 3, 0)]),
  (2, [(_Ob.spike, 0, 0), (_Ob.spike, 1, 0), (_Ob.spike, 2, 0), (_Ob.spike, 3, 0), (_Ob.spike, 4, 0), (_Ob.spike, 5, 0), (_Ob.orb, 2, 1.7)]),
  (2, [(_Ob.block, 0, 0), (_Ob.block, 0, 1)]),
  (2, [(_Ob.pad, 0, 0), (_Ob.block, 4, 2), (_Ob.block, 5, 2), (_Ob.spike, 4, 0), (_Ob.spike, 5, 0), (_Ob.spike, 6, 0)]),
];

double _speedAt(double m) => min(_maxSpeed, _startSpeed + m * 0.45);
int _levelAt(double m) => min(2, (m / 120).floor());

class _State extends ChangeNotifier {
  final rnd = Random();
  _Phase phase = _Phase.ready;
  double dist = 0, py = 0, vy = 0, rot = 0, t = 0, flash = 0, speed = _startSpeed, nextX = 0;
  bool grounded = true, held = false;
  List<_Obstacle> obs = [];
  List<_Particle> particles = [];
  int chunk = 0, passed = 0, lastMark = 0, best = 0;
  String bannerText = '';
  double bannerT = 0;

  void tick() => notifyListeners();
}

class SignalJumpGame extends StatefulWidget {
  const SignalJumpGame({super.key});

  @override
  State<SignalJumpGame> createState() => _SignalJumpGameState();
}

class _SignalJumpGameState extends State<SignalJumpGame> with SingleTickerProviderStateMixin {
  final s = _State();
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  int attempt = 0;
  int metres = 0;
  bool newBest = false;
  String note = '';
  DateTime _startedAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_frame)..start();
    GameSound.instance.preload(const ['jump', 'pad', 'orb', 'crash', 'checkpoint']);
    GameScores.best('signal-jump').then((b) {
      if (mounted) setState(() => s.best = b);
    });
  }

  @override
  void dispose() {
    GameSound.instance.stopBeat();
    _ticker.dispose();
    s.dispose();
    super.dispose();
  }

  void _build() {
    while (s.nextX < s.dist + _w * 2) {
      final lvl = _levelAt(s.nextX / _u);
      final pool = _patterns.where((p) => p.$1 <= lvl).toList();
      final newer = pool.where((p) => p.$1 == lvl).toList();
      final pick = s.rnd.nextDouble() < 0.35 && newer.isNotEmpty ? newer : pool;
      final pat = pick[s.rnd.nextInt(pick.length)];
      final id = ++s.chunk;
      double width = 0;
      for (final o in pat.$2) {
        s.obs.add(_Obstacle(o.$1, s.nextX + o.$2 * _u, o.$3 * _u, id));
        width = max(width, o.$2 + 1);
      }
      final gap = 4 + s.rnd.nextDouble() * 3 + ((s.speed - _startSpeed) / (_maxSpeed - _startSpeed)) * 3;
      s.nextX += (width + gap) * _u;
    }
  }

  void _burst(double x, double y, int n, List<Color> colors, [double power = 1]) {
    for (var i = 0; i < n; i++) {
      final a = s.rnd.nextDouble() * pi * 2;
      final v = (60 + s.rnd.nextDouble() * 260) * power;
      s.particles.add(_Particle(x, y, cos(a) * v, sin(a) * v, 0.4 + s.rnd.nextDouble() * 0.5, colors[i % colors.length],
          3 + s.rnd.nextDouble() * 5));
    }
  }

  bool _step(double h) {
    s.dist += s.speed * h;
    final prev = s.py;
    s.vy -= _g * h;
    s.py += s.vy * h;
    s.grounded = false;
    if (s.py <= 0) {
      s.py = 0;
      s.vy = 0;
      s.grounded = true;
    }
    final left = s.dist, right = s.dist + _s;
    for (final o in s.obs) {
      if (o.x > right + _u || o.x + _u < left - _u) continue;
      switch (o.t) {
        case _Ob.block:
          if (right <= o.x + 2 || left >= o.x + _u - 2) continue;
          final top = o.y + _u;
          if (s.py < top && s.py + _s > o.y) {
            // Landing on top (a little forgiving); anything else is a crash
            if (s.vy <= 0 && prev >= top - 12) {
              s.py = top;
              s.vy = 0;
              s.grounded = true;
            } else {
              return false;
            }
          }
        case _Ob.spike:
          final hx0 = o.x + _u * 0.32, hx1 = o.x + _u * 0.68;
          if (right - 5 > hx0 && left + 5 < hx1 && s.py + 5 < o.y + _u * 0.55 && s.py + _s - 5 > o.y) return false;
        case _Ob.pad:
          if (right > o.x + 4 && left < o.x + _u - 4 && s.py <= o.y + 8 && s.vy <= 0) {
            s.vy = _padV;
            s.grounded = false;
            HapticFeedback.lightImpact();
            GameSound.instance.pad();
            _burst(o.x + _u / 2, o.y + 6, 12, const [Color(0xFFFACC15), Color(0xFFFEF08A)]);
          }
        case _Ob.orb:
          if (o.used || s.grounded || !s.held) continue;
          final dx = s.dist + _s / 2 - (o.x + _u / 2);
          final dy = s.py + _s / 2 - (o.y + _u / 2);
          if (dx * dx + dy * dy < pow(_u * 0.95, 2)) {
            o.used = true;
            s.vy = _orbV;
            HapticFeedback.lightImpact();
            GameSound.instance.orb();
            _burst(o.x + _u / 2, o.y + _u / 2, 14, const [Color(0xFFFACC15), Colors.white]);
          }
      }
    }
    return true;
  }

  Future<void> _die() async {
    s.phase = _Phase.dead;
    s.flash = 0.7;
    s.held = false;
    HapticFeedback.heavyImpact();
    GameSound.instance.stopBeat();
    GameSound.instance.crash();
    _burst(s.dist + _s / 2, s.py + _s / 2, 40,
        const [Color(0xFFF97316), Color(0xFFFDE68A), Color(0xFFFB923C), Colors.white], 1.4);
    final m = (s.dist / _u).floor();
    setState(() {
      metres = m;
      newBest = false;
      note = m >= 5 ? 'Saving...' : '';
    });
    if (m < 5) return;
    final r = await GameSave.finish('signal-jump', m, s.passed, DateTime.now().difference(_startedAt).inMilliseconds);
    if (mounted) {
      setState(() {
        newBest = r.newBest;
        s.best = r.best;
        note = r.note;
      });
    }
  }

  void _frame(Duration now) {
    final dt = min(0.033, (now - _last).inMicroseconds / 1e6);
    _last = now;
    s.t += dt;
    if (s.flash > 0) s.flash = max(0, s.flash - dt * 2.5);
    if (s.bannerT > 0) s.bannerT = max(0, s.bannerT - dt);

    if (s.phase == _Phase.ready) {
      s.dist += 120 * dt;
      s.rot = 0;
    } else if (s.phase == _Phase.playing) {
      final m = s.dist / _u;
      s.speed = _speedAt(m);
      GameSound.instance.beatTempo(120 + ((s.speed - _startSpeed) / (_maxSpeed - _startSpeed)) * 40);
      _build();
      var alive = true;
      for (var i = 0; i < _substeps && alive; i++) {
        alive = _step(dt / _substeps);
        // Jump (hold = keep jumping)
        if (alive && s.grounded && s.held) {
          s.vy = _jumpV;
          s.grounded = false;
          GameSound.instance.jump();
        }
      }
      if (s.grounded) {
        const q = pi / 2;
        s.rot = (s.rot / q).round() * q;
      } else {
        s.rot += dt * 7.2;
      }
      if (s.grounded && s.rnd.nextDouble() < 0.6) {
        s.particles.add(_Particle(s.dist, s.py + 2, -80 - s.rnd.nextDouble() * 60, 40 + s.rnd.nextDouble() * 60, 0.3,
            const Color(0xFFFDBA74), 4));
      }
      for (final o in s.obs) {
        if (o.x + _u < s.dist && o.chunk > s.passed) s.passed = o.chunk;
      }
      s.obs.removeWhere((o) => o.x + _u * 2 < s.dist - _playerX);
      final whole = m.floor();
      if (whole >= s.lastMark + 100) {
        s.lastMark = (whole ~/ 100) * 100;
        s.bannerText = '${s.lastMark} m!';
        s.bannerT = 1.2;
        HapticFeedback.mediumImpact();
        GameSound.instance.checkpoint();
      }
      if (!alive) _die();
    }

    for (final p in s.particles) {
      p.life -= dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.vy -= 900 * dt;
    }
    s.particles.removeWhere((p) => p.life <= 0);
    if (s.phase == _Phase.dead && s.particles.isEmpty) setState(() => s.phase = _Phase.over);
    s.tick();
  }

  void _start() {
    setState(() {
      s.phase = _Phase.playing;
      s.dist = 0;
      s.py = 0;
      s.vy = 0;
      s.rot = 0;
      s.grounded = true;
      s.obs = [];
      s.nextX = 14 * _u; // runway
      s.chunk = 0;
      s.passed = 0;
      s.particles = [];
      s.speed = _startSpeed;
      s.lastMark = 0;
      s.bannerT = 0;
      s.t = 0;
      attempt += 1;
      note = '';
    });
    _startedAt = DateTime.now();
    GameSound.instance.startBeat();
  }

  void _press() {
    s.held = true;
    if (s.phase == _Phase.ready) _start();
  }

  void _ranking() => showRanking(context, game: 'signal-jump', title: 'Signal Jump', unit: ' m');

  @override
  Widget build(BuildContext context) {
    return GameShell(
      title: 'Signal Jump',
      landscape: true,
      actions: [GameBarButton(icon: Icons.leaderboard_rounded, tooltip: 'Ranking', onTap: _ranking)],
      child: Stack(fit: StackFit.expand, children: [
        Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (_) => _press(),
          onPointerUp: (_) => s.held = false,
          onPointerCancel: (_) => s.held = false,
          child: CustomPaint(painter: _Painter(s)),
        ),
        if (s.phase == _Phase.ready)
          const Center(child: IgnorePointer(child: GameHint('Tap to start · hold to keep jumping'))),
        if (s.phase == _Phase.ready)
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: IgnorePointer(
              child: Text(
                '▲ jump over spikes   ■ land on blocks   ● hold jump at a ring',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12),
              ),
            ),
          ),
        if (s.phase == _Phase.over)
          GameOverCard(
            title: newBest ? 'New personal best!' : 'Crashed!',
            big: '$metres m',
            small: 'Attempt $attempt',
            best: s.best,
            note: note,
            buttonLabel: 'Try again',
            onAgain: _start,
            onRanking: _ranking,
          ),
      ]),
    );
  }
}

class _Painter extends CustomPainter {
  final _State s;
  _Painter(this.s) : super(repaint: s);

  Color _hsl(double h, double sat, double l, [double a = 1]) =>
      HSLColor.fromAHSL(a.clamp(0, 1), h % 360, sat.clamp(0, 1), l.clamp(0, 1)).toColor();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF200F46));
    final f = fitWorld(size, _w, _h);
    canvas.save();
    canvas.translate(f.o.dx, f.o.dy);
    canvas.scale(f.k);
    canvas.clipRect(const Rect.fromLTWH(0, 0, _w, _h));

    final cam = s.dist - _playerX;
    double sx(double wx) => wx - cam;
    double sy(double py) => _ground - py;

    final bpm = 120 + ((s.speed - _startSpeed) / (_maxSpeed - _startSpeed)) * 40;
    final beatPhase = s.phase == _Phase.playing ? ((s.t * bpm) / 60) % 1 : 0.99;
    final pulse = pow(1 - beatPhase, 3).toDouble();

    // Sky: hue shifts as you go further
    final hue = 262 + sin(s.dist / 1500) * 12;
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, _w, _h),
      Paint()
        ..shader = ui.Gradient.linear(const Offset(0, 0), const Offset(0, _ground),
            [_hsl(hue, 0.7, 0.10 + pulse * 0.04), _hsl(hue + 20, 0.7, 0.24 + pulse * 0.06)]),
    );

    // Background squares (parallax)
    final sq = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = _hsl(hue + 25, 0.9, 0.75, 0.07 + pulse * 0.06);
    final far = (s.dist * 0.2) % 160;
    for (var x = -far - 160; x < _w + 160; x += 160) {
      for (double y = 20; y < _ground - 40; y += 120) {
        final off = (((x + far + y) / 160).floor() % 2) != 0 ? 40.0 : 0.0;
        canvas.drawRect(Rect.fromLTWH(x + off, y, 70, 70), sq);
      }
    }
    final mid = (s.dist * 0.5) % 80;
    final midP = Paint()..color = _hsl(hue + 30, 0.8, 0.6, 0.08);
    for (var x = -mid - 80; x < _w + 80; x += 80) {
      final k = ((x + mid) % 3).floorToDouble();
      canvas.drawRect(Rect.fromLTWH(x, _ground - 60 - k * 20, 40, 60 + k * 20), midP);
    }

    // Floor
    canvas.drawRect(
      const Rect.fromLTWH(0, _ground, _w, _h - _ground),
      Paint()
        ..shader = ui.Gradient.linear(
            const Offset(0, _ground), const Offset(0, _h), [_hsl(hue + 8, 0.55, 0.2), _hsl(hue + 8, 0.6, 0.09)]),
    );
    final tileLine = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1;
    final tile = s.dist % _u;
    for (var x = -tile; x < _w; x += _u) {
      canvas.drawLine(Offset(x, _ground), Offset(x, _h), tileLine);
    }
    canvas.drawRect(const Rect.fromLTWH(0, _ground - 3, _w, 7), Paint()
      ..color = const Color(0xFFFB923C).withValues(alpha: 0.5)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 6 + pulse * 5));
    canvas.drawRect(const Rect.fromLTWH(0, _ground - 1, _w, 3), Paint()..color = const Color(0xFFFDBA74));

    // Best marker
    if (s.best > 0) {
      final bx = sx(s.best * _u);
      if (bx > -10 && bx < _w + 10) {
        final dash = Paint()
          ..color = const Color(0xCCFDE047)
          ..strokeWidth = 2;
        for (double y = 30; y < _ground; y += 12) {
          canvas.drawLine(Offset(bx, y), Offset(bx, min(y + 6, _ground)), dash);
        }
        drawGameText(canvas, 'BEST ${s.best} m', Offset(bx, 24), size: 13, weight: FontWeight.w700, color: const Color(0xFFFDE047));
      }
    }

    // Obstacles
    for (final o in s.obs) {
      final x = sx(o.x);
      if (x > _w + _u || x < -_u * 2) continue;
      final y = sy(o.y);
      switch (o.t) {
        case _Ob.block:
          canvas.drawRect(Rect.fromLTWH(x, y - _u, _u, _u), Paint()..color = const Color(0xFF1A0B3B));
          canvas.drawRect(
              Rect.fromLTWH(x + 1.5, y - _u + 1.5, _u - 3, _u - 3),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2.5
                ..color = Color.lerp(const Color(0xFFFFC107), Colors.white, pulse * 0.35)!);
          canvas.drawRect(
              Rect.fromLTWH(x + 9, y - _u + 9, _u - 18, _u - 18),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1
                ..color = Colors.white.withValues(alpha: 0.15));
        case _Ob.spike:
          final path = Path()
            ..moveTo(x + 2, y)
            ..lineTo(x + _u / 2, y - _u * 0.9)
            ..lineTo(x + _u - 2, y)
            ..close();
          canvas.drawPath(path, Paint()..color = const Color(0xFF1A0B3B));
          canvas.drawPath(
              path,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2.5
                ..shader = ui.Gradient.linear(
                    Offset(0, y - _u), Offset(0, y), const [Colors.white, Color(0xFF8B5CF6)]));
        case _Ob.pad:
          final r = Rect.fromCenter(center: Offset(x + _u / 2, y - 3), width: _u - 6, height: 12);
          canvas.drawArc(r, pi, pi, true, Paint()
            ..color = const Color(0xFFFACC15)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
          canvas.drawArc(r, pi, pi, true, Paint()..color = const Color(0xFFFACC15));
        case _Ob.orb:
          final c = Offset(x + _u / 2, y - _u / 2);
          final r = 13 + sin(s.t * 8) * 1.5;
          if (!o.used) {
            canvas.drawCircle(c, r + 2, Paint()
              ..color = const Color(0x99FACC15)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
          }
          canvas.drawCircle(c, r, Paint()..color = o.used ? const Color(0x1AFACC15) : const Color(0x59FACC15));
          canvas.drawCircle(
              c,
              r,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 4
                ..color = o.used ? const Color(0x4DFACC15) : const Color(0xFFFACC15));
      }
    }

    // Particles
    for (final p in s.particles) {
      final k = (p.life / p.max).clamp(0.0, 1.0);
      final sz = p.size * (0.4 + 0.6 * k);
      canvas.drawRect(Rect.fromCenter(center: Offset(sx(p.x), sy(p.y)), width: sz, height: sz),
          Paint()..color = p.color.withValues(alpha: k));
    }

    // The cube
    if (s.phase != _Phase.dead && s.phase != _Phase.over) {
      canvas.save();
      canvas.translate(_playerX + _s / 2, sy(s.py + _s / 2));
      canvas.rotate(s.rot);
      const box = Rect.fromLTWH(-_s / 2, -_s / 2, _s, _s);
      canvas.drawRect(box, Paint()
        ..color = const Color(0xAAFB923C)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
      canvas.drawRect(box, Paint()..color = const Color(0xFFF97316));
      canvas.drawRect(
          box.deflate(1.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = const Color(0xFF7C2D12));
      canvas.drawRect(box.deflate(7), Paint()..color = const Color(0xFFFDE68A));
      final wifi = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = const Color(0xFFC2410C);
      for (double r = 4; r <= 10; r += 4) {
        canvas.drawArc(Rect.fromCircle(center: const Offset(0, 5), radius: r), pi * 1.25, pi * 0.5, false, wifi);
      }
      canvas.drawCircle(const Offset(0, 5), 2, Paint()..color = const Color(0xFFC2410C));
      canvas.restore();
    }

    // HUD
    if (s.phase != _Phase.ready) {
      drawGameText(canvas, '${(s.dist / _u).floor()} m', const Offset(18, 42), size: 28, stroke: 5, align: TextAlign.left);
    }
    if (s.phase == _Phase.playing) {
      final fr = (s.speed - _startSpeed) / (_maxSpeed - _startSpeed);
      canvas.drawRect(const Rect.fromLTWH(_w - 138, 22, 120, 8), Paint()..color = Colors.white.withValues(alpha: 0.15));
      canvas.drawRect(Rect.fromLTWH(_w - 138, 22, 120 * fr, 8),
          Paint()..color = fr > 0.95 ? const Color(0xFFEF4444) : const Color(0xFFFDE047));
      drawGameText(canvas, 'SPEED', const Offset(_w - 138, 46),
          size: 11, weight: FontWeight.w700, align: TextAlign.left, color: Colors.white70);
    }
    if (s.bannerT > 0) {
      final a = min(1.0, s.bannerT * 2);
      drawGameText(canvas, s.bannerText, const Offset(_w / 2, 130),
          size: 44, stroke: 7, color: const Color(0xFFFDE047).withValues(alpha: a), strokeColor: Colors.black.withValues(alpha: 0.5 * a));
    }
    if (s.flash > 0) {
      canvas.drawRect(const Rect.fromLTWH(0, 0, _w, _h), Paint()..color = Colors.white.withValues(alpha: s.flash.clamp(0.0, 1.0)));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
