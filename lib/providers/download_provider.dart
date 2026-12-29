import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import '../core/services/download_manager.dart';
import '../core/services/sftp_service.dart';
import '../core/services/ssh_exec_service.dart';
import '../core/services/live_activity_service.dart';
import '../core/services/modrinth_api.dart';
import '../core/services/mirror_service.dart';
import 'server_provider.dart';

/// 下载中心状态：镜像源选择 + Modrinth 搜索 + 下载队列暴露。
class DownloadProvider extends ChangeNotifier {
  final MirrorService mirror = MirrorService();
  late final ModrinthApi api = ModrinthApi(mirror);
  late final DownloadManager manager = DownloadManager(
    maxConcurrent: 3,
    onTaskCompleteUpload: _autoUpload,
  );

  ServerConfig? uploadTarget; // 下载完成后自动上传到的服务器

  DownloadProvider() {
    manager.addListener(_syncLiveActivity);
  }

  /// 下载队列变化时，把进行中/排队中的任务汇总给实时活动通知。
  void _syncLiveActivity() {
    final active = <LiveDownloadTask>[];
    for (final t in manager.tasks) {
      if (t.status == DownloadStatus.running ||
          t.status == DownloadStatus.queued) {
        active.add(LiveDownloadTask(
          name: t.fileName,
          receivedBytes: t.receivedBytes,
          totalBytes: t.totalBytes,
          speedBps: t.status == DownloadStatus.running ? t.speed : 0,
        ));
      }
    }
    LiveActivityService.instance.updateManagerDownloads(active);
  }

  Future<void> init() async {
    await mirror.load();
    // 读取持久化的并发数
    final prefs = await SharedPreferences.getInstance();
    final c = prefs.getInt('download_concurrency');
    if (c != null) manager.setConcurrency(c);
  }

  /// 设置并发数并持久化。
  Future<void> setConcurrency(int n) async {
    manager.setConcurrency(n);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('download_concurrency', n);
  }

  int get concurrency => manager.maxConcurrent;

  /// 搜索 Modrinth。
  Future<List<ModrinthSearchResult>> search(String query,
      {String? mcVersion,
      String? loader,
      String projectType = 'mod',
      int limit = 20}) {
    return api.search(
      query: query,
      mcVersion: mcVersion,
      loader: loader,
      projectType: projectType,
      limit: limit,
    );
  }

  /// 获取某项目的版本列表。
  Future<List<ModrinthVersion>> versions(String projectId) =>
      api.versions(projectId);

  /// 入队下载：保存到应用下载目录；若配置了 uploadTarget 且其有 SSH，
  /// 完成后自动上传到 mods/plugins 目录。
  Future<DownloadTask> download({
    required String url,
    required String fileName,
    required String projectType, // mod | plugin
  }) async {
    final base = await getApplicationDocumentsDirectory();
    final saveDir = '${base.path}/downloads';
    await Directory(saveDir).create(recursive: true);
    String? remoteDir;
    final target = uploadTarget;
    if (target != null && target.hasSsh) {
      final root = await SshExecService.resolveServerDir(target);
      remoteDir = '$root/${projectType == 'plugin' ? 'plugins' : 'mods'}';
    }
    return manager.enqueue(
      url: mirror.rewrite(url),
      fileName: fileName,
      saveDir: saveDir,
      sftpRemoteDir: remoteDir,
      projectType: projectType,
    );
  }

  /// 把系统分享面板调起来，让用户把私有目录里的文件导出到「文件」等位置。
  Future<void> shareFile(String path) async {
    try {
      await const MethodChannel('mc_server_manager/update')
          .invokeMethod('shareFile', {'path': path});
    } catch (_) {}
  }

  /// 手动把某个已下载的文件上传到指定服务器的 mods / plugins 目录。
  Future<void> uploadNow(DownloadTask task, ServerConfig server) async {
    final root = await SshExecService.resolveServerDir(server);
    final dir = '$root/${task.projectType == 'plugin' ? 'plugins' : 'mods'}';
    final sftp = SftpService();
    try {
      await sftp.connect(server);
      await sftp.upload(task.savePath, '$dir/${task.fileName}');
    } finally {
      await sftp.disconnect();
    }
  }

  Future<void> _autoUpload(DownloadTask task) async {
    final target = uploadTarget;
    if (target == null || !target.hasSsh || task.sftpRemoteDir == null) return;
    try {
      await uploadViaSftp(
        task,
        ServerLike(
          host: target.host,
          sshPort: target.sshPort,
          sshUser: target.sshUser,
          sshPassword: target.sshPassword,
          sshAuthMethod: target.sshAuthMethod,
          sshPrivateKey: target.sshPrivateKey,
          sshPassphrase: target.sshPassphrase,
        ),
      );
    } catch (_) {
      // 上传失败不影响下载状态，用户可在下载记录里手动重试
    }
  }

  @override
  void dispose() {
    manager.removeListener(_syncLiveActivity);
    LiveActivityService.instance.updateManagerDownloads(const []);
    manager.dispose();
    mirror.dispose();
    super.dispose();
  }
}
