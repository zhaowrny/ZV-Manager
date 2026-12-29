import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../data/services/secure_storage_service.dart';
import '../../providers/server_provider.dart';

/// 配置备份服务。
///
/// 备份内容：
/// - 服务器配置（RCON/SSH 密码明文写入；**SSH 私钥与口令被排除**，恢复后需重新填写）
/// - SharedPreferences 中的全部偏好设置（主题/语言/玻璃/光晕/监控/镜像等）
/// - AI 模型选择（不备份 API Key，避免密钥泄露）
///
/// 备份文件存放在应用私有目录（Android: `/data/data/<pkg>/files/backups`，
/// iOS: `Documents/backups`），其他应用无法读取。文件本身不加密，
/// 因此导出分享时需用户自行确认。
class BackupService {
  static const _format = 'zvmanager-backup';
  static const _version = 1;
  static const _dirName = 'backups';
  static const _prefix = 'backup_';
  static const _maxFiles = 5;
  static const _lastBackupKey = 'backup_last_auto_at';
  static const _autoEnabledKey = 'backup_auto_enabled';
  static const _aiModelKey = 'ai_deepseek_model';

  static const _secureStorage = FlutterSecureStorage();

  /// 读取当前应用版本，失败时降级为 unknown。
  static Future<String> currentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return '${info.version}+${info.buildNumber}';
    } catch (_) {
      return 'unknown';
    }
  }

  /// 参与备份的 SharedPreferences 键（覆盖全部用户设置）。
  static const _prefKeys = [
    'app_language',
    'theme_mode',
    'theme_color',
    'theme_custom_seed',
    'glass_enabled',
    'glow_enabled',
    'background_type',
    'background_path',
    'background_video_sound',
    'mirror_line',
    'mirror_line_custom',
    'mc_quick_commands_v1',
    'monitor_enabled',
    'monitor_notify_offline',
    'monitor_notify_recovered',
    'monitor_notify_join',
    'monitor_interval_sec',
    'download_concurrency',
    'user_agreed',
  ];

  /// 主题相关键名可能与上面不同，做兼容别名。
  static const _prefKeyAliases = {
    'theme_mode': ['theme_mode', 'dark_mode', 'app_theme_mode'],
    'theme_color': ['theme_color', 'app_theme_color'],
    'theme_custom_seed': ['theme_custom_seed', 'app_theme_custom_seed'],
  };

  static Future<Directory> _backupDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/$_dirName');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// 备份前脱敏服务器配置：移除 SSH 私钥与口令。
  ///
  /// 私钥属于高敏感凭据，且备份文件本身不加密（用户可能导出分享），
  /// 因此与「API Key 绝不入备份」同等对待。`sshAuthMethod` 保留，
  /// 恢复后仍显示为私钥登录模式，用户重新粘贴/导入私钥即可。
  static List<Map<String, dynamic>> sanitizeServersForBackup(
      List<Map<String, dynamic>> servers) {
    return [
      for (final raw in servers)
        (Map<String, dynamic>.from(raw)
          ..remove('sshPrivateKey')
          ..remove('sshPassphrase')),
    ];
  }

  /// 生成一次备份，返回备份文件路径。
  static Future<String> createBackup({
    required List<Map<String, dynamic>> servers,
    String? appVersion,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final prefData = <String, dynamic>{};
    for (final key in _prefKeys) {
      final aliases = _prefKeyAliases[key] ?? [key];
      for (final k in aliases) {
        if (!prefs.containsKey(k)) continue;
        final value = prefs.get(k);
        if (value != null) prefData[k] = value;
        break;
      }
    }

    // AI 模型选择（加密存储中只备份模型 ID，绝不备份 API Key）
    String? aiModel;
    try {
      aiModel = await _secureStorage.read(key: _aiModelKey);
    } catch (_) {}

    final payload = <String, dynamic>{
      'format': _format,
      'version': _version,
      'createdAt': DateTime.now().toIso8601String(),
      'appVersion': appVersion ?? await currentVersion(),
      'servers': sanitizeServersForBackup(servers),
      'prefs': prefData,
      'secure': {'aiModel': aiModel},
    };

    final dir = await _backupDir();
    final now = DateTime.now();
    final stamp = '${now.year.toString().padLeft(4, '0')}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}'
        '${now.second.toString().padLeft(2, '0')}';
    final file = File('${dir.path}/$_prefix$stamp.json');
    await file
        .writeAsString(const JsonEncoder.withIndent('  ').convert(payload));

    await prefs.setString(_lastBackupKey, now.toIso8601String());
    await _pruneOldBackups(dir);
    return file.path;
  }

  /// 列出已有备份（按时间倒序）。
  static Future<List<BackupInfo>> listBackups() async {
    final dir = await _backupDir();
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) =>
            f.path.split(Platform.pathSeparator).last.startsWith(_prefix))
        .toList()
      ..sort((a, b) => b.path.compareTo(a.path));

    final result = <BackupInfo>[];
    for (final f in files) {
      try {
        final data = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        final servers = (data['servers'] as List?)?.length ?? 0;
        final created = DateTime.tryParse(data['createdAt'] ?? '');
        result.add(BackupInfo(
          path: f.path,
          fileName: f.path.split(Platform.pathSeparator).last,
          createdAt: created ?? f.lastModifiedSync(),
          serverCount: servers,
          appVersion: data['appVersion'] as String?,
          sizeBytes: await f.length(),
        ));
      } catch (_) {
        // 损坏的备份文件不列入，避免恢复时崩溃
      }
    }
    return result;
  }

  /// 读取备份内容用于预览/校验。
  static Future<Map<String, dynamic>?> readBackup(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) return null;
      final data =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      if (data['format'] != _format) return null;
      return data;
    } catch (_) {
      return null;
    }
  }

  /// 从备份恢复。返回恢复的服务器数量。
  static Future<int> restoreBackup(String path) async {
    final data = await readBackup(path);
    if (data == null) throw const BackupFormatException('备份文件格式无效或已损坏');

    // 1) 服务器配置：写回加密存储
    final rawServers = data['servers'] as List? ?? [];
    final servers =
        rawServers.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    await SecureStorageService.saveServers(
        servers.map((e) => ServerConfig.fromJson(e)).toList());

    // 2) SharedPreferences
    final prefs = await SharedPreferences.getInstance();
    final prefData = (data['prefs'] as Map?) ?? {};
    for (final entry in prefData.entries) {
      final key = entry.key as String;
      final value = entry.value;
      if (value is bool) {
        await prefs.setBool(key, value);
      } else if (value is int) {
        await prefs.setInt(key, value);
      } else if (value is double) {
        await prefs.setDouble(key, value);
      } else if (value is String) {
        await prefs.setString(key, value);
      } else if (value is List) {
        await prefs.setStringList(key, value.cast<String>());
      }
    }

    // 3) AI 模型（不含 API Key）
    final secure = (data['secure'] as Map?) ?? {};
    final aiModel = secure['aiModel'] as String?;
    if (aiModel != null) {
      await _secureStorage.write(key: _aiModelKey, value: aiModel);
    }

    return servers.length;
  }

  /// 自动备份是否开启。
  static Future<bool> isAutoEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoEnabledKey) ?? true; // 默认开启
  }

  static Future<void> setAutoEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoEnabledKey, enabled);
  }

  /// 判断是否需要自动备份（距上次超过 24 小时）。
  static Future<bool> shouldAutoBackup() async {
    if (!await isAutoEnabled()) return false;
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getString(_lastBackupKey);
    if (last == null) return true;
    final lastTime = DateTime.tryParse(last);
    if (lastTime == null) return true;
    return DateTime.now().difference(lastTime).inHours >= 24;
  }

  static DateTime? _lastChangeBackup;
  static bool _changeBackupScheduled = false;

  /// 服务器配置变更后的自动备份（debounce 2 秒，避免连续编辑生成多份）。
  static Future<void> autoBackupOnChange(
      List<Map<String, dynamic>> servers) async {
    if (!await isAutoEnabled()) return;
    _lastChangeBackup = DateTime.now();
    if (_changeBackupScheduled) return;
    _changeBackupScheduled = true;
    Future.delayed(const Duration(seconds: 2), () async {
      _changeBackupScheduled = false;
      // 冷却期内只保留最后一次变更的备份
      if (_lastChangeBackup == null ||
          DateTime.now().difference(_lastChangeBackup!).inSeconds < 1) {
        return;
      }
      try {
        await createBackup(servers: servers);
      } catch (_) {
        // 自动备份失败静默处理，不打断用户的配置操作
      }
    });
  }

  static Future<void> _pruneOldBackups(Directory dir) async {
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) =>
            f.path.split(Platform.pathSeparator).last.startsWith(_prefix))
        .toList()
      ..sort((a, b) => b.path.compareTo(a.path));
    for (final f in files.skip(_maxFiles)) {
      try {
        await f.delete();
      } catch (_) {}
    }
  }
}

/// 备份条目摘要。
class BackupInfo {
  final String path;
  final String fileName;
  final DateTime createdAt;
  final int serverCount;
  final String? appVersion;
  final int sizeBytes;

  const BackupInfo({
    required this.path,
    required this.fileName,
    required this.createdAt,
    required this.serverCount,
    required this.appVersion,
    required this.sizeBytes,
  });
}

class BackupFormatException implements Exception {
  final String message;
  const BackupFormatException(this.message);
  @override
  String toString() => message;
}
