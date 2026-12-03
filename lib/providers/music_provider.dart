import 'package:flutter/foundation.dart';

import '../core/services/music_service.dart';

/// 本地音乐状态：曲目列表、搜索、播放状态与循环模式。
class MusicProvider extends ChangeNotifier {
  final MusicService _service;

  MusicProvider({MusicService? service}) : _service = service ?? MusicService();

  List<Track> _all = const [];
  String _query = '';
  PlaybackStatus _status = const PlaybackStatus();
  bool _loading = false;
  bool _scanned = false;
  bool _hasPermission = false;

  List<Track> get tracks {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _all;
    return _all
        .where((t) =>
            t.title.toLowerCase().contains(q) ||
            t.artist.toLowerCase().contains(q) ||
            t.album.toLowerCase().contains(q))
        .toList();
  }

  List<Track> get allTracks => _all;
  String get query => _query;
  PlaybackStatus get status => _status;
  bool get loading => _loading;
  bool get scanned => _scanned;
  bool get hasPermission => _hasPermission;

  MusicService get service => _service;

  /// 初始化：订阅状态 → 查权限 → 有权限则自动扫描。
  Future<void> init() async {
    _service.listenStatus(_onStatus);
    _hasPermission = await _service.hasPermission();
    notifyListeners();
    if (_hasPermission) {
      await scan();
    }
  }

  void _onStatus(PlaybackStatus s) {
    _status = s;
    notifyListeners();
  }

  Future<void> scan() async {
    _loading = true;
    notifyListeners();
    final list = await _service.scan();
    _all = list;
    _scanned = true;
    _loading = false;
    notifyListeners();
  }

  Future<bool> requestPermission() async {
    final granted = await _service.requestPermission();
    _hasPermission = granted;
    notifyListeners();
    if (granted) await scan();
    return granted;
  }

  void setQuery(String q) {
    if (_query == q) return;
    _query = q;
    notifyListeners();
  }

  /// 当前是否正在播放某首（用于列表高亮）。
  bool isCurrent(int index) => _status.index == index;

  Future<void> playIndex(int index) => _service.playIndex(index);
  Future<void> pause() => _service.pause();
  Future<void> resume() => _service.resume();
  Future<void> toggle() => _service.toggle();
  Future<void> seek(int ms) => _service.seek(ms);
  Future<void> stop() => _service.stop();
  Future<void> next() => _service.next();
  Future<void> prev() => _service.prev();

  Future<void> setLoopMode(int mode) async {
    await _service.setLoopMode(mode);
    _status = PlaybackStatus(
      index: _status.index,
      playing: _status.playing,
      positionMs: _status.positionMs,
      durationMs: _status.durationMs,
      loopMode: mode,
      title: _status.title,
    );
    notifyListeners();
  }

  /// 由搜索结果里的局部下标映射到真实列表下标再播放。
  Future<void> playVisible(int visibleIndex) async {
    final list = tracks;
    if (visibleIndex < 0 || visibleIndex >= list.length) return;
    final track = list[visibleIndex];
    final realIndex = _all.indexWhere((t) => t.path == track.path);
    if (realIndex >= 0) await playIndex(realIndex);
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }
}
