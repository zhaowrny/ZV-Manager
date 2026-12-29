import 'package:file_picker/file_picker.dart';
import '../../providers/wallpaper_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../dashboard/server_picker_bar.dart';
import 'mod_provider.dart';
import 'mod_detail_page.dart';
import 'dependency_tree_page.dart';
import '../../core/l10n/strings.dart';
import '../../core/widgets/empty_state_page.dart';
import '../../core/widgets/z_widgets.dart';

/// 模组/插件管理页：列出服务器 mods / plugins 目录中的 jar 文件，
/// 支持上传 / 删除 / 重命名 / 查看详情（M1）。
class ModListPage extends StatefulWidget {
  const ModListPage({super.key});

  @override
  State<ModListPage> createState() => _ModListPageState();
}

class _ModListPageState extends State<ModListPage>
    with AutomaticKeepAliveClientMixin {
  ModProvider? _provider;

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final server = context.read<SelectedServerHolder>().server;
    if (server != null &&
        (_provider == null || _provider!.server?.id != server.id)) {
      _disposeProvider();
      final p = ModProvider();
      _provider = p;
      p.open(server);
    }
  }

  @override
  void dispose() {
    _disposeProvider();
    super.dispose();
  }

  void _disposeProvider() {
    _provider?.disconnect();
    _provider?.dispose();
    _provider = null;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final server = context.watch<SelectedServerHolder>().server;
    if (server == null) {
      return EmptyStatePage(
        title: '模组管理',
        icon: Icons.extension_outlined,
        message: '请先在「服务器」页选择一台服务器',
      );
    }
    if (!server.hasSsh) {
      return EmptyStatePage(
        title: '模组管理',
        icon: Icons.extension_outlined,
        message: '「${server.name}」未开启 SSH，请在服务器设置中开启后使用模组管理',
      );
    }
    final hasWallpaper = context.watch<WallpaperProvider>().hasWallpaper;
    final p = _provider;
    if (p == null) return const SizedBox.shrink();
    return ChangeNotifierProvider<ModProvider>.value(
      value: p,
      child: Consumer<ModProvider>(builder: (context, mod, _) {
        final st = ZStyle.of(context, hasWallpaper: hasWallpaper);
        return Scaffold(
          backgroundColor: hasWallpaper ? Colors.transparent : null,
          appBar: ZAppBar(
            title: T('模组管理'),
            backgroundColor: hasWallpaper ? Colors.transparent : null,
            actions: [
              ZIconButton(
                icon: const Icon(Icons.refresh),
                onPressed: mod.loading ? null : mod.refresh,
                tooltip: S.t('刷新'),
              ),
              ZIconButton(
                icon: const Icon(Icons.account_tree_outlined),
                tooltip: S.t('依赖仓库'),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => DependencyTreePage(server: server),
                  ),
                ),
              ),
            ],
          ),
          body: Column(
            children: [
              // ---------- 目录切换 + 排序 ----------
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                child: Row(
                  children: [
                    // Row 给非 flex 子级的是无界宽度，而 GlassSegmentedControl 内部
                    // 用 Expanded 等分，必须给一个明确宽度，否则会布局异常而不可见。
                    SizedBox(
                      width: 196,
                      child: _DirSwitch(
                        value: mod.currentDir,
                        onChanged: (v) =>
                            mod.open(server, dir: v, allowAutoSwitch: false),
                      ),
                    ),
                    const Spacer(),
                    if (mod.files.isNotEmpty)
                      Text(
                        S.f('{0} 个文件', [mod.files.length]),
                        style: TextStyle(fontSize: 12, color: st.subColor),
                      ),
                    ZMenuButton(
                      trigger: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Icon(Icons.sort_rounded,
                            size: 20, color: st.subColor),
                      ),
                      tooltip: S.t('排序'),
                      menuWidth: 190,
                      items: [
                        ZMenuItem(
                          title: S.t('按名称'),
                          icon: const Icon(Icons.sort_by_alpha),
                          selected: mod.sortMode == ModSortMode.name,
                          onTap: () => mod.setSortMode(ModSortMode.name),
                        ),
                        ZMenuItem(
                          title: S.t('按大小'),
                          icon: const Icon(Icons.data_usage_rounded),
                          selected: mod.sortMode == ModSortMode.size,
                          onTap: () => mod.setSortMode(ModSortMode.size),
                        ),
                        ZMenuItem(
                          title: S.t('按修改时间'),
                          icon: const Icon(Icons.schedule_rounded),
                          selected: mod.sortMode == ModSortMode.mtime,
                          onTap: () => mod.setSortMode(ModSortMode.mtime),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (mod.loading) const LinearProgressIndicator(minHeight: 2),
              if (mod.error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline,
                          size: 16, color: st.scheme.error),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          S.f('加载失败：{0}', [mod.error.toString()]),
                          style:
                              TextStyle(fontSize: 12.5, color: st.scheme.error),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: mod.files.isEmpty && !mod.loading
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 32),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                mod.directoryMissing
                                    ? Icons.folder_off_outlined
                                    : Icons.extension_off_outlined,
                                size: 40,
                                color: st.subColor,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                mod.directoryMissing
                                    ? S.f('服务端不存在 {0} 文件夹', [mod.currentDir])
                                    : S.t('目录下没有 .jar 文件'),
                                textAlign: TextAlign.center,
                                style:
                                    TextStyle(fontSize: 13, color: st.subColor),
                              ),
                              if (mod.directoryMissing) ...[
                                const SizedBox(height: 8),
                                Text(
                                  S.t('可在服务器设置中修改服务端工作目录，或切换到另一个目录'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      fontSize: 11.5, color: st.subColor),
                                ),
                              ] else ...[
                                const SizedBox(height: 16),
                                ZButton.tonal(
                                  onPressed: mod.loading
                                      ? null
                                      : () => _upload(context, mod),
                                  child: T('上传 jar'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    : ListView(
                        // 面板内含玻璃：关闭列表项默认 RepaintBoundary
                        addRepaintBoundaries: false,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                        children: [
                          ZPanel(style: st, children: [
                            for (var i = 0; i < mod.files.length; i++) ...[
                              if (i > 0) ZDivider(style: st),
                              _jarRow(context, mod, mod.files[i], st),
                            ],
                          ]),
                        ],
                      ),
              ),
            ],
          ),
          floatingActionButton: mod.directoryMissing || mod.error != null
              ? null
              : ZFab(
                  icon: const Icon(Icons.upload_file),
                  label: T('上传 jar'),
                  onPressed: mod.loading ? null : () => _upload(context, mod),
                ),
        );
      }),
    );
  }

  /// 单个 jar 行：文件名 + 元数据（名称/版本/大小）+ 操作菜单。
  Widget _jarRow(
      BuildContext context, ModProvider mod, RemoteJarFile f, ZStyle st) {
    final metaLine = [
      if (f.meta.name != null) f.meta.name!,
      if (f.meta.version != null) f.meta.version!,
      _fmtSize(f.size),
    ].join(' · ');
    return ZRow(
      style: st,
      title: f.fileName,
      subtitle: metaLine,
      leading: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: const Color(0xFFAB47BC).withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(11),
        ),
        child: const Icon(Icons.extension_rounded,
            size: 18, color: Color(0xFFAB47BC)),
      ),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ModDetailPage(file: f, provider: mod),
        ),
      ),
      trailing: ZMenuButton(
        trigger: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(Icons.more_vert, size: 20, color: st.subColor),
        ),
        tooltip: S.t('更多操作'),
        menuWidth: 180,
        items: [
          ZMenuItem(
            title: S.t('详情'),
            icon: const Icon(Icons.info_outline),
            onTap: () => _onAction(context, mod, f, 'detail'),
          ),
          ZMenuItem(
            title: S.t('重命名'),
            icon: const Icon(Icons.drive_file_rename_outline),
            onTap: () => _onAction(context, mod, f, 'rename'),
          ),
          ZMenuItem(
            title: S.t('删除'),
            icon: const Icon(Icons.delete_outline),
            destructive: true,
            onTap: () => _onAction(context, mod, f, 'delete'),
          ),
        ],
      ),
    );
  }

  Future<void> _upload(BuildContext context, ModProvider mod) async {
    PlatformFile? file;
    try {
      // 单选使用 pickFile，返回 PlatformFile?
      file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['jar'],
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(S.f('选择文件失败：{0}', [e.toString()]))),
        );
      }
      return;
    }

    if (file == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(S.t('未选择 jar 文件'))),
        );
      }
      return;
    }

    final jarPath = file.path;
    if (jarPath == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(S.t('无法获取文件路径，请尝试其他文件管理器'))),
        );
      }
      return;
    }

    try {
      await mod.uploadJar(jarPath);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(S.f('上传失败：{0}', [e.toString()]))),
        );
      }
    }
  }

  Future<void> _onAction(BuildContext context, ModProvider mod, RemoteJarFile f,
      String action) async {
    switch (action) {
      case 'delete':
        final ok = await showDialog<bool>(
          context: context,
          builder: (_) => ZDialog(
            title: T('确认删除'),
            content: Text(S.f('确定要删除 {0} 吗？此操作不可恢复。', [f.fileName])),
            actions: [
              ZButton.outline(
                height: kZDialogActionHeight,
                minWidth: kZDialogActionMinWidth,
                padding: kZDialogActionPadding,
                onPressed: () => Navigator.pop(context, false),
                child: T('取消'),
              ),
              ZButton(
                  height: kZDialogActionHeight,
                  minWidth: kZDialogActionMinWidth,
                  padding: kZDialogActionPadding,
                  onPressed: () => Navigator.pop(context, true),
                  child: T('删除')),
            ],
          ),
        );
        if (ok == true) await mod.deleteJar(f.fileName);
        break;
      case 'rename':
        final ctrl = TextEditingController(text: f.fileName);
        final newName = await showDialog<String>(
          context: context,
          builder: (_) => ZDialog(
            title: T('重命名'),
            content: ZTextField(controller: ctrl, autofocus: true),
            actions: [
              ZButton.outline(
                height: kZDialogActionHeight,
                minWidth: kZDialogActionMinWidth,
                padding: kZDialogActionPadding,
                onPressed: () => Navigator.pop(context),
                child: T('取消'),
              ),
              ZButton(
                  height: kZDialogActionHeight,
                  minWidth: kZDialogActionMinWidth,
                  padding: kZDialogActionPadding,
                  onPressed: () => Navigator.pop(context, ctrl.text.trim()),
                  child: T('确定')),
            ],
          ),
        );
        if (newName != null && newName.isNotEmpty && newName != f.fileName) {
          await mod.renameJar(f.fileName, newName);
        }
        break;
    }
  }

  String _fmtSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
}

/// mods / plugins 目录切换：玻璃模式用库的 GlassSegmentedControl，
/// 非玻璃模式退回 Material SegmentedButton。
class _DirSwitch extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;

  const _DirSwitch({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: ZSegmentedControl<String>(
        segments: const [
          ZSegmentOption(value: 'mods', label: 'mods'),
          ZSegmentOption(value: 'plugins', label: 'plugins'),
        ],
        selected: value,
        onChanged: onChanged,
        height: 36,
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
      ),
    );
  }
}
