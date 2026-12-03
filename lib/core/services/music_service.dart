import 'dart:async';

import 'package:flutter/services.dart';

/// 一首本地曲目（字段与原生 MusicEngine.Track.toMap() 对齐）。
class Track {
  final int id;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final String path;

  const Track({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    required this.path,
  });

  factory Track.fromMap(Map<dynamic, dynamic> m) => Track(
        id: (m['id'] as num?)?.toInt() ?? 0,
        title: (m['title'] as String?) ?? '',
        artist: (m['artist'] as String?) ?? '',
        album: (m['album'] as String?) ?? '',
        durationMs: (m['duration'] as num?)?.toInt() ?? 0,
        path: (m['path'] as String?) ?? '',
      );

  String get displayName => title.isNotEmpty ? title : '(未知标题)';
  String get subTitle => [artist, album].where((s) => s.isNotEmpty).join(' · ');

  String get durationText {
    final total = durationMs ~/ 1000;
    final m = total ~/ 60;
    final s = total % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}

/// 播放状态快照。
class PlaybackStatus {
  final int index;
  final bool playing;
  final int positionMs;
  final int durationMs;
  final int loopMode;
  final String title;

  const PlaybackStatus({
    this.index = -1,
    this.playing = false,
    this.positionMs = 0,
    this.durationMs = 0,
    this.loopMode = 0,
    this.title = '',
  });

  factory PlaybackStatus.fromMap(Map<dynamic, dynamic> m) => PlaybackStatus(
        index: (m['index'] as num?)?.toInt() ?? -1,
        playing: (m['playing'] as bool?) ?? false,
        positionMs: (m['position'] as num?)?.toInt() ?? 0,
        durationMs: (m['duration'] as num?)?.toInt() ?? 0,
        loopMode: (m['loopMode'] as num?)?.toInt() ?? 0,
        title: (m['title'] as String?) ?? '',
      );
}

/// 与 Android 原生 MusicEngine 通信的服务（零第三方依赖）。
class MusicService {
  static const _channel = MethodChannel('mc_server_manager/music');
  static const _statusChannel = EventChannel('mc_server_manager/music_status');

  StreamSubscription<dynamic>? _statusSub;

  Future<bool> hasPermission() async {
    try {
      return (await _channel.invokeMethod<bool>('hasPermission')) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestPermission() async {
    try {
      return (await _channel.invokeMethod<bool>('requestPermission')) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 扫描本机音频，返回曲目列表；原生侧在后台线程执行。
  Future<List<Track>> scan() async {
    try {
      final list = await _channel.invokeListMethod<dynamic>('scan') ?? [];
      return list
          .whereType<Map<dynamic, dynamic>>()
          .map(Track.fromMap)
          .toList();
    } catch (_) {
      return const <Track>[];
    }
  }

  Future<bool> playIndex(int index) async =>
      (await _channel.invokeMethod<bool>('playIndex', {'index': index})) ??
      false;

  Future<bool> playPath(String path) async =>
      (await _channel.invokeMethod<bool>('playPath', {'path': path})) ?? false;

  Future<void> pause() => _channel.invokeMethod('pause');
  Future<void> resume() => _channel.invokeMethod('resume');
  Future<bool> toggle() async =>
      (await _channel.invokeMethod<bool>('toggle')) ?? false;
  Future<void> seek(int ms) => _channel.invokeMethod('seek', {'ms': ms});
  Future<void> stop() => _channel.invokeMethod('stop');
  Future<bool> next() async =>
      (await _channel.invokeMethod<bool>('next')) ?? false;
  Future<bool> prev() async =>
      (await _channel.invokeMethod<bool>('prev')) ?? false;
  Future<int> setLoopMode(int mode) async =>
      (await _channel.invokeMethod<int>('setLoopMode', {'mode': mode})) ?? 0;

  Future<PlaybackStatus> status() async {
    try {
      final m = await _channel.invokeMethod<Map<dynamic, dynamic>>('status');
      return m == null ? const PlaybackStatus() : PlaybackStatus.fromMap(m);
    } catch (_) {
      return const PlaybackStatus();
    }
  }

  /// 订阅播放状态（每 300ms 推送一次 + 状态变化时立即推送）。
  void listenStatus(void Function(PlaybackStatus) onData) {
    _statusSub?.cancel();
    _statusSub = _statusChannel.receiveBroadcastStream().listen((event) {
      if (event is Map<dynamic, dynamic>) {
        onData(PlaybackStatus.fromMap(event));
      }
    });
  }

  void dispose() {
    _statusSub?.cancel();
    _statusSub = null;
  }
}
