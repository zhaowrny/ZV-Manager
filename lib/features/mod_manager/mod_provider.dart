import 'dart:convert';
import 'dart:io';
import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../../core/services/jar_metadata.dart';
import '../../core/services/sftp_service.dart';
import '../../core/services/ssh_exec_service.dart';
import '../../providers/server_provider.dart';

enum ModSortMode { name, size, mtime }

/// 模组/插件管理状态：通过 SFTP 列出 mods/plugins 目录的 jar 文件，
/// 本地缓存元数据解析结果。
class ModProvider extends ChangeNotifier {
  ServerConfig? server;
  String currentDir = 'mods'; // mods | plugins
  final Map<String, RemoteJarFile> _files = {};
  bool loading = false;
  String? error;

  /// 当前所选 mods / plugins 目录在服务端不存在（如纯插件服没有 mods）。
  bool directoryMissing = false;
  ModSortMode sortMode = ModSortMode.name;

  void setSortMode(ModSortMode mode) {
    sortMode = mode;
    notifyListeners();
  }

  final SftpService _sftp = SftpService();

  List<RemoteJarFile> get files {
    final list = _files.values.toList();
    list.sort((a, b) => switch (sortMode) {
          ModSortMode.name =>
            a.fileName.toLowerCase().compareTo(b.fileName.toLowerCase()),
          ModSortMode.size => b.size.compareTo(a.size),
          ModSortMode.mtime => b.mtime.compareTo(a.mtime),
        });
    return list;
  }

  /// 标记本次自动切换是否已执行，避免 mods/plugins 都不存在时来回跳转。
  bool _autoSwitched = false;

  Future<void> open(
    ServerConfig s, {
    String dir = 'mods',
    bool allowAutoSwitch = true,
  }) async {
    server = s;
    currentDir = dir;
    _autoSwitched = !allowAutoSwitch;
    await refresh();
  }

  /// 按服务端工作目录定位 mods / plugins（可用配置或自动查找 server.properties）。
  Future<String> get _remoteBase async {
    final root = await SshExecService.resolveServerDir(server!);
    return '$root/$currentDir';
  }

  Future<void> refresh() async {
    final s = server;
    if (s == null || !s.hasSsh) return;
    loading = true;
    error = null;
    directoryMissing = false;
    notifyListeners();
    try {
      await _sftp.connect(s);
      final base = await _remoteBase;
      final items = await _sftp.listDir(base);
      _files.clear();
      for (final item in items) {
        if (item.attr.isDirectory || !item.filename.endsWith('.jar')) continue;
        _files[item.filename] = RemoteJarFile(
          fileName: item.filename,
          remotePath: '$base/${item.filename}',
          size: item.attr.size ?? 0,
          mtime: DateTime.fromMillisecondsSinceEpoch(
              (item.attr.modifyTime ?? 0) * 1000),
        );
      }
      // 后台解析元数据（复用本地缓存）
      final cacheDir = await _cacheDir();
      for (final f in _files.values) {
        final meta = await _metadataFor(f, cacheDir);
        f.meta = meta;
      }
      loading = false;
      notifyListeners();
    } catch (e) {
      loading = false;
      // 目录不存在不是连接故障，单独标记，让页面给出明确提示而不是继续显示上传入口。
      if (e is SftpStatusError && e.code == SftpStatusCode.noSuchFile) {
        directoryMissing = true;
        error = null;
        notifyListeners();
        // 纯插件服没有 mods 目录：自动切到 plugins（只自动切一次）。
        if (currentDir == 'mods' && !_autoSwitched) {
          _autoSwitched = true;
          currentDir = 'plugins';
          await refresh();
        }
        return;
      }
      error = e.toString();
      notifyListeners();
    }
  }

  /// 首次进入时下载 jar 解析元数据并缓存到本地，之后按 (name,size,mtime) 复用。
  Future<JarMetadata> _metadataFor(RemoteJarFile f, Directory cacheDir) async {
    final cacheFile = File('${cacheDir.path}/${f.cacheKey}.meta.json');
    if (await cacheFile.exists()) {
      try {
        return JarMetaCache.fromJsonString(await cacheFile.readAsString());
      } catch (_) {}
    }
    try {
      final tmp = File('${cacheDir.path}/${f.cacheKey}.jar');
      await _sftp.download(f.remotePath, tmp.path);
      final meta = JarMetadata.parse(tmp.path);
      await tmp.delete();
      await cacheFile.writeAsString(meta.toJsonString());
      return meta;
    } catch (_) {
      return JarMetadata.empty;
    }
  }

  Future<Directory> _cacheDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/jar_meta_cache');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// 上传本地 jar。
  Future<void> uploadJar(String localPath) async {
    final name = localPath.split(Platform.pathSeparator).last;
    await _sftp.upload(localPath, '${await _remoteBase}/$name');
    await refresh();
  }

  /// 删除远程 jar。
  Future<void> deleteJar(String fileName) async {
    await _sftp.delete('${await _remoteBase}/$fileName');
    _files.remove(fileName);
    notifyListeners();
  }

  /// 重命名远程 jar。
  Future<void> renameJar(String oldName, String newName) async {
    await _sftp.rename('${await _remoteBase}/$oldName', newName);
    await refresh();
  }

  Future<void> disconnect() => _sftp.disconnect();
}

/// 远程 jar 文件描述。
class RemoteJarFile {
  final String fileName;
  final String remotePath;
  final int size;
  final DateTime mtime;
  JarMetadata meta = JarMetadata.empty;

  RemoteJarFile({
    required this.fileName,
    required this.remotePath,
    required this.size,
    required this.mtime,
  });

  String get cacheKey =>
      '${fileName.hashCode}_${size}_${mtime.millisecondsSinceEpoch ~/ 1000}';
}

extension JarMetaCache on JarMetadata {
  String toJsonString() => jsonEncode({
        'name': name,
        'version': version,
        'authors': authors,
        'description': description,
        'depends': depends,
        'softDepends': softDepends,
        'source': source,
      });

  static JarMetadata fromJsonString(String s) {
    final m = jsonDecode(s) as Map<String, dynamic>;
    return JarMetadata(
      name: m['name'],
      version: m['version'],
      authors: m['authors'],
      description: m['description'],
      depends: List<String>.from(m['depends'] ?? const []),
      softDepends: List<String>.from(m['softDepends'] ?? const []),
      source: m['source'] ?? 'cache',
    );
  }
}
