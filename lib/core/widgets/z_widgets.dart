import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show
        GlassButton,
        GlassButtonStyle,
        GlassIconButton,
        GlassMenu,
        GlassMenuItem,
        GlassSearchBar,
        GlassSegment,
        GlassSegmentedControl,
        GlassSwitch,
        GlassTextField,
        LiquidOval,
        LiquidRoundedRectangle,
        LiquidRoundedSuperellipse,
        LiquidVerticalRoundedSuperellipse;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../../providers/wallpaper_provider.dart';
import 'liquid_glass.dart';

/// ZL2 风格的通用视觉组件集合。
///
/// 设计要点（与 ZalithLauncher 保持一致的观感）：
/// - **分组圆角面板**：一组相关设置包在 18px 圆角容器里，行与行之间用极细
///   分隔线，而不是每行一张 Card。这样竖屏下信息密度更高、层级更清晰。
/// - **两行行样式**：左侧「粗标题 + 小字灰色说明」，右侧「当前值 / 控件 / 箭头」。
///   说明文字用较小字号 + 降低不透明度，形成明确的视觉主次。
/// - **圆形勾选钮**：开关不用 Material Switch，而用 46px 圆形按钮，
///   选中时绿底白勾（ZL2 的标志性元素）。
///
/// 所有组件都接受 [hasWallpaper]，在有自定义壁纸时自动切换为半透明深色
/// 浮层 + 白色文字，保证文字在任意背景下都能读清。

/// 全站强调色：开关/选中态/徽章统一使用。
/// 由 ThemeProvider 在切换主题配色时同步赋值，所有引用点自动跟随，无需逐处传参。
Color kZAccent = const Color(0xFF4CAF50);

/// 液态玻璃模式：由 GlassProvider 在开关切换时同步赋值。
///
/// 用全局变量而不是逐层传参，是因为它影响的是「所有 ZPanel / ZAppBar」这类
/// 底层组件，28 处调用点逐个加参数既容易漏，也把简单的事搞复杂了。
bool kZGlass = false;

/// 响应式液态玻璃开关作用域。
///
/// [kZGlass] 是供非 build 上下文读取的全局快照；但只在 build 里直接读全局变量
/// 的组件不会因开关切换而重建（例如 IndexedStack 里已挂载的页面）。
/// `MaterialApp.builder` 会按开关提供此作用域，组件用 [zGlassOf] 读取即可
/// 自动订阅变化，切换后立即刷新样式。
class ZGlassModeScope extends InheritedWidget {
  final bool enabled;

  const ZGlassModeScope(
      {super.key, required this.enabled, required super.child});

  static ZGlassModeScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ZGlassModeScope>();

  static bool of(BuildContext context) => maybeOf(context)?.enabled ?? kZGlass;

  @override
  bool updateShouldNotify(ZGlassModeScope oldWidget) =>
      oldWidget.enabled != enabled;
}

/// 读取当前液态玻璃开关并订阅其变化（须在 build 中调用）。
bool zGlassOf(BuildContext context) => ZGlassModeScope.of(context);

/// 是否有自定义壁纸（由 app.dart 在构建主题时同步赋值）。
/// 供弹窗、按钮等拿不到 ZStyle 的组件决定玻璃上的文字配色。
bool kZHasWallpaper = false;

/// ZL2 圆角：分组面板与内部行的圆角。
const double kZRadius = 18.0;

/// 标记子树已经位于一块玻璃表面上（玻璃弹窗 / 玻璃底部弹层内部）。
///
/// 处于该作用域内时：
/// - [ZPanel] 不再叠第二层 backdrop 采样，直接透出宿主玻璃（避免「玻璃叠玻璃」）；
/// - 按钮、开关等控件改用不带 backdrop 的高光拟玻璃样式。
class ZGlassScope extends InheritedWidget {
  const ZGlassScope({super.key, required super.child});

  static ZGlassScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ZGlassScope>();

  static bool isInside(BuildContext context) => maybeOf(context) != null;

  @override
  bool updateShouldNotify(ZGlassScope oldWidget) => false;
}

/// 分组面板的着色与文字色工具。
///
/// 把「有壁纸 / 无壁纸」两套配色集中在这里，避免每个页面各写一遍
/// `Colors.black.withValues(alpha: 0.45)` 之类的魔数。
class ZStyle {
  final bool hasWallpaper;
  final ColorScheme scheme;

  /// 液态玻璃开关快照（由 [ZStyle.of] 从作用域读取）。
  final bool? glass;

  const ZStyle({required this.hasWallpaper, required this.scheme, this.glass});

  bool get _glass => glass ?? kZGlass;

  /// 从 BuildContext 推导（需要外部传入 hasWallpaper）。
  factory ZStyle.of(BuildContext context, {required bool hasWallpaper}) =>
      ZStyle(
        hasWallpaper: hasWallpaper,
        scheme: Theme.of(context).colorScheme,
        glass: zGlassOf(context),
      );

  /// 面板底色。
  ///
  /// - 普通模式：有壁纸用半透明黑浮层，否则用主题低层容器色；
  /// - 液态玻璃：壁纸上用更透的深色玻璃（保证白字可读），无壁纸时用
  ///   半透明 surface —— 实际观感由 [ZPanel] 的模糊 + 高光渐变负责。
  Color get panelColor {
    if (_glass) {
      return hasWallpaper
          ? Colors.black.withValues(alpha: 0.30)
          : scheme.surface.withValues(alpha: 0.55);
    }
    return hasWallpaper
        ? Colors.black.withValues(alpha: 0.45)
        : scheme.surfaceContainerLow;
  }

  /// 主文字色。
  Color get titleColor => hasWallpaper ? Colors.white : scheme.onSurface;

  /// 次要说明文字色。
  Color get subColor => hasWallpaper
      ? Colors.white.withValues(alpha: 0.62)
      : scheme.onSurfaceVariant;

  /// 分隔线色。
  Color get dividerColor => hasWallpaper
      ? Colors.white.withValues(alpha: 0.10)
      : scheme.outlineVariant;

  /// 面板描边色：液态玻璃下是一圈高光边，普通模式仅用于在壁纸上勾出边界。
  Color get borderColor {
    if (_glass) {
      return hasWallpaper
          ? Colors.white.withValues(alpha: 0.34)
          : Colors.white.withValues(alpha: 0.65);
    }
    return Colors.white.withValues(alpha: 0.08);
  }
}

/// 分组面板：圆角容器 + 子行纵向排列。
///
/// 用法：把若干 [ZRow] 之间用 [ZDivider] 隔开后放进 children。
class ZPanel extends StatelessWidget {
  final List<Widget> children;
  final ZStyle style;

  const ZPanel({super.key, required this.style, required this.children});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(kZRadius);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );

    if (!zGlassOf(context)) {
      return Container(
        decoration: BoxDecoration(
          color: style.panelColor,
          borderRadius: radius,
          border: Border.all(color: style.borderColor, width: 1),
        ),
        child: content,
      );
    }

    // 已在玻璃弹窗/弹层内：不再叠第二层 backdrop 采样，直接透出宿主玻璃表面。
    if (ZGlassScope.maybeOf(context) != null) {
      return Padding(
        padding: const EdgeInsets.all(1),
        child: content,
      );
    }

    // 液态玻璃：阴影留在外侧，玻璃本体（折射/高光/裁切）交给 LiquidGlass，
    // 不再手写 BackdropFilter —— 否则会重复采样背景。
    final tint = style.panelColor;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: LiquidGlass(
        borderRadius: radius,
        tint: tint,
        quality: GlassQuality.premium,
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: content,
        ),
      ),
    );
  }
}

/// 面板内的行分隔线（左右各留 16 的缩进）。
class ZDivider extends StatelessWidget {
  final ZStyle style;
  const ZDivider({super.key, required this.style});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Divider(height: 1, thickness: 1, color: style.dividerColor),
    );
  }
}

/// 两行式设置行：粗标题 + 灰色说明 + 右侧值/控件/箭头。
///
/// - [onTap] 为空时整行不可点击（纯展示行），也不显示右侧箭头；
/// - [trailing] 与 [value] 可同时存在；都没有且 [onTap] 不为空时显示 chevron。
/// - [leading] 可选，用于在标题左侧放一个小图标（如日志文件行）。
class ZRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final ZStyle style;
  final Widget? leading;
  final Widget? trailing;
  final String? value;
  final VoidCallback? onTap;

  /// 标题用主题色的强调样式（如危险操作变红）。
  final Color? titleOverride;

  const ZRow({
    super.key,
    required this.title,
    required this.style,
    this.subtitle,
    this.leading,
    this.trailing,
    this.value,
    this.onTap,
    this.titleOverride,
  });

  @override
  Widget build(BuildContext context) {
    final showChevron = trailing == null && onTap != null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(kZRadius),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(
          children: [
            if (leading != null) ...[
              leading!,
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    S.t(title),
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: titleOverride ?? style.titleColor,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      S.t(subtitle!),
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: style.subColor,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (value != null) ...[
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  value!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 13, color: style.subColor),
                ),
              ),
            ],
            if (trailing != null) ...[
              const SizedBox(width: 10),
              trailing!,
            ] else if (showChevron) ...[
              const SizedBox(width: 4),
              Icon(Icons.chevron_right, size: 20, color: style.subColor),
            ],
          ],
        ),
      ),
    );
  }
}

/// ZL2 式圆形勾选开关：选中为绿底白勾，未选中为描边空心圆。
/// 胶囊开关：关闭时灰色轨道 + 白色圆滑块，开启时轨道变为当前主题强调色。
///
/// 参数与原 ZToggle 兼容（[size] 作为轨道高度基准、[borderColor] 作为关闭态
/// 轨道色），便于全站平滑替换。[enabled] 为 false 时置灰且不可点击，用于
/// 「跟随系统」开启时联动禁用「深色模式」。
class ZSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final double size;
  final Color? borderColor;
  final bool enabled;

  const ZSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.size = 46,
    this.borderColor,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final trackH = (size * 0.7).clamp(24.0, 32.0).toDouble();
    final trackW = trackH * 2.05;

    // 玻璃模式直接使用库的原生 GlassSwitch：滑块本身是一整块液态玻璃透镜，
    // 按下/长按/横向拖动会像 iOS 开关一样抬起并折射背景。
    if (zGlassOf(context)) {
      return GlassSwitch(
        value: value,
        onChanged: enabled ? onChanged : null,
        width: trackW,
        height: trackH,
        activeColor: kZAccent,
        inactiveColor: (borderColor ?? Colors.black).withValues(
          alpha: borderColor == null ? 0.30 : 0.22,
        ),
        quality: GlassQuality.premium,
      );
    }

    final offTrack =
        (borderColor ?? Theme.of(context).colorScheme.outlineVariant)
            .withValues(alpha: 0.32);
    final onTrack = enabled ? kZAccent : kZAccent.withValues(alpha: 0.4);
    final thumb = trackH - 6.0;
    return GestureDetector(
      onTap: enabled ? () => onChanged(!value) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: trackW,
        height: trackH,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(trackH / 2),
          color: value ? onTrack : offTrack,
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: thumb,
            height: thumb,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.18),
                  blurRadius: 2,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 圆形打勾标记：选中为实心圆底白勾，未选中为描边空心圆。
///
/// 与 [ZSwitch] 的滑块开关不同，它表达「选中 / 未选中」的标记语义，
/// 适用于二值状态、单选列表与多选列表。参数与 [ZSwitch] 兼容，
/// 便于直接替换；[enabled] 为 false 时置灰且不响应点击。
class ZCheck extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final double size;
  final Color? borderColor;
  final bool enabled;

  const ZCheck({
    super.key,
    required this.value,
    this.onChanged,
    this.size = 26,
    this.borderColor,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (zGlassOf(context)) {
      final active = value;
      final accent = enabled ? kZAccent : kZAccent.withValues(alpha: 0.45);
      final dark = theme.brightness == Brightness.dark;
      final lightSurface = !dark && !kZHasWallpaper;
      return GestureDetector(
        onTap: enabled && onChanged != null ? () => onChanged!(!value) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: active
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color.lerp(accent, Colors.white, 0.34)!,
                      accent.withValues(alpha: enabled ? 0.88 : 0.45),
                      Color.lerp(accent, Colors.black, 0.16)!,
                    ],
                  )
                : LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: lightSurface
                        ? [
                            Colors.white.withValues(alpha: 0.88),
                            theme.colorScheme.outlineVariant
                                .withValues(alpha: 0.22),
                          ]
                        : [
                            Colors.white.withValues(alpha: 0.32),
                            Colors.white.withValues(alpha: 0.08),
                          ],
                  ),
            border: Border.all(
              color: active
                  ? Colors.white.withValues(alpha: 0.55)
                  : (borderColor ??
                          (lightSurface
                              ? theme.colorScheme.outlineVariant
                              : Colors.white))
                      .withValues(alpha: lightSurface ? 0.65 : 0.45),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: active
                    ? accent.withValues(alpha: 0.35)
                    : Colors.black.withValues(alpha: 0.12),
                blurRadius: active ? 10 : 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: value
              ? Icon(Icons.check, size: size * 0.62, color: Colors.white)
              : null,
        ),
      );
    }
    final dim = (borderColor ?? Theme.of(context).colorScheme.outlineVariant)
        .withValues(alpha: 0.55);
    final accent = enabled ? kZAccent : kZAccent.withValues(alpha: 0.4);
    return GestureDetector(
      onTap: enabled && onChanged != null ? () => onChanged!(!value) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: value ? accent : Colors.transparent,
          border: Border.all(color: value ? accent : dim, width: 2),
        ),
        child: value
            ? Icon(Icons.check, size: size * 0.62, color: Colors.white)
            : null,
      ),
    );
  }
}

/// 圆形选择钮组：一组互斥选项，选中项显示绿底白勾，未选中显示图标。
///
/// 用于「亮色 / 暗色 / 跟随系统」这类三选一，也可复用到镜像线路等单选场景。
class ZSegmentedCircles<V> extends StatelessWidget {
  final List<ZCircleOption<V>> options;
  final V value;
  final ValueChanged<V> onChanged;
  final Color onSurface;
  final double size;

  const ZSegmentedCircles({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    required this.onSurface,
    this.size = 38,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final o in options)
          GestureDetector(
            onTap: () => onChanged(o.value),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: size,
              height: size,
              margin: const EdgeInsets.only(left: 6),
              decoration: zGlassOf(context)
                  ? BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: value == o.value
                          ? LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Color.lerp(kZAccent, Colors.white, 0.34)!,
                                kZAccent.withValues(alpha: 0.86),
                                Color.lerp(kZAccent, Colors.black, 0.16)!,
                              ],
                            )
                          : LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Colors.white.withValues(alpha: 0.30),
                                Colors.white.withValues(alpha: 0.06),
                              ],
                            ),
                      border: Border.all(
                        color: value == o.value
                            ? Colors.white.withValues(alpha: 0.55)
                            : Colors.white.withValues(alpha: 0.42),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: value == o.value
                              ? kZAccent.withValues(alpha: 0.34)
                              : Colors.black.withValues(alpha: 0.12),
                          blurRadius: value == o.value ? 10 : 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    )
                  : BoxDecoration(
                      shape: BoxShape.circle,
                      color: value == o.value ? kZAccent : Colors.transparent,
                      border: Border.all(
                        color: value == o.value
                            ? kZAccent
                            : onSurface.withValues(alpha: 0.35),
                        width: 2,
                      ),
                    ),
              child: Icon(
                value == o.value ? Icons.check : o.icon,
                size: size * 0.53,
                color: value == o.value
                    ? Colors.white
                    : onSurface.withValues(alpha: 0.7),
              ),
            ),
          ),
      ],
    );
  }
}

/// [ZSegmentedCircles] 的单个选项描述。
class ZCircleOption<V> {
  final V value;
  final IconData icon;
  const ZCircleOption({required this.value, required this.icon});
}

/// 小块状态胶囊（在线/离线、下载状态等），比 Chip 更紧凑。
class ZBadge extends StatelessWidget {
  final String label;
  final Color color;
  final bool outlined;
  const ZBadge({
    super.key,
    required this.label,
    required this.color,
    this.outlined = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(20),
        border:
            outlined ? Border.all(color: color.withValues(alpha: 0.28)) : null,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          height: 1.3,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

/// ZL2 风格的弹层/列表行：左侧彩色图标块 + 粗标题 + 可选说明 + 右侧控件/箭头。
///
/// 用于替换旧式 [ListTile]（底部弹层、对话框、详情页头部、依赖列表等）：
/// - [icon] + [iconColor] 决定左侧圆角图标块（默认绿色，危险操作用红色）；
/// - [subtitleMono] 让说明文字用等宽字体（如命令、文件名）；
/// - 有 [onTap] 且无 [trailing] 时显示右侧 chevron；[danger] 让标题与图标变红。
class ZSheetRow extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String title;
  final String? subtitle;
  final bool subtitleMono;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;

  const ZSheetRow({
    super.key,
    required this.icon,
    this.iconColor,
    required this.title,
    this.subtitle,
    this.subtitleMono = false,
    this.trailing,
    this.onTap,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = danger ? Colors.red : (iconColor ?? kZAccent);
    final showChevron = trailing == null && onTap != null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 20, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    S.t(title),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: danger ? Colors.red : scheme.onSurface,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      S.t(subtitle!),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        fontFamily: subtitleMono ? 'monospace' : null,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              trailing!,
            ] else if (showChevron) ...[
              const SizedBox(width: 4),
              Icon(Icons.chevron_right,
                  size: 20, color: scheme.onSurfaceVariant),
            ],
          ],
        ),
      ),
    );
  }
}

/// ZL2 风格的沉浸式 AppBar。
///
/// 全局 [appBarTheme] 已把底色设为透明，这里再统一处理「前景色」与「状态栏」，
/// 避免两类问题：
/// 1. 有壁纸时顶栏文字/图标仍是深色 → 看不清；
/// 2. 切页时顶栏在「白不透明 ↔ 透明」之间跳变 → 视觉闪烁。
///
/// 有自定义壁纸时：标题/图标转白、状态栏图标转浅色；无壁纸时跟随主题。
/// 接受与 [AppBar] 同名的常用参数，可直接替换页面里的 `AppBar(`，无需改动其余代码。
class ZAppBar extends StatelessWidget implements PreferredSizeWidget {
  final Widget? title;
  final String? subtitle;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final Widget? leading;
  final bool automaticallyImplyLeading;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final SystemUiOverlayStyle? systemOverlayStyle;
  final double? elevation;
  final double? scrolledUnderElevation;

  const ZAppBar({
    super.key,
    this.title,
    this.subtitle,
    this.actions,
    this.bottom,
    this.leading,
    this.automaticallyImplyLeading = true,
    this.backgroundColor,
    this.foregroundColor,
    this.systemOverlayStyle,
    this.elevation,
    this.scrolledUnderElevation,
  });

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final hasWallpaper = context.watch<WallpaperProvider>().hasWallpaper;
    final titleWidget = (subtitle == null || subtitle!.isEmpty)
        ? title
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (title != null) title!,
              const SizedBox(height: 2),
              Text(
                subtitle!,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.2,
                  color: hasWallpaper
                      ? Colors.white.withValues(alpha: 0.72)
                      : Theme.of(context).hintColor,
                ),
              ),
            ],
          );
    final appBar = AppBar(
      leading: leading,
      automaticallyImplyLeading: automaticallyImplyLeading,
      title: titleWidget,
      actions: actions,
      bottom: bottom,
      elevation: elevation ?? 0,
      scrolledUnderElevation: scrolledUnderElevation ?? 0,
      backgroundColor: backgroundColor ??
          (zGlassOf(context)
              ? Colors.transparent // 液态玻璃：染色交给 LiquidGlass 光学层
              : (hasWallpaper ? Colors.transparent : null)),
      foregroundColor: foregroundColor ?? (hasWallpaper ? Colors.white : null),
      systemOverlayStyle: systemOverlayStyle ??
          (hasWallpaper
              ? const SystemUiOverlayStyle(
                  statusBarColor: Colors.transparent,
                  statusBarIconBrightness: Brightness.light,
                  statusBarBrightness: Brightness.dark,
                )
              : null),
    );

    // 液态玻璃：顶栏是通栏矩形，圆角传 0；折射/边缘高光由 LiquidGlass 负责，
    // 内容从玻璃下滚过时底边折射才看得出来。顶栏固定不动，用 premium 档。
    if (!zGlassOf(context)) return appBar;
    final glassTint = hasWallpaper
        ? Colors.black.withValues(alpha: 0.24)
        : Theme.of(context).colorScheme.surface.withValues(alpha: 0.5);
    return LiquidGlass(
      borderRadius: BorderRadius.zero,
      tint: glassTint,
      quality: GlassQuality.premium,
      child: appBar,
    );
  }
}

// ==================== 液态玻璃控件 ====================

/// 玻璃风格的按钮：玻璃模式下是带高光渐变与描边的拟玻璃胶囊，
/// 普通模式下退回与原先一致的 Material 按钮。
enum ZButtonKind { primary, tonal, outline }

/// 弹窗 / 弹层操作按钮的统一尺寸：取消（outline）与确认（primary）共用，
/// 保证两种样式并排时高度与最小宽度一致。
const double kZDialogActionHeight = 40;
const double kZDialogActionMinWidth = 92;
const EdgeInsets kZDialogActionPadding = EdgeInsets.symmetric(horizontal: 18);

class ZButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final Widget? child;
  final Widget? icon;
  final ZButtonKind kind;
  final Color? color;
  final EdgeInsetsGeometry? padding;
  final double? height;
  final double? minWidth;

  const ZButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.kind = ZButtonKind.primary,
    this.color,
    this.padding,
    this.height,
    this.minWidth,
  }) : icon = null;

  const ZButton.tonal({
    super.key,
    required this.onPressed,
    required this.child,
    this.color,
    this.padding,
    this.height,
    this.minWidth,
  })  : kind = ZButtonKind.tonal,
        icon = null;

  const ZButton.outline({
    super.key,
    required this.onPressed,
    required this.child,
    this.color,
    this.padding,
    this.height,
    this.minWidth,
  })  : kind = ZButtonKind.outline,
        icon = null;

  const ZButton.icon({
    super.key,
    required this.onPressed,
    required this.icon,
    required Widget label,
    this.kind = ZButtonKind.primary,
    this.color,
    this.padding,
    this.height,
    this.minWidth,
  }) : child = label;

  const ZButton.outlineIcon({
    super.key,
    required this.onPressed,
    required this.icon,
    required Widget label,
    this.color,
    this.padding,
    this.height,
    this.minWidth,
  })  : kind = ZButtonKind.outline,
        child = label;

  Widget _content(Color fg) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          IconTheme.merge(
            data: IconThemeData(size: 18, color: fg),
            child: icon!,
          ),
          const SizedBox(width: 8),
        ],
        DefaultTextStyle.merge(
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
            color: fg,
          ),
          child: child ?? const SizedBox.shrink(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final disabled = onPressed == null;

    if (!zGlassOf(context)) {
      final minSize = (height == null && minWidth == null)
          ? null
          : Size(minWidth ?? 0, height ?? 0);
      if (kind == ZButtonKind.outline) {
        return OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            padding: padding,
            minimumSize: minSize,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            side: color == null ? null : BorderSide(color: color!),
          ),
          child: _content(color ?? scheme.primary),
        );
      }
      if (kind == ZButtonKind.tonal) {
        return FilledButton.tonal(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            padding: padding,
            minimumSize: minSize,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: _content(color ?? scheme.onSecondaryContainer),
        );
      }
      return FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: color,
          padding: padding,
          minimumSize: minSize,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: _content(Colors.white),
      );
    }

    final inGlass = ZGlassScope.isInside(context);
    final onWallpaper = !inGlass && kZHasWallpaper;
    final base = color ?? kZAccent;

    // 使用库的 GlassButton：真正的玻璃 shader 表面 + Apple 的按压膨胀/拖拽
    // 弹性 + 触碰光晕，而不是自绘渐变。
    final GlassButtonStyle gStyle;
    Color? tint;
    final Color fg;
    switch (kind) {
      case ZButtonKind.primary:
        gStyle = GlassButtonStyle.prominent;
        tint = base;
        fg = base.computeLuminance() > 0.55 ? Colors.black : Colors.white;
      case ZButtonKind.tonal:
        gStyle = GlassButtonStyle.filled;
        tint = base.withValues(alpha: 0.38);
        fg = onWallpaper ? Colors.white : scheme.onSurface;
      case ZButtonKind.outline:
        gStyle = GlassButtonStyle.clear;
        tint = color?.withValues(alpha: 0.25);
        fg = onWallpaper ? Colors.white : (color ?? scheme.primary);
    }

    final button = GlassButton.custom(
      onTap: onPressed ?? () {},
      enabled: !disabled,
      height: height ?? 48,
      shape: const LiquidRoundedSuperellipse(borderRadius: 1000),
      style: gStyle,
      tintColor: tint,
      quality: GlassQuality.premium,
      useOwnLayer: true,
      child: Padding(
        padding:
            padding ?? EdgeInsets.symmetric(horizontal: icon != null ? 18 : 22),
        child: _content(fg),
      ),
    );
    if (minWidth == null) return button;
    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: minWidth!),
      child: button,
    );
  }
}

/// 玻璃图标按钮：直接转发到库的 [GlassIconButton]，不再手绘玻璃特效。
/// 非玻璃模式回退到普通 [IconButton]。
class ZIconButton extends StatelessWidget {
  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? color;
  final double? iconSize;
  final VisualDensity? visualDensity;
  final double size;
  final bool filled;

  const ZIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.color,
    this.iconSize,
    this.visualDensity,
    this.size = 40,
  }) : filled = false;

  const ZIconButton.filled({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.color,
    this.iconSize,
    this.visualDensity,
    this.size = 42,
  }) : filled = true;

  @override
  Widget build(BuildContext context) {
    if (!zGlassOf(context)) {
      if (filled) {
        return IconButton.filled(
          icon: icon,
          onPressed: onPressed,
          tooltip: tooltip,
          iconSize: iconSize,
          color: color,
        );
      }
      return IconButton(
        icon: icon,
        onPressed: onPressed,
        tooltip: tooltip,
        iconSize: iconSize,
        color: color,
        visualDensity: visualDensity,
      );
    }

    final theme = Theme.of(context);
    final base = color ?? kZAccent;
    final Color resolvedIconColor;
    if (filled) {
      resolvedIconColor =
          base.computeLuminance() > 0.55 ? Colors.black : Colors.white;
    } else {
      resolvedIconColor =
          color ?? IconTheme.of(context).color ?? theme.colorScheme.onSurface;
    }

    final button = GlassIconButton(
      icon: icon,
      onPressed: onPressed,
      size: size,
      iconSize: iconSize,
      iconColor: resolvedIconColor,
      style: filled ? GlassButtonStyle.prominent : GlassButtonStyle.clear,
      tintColor: filled ? base : null,
      useOwnLayer: true,
      quality: GlassQuality.premium,
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

// ==================== 弹出菜单 ====================

/// 弹出菜单项描述。
class ZMenuItem {
  final String title;
  final Widget? icon;
  final bool destructive;
  final bool selected;
  final VoidCallback onTap;

  const ZMenuItem({
    required this.title,
    required this.onTap,
    this.icon,
    this.destructive = false,
    this.selected = false,
  });
}

/// 玻璃弹出菜单：玻璃模式直接用库的 [GlassMenu]（从触发器位置形变展开），
/// 非玻璃模式退回 Material [PopupMenuButton]。
class ZMenuButton extends StatelessWidget {
  final Widget trigger;
  final String tooltip;
  final List<ZMenuItem> items;
  final double menuWidth;

  const ZMenuButton({
    super.key,
    required this.trigger,
    required this.tooltip,
    required this.items,
    this.menuWidth = 200,
  });

  @override
  Widget build(BuildContext context) {
    if (!zGlassOf(context)) {
      return PopupMenuButton<int>(
        tooltip: tooltip,
        icon: trigger,
        onSelected: (i) => items[i].onTap(),
        itemBuilder: (_) => [
          for (var i = 0; i < items.length; i++)
            PopupMenuItem<int>(
              value: i,
              height: 44,
              child: Row(
                children: [
                  if (items[i].icon != null) ...[
                    IconTheme.merge(
                      data: IconThemeData(
                        size: 19,
                        color: items[i].destructive
                            ? Theme.of(context).colorScheme.error
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      child: items[i].icon!,
                    ),
                    const SizedBox(width: 12),
                  ],
                  Text(
                    items[i].title,
                    style: TextStyle(
                      fontWeight: items[i].selected ? FontWeight.w700 : null,
                      color: items[i].destructive
                          ? Theme.of(context).colorScheme.error
                          : null,
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }

    return GlassMenu(
      trigger: trigger,
      semanticLabel: tooltip,
      menuWidth: menuWidth,
      maxStackHeight: 360,
      quality: GlassQuality.premium,
      items: [
        for (final item in items)
          GlassMenuItem(
            title: item.title,
            icon: item.icon,
            isDestructive: item.destructive,
            isSelected: item.selected,
            onTap: item.onTap,
          ),
      ],
    );
  }
}

// ==================== 下拉选择框 ====================

/// 下拉选择项。
class ZSelectOption<V> {
  final V value;
  final String label;

  const ZSelectOption({required this.value, required this.label});
}

/// 下拉选择框：玻璃模式下触发器是 [GlassButton] 玻璃胶囊，点击后由 [GlassMenu]
/// 形变展开玻璃菜单；关闭玻璃时退回 Material [DropdownButton]。
/// 传入 [manualLabel] + [onManualInput] 可在菜单末尾追加自定义入口（如手动输入）。
class ZDropdown<V> extends StatelessWidget {
  final V? value;
  final List<ZSelectOption<V>> options;
  final ValueChanged<V?> onChanged;
  final String? hint;

  /// 非 expanded 模式下的固定宽度；expanded 模式自动占满父级（放进 Expanded）。
  final double width;
  final bool expanded;
  final double height;
  final double? menuWidth;
  final IconData? leadingIcon;
  final String? manualLabel;
  final VoidCallback? onManualInput;

  const ZDropdown({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.hint,
    this.width = 132,
    this.expanded = false,
    this.height = 44,
    this.menuWidth,
    this.leadingIcon,
    this.manualLabel,
    this.onManualInput,
  });

  List<_ZDropdownEntry<V>> _entries() => [
        // 手动输入入口固定放在列表最上面，方便直接自定义版本号。
        if (manualLabel != null && onManualInput != null)
          _ZDropdownEntry<V>(label: manualLabel!, manual: true),
        for (final o in options)
          _ZDropdownEntry<V>(value: o.value, label: o.label),
      ];

  void _handleEntry(_ZDropdownEntry<V>? entry) {
    if (entry == null) return;
    if (entry.manual) {
      onManualInput?.call();
    } else {
      onChanged(entry.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final glass = zGlassOf(context);
    final entries = _entries();

    _ZDropdownEntry<V>? selected;
    for (final e in entries) {
      if (!e.manual && e.value == value) {
        selected = e;
        break;
      }
    }
    // 当前值不在候选里（例如手动输入的自定义版本）也补一个条目，避免显示成 hint。
    if (selected == null && value != null) {
      selected = _ZDropdownEntry<V>(value: value, label: '$value');
      entries.insert(0, selected);
    }

    if (!glass) {
      final items = [
        for (final e in entries)
          DropdownMenuItem<_ZDropdownEntry<V>>(
            value: e,
            child: Text(e.label, overflow: TextOverflow.ellipsis),
          ),
      ];
      if (expanded) {
        return InputDecorator(
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<_ZDropdownEntry<V>>(
              value: selected,
              isDense: true,
              isExpanded: true,
              hint: hint == null
                  ? null
                  : Text(hint!, overflow: TextOverflow.ellipsis),
              items: items,
              onChanged: _handleEntry,
            ),
          ),
        );
      }
      return SizedBox(
        width: width,
        child: DropdownButtonHideUnderline(
          child: DropdownButton<_ZDropdownEntry<V>>(
            value: selected,
            isExpanded: true,
            hint: hint == null
                ? null
                : Text(hint!, overflow: TextOverflow.ellipsis),
            items: items,
            onChanged: _handleEntry,
          ),
        ),
      );
    }

    final scheme = Theme.of(context).colorScheme;
    final fg = kZHasWallpaper ? Colors.white : scheme.onSurface;
    final current = selected;
    final label = current?.label ?? hint ?? '';
    final isHint = current == null;

    Widget buildMenu(double triggerWidth) {
      final effectiveMenuWidth = menuWidth ??
          (expanded ? (triggerWidth < 168 ? 168 : triggerWidth) : 190);
      return GlassMenu(
        triggerBuilder: (ctx, toggleMenu) => GlassButton.custom(
          onTap: toggleMenu,
          width: triggerWidth,
          height: height,
          shape: LiquidRoundedSuperellipse(borderRadius: height / 2),
          style: GlassButtonStyle.filled,
          quality: GlassQuality.premium,
          useOwnLayer: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                if (leadingIcon != null) ...[
                  Icon(leadingIcon, size: 18, color: fg),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: isHint ? fg.withValues(alpha: 0.62) : fg,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.expand_more_rounded,
                  size: 20,
                  color: fg.withValues(alpha: 0.78),
                ),
              ],
            ),
          ),
        ),
        semanticLabel: hint ?? label,
        menuWidth: effectiveMenuWidth,
        maxStackHeight: 340,
        quality: GlassQuality.premium,
        items: [
          // 手动输入入口固定放在展开列表最上面。
          if (manualLabel != null && onManualInput != null)
            GlassMenuItem(
              title: manualLabel!,
              icon: const Icon(Icons.edit_outlined, size: 20),
              onTap: onManualInput!,
            ),
          for (final o in options)
            GlassMenuItem(
              title: o.label,
              isSelected: o.value == value,
              onTap: () => onChanged(o.value),
            ),
        ],
      );
    }

    if (expanded) {
      return LayoutBuilder(
        builder: (context, constraints) => buildMenu(constraints.maxWidth),
      );
    }
    return buildMenu(width);
  }
}

class _ZDropdownEntry<V> {
  final V? value;
  final String label;
  final bool manual;

  const _ZDropdownEntry({
    this.value,
    required this.label,
    this.manual = false,
  });
}

// ==================== 液态玻璃输入 / 分段控件 ====================

/// 输入框长按时的标准操作菜单（复制 / 粘贴 / 全选）。
///
/// 不用库的 `GlassEditMenu.adaptiveBuilder`：它在 Android 上会弹出全屏
/// 半透明玻璃遮罩，异常时无法关闭；也不传 null（那样会直接没有菜单）。
Widget zDefaultContextMenu(
  BuildContext context,
  EditableTextState editableTextState,
) =>
    AdaptiveTextSelectionToolbar.editableText(
      editableTextState: editableTextState,
    );

/// 文本框：玻璃模式直接用库的 [GlassTextField]，普通模式退回 Material [TextField]。
/// 调用方无需关心当前是否开启液态玻璃。
class ZTextField extends StatelessWidget {
  final TextEditingController? controller;
  final bool autofocus;
  final bool obscureText;
  final String? placeholder;
  final TextStyle? placeholderStyle;
  final TextStyle? textStyle;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final int? minLines;
  final int? maxLines;
  final TextAlign textAlign;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final VoidCallback? onSuffixTap;
  final EdgeInsetsGeometry? padding;
  final double? height;
  final double radius;

  const ZTextField({
    super.key,
    this.controller,
    this.autofocus = false,
    this.obscureText = false,
    this.placeholder,
    this.placeholderStyle,
    this.textStyle,
    this.keyboardType,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.minLines,
    this.maxLines,
    this.textAlign = TextAlign.start,
    this.prefixIcon,
    this.suffixIcon,
    this.onSuffixTap,
    this.padding,
    this.height,
    this.radius = 12,
  });

  @override
  Widget build(BuildContext context) {
    if (zGlassOf(context)) {
      return GlassTextField(
        controller: controller,
        autofocus: autofocus,
        obscureText: obscureText,
        placeholder: placeholder,
        placeholderStyle: placeholderStyle,
        textStyle: textStyle,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        minLines: minLines,
        maxLines: maxLines ?? 1,
        textAlign: textAlign,
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon,
        onSuffixTap: onSuffixTap,
        padding: padding ??
            const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
        height: height,
        shape: LiquidRoundedRectangle(borderRadius: radius),
        useOwnLayer: true,
        quality: GlassQuality.premium,
        contextMenuBuilder: zDefaultContextMenu,
        magnifierConfiguration: TextMagnifierConfiguration.disabled,
      );
    }

    final scheme = Theme.of(context).colorScheme;
    final field = TextField(
      controller: controller,
      autofocus: autofocus,
      obscureText: obscureText,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      minLines: minLines,
      maxLines: maxLines ?? 1,
      textAlign: textAlign,
      style: textStyle,
      decoration: InputDecoration(
        hintText: placeholder,
        hintStyle: placeholderStyle,
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon == null
            ? null
            : (onSuffixTap == null
                ? suffixIcon
                : GestureDetector(onTap: onSuffixTap, child: suffixIcon)),
        isDense: height != null,
        contentPadding: padding ??
            EdgeInsets.symmetric(
              horizontal: 14,
              vertical: height == null ? 12 : 10,
            ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
      ),
    );
    if (height == null) return field;
    return SizedBox(height: height, child: field);
  }
}

/// 搜索框：玻璃模式直接用库的 [GlassSearchBar]，普通模式退回圆角填充样式。
class ZSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final String placeholder;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  const ZSearchBar({
    super.key,
    required this.controller,
    required this.placeholder,
    this.onChanged,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    if (zGlassOf(context)) {
      return GlassSearchBar(
        controller: controller,
        placeholder: placeholder,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        useOwnLayer: true,
        quality: GlassQuality.premium,
        contextMenuBuilder: zDefaultContextMenu,
        magnifierConfiguration: TextMagnifierConfiguration.disabled,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          Icon(Icons.search, size: 20, color: scheme.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              decoration: InputDecoration(
                hintText: placeholder,
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 分段选择项。
class ZSegmentOption<V> {
  final V value;
  final String label;
  final Widget? icon;

  const ZSegmentOption({required this.value, required this.label, this.icon});
}

/// 分段切换条：玻璃模式用库的 [GlassSegmentedControl]，
/// 普通模式退回 Material [SegmentedButton]。
class ZSegmentedControl<V> extends StatelessWidget {
  final List<ZSegmentOption<V>> segments;
  final V selected;
  final ValueChanged<V> onChanged;
  final double height;
  final TextStyle? textStyle;

  const ZSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.height = 44,
    this.textStyle,
  });

  @override
  Widget build(BuildContext context) {
    if (!zGlassOf(context)) {
      return SegmentedButton<V>(
        segments: [
          for (final s in segments)
            ButtonSegment<V>(
              value: s.value,
              label: Text(s.label),
              icon: s.icon,
            ),
        ],
        selected: {selected},
        showSelectedIcon: false,
        onSelectionChanged: (selection) => onChanged(selection.first),
        style: SegmentedButton.styleFrom(
          visualDensity: VisualDensity.compact,
          textStyle: textStyle,
        ),
      );
    }
    final index = segments.indexWhere((s) => s.value == selected);
    return GlassSegmentedControl(
      segments: [
        for (final s in segments) GlassSegment(label: s.label, icon: s.icon),
      ],
      selectedIndex: index < 0 ? 0 : index,
      onSegmentSelected: (i) => onChanged(segments[i].value),
      height: height,
      useOwnLayer: true,
      quality: GlassQuality.premium,
      selectedTextStyle: textStyle,
      unselectedTextStyle: textStyle,
    );
  }
}

/// 液态玻璃悬浮按钮（FAB）：圆形图标按钮或带文字的胶囊按钮。
class ZFab extends StatelessWidget {
  final VoidCallback? onPressed;
  final Widget icon;
  final Widget? label;
  final String? tooltip;
  final Color? color;

  const ZFab({
    super.key,
    required this.onPressed,
    required this.icon,
    this.label,
    this.tooltip,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    if (!zGlassOf(context)) {
      if (label == null) {
        return FloatingActionButton(
          onPressed: onPressed,
          tooltip: tooltip,
          child: icon,
        );
      }
      return FloatingActionButton.extended(
        onPressed: onPressed,
        tooltip: tooltip,
        icon: icon,
        label: label!,
      );
    }

    final base = color ?? kZAccent;
    final fg = base.computeLuminance() > 0.55 ? Colors.black : Colors.white;
    final Widget body = Padding(
      padding: EdgeInsets.symmetric(horizontal: label == null ? 16 : 20),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconTheme.merge(
            data: IconThemeData(color: fg, size: 24),
            child: icon,
          ),
          if (label != null) ...[
            const SizedBox(width: 8),
            DefaultTextStyle.merge(
              style: TextStyle(
                color: fg,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
              child: label!,
            ),
          ],
        ],
      ),
    );

    Widget fab = GlassButton.custom(
      onTap: onPressed ?? () {},
      enabled: onPressed != null,
      width: label == null ? 56 : null,
      height: 56,
      shape: label == null
          ? const LiquidOval()
          : const LiquidRoundedSuperellipse(borderRadius: 1000),
      style: GlassButtonStyle.prominent,
      tintColor: base,
      quality: GlassQuality.premium,
      useOwnLayer: true,
      child: body,
    );
    if (tooltip != null) {
      fab = Tooltip(message: tooltip!, child: fab);
    }
    return fab;
  }
}

/// 玻璃弹窗表面：替代自定义的 `Dialog(child: ...)`。
class ZDialogSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsets? insetPadding;
  final double radius;
  final Color? tint;

  const ZDialogSurface({
    super.key,
    required this.child,
    this.insetPadding,
    this.radius = 28,
    this.tint,
  });

  @override
  Widget build(BuildContext context) {
    if (!zGlassOf(context)) {
      return Dialog(
        insetPadding: insetPadding,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
        child: child,
      );
    }
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: insetPadding ??
          const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: LiquidGlass(
          borderRadius: BorderRadius.circular(radius),
          tint: tint,
          quality: GlassQuality.premium,
          child: ZGlassScope(child: child),
        ),
      ),
    );
  }
}

/// 玻璃确认/提示弹窗：即原 `AlertDialog` 的玻璃版（参数保持兼容）。
class ZDialog extends StatelessWidget {
  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final EdgeInsetsGeometry? titlePadding;
  final EdgeInsetsGeometry? contentPadding;
  final EdgeInsetsGeometry? actionsPadding;
  final EdgeInsets? insetPadding;
  final MainAxisAlignment? actionsAlignment;
  final bool scrollable;

  const ZDialog({
    super.key,
    this.title,
    this.content,
    this.actions,
    this.titlePadding,
    this.contentPadding,
    this.actionsPadding,
    this.insetPadding,
    this.actionsAlignment,
    this.scrollable = false,
  });

  @override
  Widget build(BuildContext context) {
    if (!zGlassOf(context)) {
      return AlertDialog(
        title: title,
        content: content,
        actions: actions,
        titlePadding: titlePadding,
        contentPadding: contentPadding,
        actionsPadding: actionsPadding,
        insetPadding: insetPadding ??
            const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
        actionsAlignment: actionsAlignment,
        scrollable: scrollable,
      );
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasTitle = title != null;
    final hasContent = content != null;
    final hasActions = actions != null && actions!.isNotEmpty;

    Widget body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasTitle)
          Padding(
            padding: titlePadding ??
                EdgeInsets.fromLTRB(24, 22, 24, hasContent ? 12 : 22),
            child: DefaultTextStyle.merge(
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
              child: title!,
            ),
          ),
        if (hasContent)
          Flexible(
            child: Padding(
              padding: contentPadding ??
                  EdgeInsets.fromLTRB(24, hasTitle ? 0 : 22, 24, 8),
              child: DefaultTextStyle.merge(
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.5,
                  color: scheme.onSurfaceVariant,
                ),
                child: scrollable
                    ? SingleChildScrollView(child: content)
                    : content!,
              ),
            ),
          ),
        if (hasActions)
          Padding(
            padding: actionsPadding ?? const EdgeInsets.fromLTRB(24, 8, 24, 18),
            child: OverflowBar(
              alignment: actionsAlignment ?? MainAxisAlignment.end,
              overflowAlignment: OverflowBarAlignment.end,
              spacing: 8,
              overflowSpacing: 8,
              children: actions!,
            ),
          ),
      ],
    );

    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: insetPadding ??
          const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 520),
        child: LiquidGlass(
          borderRadius: BorderRadius.circular(28),
          quality: GlassQuality.premium,
          child: ZGlassScope(child: body),
        ),
      ),
    );
  }
}

/// 玻璃底部弹层：普通模式下等价于原 `showZSheet`，
/// 玻璃模式下把整个弹层变成顶部圆角的玻璃表面，内部 ZPanel 自动透明化。
Future<R?> showZSheet<R>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool showDragHandle = false,
  bool enableDrag = true,
  Color? backgroundColor,
  ShapeBorder? shape,
}) {
  if (!zGlassOf(context)) {
    return showModalBottomSheet<R>(
      context: context,
      isScrollControlled: isScrollControlled,
      showDragHandle: showDragHandle,
      enableDrag: enableDrag,
      backgroundColor: backgroundColor,
      shape: shape,
      builder: builder,
    );
  }
  return showModalBottomSheet<R>(
    context: context,
    isScrollControlled: isScrollControlled,
    showDragHandle: showDragHandle,
    enableDrag: enableDrag,
    backgroundColor: Colors.transparent,
    elevation: 0,
    shape: shape,
    builder: (ctx) => LiquidGlass(
      shape: const LiquidVerticalRoundedSuperellipse(
        topRadius: 28,
        bottomRadius: 0,
      ),
      quality: GlassQuality.premium,
      child: ZGlassScope(child: builder(ctx)),
    ),
  );
}
