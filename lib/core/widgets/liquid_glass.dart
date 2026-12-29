import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

export 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassQuality;

/// 全站液态玻璃表面（基于 `liquid_glass_widgets` 的 fragment shader）。
///
/// 旧实现只是在 `BackdropFilter` 高斯模糊上叠渐变/描边，没有折射；
/// 现在由库负责圆角裁切、背景采样、边缘折射、色散与镜面高光，
/// 调用方**不要再自己包 `BackdropFilter`**，否则会重复采样背景浪费 GPU。
///
/// 质量档位：全站统一用最高画质 [GlassQuality.premium]（Impeller 下完整折射 +
/// 色散 + 霜化），非 Impeller 后端（Skia / Web / 旧 Android）库会自动降级；
/// `LiquidGlassWidgets.wrap(adaptiveQuality: true)` 仍会在弱机上兜底降档。
///
/// **放在 ListView / GridView 里时必须给列表设 `addRepaintBoundaries: false`**：
/// 列表默认会给每个 item 自动包一层 RepaintBoundary，滚动收尾时该独立图层里的
/// backdrop 采样拿不到真实背景，玻璃会短暂退化成纯染色面板（约半秒后恢复）。
class LiquidGlass extends StatelessWidget {
  final Widget child;

  /// 圆角；四个角传 `BorderRadius.zero` 表示直角（通栏顶栏）。
  final BorderRadius borderRadius;

  /// 玻璃染色底色（来自 `ZStyle.panelColor`）。
  ///
  /// 传 null 时使用库校准的 iOS 27 中性玻璃色（随亮/暗主题变化），
  /// 适合弹窗、弹层这类需要保持系统配色的表面。
  final Color? tint;

  /// 自定义形状（例如 `LiquidOval()` 做圆形按钮、
  /// `LiquidVerticalRoundedSuperellipse` 做顶部圆角的底部弹层）。
  /// 传入时覆盖 [borderRadius]。
  final LiquidShape? shape;

  /// 渲染档位，默认 [GlassQuality.premium]。
  final GlassQuality quality;

  const LiquidGlass({
    super.key,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.tint,
    this.shape,
    this.quality = GlassQuality.premium,
  });

  LiquidShape get _shape {
    if (shape != null) return shape!;
    final r = borderRadius.topLeft.x;
    if (r <= 0) return const LiquidRoundedRectangle(borderRadius: 0);
    return LiquidRoundedSuperellipse(borderRadius: r);
  }

  @override
  Widget build(BuildContext context) {
    // 用库校准过的 iOS 27 预设（厚度/折射/霜化/边缘高光），有 tint 时换成
    // 应用自己的面板色，保证明暗两种主题下观感与库的标定一致。
    var settings = LiquidGlassSettings.ios27(context).copyWith(
      chromaticAberration: 0.03,
    );
    if (tint != null) {
      settings = settings.copyWith(glassColor: tint);
    }
    return AdaptiveGlass(
      shape: _shape,
      settings: settings,
      quality: quality,
      useOwnLayer: true,
      child: child,
    );
  }
}
