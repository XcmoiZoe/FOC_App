import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme.dart';
import 'game_sound.dart';

/// Best scores, kept on this phone.
class GameScores {
  static String _key(String game) => 'game_best_$game';

  static Future<int> best(String game) async {
    final p = await SharedPreferences.getInstance();
    return p.getInt(_key(game)) ?? 0;
  }

  /// Saves the score if it beats the best. Returns true for a new best.
  static Future<bool> submit(String game, int score) async {
    final p = await SharedPreferences.getInstance();
    final old = p.getInt(_key(game)) ?? 0;
    if (score <= old) return false;
    await p.setInt(_key(game), score);
    return true;
  }
}

/// A game page: fills the screen, with a back button and a fullscreen
/// button on top. Fullscreen hides the phone's status and navigation bars
/// and turns the screen to the game's side (landscape for wide games).
class GameShell extends StatefulWidget {
  final String title;
  final bool landscape;
  final Color background;
  final Widget child;
  final List<Widget> actions;

  const GameShell({
    super.key,
    required this.title,
    required this.child,
    this.landscape = false,
    this.background = AppColors.background,
    this.actions = const [],
  });

  @override
  State<GameShell> createState() => _GameShellState();
}

class _GameShellState extends State<GameShell> {
  bool _full = false;

  @override
  void initState() {
    super.initState();
    GameSound.instance.init();
  }

  Future<void> _setFull(bool on) async {
    setState(() => _full = on);
    if (on) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await SystemChrome.setPreferredOrientations(widget.landscape
          ? const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
          : const [DeviceOrientation.portraitUp]);
    } else {
      await _restore();
    }
  }

  static Future<void> _restore() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await SystemChrome.setPreferredOrientations(const []);
  }

  @override
  void dispose() {
    if (_full) _restore();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bar = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Row(
        children: [
          _RoundButton(icon: Icons.arrow_back_rounded, tooltip: 'Back', onTap: () => Navigator.of(context).maybePop()),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              widget.title,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white),
            ),
          ),
          ...widget.actions,
          ValueListenableBuilder<bool>(
            valueListenable: GameSound.instance.muted,
            builder: (_, muted, _) => Padding(
              padding: const EdgeInsets.only(left: 6),
              child: _RoundButton(
                icon: muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                tooltip: muted ? 'Sound on' : 'Sound off',
                onTap: GameSound.instance.toggleMute,
              ),
            ),
          ),
          const SizedBox(width: 6),
          _RoundButton(
            icon: _full ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
            tooltip: _full ? 'Exit fullscreen' : 'Fullscreen',
            onTap: () => _setFull(!_full),
          ),
        ],
      ),
    );

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && _full) _restore();
      },
      child: Scaffold(
        backgroundColor: widget.background,
        body: SafeArea(
          child: Column(children: [bar, Expanded(child: widget.child)]),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const _RoundButton({required this.icon, required this.tooltip, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.surfaceHigh,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(8), child: Icon(icon, color: Colors.white, size: 24)),
        ),
      ),
    );
  }
}

/// Small header button used in a game's top bar (e.g. pause).
class GameBarButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const GameBarButton({super.key, required this.icon, required this.tooltip, required this.onTap});

  @override
  Widget build(BuildContext context) => _RoundButton(icon: icon, tooltip: tooltip, onTap: onTap);
}

/// The result card shown over a game when a run ends.
class GameOverCard extends StatelessWidget {
  final String title;
  final String big;
  final String small;
  final int best;
  final String buttonLabel;
  final VoidCallback onAgain;
  final String note;
  final VoidCallback? onRanking;

  const GameOverCard({
    super.key,
    required this.title,
    required this.big,
    required this.small,
    required this.best,
    required this.onAgain,
    this.buttonLabel = 'Play again',
    this.note = '',
    this.onRanking,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black.withValues(alpha: 0.5),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 280),
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.outline),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.emoji_events_rounded, color: AppColors.amber, size: 42),
            const SizedBox(height: 6),
            Text(title, textAlign: TextAlign.center, style: GoogleFonts.poppins(fontSize: 19, fontWeight: FontWeight.w700, color: Colors.white)),
            const SizedBox(height: 4),
            Text(big, style: GoogleFonts.poppins(fontSize: 38, fontWeight: FontWeight.w900, color: Colors.white, height: 1.1)),
            Text(small, textAlign: TextAlign.center, style: GoogleFonts.poppins(fontSize: 13, color: AppColors.textSecondary)),
            const SizedBox(height: 4),
            Text('Your best: $best', style: GoogleFonts.poppins(fontSize: 12, color: AppColors.textMuted)),
            if (note.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(note,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.amberSoft)),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(onPressed: onAgain, child: Text(buttonLabel)),
            ),
            if (onRanking != null)
              TextButton.icon(
                onPressed: onRanking,
                icon: const Icon(Icons.leaderboard_rounded, color: Colors.white70, size: 18),
                label: Text('Ranking', style: GoogleFonts.poppins(color: Colors.white70, fontWeight: FontWeight.w600)),
              ),
          ],
        ),
      ),
    );
  }
}

/// A rounded "Tap to start" style pill.
class GameHint extends StatelessWidget {
  final String text;
  const GameHint(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(AppRadius.pill)),
      child: Text(text, style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
    );
  }
}

/// Fits a W x H game world inside [size], centred. Returns scale and offset.
({double k, Offset o}) fitWorld(Size size, double w, double h) {
  final k = (size.width / w < size.height / h) ? size.width / w : size.height / h;
  return (k: k, o: Offset((size.width - w * k) / 2, (size.height - h * k) / 2));
}

/// Draws text in a game world, with an optional dark outline.
void drawGameText(
  Canvas canvas,
  String text,
  Offset at, {
  double size = 28,
  Color color = Colors.white,
  FontWeight weight = FontWeight.w900,
  TextAlign align = TextAlign.center,
  double stroke = 0,
  Color strokeColor = const Color(0x73000000),
}) {
  TextPainter make(Paint? fg) => TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(fontSize: size, fontWeight: weight, color: fg == null ? color : null, foreground: fg, fontFamily: 'sans-serif'),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
  final fill = make(null);
  // `at` is the text's baseline point, like canvas fillText
  final dx = align == TextAlign.center ? fill.width / 2 : (align == TextAlign.right ? fill.width : 0);
  final pos = Offset(at.dx - dx, at.dy - fill.computeDistanceToActualBaseline(TextBaseline.alphabetic));
  if (stroke > 0) {
    make(Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeJoin = StrokeJoin.round
          ..color = strokeColor)
        .paint(canvas, pos);
  }
  fill.paint(canvas, pos);
}
