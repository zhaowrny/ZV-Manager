import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';

import '../../providers/server_provider.dart';
import '../utils/local_network_permission.dart';
import 'ssh_auth.dart';

/// `df -Pk` 解析出的磁盘使用情况。
class DiskUsage {
  final String filesystem;
  final int totalKb;
  final int usedKb;
  final int availableKb;
  final int percent;
  final String mount;

  /// 被统计的目录（通常是服务端工作目录）。
  final String serverDir;

  const DiskUsage({
    required this.filesystem,
    required this.totalKb,
    required this.usedKb,
    required this.availableKb,
    required this.percent,
    required this.mount,
    this.serverDir = '',
  });

  /// 解析 POSIX `df -Pk` 输出（每个挂载点一行，字段固定 6 列）。
  /// 无法识别时返回 null，不抛异常。
  static DiskUsage? parseDf(String output, {String serverDir = ''}) {
    final lines = output
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    for (var i = 0; i < lines.length; i++) {
      final parts = lines[i].split(RegExp(r'\s+'));
      if (parts.length < 6) continue;
      final total = int.tryParse(parts[1]);
      final used = int.tryParse(parts[2]);
      final avail = int.tryParse(parts[3]);
      final cap = parts[4];
      if (total == null || used == null || avail == null) continue;
      if (!cap.endsWith('%')) continue;
      final pct = int.tryParse(cap.substring(0, cap.length - 1));
      if (pct == null) continue;
      return DiskUsage(
        filesystem: parts[0],
        totalKb: total,
        usedKb: used,
        availableKb: avail,
        percent: pct,
        mount: parts[5],
        serverDir: serverDir,
      );
    }
    return null;
  }

  String get usedText => _formatKb(usedKb);
  String get totalText => _formatKb(totalKb);
  String get availableText => _formatKb(availableKb);

  static String _formatKb(int kb) {
    if (kb <= 0) return '0 B';
    final bytes = kb * 1024;
    const units = ['B', 'KB', 'MB', 'GB', 'TB', 'PB'];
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

/// 一次性 SSH 命令执行服务（不建立交互 Shell，不影响终端会话）。
///
/// 复用 [sshIdentitiesFor] 的私钥解析和本地网络权限检查，
/// 供仪表盘等只需要“跑一条命令拿结果”的场景使用。
class SshExecService {
  SshExecService._();

  static Future<SSHRunResult> run(
    ServerConfig server,
    String command, {
    Duration timeout = const Duration(seconds: 12),
  }) async {
    if (server.isDemo) throw Exception('演示服务器不支持执行 SSH 命令');
    await LocalNetworkPermission.ensureForHost(server.host);
    final identities = sshIdentitiesFor(server);
    final socket = await SSHSocket.connect(
      server.host,
      server.sshPort,
      timeout: timeout,
    );
    SSHClient? client;
    try {
      client = SSHClient(
        socket,
        username: server.sshUser,
        identities: identities.isEmpty ? null : identities,
        onPasswordRequest: () => server.sshPassword,
        keepAliveInterval: const Duration(seconds: 10),
      );
      return await client.runWithResult(command).timeout(timeout);
    } finally {
      client?.close();
      socket.destroy();
    }
  }

  static final Map<String, String> _dirCache = {};

  /// 定位 Minecraft 服务端工作目录（mods / plugins / logs 所在目录）。
  ///
  /// 优先使用用户在服务器表单里手动填写的 `sshServerDir`；留空时通过 SSH
  /// 查找 `server.properties` 自动定位（搜索家目录与 /opt、/srv、/var/games、
  /// /var/lib，最多 4 层）。结果按服务器缓存，避免每次刷新都跑一遍 find。
  /// 找不到时回退到 SSH 登录家目录。
  static Future<String> resolveServerDir(ServerConfig server) async {
    final configured = server.sshServerDir.trim();
    if (configured.isNotEmpty) {
      return configured.replaceAll(RegExp(r'/+$'), '');
    }
    final cacheKey =
        '${server.id}|${server.host}|${server.sshPort}|${server.sshUser}';
    final cached = _dirCache[cacheKey];
    if (cached != null) return cached;

    final home = server.sshUser == 'root' ? '/root' : '/home/${server.sshUser}';
    var resolved = home;
    try {
      final cmd = 'p=\$(find "$home" /opt /srv /var/games /var/lib '
          '-maxdepth 4 -name server.properties -print -quit 2>/dev/null); '
          '[ -n "\$p" ] && dirname "\$p"';
      final result = await run(server, cmd);
      if (result.exitCode == 0) {
        final out = utf8.decode(result.stdout, allowMalformed: true).trim();
        if (out.startsWith('/')) resolved = out;
      }
    } catch (_) {
      // 探测失败时回退家目录，不阻断模组/日志/磁盘功能
    }
    _dirCache[cacheKey] = resolved;
    return resolved;
  }

  /// 清除某台服务器的自动定位缓存（编辑/删除服务器时调用）。
  static void clearServerDirCache([String? serverId]) {
    if (serverId == null) {
      _dirCache.clear();
    } else {
      _dirCache.removeWhere((k, _) => k.startsWith('$serverId|'));
    }
  }

  /// 获取服务端工作目录所在分区的磁盘使用率。
  static Future<DiskUsage?> diskUsage(ServerConfig server) async {
    final dir = await resolveServerDir(server);
    final result = await run(server, "df -Pk '$dir' 2>/dev/null || df -Pk .");
    if (result.exitCode != 0) {
      final err = utf8.decode(result.stderr, allowMalformed: true).trim();
      throw Exception(err.isNotEmpty ? err : '获取磁盘信息失败');
    }
    return DiskUsage.parseDf(
      utf8.decode(result.stdout, allowMalformed: true),
      serverDir: dir,
    );
  }
}
