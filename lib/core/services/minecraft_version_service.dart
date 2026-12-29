import 'package:dio/dio.dart';

/// 从 Mojang 官方版本清单获取 Minecraft 版本列表（无需密钥）。
///
/// 清单接口：https://piston-meta.mojang.com/mc/game/version_manifest_v2.json
/// 只保留正式版（type=release，按清单顺序新→旧），快照/远古版本可通过
/// 下载页的「手动输入…」使用。结果在内存中缓存 6 小时，避免每次进页面都请求。
class MinecraftVersionService {
  MinecraftVersionService._();

  static const String _userAgent =
      'ZVManager/2.7 (gitee.com/driftinblock/zvmanager)';

  static const List<String> _manifestUrls = [
    'https://piston-meta.mojang.com/mc/game/version_manifest_v2.json',
    'https://launchermeta.mojang.com/mc/game/version_manifest_v2.json',
  ];

  static const Duration _cacheTtl = Duration(hours: 6);

  static final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 20),
    headers: {'User-Agent': _userAgent},
  ));

  static List<String>? _cache;
  static DateTime? _cachedAt;

  /// 获取正式版版本列表（新→旧）。失败时抛出异常，由调用方回退到内置列表。
  static Future<List<String>> fetchVersions({bool forceRefresh = false}) async {
    final cached = _cache;
    final cachedAt = _cachedAt;
    if (!forceRefresh &&
        cached != null &&
        cachedAt != null &&
        DateTime.now().difference(cachedAt) < _cacheTtl) {
      return cached;
    }

    Object? lastError;
    for (final url in _manifestUrls) {
      try {
        final resp = await _dio.get(url);
        final data = resp.data;
        if (data is! Map) {
          lastError = '响应格式异常';
          continue;
        }
        final raw = data['versions'];
        if (raw is! List) {
          lastError = '缺少 versions 字段';
          continue;
        }
        final releases = <String>[];
        for (final item in raw) {
          if (item is! Map) continue;
          final type = item['type'];
          final id = item['id'];
          if (type == 'release' && id is String && id.isNotEmpty) {
            releases.add(id);
          }
        }
        if (releases.isEmpty) {
          lastError = '版本列表为空';
          continue;
        }
        _cache = List.unmodifiable(releases);
        _cachedAt = DateTime.now();
        return _cache!;
      } catch (e) {
        lastError = e;
      }
    }
    throw Exception('获取 MC 版本列表失败：$lastError');
  }
}
