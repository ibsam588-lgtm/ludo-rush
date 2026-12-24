import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

import 'app_platform_service.dart';

abstract interface class SoundtrackAudio {
  Future<void> setLooping();

  Future<void> setVolume(double volume);

  Future<void> playAsset(String asset, double volume);

  Future<void> stop();

  Future<void> pause();

  Future<void> resume();

  Future<void> dispose();
}

class AudioplayersSoundtrackAudio implements SoundtrackAudio {
  final AudioPlayer _player;

  AudioplayersSoundtrackAudio({AudioPlayer? player})
    : _player = player ?? AudioPlayer();

  @override
  Future<void> setLooping() => _player.setReleaseMode(ReleaseMode.loop);

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);

  @override
  Future<void> playAsset(String asset, double volume) =>
      _player.play(AssetSource(asset), volume: volume, position: Duration.zero);

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> resume() => _player.resume();

  @override
  Future<void> dispose() => _player.dispose();
}

// The iOS audioplayers backend seeks to zero after the completion callback.
// Schedule repeats inside AVAudioPlayer so no round trip occurs at the seam.
class _IosLoopAudio implements SoundtrackAudio {
  static const _channel = MethodChannel('ludo_rush/soundtrack');

  @override
  Future<void> setLooping() async {} // Always loops at the native player.

  @override
  Future<void> setVolume(double volume) =>
      _channel.invokeMethod<void>('volume', volume);

  @override
  Future<void> playAsset(String asset, double volume) => _channel
      .invokeMethod<void>('play', {'asset': 'assets/$asset', 'volume': volume});

  @override
  Future<void> stop() => _channel.invokeMethod<void>('stop');

  @override
  Future<void> pause() => _channel.invokeMethod<void>('pause');

  @override
  Future<void> resume() => _channel.invokeMethod<void>('resume');

  @override
  Future<void> dispose() => stop();
}

abstract final class SoundtrackCatalog {
  static const royalAdventure = 'royal_adventure';
  static const luckyDiceDance = 'lucky_dice_dance';
  static const starlightBoardwalk = 'starlight_boardwalk';
  static const diceParade = 'dice_parade';
  static const victorySpark = 'victory_spark';
  static const carnivalCrown = 'carnival_crown';
  static const defaultId = victorySpark;
  static const defaultVolume = 0.28;

  /// Keep the player's chosen music in the lobby, even when their favorite
  /// track is one of the defaults for gameplay or results.
  static String forPage(String lobby, String? page, {bool won = false}) {
    final selected = normalize(lobby);
    final playing = selected == diceParade ? royalAdventure : diceParade;
    final celebration = selected == victorySpark ? carnivalCrown : victorySpark;
    if (page == '/game') return playing;
    if (page == '/results') {
      return won ? celebration : (selected == starlightBoardwalk ? luckyDiceDance : starlightBoardwalk);
    }
    return selected;
  }

  static const ids = [
    victorySpark,
    royalAdventure,
    luckyDiceDance,
    starlightBoardwalk,
    diceParade,
    carnivalCrown,
  ];

  static const assets = {
    royalAdventure: 'audio/music-royal-adventure.mp3',
    luckyDiceDance: 'audio/music-lucky-dice-dance.mp3',
    starlightBoardwalk: 'audio/music-starlight-boardwalk.mp3',
    diceParade: 'audio/music-dice-parade.mp3',
    victorySpark: 'audio/music-victory-spark.mp3',
    carnivalCrown: 'audio/music-carnival-crown.mp3',
  };

  static const _legacyIds = {
    'crown_circuit': royalAdventure,
    'neon_dash': luckyDiceDance,
    'carnival_hop': starlightBoardwalk,
  };

  static String normalize(String value) =>
      ids.contains(value) ? value : _legacyIds[value] ?? defaultId;
}

class SoundtrackService {
  SoundtrackAudio? _audio;
  String _track = SoundtrackCatalog.defaultId;
  bool _enabled = false;
  String? _loadedTrack;
  bool _configured = false;
  bool _pausedByLifecycle = false;
  bool _disposed = false;
  bool _ducked = false;
  Future<void> _pendingOperation = Future.value();

  SoundtrackService({SoundtrackAudio? audio}) : _audio = audio;

  SoundtrackAudio get _output => _audio ??= AppPlatformService.isIOS
      ? _IosLoopAudio()
      : AudioplayersSoundtrackAudio();

  double get _volume => _ducked ? 0.08 : SoundtrackCatalog.defaultVolume;

  Future<void> configure({required String track, required bool enabled}) =>
      _enqueue(() async {
        _track = SoundtrackCatalog.normalize(track);
        await _enable(enabled);
      });

  Future<void> select(String track) => configure(track: track, enabled: true);

  Future<void> setEnabled(bool enabled) => _enqueue(() => _enable(enabled));

  Future<void> _enable(bool enabled) async {
    _enabled = enabled;
    if (!enabled) {
      if (_loadedTrack != null) {
        _loadedTrack = null;
        await _output.stop();
      }
    } else if (!_pausedByLifecycle) {
      await _ensurePlaying();
    }
  }

  Future<void> setDucked(bool ducked) => _enqueue(() async {
    if (_ducked == ducked) return;
    _ducked = ducked;
    if (_configured) await _output.setVolume(_volume);
  });

  Future<void> pauseForLifecycle() => _enqueue(() async {
    if (_pausedByLifecycle) return;
    _pausedByLifecycle = true;
    if (_loadedTrack != null) await _output.pause();
  });

  Future<void> resumeAfterLifecycle() => _enqueue(() async {
    final paused = _pausedByLifecycle;
    _pausedByLifecycle = false;
    if (!_enabled) return;
    if (paused && _loadedTrack == _track) {
      try {
        await _output.resume();
        return;
      } catch (_) {
        // Retry a lost audio session once from its asset.
        _loadedTrack = null;
      }
    }
    await _ensurePlaying();
  });

  Future<void> _ensurePlaying() async {
    // Both lifecycle and the settings UI can deliver the same request twice.
    if (_loadedTrack == _track) return;
    _loadedTrack = null;
    try {
      await _startLoop();
    } catch (_) {
      // Use the existing backend if native asset lookup is unavailable.
      if (_audio is! _IosLoopAudio) rethrow;
      _configured = false;
      _audio = AudioplayersSoundtrackAudio();
      await _startLoop();
    }
    _loadedTrack = _track;
  }

  Future<void> _startLoop() async {
    if (!_configured) {
      await _output.setLooping();
      await _output.setVolume(_volume);
      _configured = true;
    }
    await _output.playAsset(SoundtrackCatalog.assets[_track]!, _volume);
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _pendingOperation;
    await _audio?.dispose();
    _audio = null;
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    if (_disposed) return Future.value();
    final next = _pendingOperation.then((_) async {
      if (_disposed) return;
      try {
        await operation();
      } catch (_) {
        // Browsers can reject autoplay and platforms can briefly lose focus.
      }
    });
    _pendingOperation = next;
    return next;
  }
}
