import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../theme.dart';
import 'game_shell.dart';
import 'game_sound.dart';
import 'ranking_view.dart';

/* Signal Stack: network blocks fall into the rack. Move and turn them to fill
   whole rows; a full row clears. Every 10 rows the level goes up and blocks
   fall faster. Same scoring as the web game:
   1 row 100, 2 rows 300, 3 rows 500, 4 rows 800, x level; clearing rows block
   after block adds a combo bonus of 50 x (combo - 1) x level (capped at x10). */

const int _cols = 10;
const int _rows = 20;
const double _cell = 30;
const double _bw = _cols * _cell;
const double _bh = _rows * _cell;
const int _clearMs = 220;
const int _lockMs = 450;
const _linePoints = [0, 100, 300, 500, 800];
const int _comboPoints = 50;
const int _comboCap = 10;

typedef _Cells = List<(int, int)>;

const _shapes = <(_Cells, Color)>[
  ([(0, 1), (1, 1), (2, 1), (3, 1)], Color(0xFFF97316)), // bar
  ([(0, 0), (1, 0), (0, 1), (1, 1)], Color(0xFFFFC107)), // square
  ([(1, 0), (0, 1), (1, 1), (2, 1)], Color(0xFFA78BFA)), // tee
  ([(1, 0), (2, 0), (0, 1), (1, 1)], Color(0xFFF472B6)), // zig
  ([(0, 0), (1, 0), (1, 1), (2, 1)], Color(0xFFFB7185)), // zag
  ([(0, 0), (0, 1), (1, 1), (2, 1)], Color(0xFFE879F9)), // hook
  ([(2, 0), (0, 1), (1, 1), (2, 1)], Color(0xFFFDE68A)), // crook
];

int _fallMs(int level) => max(70, 800 - (level - 1) * 70);

_Cells _rotate(_Cells cells) {
  final size = cells.map((c) => max(c.$1, c.$2)).reduce(max) + 1;
  return [for (final c in cells) (size - 1 - c.$2, c.$1)];
}

enum _Phase { ready, playing, paused, over }

class _Piece {
  final int shape;
  _Cells cells;
  int x, y;
  _Piece(this.shape, this.cells, this.x, this.y);
}

class _State extends ChangeNotifier {
  final rnd = Random();
  _Phase phase = _Phase.ready;
  List<List<Color?>> board = _empty();
  _Piece? piece;
  int next = 0;
  List<int> bag = [];
  int score = 0, lines = 0, level = 1, combo = 0, bestCombo = 0;
  double comboFlash = 0, fallAcc = 0, lockAcc = 0;
  List<int>? clearingRows;
  double clearingT = 0;
  bool softDrop = false;

  static List<List<Color?>> _empty() => List.generate(_rows, (_) => List<Color?>.filled(_cols, null));

  bool fits(_Cells cells, int px, int py) {
    for (final c in cells) {
      final bx = px + c.$1, by = py + c.$2;
      if (bx < 0 || bx >= _cols || by >= _rows) return false;
      if (by >= 0 && board[by][bx] != null) return false;
    }
    return true;
  }

  int fromBag() {
    if (bag.isEmpty) bag = [0, 1, 2, 3, 4, 5, 6]..shuffle(rnd);
    return bag.removeLast();
  }

  void tick() => notifyListeners();
}

class SignalStackGame extends StatefulWidget {
  const SignalStackGame({super.key});

  @override
  State<SignalStackGame> createState() => _SignalStackGameState();
}

class _SignalStackGameState extends State<SignalStackGame> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final s = _State();
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  final _fmt = NumberFormat.decimalPattern('en_US');
  int best = 0;
  bool newBest = false;
  String note = '';
  String? toast;
  Timer? _toastTimer;
  DateTime _startedAt = DateTime.now();
  // Swipe on the rack
  double _dragX = 0, _dragY = 0, _cellPx = 20;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_frame)..start();
    GameSound.instance.preload(const ['move', 'turn', 'drop', 'lock', 'clear1', 'clear2', 'combo1', 'combo_break', 'level_up', 'game_over']);
    GameScores.best('signal-stack').then((b) {
      if (mounted) setState(() => best = b);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _toastTimer?.cancel();
    s.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && s.phase == _Phase.playing) _togglePause();
  }

  void _showToast(String text) {
    _toastTimer?.cancel();
    setState(() => toast = text);
    _toastTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => toast = null);
    });
  }

  Future<void> _finish() async {
    setState(() {
      s.phase = _Phase.over;
      newBest = false;
      note = s.score > 0 ? 'Saving...' : '';
    });
    HapticFeedback.heavyImpact();
    GameSound.instance.gameOver();
    final r = await GameSave.finish('signal-stack', s.score, s.lines, DateTime.now().difference(_startedAt).inMilliseconds);
    if (mounted) {
      setState(() {
        newBest = r.newBest;
        best = r.best;
        note = r.note;
      });
    }
  }

  void _spawn() {
    final shape = s.next;
    s.next = s.fromBag();
    final p = _Piece(shape, [..._shapes[shape].$1], 3, -1);
    s.fallAcc = 0;
    s.lockAcc = 0;
    if (!s.fits(p.cells, p.x, p.y)) {
      s.piece = null;
      _finish();
      return;
    }
    s.piece = p;
  }

  void _lock() {
    final p = s.piece;
    if (p == null) return;
    var above = false;
    for (final c in p.cells) {
      final by = p.y + c.$2;
      if (by < 0) {
        above = true;
      } else {
        s.board[by][p.x + c.$1] = _shapes[p.shape].$2;
      }
    }
    s.piece = null;
    if (above) {
      _finish();
      return;
    }
    final full = [for (var i = 0; i < _rows; i++) if (s.board[i].every((c) => c != null)) i];
    if (full.isNotEmpty) {
      s.clearingRows = full;
      s.clearingT = 0;
    } else {
      HapticFeedback.selectionClick();
      GameSound.instance.lock();
      if (s.combo > 1) GameSound.instance.comboBreak();
      if (s.combo > 0) setState(() => s.combo = 0);
      _spawn();
    }
  }

  void _clearRows() {
    final rows = s.clearingRows!;
    s.board = [for (var i = 0; i < _rows; i++) if (!rows.contains(i)) s.board[i]];
    while (s.board.length < _rows) {
      s.board.insert(0, List<Color?>.filled(_cols, null));
    }
    s.combo += 1;
    final int bonus = s.combo > 1 ? (_comboPoints * min(_comboCap, s.combo - 1) * s.level).toInt() : 0;
    s.score += _linePoints[rows.length] * s.level + bonus;
    s.lines += rows.length;
    final oldLevel = s.level;
    s.level = 1 + s.lines ~/ 10;
    s.bestCombo = max(s.bestCombo, s.combo);
    if (s.combo > 1) s.comboFlash = 900;
    HapticFeedback.mediumImpact();
    GameSound.instance.clear(rows.length);
    if (s.combo > 1) GameSound.instance.combo(s.combo);
    if (s.level > oldLevel) Future.delayed(const Duration(milliseconds: 350), GameSound.instance.levelUp);
    final label = ['', 'Line restored', 'Double restore!', 'Triple restore!', 'Full network up!'][rows.length];
    _showToast(s.combo > 1
        ? 'Combo x${s.combo} · +${_fmt.format(bonus)}'
        : s.level > oldLevel
            ? '$label · Level ${s.level}!'
            : label);
    s.clearingRows = null;
    _spawn();
    setState(() {});
  }

  void _move(int dx) {
    final p = s.piece;
    if (s.phase != _Phase.playing || p == null || s.clearingRows != null) return;
    if (s.fits(p.cells, p.x + dx, p.y)) {
      p.x += dx;
      s.lockAcc = 0;
      HapticFeedback.selectionClick();
      GameSound.instance.move();
    }
  }

  void _turn() {
    final p = s.piece;
    if (s.phase != _Phase.playing || p == null || s.clearingRows != null || p.shape == 1) return;
    final r = _rotate(p.cells);
    for (final kick in const [0, -1, 1, -2, 2]) {
      if (s.fits(r, p.x + kick, p.y)) {
        p.cells = r;
        p.x += kick;
        s.lockAcc = 0;
        HapticFeedback.selectionClick();
        GameSound.instance.turn();
        return;
      }
    }
  }

  void _stepDown() {
    final p = s.piece;
    if (s.phase != _Phase.playing || p == null || s.clearingRows != null) return;
    if (s.fits(p.cells, p.x, p.y + 1)) {
      p.y += 1;
      s.fallAcc = 0;
    }
  }

  void _drop() {
    final p = s.piece;
    if (s.phase != _Phase.playing || p == null || s.clearingRows != null) return;
    while (s.fits(p.cells, p.x, p.y + 1)) {
      p.y += 1;
    }
    HapticFeedback.lightImpact();
    GameSound.instance.drop();
    _lock();
  }

  void _frame(Duration now) {
    final dt = min(50.0, (now - _last).inMicroseconds / 1000);
    _last = now;
    if (s.comboFlash > 0) s.comboFlash = max(0, s.comboFlash - dt);
    if (s.phase == _Phase.playing) {
      if (s.clearingRows != null) {
        s.clearingT += dt;
        if (s.clearingT >= _clearMs) _clearRows();
      } else if (s.piece != null) {
        final p = s.piece!;
        if (!s.fits(p.cells, p.x, p.y + 1)) {
          s.lockAcc += dt;
          if (s.lockAcc >= _lockMs) _lock();
        } else {
          s.fallAcc += dt;
          final every = s.softDrop ? min(45, _fallMs(s.level)) : _fallMs(s.level);
          while (s.fallAcc >= every && s.fits(p.cells, p.x, p.y + 1)) {
            s.fallAcc -= every;
            p.y += 1;
          }
        }
      }
    }
    s.tick();
  }

  void _start() {
    setState(() {
      s.board = _State._empty();
      s.bag = [];
      s.next = s.fromBag();
      s.score = 0;
      s.lines = 0;
      s.level = 1;
      s.combo = 0;
      s.bestCombo = 0;
      s.comboFlash = 0;
      s.clearingRows = null;
      s.phase = _Phase.playing;
      note = '';
      toast = null;
    });
    _startedAt = DateTime.now();
    _spawn();
  }

  void _togglePause() {
    setState(() {
      if (s.phase == _Phase.playing) {
        s.phase = _Phase.paused;
        s.softDrop = false;
      } else if (s.phase == _Phase.paused) {
        s.phase = _Phase.playing;
      }
    });
  }

  void _ranking() {
    if (s.phase == _Phase.playing) _togglePause();
    showRanking(context, game: 'signal-stack', title: 'Signal Stack');
  }

  Widget _stat(String label, String value, {bool hot = false}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          gradient: hot ? const LinearGradient(colors: [Color(0xFFFBBF24), Color(0xFFF97316)]) : null,
          color: hot ? null : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: GoogleFonts.poppins(fontSize: 10, fontWeight: FontWeight.w600, color: hot ? Colors.white : Colors.white54)),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: GoogleFonts.poppins(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white, height: 1.15)),
          ),
        ]),
      ),
    );
  }

  Widget _pad(IconData icon, String label, {VoidCallback? onDown, VoidCallback? onUp, int flex = 1}) {
    return Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Listener(
          onPointerDown: (_) => onDown?.call(),
          onPointerUp: (_) => onUp?.call(),
          onPointerCancel: (_) => onUp?.call(),
          child: Container(
            height: 58,
            decoration: BoxDecoration(
              color: flex > 1 ? AppColors.amber : AppColors.surfaceHigh,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: flex > 1 ? Colors.black : Colors.white, size: 26, semanticLabel: label),
              if (flex > 1) ...[
                const SizedBox(width: 6),
                Text(label, style: GoogleFonts.poppins(color: Colors.black, fontWeight: FontWeight.w700)),
              ],
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final playing = s.phase == _Phase.playing || s.phase == _Phase.paused;
    return GameShell(
      title: 'Signal Stack',
      actions: [
        if (playing)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: GameBarButton(
              icon: s.phase == _Phase.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              tooltip: s.phase == _Phase.paused ? 'Resume' : 'Pause',
              onTap: _togglePause,
            ),
          ),
        GameBarButton(icon: Icons.leaderboard_rounded, tooltip: 'Ranking', onTap: _ranking),
      ],
      child: Column(children: [
        // Stats + next block
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
          child: SizedBox(
            height: 50,
            child: Row(children: [
              _stat('SCORE', _fmt.format(s.score)),
              const SizedBox(width: 6),
              _stat('LINES', '${s.lines}'),
              const SizedBox(width: 6),
              _stat('LEVEL', '${s.level}'),
              const SizedBox(width: 6),
              _stat('COMBO', s.combo > 1 ? 'x${s.combo}' : '–', hot: s.combo > 1),
              const SizedBox(width: 6),
              Container(
                width: 64,
                decoration: BoxDecoration(color: AppColors.surfaceHigh, borderRadius: BorderRadius.circular(10)),
                child: CustomPaint(painter: _NextPainter(s)),
              ),
            ]),
          ),
        ),
        // The rack
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: _bw / _bh,
              child: LayoutBuilder(builder: (context, c) {
                _cellPx = c.maxWidth / _cols;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _turn,
                  onPanStart: (_) {
                    _dragX = 0;
                    _dragY = 0;
                  },
                  onPanUpdate: (d) {
                    _dragX += d.delta.dx;
                    _dragY += d.delta.dy;
                    while (_dragX > _cellPx) {
                      _dragX -= _cellPx;
                      _move(1);
                    }
                    while (_dragX < -_cellPx) {
                      _dragX += _cellPx;
                      _move(-1);
                    }
                    while (_dragY > _cellPx) {
                      _dragY -= _cellPx;
                      _stepDown();
                    }
                    if (_dragY < 0) _dragY = 0;
                  },
                  onPanEnd: (d) {
                    final v = d.velocity.pixelsPerSecond;
                    if (v.dy > 1400 && v.dy.abs() > v.dx.abs() * 2) _drop();
                  },
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(fit: StackFit.expand, children: [
                      CustomPaint(painter: _BoardPainter(s)),
                      if (toast != null)
                        Positioned(
                          top: 10,
                          left: 8,
                          right: 8,
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                              decoration: BoxDecoration(color: AppColors.amber, borderRadius: BorderRadius.circular(AppRadius.pill)),
                              child: Text(toast!,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.poppins(color: Colors.black, fontWeight: FontWeight.w700, fontSize: 12)),
                            ),
                          ),
                        ),
                      if (s.phase == _Phase.ready || s.phase == _Phase.paused)
                        Container(
                          color: Colors.black.withValues(alpha: 0.5),
                          alignment: Alignment.center,
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Text(s.phase == _Phase.paused ? 'Paused' : 'Ready?',
                                style: GoogleFonts.poppins(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 10),
                            ElevatedButton.icon(
                              onPressed: s.phase == _Phase.paused ? _togglePause : _start,
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: Text(s.phase == _Phase.paused ? 'Resume' : 'Start'),
                            ),
                            if (s.phase == _Phase.ready)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                                child: Text('Swipe to move · tap to turn\nswipe down to speed up · flick down to drop',
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.poppins(color: Colors.white70, fontSize: 11)),
                              ),
                          ]),
                        ),
                    ]),
                  ),
                );
              }),
            ),
          ),
        ),
        // Buttons
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          child: Row(children: [
            _pad(Icons.arrow_back_rounded, 'Left', onDown: () => _move(-1)),
            _pad(Icons.rotate_right_rounded, 'Turn', onDown: _turn),
            _pad(Icons.arrow_forward_rounded, 'Right', onDown: () => _move(1)),
            _pad(Icons.arrow_downward_rounded, 'Faster', onDown: () => s.softDrop = true, onUp: () => s.softDrop = false),
            _pad(Icons.keyboard_double_arrow_down_rounded, 'Drop', onDown: _drop, flex: 2),
          ]),
        ),
      ]).withOverlay(s.phase == _Phase.over
          ? GameOverCard(
              title: newBest ? 'New personal best!' : 'Rack full!',
              big: _fmt.format(s.score),
              small: '${s.lines} ${s.lines == 1 ? 'line' : 'lines'} · level ${s.level}'
                  '${s.bestCombo > 1 ? ' · best combo x${s.bestCombo}' : ''}',
              best: best,
              note: note,
              onAgain: _start,
              onRanking: _ranking,
            )
          : null),
    );
  }
}

extension on Widget {
  Widget withOverlay(Widget? overlay) =>
      overlay == null ? this : Stack(fit: StackFit.expand, children: [this, overlay]);
}

void _drawBlock(Canvas canvas, double cx, double cy, Color color, [double size = _cell, double alpha = 1]) {
  final x = cx + 1.5, y = cy + 1.5, sz = size - 3;
  final r = RRect.fromRectAndRadius(Rect.fromLTWH(x, y, sz, sz), Radius.circular(size * 0.2));
  canvas.drawRRect(r, Paint()..color = color.withValues(alpha: alpha));
  canvas.drawRRect(
    r,
    Paint()
      ..shader = ui.Gradient.linear(Offset(0, y), Offset(0, y + sz),
          const [Color(0x59FFFFFF), Color(0x00FFFFFF), Color(0x38000000)], const [0, 0.5, 1]),
  );
  final bar = Paint()..color = Colors.white.withValues(alpha: 0.75 * alpha);
  final bw = sz * 0.11;
  for (var i = 0; i < 3; i++) {
    final bh = sz * (0.16 + i * 0.13);
    canvas.drawRect(Rect.fromLTWH(x + sz * 0.28 + i * bw * 1.6, y + sz * 0.74 - bh, bw, bh), bar);
  }
}

class _BoardPainter extends CustomPainter {
  final _State s;
  _BoardPainter(this.s) : super(repaint: s);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / _bw);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, _bw, _bh),
      Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(0, _bh), const [Color(0xFF2A125A), Color(0xFF1A0B3B)]),
    );
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.05)
      ..strokeWidth = 1;
    for (var x = 1; x < _cols; x++) {
      canvas.drawLine(Offset(x * _cell, 0), Offset(x * _cell, _bh), grid);
    }
    for (var y = 1; y < _rows; y++) {
      canvas.drawLine(Offset(0, y * _cell), Offset(_bw, y * _cell), grid);
    }

    for (var y = 0; y < _rows; y++) {
      for (var x = 0; x < _cols; x++) {
        final c = s.board[y][x];
        if (c != null) _drawBlock(canvas, x * _cell, y * _cell, c);
      }
    }

    final rows = s.clearingRows;
    if (rows != null) {
      final a = 0.5 + 0.5 * sin((s.clearingT / _clearMs) * pi * 3);
      final p = Paint()..color = Colors.white.withValues(alpha: (0.35 + a * 0.5).clamp(0.0, 1.0));
      for (final r in rows) {
        canvas.drawRect(Rect.fromLTWH(0, r * _cell, _bw, _cell), p);
      }
    }

    final p = s.piece;
    if (p != null) {
      var gy = p.y;
      while (s.fits(p.cells, p.x, gy + 1)) {
        gy += 1;
      }
      final guide = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white.withValues(alpha: 0.35);
      for (final c in p.cells) {
        if (gy + c.$2 < 0) continue;
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTWH((p.x + c.$1) * _cell + 3, (gy + c.$2) * _cell + 3, _cell - 6, _cell - 6), const Radius.circular(5)),
            guide);
      }
      for (final c in p.cells) {
        if (p.y + c.$2 >= 0) _drawBlock(canvas, (p.x + c.$1) * _cell, (p.y + c.$2) * _cell, _shapes[p.shape].$2);
      }
    }

    if (s.comboFlash > 0 && s.combo > 1) {
      final t = s.comboFlash / 900;
      final a = min(1.0, t * 2);
      canvas.save();
      canvas.translate(_bw / 2, _bh * 0.42);
      final sc = 1 + (1 - t) * 0.25;
      canvas.scale(sc);
      drawGameText(canvas, 'COMBO x${s.combo}', const Offset(0, 14),
          size: 40, stroke: 7, color: const Color(0xFFFDE047).withValues(alpha: a), strokeColor: Colors.black.withValues(alpha: 0.6 * a));
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BoardPainter old) => false;
}

class _NextPainter extends CustomPainter {
  final _State s;
  _NextPainter(this.s) : super(repaint: s);

  @override
  void paint(Canvas canvas, Size size) {
    if (s.phase == _Phase.ready) {
      drawGameText(canvas, 'NEXT', Offset(size.width / 2, size.height / 2 + 4), size: 10, weight: FontWeight.w600, color: Colors.white54);
      return;
    }
    final sh = _shapes[s.next];
    final xs = sh.$1.map((c) => c.$1), ys = sh.$1.map((c) => c.$2);
    final w = xs.reduce(max) - xs.reduce(min) + 1, h = ys.reduce(max) - ys.reduce(min) + 1;
    final cell = min((size.width - 10) / 4, (size.height - 10) / 2);
    final ox = (size.width - w * cell) / 2 - xs.reduce(min) * cell;
    final oy = (size.height - h * cell) / 2 - ys.reduce(min) * cell;
    for (final c in sh.$1) {
      _drawBlock(canvas, ox + c.$1 * cell, oy + c.$2 * cell, sh.$2, cell);
    }
  }

  @override
  bool shouldRepaint(_NextPainter old) => false;
}
