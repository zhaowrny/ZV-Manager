import 'package:flutter/widgets.dart';

/// 响应式断点：以 Material 3 的窗口宽度类为基准。
///
/// - 手机：< 600dp，底部胶囊导航 + 单列内容；
/// - 平板 / 横屏宽屏：≥ 600dp，左侧 NavigationRail + 多列内容；
/// - 大屏：≥ 840dp，内容进一步分栏。
class Responsive {
  const Responsive._();

  /// 平板 / 宽屏断点（dp）。
  static const double tablet = 600;

  /// 大屏断点（dp）。
  static const double desktop = 840;

  /// 内容最大宽度：宽屏下限制正文区，避免一行文字过长影响阅读。
  static const double contentMaxWidth = 960;

  /// 当前是否为平板 / 宽屏。
  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= tablet;

  /// 当前是否为大屏。
  static bool isDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= desktop;

  /// 是否为横屏（以宽度大于高度为判据，比 orientation 枚举更稳）。
  static bool isLandscape(BuildContext context) {
    final s = MediaQuery.sizeOf(context);
    return s.width > s.height;
  }

  /// 把内容限制在 [contentMaxWidth] 内并在宽屏居中。
  /// 窄屏原样返回，不额外增加层级。
  static Widget centerContent(Widget child) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: contentMaxWidth),
        child: child,
      ),
    );
  }
}
