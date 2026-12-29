import 'package:material_ui/material_ui.dart';
import '../../providers/server_provider.dart';
import 'package:provider/provider.dart';
import '../../providers/wallpaper_provider.dart';
import '../../core/utils/rcon_client.dart';
import '../../providers/rcon_provider.dart';
import '../../providers/language_provider.dart';
import '../console/console_page.dart';
import '../dashboard/dashboard_page.dart';
import '../dashboard/server_picker_bar.dart';
import '../mod_manager/mod_list_page.dart';
import '../player_management/player_list_page.dart';
import '../settings/settings_page.dart';
import '../../providers/music_provider.dart';
import '../../core/utils/responsive.dart';
import '../../core/widgets/playing_dot.dart';
import '../terminal/terminal_page.dart';
import '../ai/ai_page.dart';
import '../music/music_page.dart';
import '../../core/l10n/strings.dart';
import '../../core/widgets/z_widgets.dart';
import 'pill_nav_bar.dart';

/// 主导航壳：底部悬浮胶囊导航「服务器 · 控制台 · 玩家 · 模组 · 我的」（M4）。
///
/// 「控制台」页签内合并了 RCON 控制台与 SSH 终端，通过页内分段切换。
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  static const _selectedIcons = [
    Icons.dns,
    Icons.terminal,
    Icons.group,
    Icons.extension,
    Icons.smart_toy,
    Icons.music_note,
    Icons.settings,
  ];

  static const _unselectedIcons = [
    Icons.dns_outlined,
    Icons.terminal_outlined,
    Icons.group_outlined,
    Icons.extension_outlined,
    Icons.smart_toy_outlined,
    Icons.music_note_outlined,
    Icons.settings_outlined,
  ];

  void _selectTab(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final en = context.watch<LanguageProvider>().isEnglish;
    final hasWallpaper = context.watch<WallpaperProvider>().hasWallpaper;
    // 音乐在后台播放时，底部导航的音乐页签显示呼吸光点（活入口）。
    // 用 select 只在 playing 布尔值翻转时重建，避免每 300ms 的进度推送
    // 触发整个导航壳（含 IndexedStack）重建。
    final musicPlaying =
        context.select<MusicProvider, bool>((p) => p.status.playing);
    final labels = en
        ? ['Servers', 'Console', 'Players', 'Mods', 'AI', 'Music', 'Me']
        : ['服务器', '控制台', '玩家', '模组', 'AI', '音乐', '我的'];
    final pages = [
      const DashboardPage(),
      const _ConsoleTab(),
      const _PlayerTab(),
      const ModListPage(),
      const AiPage(),
      const MusicPage(),
      const SettingsPage(),
    ];
    // 平板 / 横屏宽屏：左侧 Rail 常驻，右侧内容；窄屏或高度不足的
    // 手机横屏仍用底部胶囊，避免 Rail 因高度不够被裁掉选项。
    return LayoutBuilder(
      builder: (context, constraints) {
        final useRail = constraints.maxWidth >= Responsive.tablet &&
            constraints.maxHeight >= 600;
        if (useRail) {
          return Scaffold(
            body: Row(
              children: [
                _TabletRail(
                  selectedIndex: _index,
                  labels: labels,
                  icons: _unselectedIcons,
                  onSelected: _selectTab,
                  musicPlaying: musicPlaying,
                ),
                Expanded(
                  child: IndexedStack(index: _index, children: pages),
                ),
              ],
            ),
          );
        }
        return Scaffold(
          body: IndexedStack(index: _index, children: pages),
          bottomNavigationBar: PillNavBar(
            selectedIndex: _index,
            labels: labels,
            selectedIcons: _selectedIcons,
            unselectedIcons: _unselectedIcons,
            onSelected: _selectTab,
            hasWallpaper: hasWallpaper,
            playingIndex: musicPlaying ? 5 : null,
          ),
        );
      },
    );
  }
}

/// 平板 / 横屏用的左侧导航栏。
///
/// 常驻展开文字，7 个目的地竖排不拥挤；音乐播放中在图标右上角显示呼吸光点。
class _TabletRail extends StatelessWidget {
  final int selectedIndex;
  final List<String> labels;
  final List<IconData> icons;
  final ValueChanged<int> onSelected;
  final bool musicPlaying;

  const _TabletRail({
    required this.selectedIndex,
    required this.labels,
    required this.icons,
    required this.onSelected,
    required this.musicPlaying,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasWallpaper = context.watch<WallpaperProvider>().hasWallpaper;
    // 有壁纸时 Rail 半透明深底配白色内容，与底部胶囊一致保持沉浸感
    final bg = hasWallpaper
        ? Colors.black.withValues(alpha: 0.28)
        : scheme.surfaceContainerLow;
    final indicator = hasWallpaper
        ? Colors.white.withValues(alpha: 0.18)
        : scheme.primaryContainer;

    return NavigationRail(
      backgroundColor: bg,
      selectedIndex: selectedIndex,
      onDestinationSelected: onSelected,
      labelType: NavigationRailLabelType.all,
      minWidth: 76,
      extended: false,
      groupAlignment: -0.85,
      indicatorColor: indicator,
      selectedIconTheme: IconThemeData(
        color: hasWallpaper ? Colors.white : scheme.primary,
      ),
      unselectedIconTheme: IconThemeData(
        color: hasWallpaper
            ? Colors.white.withValues(alpha: 0.65)
            : scheme.onSurfaceVariant,
      ),
      selectedLabelTextStyle: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        color: hasWallpaper ? Colors.white : scheme.primary,
      ),
      unselectedLabelTextStyle: TextStyle(
        fontSize: 11.5,
        color: hasWallpaper
            ? Colors.white.withValues(alpha: 0.65)
            : scheme.onSurfaceVariant,
      ),
      leading: Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 8),
        child: Icon(Icons.dns_rounded,
            color: hasWallpaper ? Colors.white : kZAccent, size: 26),
      ),
      destinations: [
        for (var i = 0; i < labels.length; i++)
          NavigationRailDestination(
            icon: _railIcon(
                i, hasWallpaper ? Colors.white : scheme.onSurfaceVariant),
            selectedIcon:
                _railIcon(i, hasWallpaper ? Colors.white : scheme.primary),
            label: Text(labels[i]),
          ),
      ],
    );
  }

  Widget _railIcon(int i, Color color) {
    final icon = Icon(icons[i], size: 22);
    if (i != 5 || !musicPlaying) return icon;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        icon,
        Positioned(right: -3, top: -2, child: PlayingDot(color: kZAccent)),
      ],
    );
  }
}

/// 页签通用骨架：带标题 AppBar（无服务器选中时副标题为空）。
class _TabScaffold extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;
  final PreferredSizeWidget? bottom;

  const _TabScaffold({
    required this.title,
    required this.child,
    this.subtitle,
    this.bottom,
  });

  @override
  Widget build(BuildContext context) {
    final hasWallpaper = context.watch<WallpaperProvider>().hasWallpaper;
    return Scaffold(
      backgroundColor: hasWallpaper ? Colors.transparent : null,
      appBar: ZAppBar(
        title: subtitle == null || subtitle!.isEmpty
            ? Text(title)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title),
                  Text(subtitle!,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: Theme.of(context).hintColor)),
                ],
              ),
        bottom: bottom,
      ),
      body: child,
    );
  }
}

/// 控制台页签：RCON 控制台与 SSH 终端合并为同一个页签。
///
/// 顶部用分段控件切换两种模式；两者用 IndexedStack 保活，
/// 来回切换不会丢失控制台输出或终端会话。
class _ConsoleTab extends StatefulWidget {
  const _ConsoleTab();

  @override
  State<_ConsoleTab> createState() => _ConsoleTabState();
}

class _ConsoleTabState extends State<_ConsoleTab> {
  /// 0 = RCON 控制台，1 = SSH 终端
  int _mode = 0;

  PreferredSizeWidget _switch() => _ConsoleModeSwitch(
        value: _mode,
        onChanged: (v) => setState(() => _mode = v),
      );

  @override
  Widget build(BuildContext context) {
    final holder = context.watch<SelectedServerHolder>();
    final servers = context.watch<ServerProvider>().servers;
    final rcon = context.read<RconProvider>();
    // 冷启动恢复是异步的，列表非空时兜底第一台，避免一帧「请先选择」
    final server = holder.server ?? (servers.isNotEmpty ? servers.first : null);

    Widget consoleTab;
    if (server == null) {
      consoleTab = _TabScaffold(
        title: S.t('控制台'),
        bottom: _switch(),
        child: const _NeedServerHint(),
      );
    } else {
      consoleTab = FutureBuilder<RconClient>(
        future: rcon.getClient(server),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return _TabScaffold(
              title: S.t('控制台'),
              subtitle: server.name,
              bottom: _switch(),
              child: const Center(child: CircularProgressIndicator()),
            );
          }
          if (snap.hasError) {
            return _TabScaffold(
              title: S.t('控制台'),
              subtitle: server.name,
              bottom: _switch(),
              child: Center(
                  child: Text(S.f('RCON 连接失败：{0}', [snap.error.toString()]))),
            );
          }
          return ConsolePage(
              rconClient: snap.data!,
              bottom: _switch(),
              isBedrock: server.isBedrock);
        },
      );
    }

    return IndexedStack(
      index: _mode,
      children: [
        consoleTab,
        TerminalPage(bottom: _switch()),
      ],
    );
  }
}

/// 「控制台 / 终端」分段切换条，放在 AppBar 的 bottom 槽位。
class _ConsoleModeSwitch extends StatelessWidget
    implements PreferredSizeWidget {
  final int value;
  final ValueChanged<int> onChanged;

  const _ConsoleModeSwitch({required this.value, required this.onChanged});

  static const double _height = 52;

  @override
  Size get preferredSize => const Size.fromHeight(_height);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _height,
      child: Center(
        child: ZSegmentedControl<int>(
          segments: [
            ZSegmentOption(value: 0, label: S.t('控制台')),
            ZSegmentOption(value: 1, label: S.t('终端')),
          ],
          selected: value,
          onChanged: onChanged,
          height: 36,
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// 玩家页签。
class _PlayerTab extends StatelessWidget {
  const _PlayerTab();

  @override
  Widget build(BuildContext context) {
    final holder = context.watch<SelectedServerHolder>();
    final servers = context.watch<ServerProvider>().servers;
    final rcon = context.read<RconProvider>();
    final server = holder.server ?? (servers.isNotEmpty ? servers.first : null);
    if (server == null) {
      return _TabScaffold(title: S.t('玩家'), child: const _NeedServerHint());
    }
    return FutureBuilder<RconClient>(
      future: rcon.getClient(server),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return _TabScaffold(
            title: S.t('玩家'),
            subtitle: server.name,
            child: const Center(child: CircularProgressIndicator()),
          );
        }
        if (snap.hasError) {
          return _TabScaffold(
            title: S.t('玩家'),
            subtitle: server.name,
            child: Center(
                child: Text(S.f('RCON 连接失败：{0}', [snap.error.toString()]))),
          );
        }
        return PlayerListPage(
            rconClient: snap.data!,
            server: server,
            isBedrock: server.isBedrock); // 自带 AppBar
      },
    );
  }
}

class _NeedServerHint extends StatelessWidget {
  const _NeedServerHint();

  @override
  Widget build(BuildContext context) {
    return const Center(child: T('请先在「服务器」页选择一台服务器'));
  }
}
