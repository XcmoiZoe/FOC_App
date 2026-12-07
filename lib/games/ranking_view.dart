import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../theme.dart';
import 'game_shell.dart';
import 'games_api.dart';

final _num = NumberFormat.decimalPattern('en_US');

/// Saves a finished game: on this phone (best ever) and to the ranking.
/// Returns a short line for the result card.
class GameSave {
  static Future<({bool newBest, int best, String note, int? rank})> finish(
      String game, int score, int fixes, int durationMs) async {
    final localNew = await GameScores.submit(game, score);
    final localBest = await GameScores.best(game);
    if (score <= 0) return (newBest: false, best: localBest, note: '', rank: null);
    try {
      final r = await GamesApi.submit(game, score, fixes, durationMs);
      return (
        newBest: r.newBest || localNew,
        best: localBest,
        note: r.rank != null ? 'Rank #${r.rank} today' : 'Saved to the ranking',
        rank: r.rank,
      );
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      return (newBest: localNew, best: localBest, note: 'Not saved to the ranking: $msg', rank: null);
    }
  }
}

/// Opens the ranking of every player for a game.
Future<void> showRanking(BuildContext context, {required String game, required String title, String unit = ''}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg))),
    builder: (_) => FractionallySizedBox(heightFactor: 0.8, child: RankingView(game: game, title: title, unit: unit)),
  );
}

class RankingView extends StatefulWidget {
  final String game;
  final String title;
  final String unit;
  const RankingView({super.key, required this.game, required this.title, this.unit = ''});

  @override
  State<RankingView> createState() => _RankingViewState();
}

class _RankingViewState extends State<RankingView> {
  static const _periods = [('day', 'Today'), ('week', 'This week'), ('all', 'All time')];
  String period = 'day';
  RankingData? data;
  String? error;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final d = await GamesApi.ranking(widget.game, period);
      if (mounted) setState(() => data = d);
    } catch (e) {
      if (mounted) setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String _score(int v) => '${_num.format(v)}${widget.unit}';

  @override
  Widget build(BuildContext context) {
    final d = data;
    final inTop = d?.rows.any((r) => r.me) ?? false;
    return SafeArea(
      top: false,
      child: Column(children: [
        const SizedBox(height: 10),
        Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
          child: Row(children: [
            const Icon(Icons.leaderboard_rounded, color: AppColors.amber),
            const SizedBox(width: 8),
            Expanded(
              child: Text('${widget.title} ranking',
                  style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white)),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              for (final p in _periods)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(p.$2),
                    selected: period == p.$1,
                    onSelected: (_) {
                      if (period == p.$1) return;
                      period = p.$1;
                      _load();
                    },
                    selectedColor: AppColors.amber,
                    backgroundColor: AppColors.surfaceHigh,
                    labelStyle: GoogleFonts.poppins(
                        fontSize: 12, fontWeight: FontWeight.w600, color: period == p.$1 ? Colors.black : Colors.white),
                    side: BorderSide.none,
                    showCheckmark: false,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : error != null
                  ? _Message(icon: Icons.wifi_off_rounded, text: error!, onRetry: _load)
                  : (d == null || d.rows.isEmpty)
                      ? _Message(
                          icon: Icons.emoji_events_outlined,
                          text: period == 'day' ? 'No games yet today. Be the first!' : 'No games yet. Be the first!')
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                            itemCount: d.rows.length,
                            itemBuilder: (_, i) => _RowTile(row: d.rows[i], score: _score(d.rows[i].best)),
                          ),
                        ),
        ),
        if (d != null && !loading && error == null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
            decoration: const BoxDecoration(color: AppColors.surfaceHigh),
            child: Text(
              d.myRank == null
                  ? 'You have no score here yet. Play to get ranked!'
                  : inTop
                      ? 'You are #${d.myRank} · best ${_score(d.myBest ?? 0)}'
                      : 'Your place: #${d.myRank} · best ${_score(d.myBest ?? 0)}',
              style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white),
            ),
          ),
      ]),
    );
  }
}

class _RowTile extends StatelessWidget {
  final RankRow row;
  final String score;
  const _RowTile({required this.row, required this.score});

  @override
  Widget build(BuildContext context) {
    const medals = [Color(0xFFFFC107), Color(0xFFCBD5E1), Color(0xFFD97706)];
    final medal = row.rank <= 3 ? medals[row.rank - 1] : null;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: row.me ? AppColors.amber.withValues(alpha: 0.16) : AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: row.me ? Border.all(color: AppColors.amber.withValues(alpha: 0.6)) : null,
      ),
      child: Row(children: [
        SizedBox(
          width: 34,
          child: medal != null
              ? Icon(Icons.emoji_events_rounded, color: medal, size: 22)
              : Text('#${row.rank}', style: GoogleFonts.poppins(fontWeight: FontWeight.w700, color: AppColors.textMuted)),
        ),
        Expanded(
          child: Text(
            row.me ? '${row.name} (you)' : row.name,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600, color: Colors.white),
          ),
        ),
        Text(score, style: GoogleFonts.poppins(fontWeight: FontWeight.w800, color: Colors.white)),
      ]),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String text;
  final VoidCallback? onRetry;
  const _Message({required this.icon, required this.text, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: AppColors.textMuted, size: 40),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center, style: GoogleFonts.poppins(color: AppColors.textSecondary)),
          if (onRetry != null) TextButton(onPressed: onRetry, child: const Text('Try again')),
        ]),
      ),
    );
  }
}
