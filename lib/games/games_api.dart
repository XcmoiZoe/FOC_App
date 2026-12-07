import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Scores and the ranking of every app player (server: yes-games, /games/api/app/score).
class GamesApi {
  static const String _url = 'https://54.255.150.15/games/api/app/score';

  static Future<Map<String, String>> _headers() async {
    final p = await SharedPreferences.getInstance();
    final token = p.getString('token') ?? '';
    return {'Content-Type': 'application/json', if (token.isNotEmpty) 'Authorization': 'Bearer $token'};
  }

  static Map<String, dynamic> _read(http.Response r) {
    final data = jsonDecode(r.body);
    if (data is! Map || data['success'] != true) {
      throw Exception(data is Map ? (data['message'] ?? 'Something went wrong') : 'Something went wrong');
    }
    return Map<String, dynamic>.from(data);
  }

  /// Saves a finished game. Returns today's best and place.
  static Future<SubmitResult> submit(String game, int score, int fixes, int durationMs) async {
    final r = await http
        .post(Uri.parse(_url),
            headers: await _headers(),
            body: jsonEncode({'game': game, 'score': score, 'fixes': fixes, 'duration_ms': durationMs}))
        .timeout(const Duration(seconds: 12));
    final d = _read(r);
    return SubmitResult(
      newBest: d['newBest'] == true,
      best: (d['best'] as num?)?.toInt() ?? score,
      rank: (d['rank'] as num?)?.toInt(),
    );
  }

  /// period: day | week | all
  static Future<RankingData> ranking(String game, String period) async {
    final r = await http
        .get(Uri.parse('$_url?game=$game&period=$period'), headers: await _headers())
        .timeout(const Duration(seconds: 12));
    final d = _read(r);
    final rows = (d['ranking'] as List? ?? [])
        .map((e) => RankRow(
              rank: (e['rank'] as num).toInt(),
              name: '${e['name']}',
              best: (e['best'] as num).toInt(),
              games: (e['games'] as num).toInt(),
              me: e['me'] == true,
            ))
        .toList();
    final me = d['me'] is Map ? d['me'] as Map : null;
    return RankingData(
      rows: rows,
      myRank: (me?['rank'] as num?)?.toInt(),
      myBest: (me?['best'] as num?)?.toInt(),
    );
  }
}

class SubmitResult {
  final bool newBest;
  final int best;
  final int? rank;
  const SubmitResult({required this.newBest, required this.best, this.rank});
}

class RankRow {
  final int rank;
  final String name;
  final int best;
  final int games;
  final bool me;
  const RankRow({required this.rank, required this.name, required this.best, required this.games, required this.me});
}

class RankingData {
  final List<RankRow> rows;
  final int? myRank;
  final int? myBest;
  const RankingData({required this.rows, this.myRank, this.myBest});
}
