import 'dart:async';
import 'dart:io' show InternetAddress;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android 16+ 本地网络访问权限（ACCESS_LOCAL_NETWORK）。
///
/// targetSdk 36 起系统启用 Local Network Protection：访问局域网地址
///（192.168.x.x / 10.x.x.x 等）需要运行时授权，否则 TCP/UDP 连接会被系统拦截。
/// 这里在建立局域网连接前请求一次，并缓存结果；公网地址不触发请求，
/// 非 Android 平台或旧版本直接放行。
class LocalNetworkPermission {
  static const _channel = MethodChannel('mc_server_manager/network');

  static Future<bool>? _pending;
  static bool _checked = false;
  static bool _granted = true;

  /// 判断主机地址是否属于局域网/本机，只有这类地址才会触发权限申请。
  static bool isLocalHost(String host) {
    final h = host.trim().toLowerCase();
    if (h.isEmpty) return false;
    if (h == 'localhost' || h == '::1' || h.endsWith('.local')) return true;
    final ip = InternetAddress.tryParse(h);
    if (ip != null) {
      final raw = ip.rawAddress;
      if (raw.length == 4) {
        final a = raw[0];
        final b = raw[1];
        if (a == 127) return true; // 本机回环
        if (a == 10) return true; // 10.0.0.0/8
        if (a == 192 && b == 168) return true; // 192.168.0.0/16
        if (a == 172 && b >= 16 && b <= 31) return true; // 172.16.0.0/12
        if (a == 169 && b == 254) return true; // 链路本地
        return false;
      }
      if (raw.length == 16) {
        // IPv6 链路本地 fe80::/10 与唯一本地地址 fc00::/7
        return (raw[0] == 0xfe && (raw[1] & 0xc0) == 0x80) ||
            (raw[0] & 0xfe) == 0xfc;
      }
    }
    // 单段主机名（如 nas、server）通常由局域网 DNS 解析
    return !h.contains('.') && !h.contains(':');
  }

  /// 确保在连接 [host] 前已获得本地网络权限；公网地址直接返回 true。
  static Future<bool> ensureForHost(String host) {
    if (!isLocalHost(host)) return Future.value(true);
    return ensure();
  }

  static Future<bool> ensure() {
    if (kIsWeb) return Future.value(true);
    if (_checked && _granted) return Future.value(true);
    final pending = _pending;
    if (pending != null) return pending;
    final future = _request();
    _pending = future;
    future.whenComplete(() {
      if (identical(_pending, future)) _pending = null;
    });
    return future;
  }

  static Future<bool> _request() async {
    try {
      final ok = await _channel.invokeMethod<bool>(
        'ensureLocalNetworkPermission',
      );
      _granted = ok ?? true;
      _checked = true;
      return _granted;
    } on MissingPluginException {
      // 桌面 / 测试环境 / 旧 Android 没有该原生实现，直接放行
      _granted = true;
      _checked = true;
      return true;
    } catch (e) {
      debugPrint('本地网络权限检查失败: $e');
      _granted = false;
      _checked = true;
      return false;
    }
  }

  @visibleForTesting
  static void resetForTest() {
    _pending = null;
    _checked = false;
    _granted = true;
  }
}
