import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sounds for the games: short effects (assets/games/sfx, the same synth
/// sounds as the web games), a looping beat, and a mute switch kept on the phone.
class GameSound {
  GameSound._();
  static final instance = GameSound._();

  static const _muteKey = 'game_muted';
  final muted = ValueNotifier<bool>(false);
  final Map<String, Future<AudioPool?>> _pools = {};
  AudioPlayer? _beat;
  bool _loaded = false;

  Future<void> init() async {
    if (_loaded) return;
    _loaded = true;
    final p = await SharedPreferences.getInstance();
    muted.value = p.getBool(_muteKey) ?? false;
  }

  Future<void> toggleMute() async {
    muted.value = !muted.value;
    final p = await SharedPreferences.getInstance();
    await p.setBool(_muteKey, muted.value);
    if (muted.value) {
      await _beat?.pause();
    } else if (_beat != null && _beatOn) {
      await _beat!.resume();
    }
  }

  Future<AudioPool?> _pool(String name) => _pools[name] ??= AudioPool.create(
        source: AssetSource('games/sfx/$name.wav'),
        maxPlayers: 3,
      ).then<AudioPool?>((p) => p).catchError((Object _) => null);

  /// Loads the sounds a game uses, so the first one plays on time.
  void preload(List<String> names) {
    for (final n in names) {
      _pool(n);
    }
  }

  void play(String name, {double volume = 1}) {
    if (muted.value) return;
    _pool(name).then((p) async {
      try {
        await p?.start(volume: volume);
      } catch (_) {}
    });
  }

  // Effects (names match the files)
  void move() => play('move');
  void turn() => play('turn');
  void drop() => play('drop');
  void lock() => play('lock');
  void clear(int rows) => play('clear${rows.clamp(1, 4)}');
  void combo(int n) => play('combo${(n - 1).clamp(1, 7)}');
  void comboBreak() => play('combo_break');
  void levelUp() => play('level_up');
  void gameOver() => play('game_over');
  void jump() => play('jump', volume: 0.8);
  void pad() => play('pad');
  void orb() => play('orb');
  void coin() => play('coin');
  void crash() => play('crash');
  void checkpoint() => play('checkpoint');
  void flap() => play('flap', volume: 0.7);

  // Looping beat (Signal Jump); rate 1 = 120 bpm
  bool _beatOn = false;
  double _rate = 1;

  Future<void> startBeat() async {
    _beatOn = true;
    _rate = 1;
    try {
      _beat ??= AudioPlayer()..setReleaseMode(ReleaseMode.loop);
      await _beat!.setVolume(0.6);
      await _beat!.setPlaybackRate(1);
      if (!muted.value && _beatOn) await _beat!.play(AssetSource('games/sfx/beat.wav'));
    } catch (_) {}
  }

  /// Speeds the beat up as the game gets faster (bpm 120..160).
  void beatTempo(double bpm) {
    final r = (bpm / 120).clamp(1.0, 1.4);
    if (!_beatOn || (r - _rate).abs() < 0.03) return;
    _rate = r;
    _beat?.setPlaybackRate(r).catchError((Object _) {});
  }

  Future<void> stopBeat() async {
    _beatOn = false;
    try {
      await _beat?.stop();
    } catch (_) {}
  }
}
