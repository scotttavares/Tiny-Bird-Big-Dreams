/// Sound effects and the music-box loop. Every call is safe to make when
/// sound is unavailable: a game without audio still plays.
library;

import 'package:audioplayers/audioplayers.dart';

class GameAudio {
  bool muted = false;
  bool _musicWanted = false;
  bool _musicPlaying = false;
  AudioPlayer? _music;
  final Map<String, List<AudioPlayer>> _pools = {};
  final Map<String, int> _next = {};

  Future<void> init() async {
    try {
      // Play alongside whatever the player is already listening to.
      await AudioPlayer.global.setAudioContext(
        AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build(),
      );
    } catch (_) {}
    try {
      final music = AudioPlayer(playerId: 'music');
      await music.setReleaseMode(ReleaseMode.loop);
      await music.setVolume(0.45);
      await music.setSource(AssetSource('audio/music.wav'));
      _music = music;
      _syncMusic();
    } catch (_) {}
  }

  AudioPlayer? _player(String name) {
    try {
      final pool = _pools.putIfAbsent(name, () => []);
      if (pool.length < 2) {
        final p = AudioPlayer(playerId: '$name-${pool.length}');
        p.setReleaseMode(ReleaseMode.stop);
        pool.add(p);
        return p;
      }
      final i = (_next[name] ?? 0) % pool.length;
      _next[name] = i + 1;
      return pool[i];
    } catch (_) {
      return null;
    }
  }

  void _play(String name, [double volume = 1]) {
    if (muted) return;
    final p = _player(name);
    if (p == null) return;
    p.play(AssetSource('audio/$name.wav'), volume: volume).catchError((_) {});
  }

  void drop() => _play('drop');
  void plop() => _play('plop');
  void tumble() => _play('tumble');
  void click() => _play('click', 0.8);
  void levelUp() => _play('levelup');
  void perfect(int combo) => _play('perfect_${combo.clamp(2, 8)}');

  void startMusic() {
    _musicWanted = true;
    _syncMusic();
  }

  /// Stops the music while the app is in the background or the game is paused.
  void setMusicHeld(bool held) {
    _held = held;
    _syncMusic();
  }

  bool _held = false;

  void setMuted(bool value) {
    muted = value;
    _syncMusic();
  }

  void _syncMusic() {
    final music = _music;
    if (music == null) return;
    final shouldPlay = _musicWanted && !muted && !_held;
    if (shouldPlay == _musicPlaying) return;
    _musicPlaying = shouldPlay;
    try {
      if (shouldPlay) {
        music.resume().catchError((_) {});
      } else {
        music.pause().catchError((_) {});
      }
    } catch (_) {}
  }
}
