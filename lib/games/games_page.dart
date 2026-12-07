import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme.dart';
import 'game_shell.dart';
import 'ranking_view.dart';
import 'signal_jump.dart';
import 'signal_stack.dart';
import 'wifi_flyer.dart';

class _GameInfo {
  final String id;
  final String title;
  final String blurb;
  final IconData icon;
  final List<Color> colors;
  final String unit;
  final Widget Function() open;
  const _GameInfo(this.id, this.title, this.blurb, this.icon, this.colors, this.unit, this.open);
}

final _games = <_GameInfo>[
  _GameInfo('signal-stack', 'Signal Stack', 'Fit the falling network blocks into full rows.', Icons.view_agenda_rounded,
      const [Color(0xFF8B5CF6), Color(0xFF0EA5E9)], '', () => const SignalStackGame()),
  _GameInfo('signal-jump', 'Signal Jump', 'Run, jump and dodge spikes. Hold to keep jumping.', Icons.bolt_rounded,
      const [Color(0xFFF97316), Color(0xFFEC4899)], ' m', () => const SignalJumpGame()),
  _GameInfo('wifi-flyer', 'WiFi Flyer', 'Fly the YES! logo between the signal towers.', Icons.flight_rounded,
      const [Color(0xFF6366F1), Color(0xFFF59E0B)], '', () => const WifiFlyerGame()),
];

/// The app's mini games, with every player's ranking.
class GamesPage extends StatefulWidget {
  const GamesPage({super.key});

  @override
  State<GamesPage> createState() => _GamesPageState();
}

class _GamesPageState extends State<GamesPage> {
  final Map<String, int> best = {};

  @override
  void initState() {
    super.initState();
    _loadBest();
  }

  Future<void> _loadBest() async {
    for (final g in _games) {
      best[g.id] = await GameScores.best(g.id);
    }
    if (mounted) setState(() {});
  }

  Future<void> _play(_GameInfo g) async {
    HapticFeedback.lightImpact();
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => g.open()));
    _loadBest();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Games', style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
        backgroundColor: AppColors.background,
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text('Play, beat your best, and climb the ranking. Every player is ranked.',
              style: GoogleFonts.poppins(color: AppColors.textSecondary, fontSize: 13)),
          const SizedBox(height: AppSpacing.lg),
          for (final g in _games) ...[
            _GameCard(
              info: g,
              best: best[g.id] ?? 0,
              onPlay: () => _play(g),
              onRanking: () => showRanking(context, game: g.id, title: g.title, unit: g.unit),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
        ],
      ),
    );
  }
}

class _GameCard extends StatelessWidget {
  final _GameInfo info;
  final int best;
  final VoidCallback onPlay;
  final VoidCallback onRanking;
  const _GameCard({required this.info, required this.best, required this.onPlay, required this.onRanking});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPlay,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            height: 96,
            decoration: BoxDecoration(gradient: LinearGradient(colors: info.colors, begin: Alignment.topLeft, end: Alignment.bottomRight)),
            child: Stack(children: [
              Positioned(right: -10, bottom: -18, child: Icon(info.icon, size: 120, color: Colors.white.withValues(alpha: 0.18))),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  Icon(info.icon, color: Colors.white, size: 34),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(info.title, style: GoogleFonts.poppins(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                  ),
                ]),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(info.blurb, style: GoogleFonts.poppins(color: AppColors.textSecondary, fontSize: 12.5)),
                  const SizedBox(height: 4),
                  Text('Your best: $best${info.unit}',
                      style: GoogleFonts.poppins(color: AppColors.amberSoft, fontSize: 12, fontWeight: FontWeight.w700)),
                ]),
              ),
              IconButton(
                tooltip: 'Ranking',
                onPressed: onRanking,
                icon: const Icon(Icons.leaderboard_rounded, color: Colors.white70),
              ),
              ElevatedButton(onPressed: onPlay, child: const Text('Play')),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// A Home card that opens the Games page.
class GamesHomeCard extends StatelessWidget {
  const GamesHomeCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(AppRadius.md + 4),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Color(0xFFF97316), Color(0xFF8B5CF6)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        child: InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GamesPage()));
          },
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Row(children: [
              const Icon(Icons.sports_esports_rounded, color: Colors.white, size: 40),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Play Games', style: GoogleFonts.poppins(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                  Text('Signal Stack · Signal Jump · WiFi Flyer',
                      style: GoogleFonts.poppins(color: Colors.white.withValues(alpha: 0.9), fontSize: 12)),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 28),
            ]),
          ),
        ),
      ),
    );
  }
}
