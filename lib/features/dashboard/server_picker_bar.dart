import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../providers/server_provider.dart';

/// 跨页签共享的「当前选中服务器」。
/// Dashboard / 模组 / 终端 / 下载上传目标等页签共用此状态。
///
/// 选中 id 持久化在 SharedPreferences：冷启动后自动恢复上次选中的服务器；
/// 若该服务器已被删除或列表为空，则回退到第一台服务器（或 null）。
class SelectedServerHolder extends ChangeNotifier {
  static const _prefKey = 'selected_server_id';

  ServerConfig? _server;
  bool _loaded = false;

  ServerConfig? get server => _server;

  /// 冷启动恢复：读取上次选中的 id，匹配当前服务器列表。
  Future<void> load(ServerProvider provider) async {
    final servers = provider.servers;
    String? savedId;
    try {
      final prefs = await SharedPreferences.getInstance();
      savedId = prefs.getString(_prefKey);
    } catch (_) {}
    ServerConfig? restored;
    if (savedId != null && savedId.isNotEmpty) {
      for (final s in servers) {
        if (s.id == savedId) {
          restored = s;
          break;
        }
      }
    }
    restored ??= servers.isNotEmpty ? servers.first : null;
    _server = restored;
    _loaded = true;
    notifyListeners();
  }

  /// 服务器列表发生变化时同步选中项：列表非空但当前未选中（或选中项已被删除），
  /// 自动选中第一台，避免控制台/玩家/模组页停留在「请先选择」。
  void syncWith(ServerProvider provider) {
    final servers = provider.servers;
    if (servers.isEmpty) return;
    if (_server == null || !servers.any((s) => s.id == _server!.id)) {
      select(servers.first);
    }
  }

  void select(ServerConfig? s) {
    _server = s;
    notifyListeners();
    if (!_loaded) return;
    unawaited(_persist(s?.id));
  }

  Future<void> _persist(String? id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (id == null || id.isEmpty) {
        await prefs.remove(_prefKey);
      } else {
        await prefs.setString(_prefKey, id);
      }
    } catch (_) {}
  }
}
