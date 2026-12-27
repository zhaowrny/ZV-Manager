import 'package:material_ui/material_ui.dart';
import '../../core/l10n/strings.dart';
import '../../core/widgets/z_widgets.dart';

/// 服务器卡片的数据状态。
enum ServerCardState {
  /// 尚未完成首次探测。
  loading,

  /// 在线。
  online,

  /// 离线（不可达或鉴权失败）。
  offline,
}

/// 卡片式服务器列表项（ZL3 重做版）。
///
/// 设计要点：
/// - 顶部一道状态色装饰条 + 左侧图标块，扫一眼就能分辨在线/离线；
/// - 信息分三层：名称 / 地址 / 三段指标（人数 · TPS · 延迟）；
/// - 在线态用主题色描边 + 柔和辉光，离线态降饱和但仍保持可读；
/// - 操作（编辑 / 删除）收进 `PopupMenuButton`，避免小屏挤压内容。
class ServerCard extends StatelessWidget {
  final String name;
  final String host;
  final int port;
  final ServerCardState state;
  final int? playerCount;
  final int? maxPlayers;
  final int? latencyMs;
  final double? tps;
  final bool isBedrock;

  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const ServerCard({
    super.key,
    required this.name,
    required this.host,
    required this.port,
    required this.state,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
    this.playerCount,
    this.maxPlayers,
    this.latencyMs,
    this.tps,
    this.isBedrock = false,
  });

  /// TPS 分档着色：≥16 流畅，≥10 偏低，否则卡顿。
  static Color tpsColor(double tps) {
    if (tps >= 16) return const Color(0xFF34D399);
    if (tps >= 10) return const Color(0xFFFBBF24);
    return const Color(0xFFF87171);
  }

  /// 状态色跟随主题；在线用品牌强调色，离线红，检测中灰。
  Color get _statusColor {
    switch (state) {
      case ServerCardState.online:
        return kZAccent;
      case ServerCardState.offline:
        return const Color(0xFFF87171);
      case ServerCardState.loading:
        return const Color(0xFF94A3B8);
    }
  }

  String get _statusLabel {
    switch (state) {
      case ServerCardState.online:
        return '在线';
      case ServerCardState.offline:
        return '离线';
      case ServerCardState.loading:
        return S.t('检测中');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final online = state == ServerCardState.online;
    final statusColor = _statusColor;

    final borderColor = online
        ? kZAccent.withValues(alpha: 0.48)
        : scheme.outlineVariant.withValues(alpha: 0.7);

    return Semantics(
      button: true,
      label: '$name，$_statusLabel',
      child: Material(
        color: Colors.transparent,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(kZRadius + 2),
            color: scheme.surfaceContainerLow,
            border: Border.all(color: borderColor, width: online ? 1.4 : 1),
            boxShadow: online
                ? [
                    BoxShadow(
                      color: kZAccent.withValues(alpha: 0.10),
                      blurRadius: 18,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(kZRadius + 2),
            child: Stack(
              children: [
                // 顶部状态色装饰条
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    height: 3,
                    color: statusColor.withValues(alpha: online ? 0.9 : 0.55),
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(kZRadius + 2),
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 18, 8, 14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildHeader(context, scheme, online, statusColor),
                        const SizedBox(height: 9),
                        _buildAddress(context, scheme),
                        const SizedBox(height: 13),
                        _buildMetrics(context, scheme, online),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, ColorScheme scheme, bool online,
      Color statusColor) {
    final theme = Theme.of(context);
    return Row(
      children: [
        // 服务器图标块
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: statusColor.withValues(alpha: 0.20)),
          ),
          child: Icon(Icons.dns_rounded, size: 21, color: statusColor),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  if (isBedrock) ...[
                    const SizedBox(width: 6),
                    ZBadge(
                      label: '基岩',
                      color: const Color(0xFF38BDF8),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 5),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _StatusDot(color: statusColor, pulsing: online),
                  const SizedBox(width: 6),
                  ZBadge(
                    label: online && latencyMs != null
                        ? '$_statusLabel · ${latencyMs}ms'
                        : _statusLabel,
                    color: statusColor,
                  ),
                ],
              ),
            ],
          ),
        ),
        _buildMenu(context, scheme),
      ],
    );
  }

  Widget _buildMenu(BuildContext context, ColorScheme scheme) {
    return PopupMenuButton<String>(
      tooltip: S.t('更多操作'),
      icon: Icon(Icons.more_vert, size: 20, color: scheme.onSurfaceVariant),
      padding: EdgeInsets.zero,
      itemBuilder: (context) => [
        const PopupMenuItem(
          value: 'edit',
          height: 44,
          child: Row(
            children: [
              Icon(Icons.edit_outlined, size: 19),
              SizedBox(width: 12),
              T('编辑'),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'delete',
          height: 44,
          child: Row(
            children: [
              Icon(Icons.delete_outline, size: 19, color: scheme.error),
              const SizedBox(width: 12),
              T('删除', style: TextStyle(color: scheme.error)),
            ],
          ),
        ),
      ],
      onSelected: (value) {
        if (value == 'edit') {
          onEdit();
        } else if (value == 'delete') {
          onDelete();
        }
      },
    );
  }

  Widget _buildAddress(BuildContext context, ColorScheme scheme) {
    return Row(
      children: [
        Icon(Icons.dns_outlined, size: 14, color: scheme.onSurfaceVariant),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '$host:$port',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontSize: 12,
                  letterSpacing: 0.1,
                ),
          ),
        ),
      ],
    );
  }

  Widget _buildMetrics(BuildContext context, ColorScheme scheme, bool online) {
    final theme = Theme.of(context);

    if (state == ServerCardState.loading) {
      return _hintRow(
        icon: Icons.autorenew_rounded,
        text: S.t('正在获取状态'),
        color: const Color(0xFF94A3B8),
      );
    }

    if (!online) {
      return _hintRow(
        icon: Icons.cloud_off_outlined,
        text: S.t('无法连接 · 点击重试'),
        color: const Color(0xFFF87171),
      );
    }

    // 三段指标：在线人数 / TPS / 延迟
    final tpsValue = tps;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _MetricTile(
                icon: Icons.people_alt_outlined,
                label: S.t('在线人数'),
                value: maxPlayers != null
                    ? '${playerCount ?? 0}/$maxPlayers'
                    : '${playerCount ?? 0}',
                color: scheme.primary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MetricTile(
                icon: Icons.speed_rounded,
                label: 'TPS',
                value: tpsValue?.toStringAsFixed(1) ?? '—',
                color: tpsValue != null ? tpsColor(tpsValue) : scheme.primary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MetricTile(
                icon: Icons.network_ping_rounded,
                label: S.t('延迟'),
                value: latencyMs != null ? '${latencyMs}ms' : '—',
                color: const Color(0xFF42A5F5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 11),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              S.t('进入控制台'),
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.arrow_forward_rounded, size: 15, color: scheme.primary),
          ],
        ),
      ],
    );
  }

  Widget _hintRow({
    required IconData icon,
    required String text,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 9),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// 状态圆点：在线时带柔和呼吸光晕。
class _StatusDot extends StatefulWidget {
  final Color color;
  final bool pulsing;
  const _StatusDot({required this.color, required this.pulsing});

  @override
  State<_StatusDot> createState() => _StatusDotState();
}

class _StatusDotState extends State<_StatusDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void initState() {
    super.initState();
    if (widget.pulsing) _ctrl.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _StatusDot old) {
    super.didUpdateWidget(old);
    if (widget.pulsing && !_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    } else if (!widget.pulsing && _ctrl.isAnimating) {
      _ctrl.stop();
      _ctrl.value = 0;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final glow = widget.pulsing ? 0.18 + 0.16 * _ctrl.value : 0.0;
        return Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color,
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: glow),
                blurRadius: 8,
                spreadRadius: 2,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 三段式指标小块：上排图标 + 标签，下排数值。
class _MetricTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _MetricTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: color),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: color.withValues(alpha: 0.85),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
