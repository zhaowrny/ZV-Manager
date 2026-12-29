import 'dart:async';
import '../../core/services/ssh_exec_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/wallpaper_provider.dart';
import '../../app.dart' show navigatorKey;
import '../../providers/rcon_provider.dart';
import '../../providers/server_provider.dart';
import '../server_list/server_form_dialog.dart';
import '../download/download_page.dart';
import '../mod_manager/mod_list_page.dart';
import '../terminal/terminal_page.dart';
import 'server_picker_bar.dart';
import '../../core/l10n/strings.dart';
import '../../core/utils/responsive.dart';
import '../../core/widgets/z_widgets.dart';

/// 服务器 Dashboard：卡片式布局展示选中服务器的
/// 在线状态 / 延迟 / 在线人数 / TPS / 磁盘（SSH 采集）+ 快捷入口（M4）。
class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  static const _checkingColor = Color(0xFFFFA726);

  Map<String, ServerStatus> _status = {};
  Timer? _pollTimer;
  bool _refreshing = false;

  /// 磁盘使用率（按服务器 id 缓存，60 秒节流，避免每 5 秒都建立 SSH 连接）。
  final Map<String, DiskUsage> _disk = {};
  final Map<String, String> _diskError = {};
  final Map<String, DateTime> _diskFetchedAt = {};
  bool _diskLoading = false;
  String? _diskLoadingId;

  @override
  void initState() {
    super.initState();
    _refreshAll();
    final holder = context.read<SelectedServerHolder>();
    holder.addListener(_onSelectedServerChanged);
    _refreshDisk(_currentSelectedServer());
    // 每 5 秒轮询一次，用于断线提醒
    _pollTimer = Timer.periodic(
        const Duration(seconds: 5), (_) => _refreshAll(alertOnDrop: true));
  }

  @override
  void dispose() {
    context
        .read<SelectedServerHolder>()
        .removeListener(_onSelectedServerChanged);
    _pollTimer?.cancel();
    super.dispose();
  }

  ServerConfig? _currentSelectedServer() {
    final servers = context.read<ServerProvider>().servers;
    final holder = context.read<SelectedServerHolder>();
    return holder.server ?? (servers.isNotEmpty ? servers.first : null);
  }

  void _onSelectedServerChanged() {
    if (!mounted) return;
    _refreshDisk(_currentSelectedServer(), force: true);
  }

  /// 通过 SSH 取一次磁盘使用率，仅对当前选中且配置了 SSH 的服务器执行。
  Future<void> _refreshDisk(ServerConfig? server, {bool force = false}) async {
    if (!mounted || server == null) return;
    final hasCred = server.hasSsh &&
        (server.sshAuthMethod == SshAuthMethod.password ||
            server.sshPrivateKey.trim().isNotEmpty);
    if (!hasCred) return;
    if (_diskLoading && _diskLoadingId == server.id) return;
    final last = _diskFetchedAt[server.id];
    if (!force &&
        last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 60) &&
        (_disk.containsKey(server.id) || _diskError.containsKey(server.id))) {
      return;
    }

    setState(() {
      _diskLoading = true;
      _diskLoadingId = server.id;
    });
    try {
      final usage = await SshExecService.diskUsage(server);
      if (!mounted) return;
      setState(() {
        _disk[server.id] = usage ??
            const DiskUsage(
              filesystem: '',
              totalKb: 0,
              usedKb: 0,
              availableKb: 0,
              percent: 0,
              mount: '',
            );
        _diskError.remove(server.id);
        _diskFetchedAt[server.id] = DateTime.now();
        _diskLoading = false;
        _diskLoadingId = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _disk.remove(server.id);
        _diskError[server.id] = e.toString();
        _diskFetchedAt[server.id] = DateTime.now();
        _diskLoading = false;
        _diskLoadingId = null;
      });
    }
  }

  void _showDiskDetails(DiskUsage d) {
    showDialog<void>(
      context: context,
      builder: (_) => ZDialog(
        title: T('磁盘使用情况'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (d.serverDir.isNotEmpty) ...[
              Text('服务端目录：${d.serverDir}'),
              const SizedBox(height: 6),
            ],
            if (d.filesystem.isNotEmpty) ...[
              Text('文件系统：${d.filesystem}'),
              const SizedBox(height: 6),
              Text('挂载点：${d.mount}'),
              const SizedBox(height: 6),
            ],
            Text('使用率：${d.percent}%'),
            const SizedBox(height: 6),
            Text('已用：${d.usedText} / ${d.totalText}'),
            const SizedBox(height: 6),
            Text('可用：${d.availableText}'),
          ],
        ),
        actions: [
          ZButton.outline(
            height: kZDialogActionHeight,
            minWidth: kZDialogActionMinWidth,
            padding: kZDialogActionPadding,
            onPressed: () => Navigator.pop(context),
            child: T('关闭'),
          ),
        ],
      ),
    );
  }

  /// 刷新所有服务器的在线状态。
  ///
  /// 串行逐个查询（而非并发），避免同时向多台服务器发起 RCON 握手；
  /// [alertOnDrop] 为 true 时（即定时轮询），会对比上一轮状态，
  /// 发现"由在线转为离线"就弹提醒——这是最核心的告警能力。
  Future<void> _refreshAll({
    bool alertOnDrop = false,
    bool refreshDisk = false,
  }) async {
    if (_refreshing) return;
    _refreshing = true;
    final rcon = context.read<RconProvider>();
    final servers =
        List<ServerConfig>.from(context.read<ServerProvider>().servers);
    final previous = Map<String, ServerStatus>.from(_status);
    final updated = Map<String, ServerStatus>.from(_status);
    try {
      // 并发检查 + 每个服务器返回后立即刷新 UI，避免慢服务器拖住已连上的结果
      await Future.wait(servers.map((s) async {
        ServerStatus st;
        try {
          st = await rcon.checkStatus(s);
        } catch (_) {
          st = ServerStatus(online: false);
        }
        if (!mounted) return;
        updated[s.id] = st;
        setState(() => _status = Map<String, ServerStatus>.from(updated));
      }));
      if (!mounted) return;
      // 清理已删除服务器的缓存状态
      final alive = servers.map((s) => s.id).toSet();
      if (updated.keys.any((id) => !alive.contains(id))) {
        updated.removeWhere((id, _) => !alive.contains(id));
        setState(() => _status = Map<String, ServerStatus>.from(updated));
      }
      // 断线检测：上一轮在线、这一轮离线 → 弹出提醒
      if (alertOnDrop) {
        for (final s in servers) {
          final prev = previous[s.id];
          final now = updated[s.id];
          if ((prev?.online ?? false) && !(now?.online ?? false)) {
            _showDisconnectAlert(s.name);
          }
        }
      }
    } finally {
      _refreshing = false;
    }
    // 磁盘使用率走 SSH，节流刷新，不跟着 5 秒 RCON 轮询
    _refreshDisk(_currentSelectedServer(), force: refreshDisk);
  }

  /// 添加服务器：弹出服务器表单，保存后自动选中。
  Future<void> _addServer() async {
    // 在 await 前捕获 Provider，避免跨 async 使用 BuildContext
    final serverProvider = context.read<ServerProvider>();
    final holder = context.read<SelectedServerHolder>();
    final server = await showDialog<ServerConfig>(
      context: context,
      builder: (_) => const ServerFormDialog(),
    );
    if (server == null || !mounted) return;
    await serverProvider.addServer(server);
    SshExecService.clearServerDirCache(server.id);
    holder.select(server);
    _refreshAll(refreshDisk: true);
  }

  /// 服务器卡片菜单：编辑 / 删除。
  Future<void> _onServerAction(
      BuildContext context, ServerConfig s, String action) async {
    final serverProvider = context.read<ServerProvider>();
    final rconProvider = context.read<RconProvider>();
    final holder = context.read<SelectedServerHolder>();
    if (action == 'edit') {
      final updated = await showDialog<ServerConfig>(
        context: context,
        builder: (_) => ServerFormDialog(existingServer: s),
      );
      if (updated == null || !mounted) return;
      await serverProvider.updateServer(updated);
      SshExecService.clearServerDirCache(updated.id);
      // 若编辑的是当前选中服务器，刷新选中引用
      if (holder.server?.id == updated.id) holder.select(updated);
      _refreshAll(refreshDisk: true);
      return;
    }
    if (action == 'delete') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => ZDialog(
          title: T('删除服务器'),
          content: Text(S.f('确定要删除「{0}」吗？仅删除本应用中的连接配置，不影响服务器本身。', [s.name])),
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
              color: Colors.red,
              onPressed: () => Navigator.pop(context, true),
              child: T('删除'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      await serverProvider.removeServer(s.id);
      SshExecService.clearServerDirCache(s.id);
      rconProvider.disposeServer(s.id);
      if (holder.server?.id == s.id) {
        final remaining = serverProvider.servers;
        holder.select(remaining.isNotEmpty ? remaining.first : null);
      }
      setState(() => _status.remove(s.id));
    }
  }

  /// 断线提醒：页面内 SnackBar + 顶部全局提示。
  void _showDisconnectAlert(String serverName) {
    final nav = navigatorKey.currentContext;
    if (nav == null) return;
    final messenger = ScaffoldMessenger.maybeOf(nav);
    if (messenger == null) return;
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
        backgroundColor: Colors.red.shade700,
        content: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.white),
            const SizedBox(width: 8),
            Expanded(child: Text(S.f('服务器「{0}」已断开连接！', [serverName]))),
          ],
        ),
        action: SnackBarAction(
          label: S.t('知道了'),
          textColor: Colors.white,
          onPressed: messenger.hideCurrentSnackBar,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final servers = context.watch<ServerProvider>().servers;
    final holder = context.watch<SelectedServerHolder>();
    final selected =
        holder.server ?? (servers.isNotEmpty ? servers.first : null);
    final hasWallpaper = context.watch<WallpaperProvider>().hasWallpaper;
    final status = selected != null ? _status[selected.id] : null;
    final statusLoading = status == null;
    final statusOnline = status?.online == true;
    final statusColor = statusLoading
        ? _checkingColor
        : statusOnline
            ? kZAccent
            : const Color(0xFFEF5350);
    final st = ZStyle.of(context, hasWallpaper: hasWallpaper);
    final disk = selected != null ? _disk[selected.id] : null;
    final diskHasCred = selected != null &&
        selected.hasSsh &&
        (selected.sshAuthMethod == SshAuthMethod.password ||
            selected.sshPrivateKey.trim().isNotEmpty);
    final diskLoading =
        diskHasCred && _diskLoading && _diskLoadingId == selected.id;
    final diskSub = !diskHasCred
        ? S.t('需 SSH 终端')
        : diskLoading
            ? S.t('检测中')
            : disk != null
                ? '${disk.percent}%'
                : _diskError.containsKey(selected.id)
                    ? S.t('获取失败')
                    : '—';

    return Scaffold(
      backgroundColor: hasWallpaper ? Colors.transparent : null,
      appBar: ZAppBar(
        title: const Text('ZV Manager'),
        backgroundColor: hasWallpaper ? Colors.transparent : null,
        actions: [
          ZIconButton(
            icon: const Icon(Icons.refresh),
            tooltip: S.t('刷新状态'),
            onPressed: () => _refreshAll(refreshDisk: true),
          ),
          ZIconButton(
            icon: const Icon(Icons.add),
            tooltip: S.t('添加服务器'),
            onPressed: _addServer,
          ),
        ],
      ),
      floatingActionButton: servers.isEmpty
          ? null
          : ZFab(
              onPressed: _addServer,
              tooltip: S.t('添加服务器'),
              icon: const Icon(Icons.add),
            ),
      body: servers.isEmpty
          ? _EmptyDashboard(onAdd: _addServer, style: st)
          : Responsive.centerContent(
              RefreshIndicator(
                onRefresh: () => _refreshAll(refreshDisk: true),
                child: ListView(
                  // 面板内含玻璃：关闭列表项默认 RepaintBoundary，避免滚动收尾时 backdrop 失效
                  addRepaintBoundaries: false,
                  physics: const AlwaysScrollableScrollPhysics(),
                  // 性能：预渲染一屏内容，减少快速滚动时的空白帧
                  scrollCacheExtent: const ScrollCacheExtent.pixels(600),
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
                  children: [
                    // ---------- 当前服务器 ----------
                    if (selected != null)
                      _CurrentServerPanel(
                        server: selected,
                        status: status,
                        servers: servers,
                        style: st,
                        onSelect: (s) {
                          holder.select(s);
                          setState(() {});
                        },
                      ),
                    const SizedBox(height: 16),
                    _label(S.t('运行状态'), st),
                    GridView.count(
                      crossAxisCount: Responsive.isTablet(context) ? 4 : 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      childAspectRatio: 1.95,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      children: [
                        _statusTile(
                          style: st,
                          icon: statusLoading
                              ? Icons.sync_rounded
                              : statusOnline
                                  ? Icons.wifi_rounded
                                  : Icons.wifi_off_rounded,
                          color: statusColor,
                          label: statusLoading
                              ? S.t('连接中')
                              : statusOnline
                                  ? S.t('在线')
                                  : S.t('离线'),
                          sub: statusOnline ? '${status?.latencyMs}ms' : '—',
                        ),
                        _statusTile(
                          style: st,
                          icon: Icons.people_alt_rounded,
                          color: const Color(0xFF42A5F5),
                          label: S.t('在线人数'),
                          sub: statusOnline
                              ? '${status?.playerCount ?? 0}'
                              : '—',
                        ),
                        _statusTile(
                          style: st,
                          icon: Icons.speed_rounded,
                          color: const Color(0xFFFFA726),
                          label: 'TPS',
                          sub: status?.tps?.toStringAsFixed(1) ?? '—',
                        ),
                        _statusTile(
                          style: st,
                          icon: Icons.storage_rounded,
                          color: const Color(0xFFAB47BC),
                          label: S.t('磁盘'),
                          sub: diskSub,
                          onTap: disk != null && disk.filesystem.isNotEmpty
                              ? () => _showDiskDetails(disk)
                              : null,
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _label(S.t('服务器'), st),
                    ZPanel(style: st, children: [
                      for (var i = 0; i < servers.length; i++) ...[
                        if (i > 0) ZDivider(style: st),
                        _serverRow(servers[i], selected, st),
                      ],
                    ]),
                    const SizedBox(height: 20),
                    _label(S.t('快捷入口'), st),
                    ZPanel(style: st, children: [
                      ZRow(
                        title: '下载中心',
                        subtitle: '搜索 Modrinth 模组，镜像加速下载',
                        style: st,
                        leading: _entryIcon(
                            Icons.download_rounded, const Color(0xFF42A5F5)),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const DownloadPage())),
                      ),
                      ZDivider(style: st),
                      ZRow(
                        title: '远程终端',
                        subtitle: '通过 SSH 执行任意命令',
                        style: st,
                        leading: _entryIcon(
                            Icons.terminal_rounded, const Color(0xFFFF7043)),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const TerminalPage())),
                      ),
                      ZDivider(style: st),
                      ZRow(
                        title: '模组管理',
                        subtitle: '上传、删除、查看依赖',
                        style: st,
                        leading: _entryIcon(
                            Icons.extension_rounded, const Color(0xFFAB47BC)),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const ModListPage())),
                      ),
                    ]),
                  ],
                ),
              ),
            ),
    );
  }

  /// 面板外的小分组标题。
  Widget _label(String text, ZStyle st) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
          color: st.subColor,
        ),
      ),
    );
  }

  /// 快捷入口左侧的圆角图标块。
  Widget _entryIcon(IconData icon, Color color) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon, size: 18, color: color),
    );
  }

  /// 服务器列表行（点击切换当前服务器，右侧菜单可编辑/删除）。
  Widget _serverRow(ServerConfig s, ServerConfig? selected, ZStyle st) {
    final status = _status[s.id];
    final loading = status == null;
    final online = status?.online == true;
    final isSel = selected?.id == s.id;
    final dotColor = loading
        ? _checkingColor
        : online
            ? kZAccent
            : const Color(0xFFEF5350);
    return ZRow(
      style: st,
      title: s.name,
      subtitle: '${s.host}:${s.port}',
      leading: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: dotColor.withValues(alpha: 0.16),
        ),
        child: Icon(Icons.dns_rounded, size: 17, color: dotColor),
      ),
      onTap: () => context.read<SelectedServerHolder>().select(s),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isSel) ...[
            ZBadge(label: S.t('当前'), color: kZAccent),
            const SizedBox(width: 2),
          ],
          ZMenuButton(
            trigger: Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(Icons.more_vert, size: 20, color: st.subColor),
            ),
            tooltip: S.t('更多操作'),
            menuWidth: 180,
            items: [
              ZMenuItem(
                title: S.t('编辑'),
                icon: const Icon(Icons.edit_outlined),
                onTap: () => _onServerAction(context, s, 'edit'),
              ),
              ZMenuItem(
                title: S.t('删除'),
                icon: const Icon(Icons.delete_outline),
                destructive: true,
                onTap: () => _onServerAction(context, s, 'delete'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 顶部「当前服务器」面板：名称 + 地址 + 运行指标 + 切换入口。
  Widget _statusTile({
    required ZStyle style,
    required IconData icon,
    required Color color,
    required String label,
    required String sub,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: style.panelColor,
          borderRadius: BorderRadius.circular(kZRadius),
          border: Border.all(color: style.borderColor, width: 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, color: color, size: 15),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: style.subColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                sub,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: style.titleColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 当前服务器概览面板：名称/地址/状态 + 切换下拉。
class _CurrentServerPanel extends StatelessWidget {
  final ServerConfig server;
  final ServerStatus? status;
  final List<ServerConfig> servers;
  final ZStyle style;
  final ValueChanged<ServerConfig> onSelect;

  const _CurrentServerPanel({
    required this.server,
    required this.status,
    required this.servers,
    required this.style,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final loading = status == null;
    final online = status?.online == true;
    final color = loading
        ? _DashboardPageState._checkingColor
        : online
            ? kZAccent
            : const Color(0xFFEF5350);
    return ZPanel(style: style, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(Icons.dns_rounded, color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    server.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: style.titleColor,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${server.host}:${server.port}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: style.subColor),
                  ),
                ],
              ),
            ),
            if (servers.length > 1)
              ZMenuButton(
                trigger: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(Icons.swap_horiz_rounded,
                      size: 20, color: style.subColor),
                ),
                tooltip: S.t('切换'),
                menuWidth: 220,
                items: [
                  for (final s in servers)
                    ZMenuItem(
                      title: s.name,
                      selected: s.id == server.id,
                      onTap: () => onSelect(s),
                    ),
                ],
              ),
            ZBadge(
              label: loading
                  ? S.t('连接中')
                  : online
                      ? S.t('在线')
                      : S.t('离线'),
              color: color,
            ),
          ],
        ),
      ),
    ]);
  }
}

/// 无服务器时的引导页。
class _EmptyDashboard extends StatelessWidget {
  final VoidCallback onAdd;
  final ZStyle style;
  const _EmptyDashboard({required this.onAdd, required this.style});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: kZAccent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(26),
              ),
              child: Icon(Icons.dns_rounded, size: 38, color: kZAccent),
            ),
            const SizedBox(height: 18),
            Text(
              S.t('还没有添加服务器'),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: style.titleColor,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              S.t('填入主机地址与 RCON 密码，即可在手机上管理'),
              textAlign: TextAlign.center,
              style:
                  TextStyle(fontSize: 12.5, height: 1.5, color: style.subColor),
            ),
            const SizedBox(height: 22),
            ZButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: T('添加服务器'),
            ),
          ],
        ),
      ),
    );
  }
}
