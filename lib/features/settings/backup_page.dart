import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/services/backup_service.dart';
import '../../core/widgets/z_widgets.dart';
import '../../core/utils/responsive.dart';
import '../../providers/server_provider.dart';
import '../../providers/wallpaper_provider.dart';

/// 数据备份管理页：自动备份开关、立即备份、备份列表与恢复。
class BackupPage extends StatefulWidget {
  const BackupPage({super.key});

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  List<BackupInfo> _backups = [];
  bool _autoEnabled = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final enabled = await BackupService.isAutoEnabled();
    final backups = await BackupService.listBackups();
    if (mounted) {
      setState(() {
        _autoEnabled = enabled;
        _backups = backups;
      });
    }
  }

  Future<void> _doBackup() async {
    setState(() => _busy = true);
    try {
      final servers = context.read<ServerProvider>().servers;
      final path = await BackupService.createBackup(
        servers: servers.map((s) => s.toJson()).toList(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('备份已创建：${path.split(RegExp(r'[\\/]')).last}')),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('备份失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore(BackupInfo info) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => ZDialog(
        title: const Text('恢复备份'),
        content: Text(
          '将用该备份覆盖当前的 ${info.serverCount} 台服务器配置和全部设置。\n'
          '当前配置会丢失（可先做一次备份）。\n'
          '注意：备份不包含 SSH 私钥与口令，使用私钥登录的服务器'
          '恢复后需要重新填写。确定恢复吗？',
        ),
        actions: [
          ZButton.outline(
            height: kZDialogActionHeight,
            minWidth: kZDialogActionMinWidth,
            padding: kZDialogActionPadding,
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          ZButton(
            height: kZDialogActionHeight,
            minWidth: kZDialogActionMinWidth,
            padding: kZDialogActionPadding,
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('恢复'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final count = await BackupService.restoreBackup(info.path);
      // 重新加载服务器列表让 UI 立即刷新
      if (mounted) await context.read<ServerProvider>().loadServers();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已恢复 $count 台服务器配置，请重启应用使全部设置生效')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('恢复失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _fmt(DateTime dt) {
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final hasWallpaper = context.watch<WallpaperProvider>().hasWallpaper;
    final st = ZStyle.of(context, hasWallpaper: hasWallpaper);
    return Scaffold(
      backgroundColor: hasWallpaper ? Colors.transparent : null,
      appBar: ZAppBar(
          title: const Text('数据备份'), backgroundColor: Colors.transparent),
      body: Responsive.centerContent(ListView(
        // 面板内含玻璃：关闭列表项默认 RepaintBoundary
        addRepaintBoundaries: false,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          ZPanel(style: st, children: [
            ZRow(
              title: '自动备份',
              subtitle: '每天首次使用时自动备份配置到本地；服务器变更后也会自动保存',
              style: st,
              trailing: ZSwitch(
                value: _autoEnabled,
                size: 40,
                borderColor: st.subColor,
                onChanged: (v) async {
                  await BackupService.setAutoEnabled(v);
                  if (mounted) setState(() => _autoEnabled = v);
                },
              ),
            ),
            ZDivider(style: st),
            ZRow(
              title: '立即备份',
              subtitle: '把当前服务器配置与所有设置保存为一份备份',
              style: st,
              value: _busy ? '处理中…' : null,
              onTap: _busy ? null : _doBackup,
            ),
          ]),
          const SizedBox(height: 14),
          ZPanel(style: st, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Text(
                '备份记录（保留最近 5 份）',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (_backups.isEmpty)
              const Padding(
                padding: EdgeInsets.all(28),
                child: Center(child: Text('暂无备份，点上方「立即备份」创建')),
              )
            else
              ..._backups.map((b) => Column(children: [
                    ListTile(
                      leading: const Icon(Icons.backup, color: Colors.green),
                      title: Text(_fmt(b.createdAt)),
                      subtitle: Text(
                        '${b.serverCount} 台服务器 · ${b.appVersion ?? "未知版本"} · '
                        '${(b.sizeBytes / 1024).toStringAsFixed(1)} KB',
                      ),
                      trailing: ZButton.outline(
                        onPressed: _busy ? null : () => _restore(b),
                        height: 34,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: const Text('恢复'),
                      ),
                    ),
                    ZDivider(style: st),
                  ])),
          ]),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              '说明：备份文件含服务器密码，保存在应用私有目录，其他应用无法读取。'
              '恢复服务器配置后建议重启应用，使主题、语言等全部设置生效。'
              'AI API Key 不会被备份，避免密钥泄露。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.outline,
                  ),
            ),
          ),
        ],
      )),
    );
  }
}
