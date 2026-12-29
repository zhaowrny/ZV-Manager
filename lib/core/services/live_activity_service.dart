import 'dart:async';

import 'package:flutter/foundation.dart';

import '../l10n/strings.dart';
import 'notification_service.dart';

/// 单个正在运行的下载任务摘要（供实时活动展示）。
class LiveDownloadTask {
  final String name;
  final int receivedBytes;
  final int totalBytes;
  final double speedBps;

  const LiveDownloadTask({
    required this.name,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.speedBps = 0,
  });
}

class _DownloadsState {
  final String title;
  final String body;
  final int progress;
  final bool indeterminate;
  final String shortCriticalText;

  const _DownloadsState({
    required this.title,
    required this.body,
    required this.progress,
    required this.indeterminate,
    required this.shortCriticalText,
  });

  String get key => '$title|$body|$progress|$indeterminate|$shortCriticalText';
}

/// Android 16+ Live Updates（ColorOS 状态栏胶囊 / 流体云）统一调度。
///
/// 只负责下载任务实时活动：聚合 Modrinth 下载、依赖补齐、APK 更新下载的进度，
/// 显示文件名/百分比/速度，全部结束或取消后收起。
///
/// 音乐播放已迁移到原生 MediaSession（控制中心媒体卡片 + 媒体播放前台服务），
/// 不再由这里发通知，避免出现两条音乐通知。
/// 任何系统/权限失败都静默降级。
class LiveActivityService {
  LiveActivityService._();

  static final LiveActivityService instance = LiveActivityService._();

  List<LiveDownloadTask> _managerTasks = const [];
  LiveDownloadTask? _updateTask;
  _DownloadsState? _downloadsDesired;
  String? _downloadsIdentity;
  DateTime _lastDownloadsAt = DateTime.fromMillisecondsSinceEpoch(0);
  String? _downloadsShownKey;
  bool _downloadsShown = false;
  bool _fgStarted = false;

  Future<bool>? _permissionFuture;
  bool _permissionRequested = false;

  bool _syncing = false;
  bool _syncAgain = false;

  /// 读取当前系统是否允许发布被提升的实时活动（用于诊断与回退判断）。
  Future<bool> canPostPromotedNotifications() =>
      NotificationService.instance.canPostPromotedNotifications();

  Future<bool> _ensurePermission() {
    final pending = _permissionFuture;
    if (pending != null) return pending;
    final shouldRequest = !_permissionRequested;
    _permissionRequested = true;
    final future =
        NotificationService.instance.ensurePermission(request: shouldRequest);
    _permissionFuture = future;
    future.whenComplete(() {
      if (identical(_permissionFuture, future)) _permissionFuture = null;
    });
    return future;
  }

  // -------------------- 下载实时活动 --------------------

  /// 更新下载中心（DownloadManager）当前活跃任务列表。
  void updateManagerDownloads(List<LiveDownloadTask> tasks) {
    _managerTasks = List.unmodifiable(tasks);
    _rebuildDownloads();
  }

  /// 更新 / 清除 APK 更新下载任务。
  void updateAppUpdateDownload(LiveDownloadTask? task) {
    _updateTask = task;
    _rebuildDownloads();
  }

  void clearAppUpdateDownload() => updateAppUpdateDownload(null);

  void _rebuildDownloads() {
    final all = <LiveDownloadTask>[
      ..._managerTasks,
      if (_updateTask != null) _updateTask!,
    ];
    if (all.isEmpty) {
      if (_downloadsDesired != null || _downloadsShown || _fgStarted) {
        _downloadsDesired = null;
        _downloadsIdentity = null;
        _kick();
      }
      return;
    }

    var received = 0;
    var total = 0;
    var anyUnknown = false;
    var speed = 0.0;
    for (final t in all) {
      received += t.receivedBytes < 0 ? 0 : t.receivedBytes;
      if (t.totalBytes > 0) {
        total += t.totalBytes;
      } else {
        anyUnknown = true;
      }
      speed += t.speedBps;
    }
    final indeterminate = anyUnknown || total <= 0;
    final fraction = indeterminate ? 0.0 : (received / total).clamp(0.0, 1.0);
    final percent = (fraction * 100).round();
    final progress = (fraction * 1000).round();

    final now = DateTime.now();
    final identity = '${all.length}|${all.map((t) => t.name).join(',')}|'
        '$indeterminate';
    if (identity == _downloadsIdentity &&
        now.difference(_lastDownloadsAt) < const Duration(milliseconds: 500)) {
      return;
    }

    final String title;
    final String body;
    final speedText = speed > 0 ? ' · ${_formatBytes(speed.round())}/s' : '';
    if (all.length == 1) {
      final t = all.first;
      title = S.f('正在下载 {0}', [t.name]);
      body = indeterminate
          ? '${S.t('正在下载…')}$speedText'
          : '$percent% · ${_formatBytes(received)} / ${_formatBytes(total)}$speedText';
    } else {
      title = S.f('正在下载 {0} 个文件', [all.length]);
      final progressPart = indeterminate ? '' : '$percent% · ';
      final totalPart = total > 0 ? ' / ${_formatBytes(total)}' : '';
      body = '$progressPart${_formatBytes(received)}$totalPart$speedText';
    }

    final state = _DownloadsState(
      title: title,
      body: body,
      progress: indeterminate ? 0 : progress,
      indeterminate: indeterminate,
      shortCriticalText: indeterminate ? S.t('下载中') : '$percent%',
    );
    _lastDownloadsAt = now;
    _downloadsIdentity = identity;
    if (_downloadsDesired?.key == state.key) return;
    _downloadsDesired = state;
    _kick();
  }

  // -------------------- 状态同步 --------------------

  void _kick() {
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    unawaited(_sync());
  }

  Future<void> _sync() async {
    _syncing = true;
    try {
      do {
        _syncAgain = false;
        await _syncPass();
      } while (_syncAgain);
    } catch (e) {
      debugPrint('实时活动同步失败: $e');
    } finally {
      _syncing = false;
    }
  }

  Future<void> _syncPass() async {
    final ns = NotificationService.instance;
    final downloads = _downloadsDesired;

    if (downloads == null) {
      if (_downloadsShown) {
        await ns.cancelLive(NotificationService.liveDownloadsNotificationId);
        _downloadsShown = false;
        _downloadsShownKey = null;
      }
      if (_fgStarted) {
        await ns.stopForegroundService();
        _fgStarted = false;
      }
      return;
    }

    if (!await _ensurePermission()) return;

    if (!_fgStarted) {
      final ok = await ns.startLiveDownloadsForeground(
        title: downloads.title,
        body: downloads.body,
        progress: downloads.progress,
        indeterminate: downloads.indeterminate,
        shortCriticalText: downloads.shortCriticalText,
      );
      if (ok) {
        _fgStarted = true;
        _downloadsShown = true;
        _downloadsShownKey = downloads.key;
        return;
      }
    }

    if (_downloadsShownKey != downloads.key) {
      final ok = await ns.showLiveDownloads(
        title: downloads.title,
        body: downloads.body,
        progress: downloads.progress,
        indeterminate: downloads.indeterminate,
        shortCriticalText: downloads.shortCriticalText,
      );
      if (ok) {
        _downloadsShown = true;
        _downloadsShownKey = downloads.key;
      }
    }
  }

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    final digits = unit == 0 || value >= 100 ? 0 : 1;
    return '${value.toStringAsFixed(digits)} ${units[unit]}';
  }
}
