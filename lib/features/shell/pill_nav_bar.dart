import 'dart:ui' show lerpDouble;

import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassQuality, GlassTab, GlassTabBar;
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/liquid_glass.dart';
import '../../core/widgets/playing_dot.dart';
import '../../core/widgets/z_widgets.dart';

/// 悬浮胶囊底部导航。
///
/// 整条是带阴影的圆角胶囊，选中项展开为主色胶囊并淡入文字，其余项只留图标。
/// 无壁纸走主题色；有壁纸/液态玻璃时半透明深底 + 白色内容，保持沉浸感。
class PillNavBar extends StatelessWidget {
  final int selectedIndex;
  final List<String> labels;
  final List<IconData> selectedIcons;
  final List<IconData> unselectedIcons;
  final ValueChanged<int> onSelected;
  final bool hasWallpaper;

  /// 正在播放的页签下标；对应项图标右上会显示呼吸光点（如音乐播放中）。
  final int? playingIndex;

  const PillNavBar({
    super.key,
    required this.selectedIndex,
    required this.labels,
    required this.selectedIcons,
    required this.unselectedIcons,
    required this.onSelected,
    required this.hasWallpaper,
    this.playingIndex,
  });

  // 基准尺寸；窄屏/分屏时统一乘以缩放系数，避免页签溢出。
  static const _iconSize = 22.0;
  static const _gap = 6.0;
  static const _fontSize = 12.5;
  static const _padIdle = 6.0;
  static const _padActive = 12.0;
  static const _innerPad = 6.0;
  static const _height = 64.0;
  static const _itemHeight = 48.0;

  @override
  Widget build(BuildContext context) {
    final glass = zGlassOf(context);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // 玻璃模式：直接使用库的 iOS 26 底部悬浮标签栏（折射玻璃胶囊 + 弹性
    // 液态透镜指示器 + 选中项放大），不再自绘选中底块。
    if (glass) {
      final fg = hasWallpaper ? Colors.white : scheme.onSurface;
      final idle = hasWallpaper
          ? Colors.white.withValues(alpha: 0.66)
          : scheme.onSurfaceVariant;

      Widget tabIcon(int i, {required bool selected}) {
        final icon = Icon(selected ? selectedIcons[i] : unselectedIcons[i]);
        if (playingIndex != i) return icon;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            icon,
            Positioned(
              right: -3,
              top: -2,
              child: PlayingDot(color: kZAccent),
            ),
          ],
        );
      }

      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
          child: GlassTabBar.bottom(
            tabs: [
              for (var i = 0; i < labels.length; i++)
                GlassTab(
                  icon: tabIcon(i, selected: false),
                  activeIcon: tabIcon(i, selected: true),
                  label: labels[i],
                  glowColor: playingIndex == i ? kZAccent : null,
                ),
            ],
            selectedIndex: selectedIndex,
            onTabSelected: onSelected,
            barHeight: 60,
            horizontalPadding: 10,
            verticalPadding: 10,
            iconSize: 22,
            labelFontSize: 10.5,
            tabPadding: const EdgeInsets.symmetric(horizontal: 2),
            iconLabelSpacing: 3,
            selectedLabelStyle: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
            unselectedLabelStyle: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
            selectedIconColor: fg,
            unselectedIconColor: idle,
            selectedLabelColor: fg,
            unselectedLabelColor: idle,
            indicatorColor: kZAccent.withValues(alpha: 0.22),
            quality: GlassQuality.premium,
            backgroundQuality: GlassQuality.premium,
          ),
        ),
      );
    }

    final Color pillColor;
    final Color activeBg;
    final Color activeFg;
    final Color idleFg;
    if (hasWallpaper) {
      pillColor = Colors.black.withValues(alpha: glass ? 0.30 : 0.38);
      activeBg = Colors.white.withValues(alpha: 0.20);
      activeFg = Colors.white;
      idleFg = Colors.white.withValues(alpha: 0.62);
    } else if (glass) {
      pillColor = scheme.surface.withValues(alpha: 0.62);
      activeBg = kZAccent.withValues(alpha: 0.16);
      activeFg = scheme.onSurface;
      idleFg = scheme.onSurfaceVariant;
    } else {
      pillColor = scheme.surfaceContainerHighest;
      activeBg = scheme.primary;
      activeFg = scheme.onPrimary;
      idleFg = scheme.onSurfaceVariant;
    }

    final radius = BorderRadius.circular(_height / 2);
    final hPad = MediaQuery.sizeOf(context).width < 380 ? 12.0 : 16.0;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 10),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scale =
                    _navScaleFor(context, labels, constraints.maxWidth);
                final items = SizedBox(
                  height: _height,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: _innerPad),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var i = 0; i < labels.length; i++)
                          _NavPillItem(
                            icon: selectedIndex == i
                                ? selectedIcons[i]
                                : unselectedIcons[i],
                            label: labels[i],
                            selected: selectedIndex == i,
                            scale: scale,
                            activeBg: activeBg,
                            activeFg: activeFg,
                            idleFg: idleFg,
                            playing: playingIndex == i,
                            onTap: () => onSelected(i),
                          ),
                      ],
                    ),
                  ),
                );
                return Container(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: hasWallpaper ? 0.22 : (isDark ? 0.38 : 0.14),
                        ),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: radius,
                    child: glass
                        // 悬浮胶囊属于 chrome，用 premium 档拿到完整折射
                        ? LiquidGlass(
                            borderRadius: radius,
                            tint: pillColor,
                            quality: GlassQuality.premium,
                            child: items,
                          )
                        : ColoredBox(color: pillColor, child: items),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  /// 计算统一缩放系数：把「未选中图标项 + 选中展开项」的自然宽度
  /// 与胶囊可用宽度比较，超出时整体等比收缩。
  double _navScaleFor(
      BuildContext context, List<String> labels, double available) {
    const style = TextStyle(
      fontSize: _fontSize,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.1,
    );
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    var total = 0.0;
    for (var i = 0; i < labels.length; i++) {
      total += _iconSize + _padIdle * 2;
      if (i == selectedIndex) {
        final painter = TextPainter(
          text: TextSpan(text: labels[i], style: style),
          maxLines: 1,
          textDirection: direction,
          textScaler: scaler,
        )..layout();
        total += (_padActive - _padIdle) * 2 + _gap + painter.width;
        painter.dispose();
      }
    }
    final inner = available - _innerPad * 2;
    if (total <= inner || total <= 0) return 1;
    return (inner / total).clamp(0.0, 1.0);
  }
}

/// 单个导航项：选中时胶囊底色 + 图标 + 淡入并水平展开的文字，未选中只留图标。
class _NavPillItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final double scale;
  final Color activeBg;
  final Color activeFg;
  final Color idleFg;
  final bool playing;
  final VoidCallback onTap;

  const _NavPillItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.scale,
    required this.activeBg,
    required this.activeFg,
    required this.idleFg,
    required this.onTap,
    this.playing = false,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(
          begin: selected ? 1.0 : 0.0,
          end: selected ? 1.0 : 0.0,
        ),
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) {
          final fg = Color.lerp(idleFg, activeFg, t)!;
          final bg = Color.lerp(Colors.transparent, activeBg, t)!;
          return Material(
            color: bg,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              customBorder: const StadiumBorder(),
              child: SizedBox(
                height: PillNavBar._itemHeight,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: lerpDouble(
                          PillNavBar._padIdle,
                          PillNavBar._padActive,
                          t,
                        )! *
                        scale,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Icon(
                            icon,
                            size: PillNavBar._iconSize * scale,
                            color: fg,
                          ),
                          if (playing)
                            Positioned(
                              right: -3,
                              top: -2,
                              child: PlayingDot(color: fg),
                            ),
                        ],
                      ),
                      ClipRect(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          widthFactor: t,
                          child: Padding(
                            padding: EdgeInsets.only(
                              left: PillNavBar._gap * scale,
                            ),
                            child: Opacity(
                              opacity: t,
                              child: Text(
                                label,
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.clip,
                                style: TextStyle(
                                  fontSize: PillNavBar._fontSize * scale,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.1,
                                  color: fg,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
