import 'package:flutter/material.dart';

/// 高保真液态玻璃壳。
///
/// 与早期「BackdropFilter 模糊 + 一条斜高光」不同，这里叠加了液态玻璃的
/// 几个标志性光学层：
///  1. 玻璃体渐变 —— 左上略亮、右下略暗，形成通透的厚度感；
///  2. 顶部入射光 —— 从顶边向下渐隐的柔和亮带，模拟光从上方入射；
///  3. 边缘透镜聚光 —— 沿圆角描一圈扫角渐变描边（有亮有暗），
///     这是「厚玻璃边缘聚光」最标志性的观感；
///  4. 内侧厚度暗边 —— 让玻璃看起来有实体厚度而非一张半透明纸；
///  5. 流动高光 —— 首帧一次性斜向扫过，模拟光泽流动。
///
/// 背景模糊由调用方的 BackdropFilter 负责；本组件只绘制玻璃自身的光学层，
/// 因此可安全复用在面板、顶栏、底栏等任意位置，全部使用 Flutter 稳定 API。
class LiquidGlass extends StatefulWidget {
  final Widget child;
  final BorderRadius borderRadius;

  /// 玻璃染色底色（来自 ZStyle.panelColor）。
  final Color tint;

  /// 边缘高光基色（通常来自 ZStyle.borderColor）。
  final Color edgeColor;

  /// 是否播放一次入场流动高光。
  final bool animateSheen;

  const LiquidGlass({
    super.key,
    required this.child,
    required this.borderRadius,
    required this.tint,
    required this.edgeColor,
    this.animateSheen = true,
  });

  @override
  State<LiquidGlass> createState() => _LiquidGlassState();
}

class _LiquidGlassState extends State<LiquidGlass>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  @override
  void initState() {
    super.initState();
    if (widget.animateSheen) {
      _ctrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1100),
      )..forward();
    }
  }

  @override
  void didUpdateWidget(LiquidGlass oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animateSheen && !oldWidget.animateSheen) {
      _ctrl ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1100),
      );
      _ctrl!.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sheen = _ctrl?.value ?? 0.0;
    return CustomPaint(
      painter: _LiquidGlassPainter(
        radius: widget.borderRadius,
        tint: widget.tint,
        edge: widget.edgeColor,
        sheen: sheen,
      ),
      child: widget.child,
    );
  }
}

class _LiquidGlassPainter extends CustomPainter {
  final BorderRadius radius;
  final Color tint;
  final Color edge;
  final double sheen;

  _LiquidGlassPainter({
    required this.radius,
    required this.tint,
    required this.edge,
    required this.sheen,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final rrect = radius.toRRect(rect);

    // 1) 玻璃体：左上微亮 → 右下微暗，营造通透厚度。
    final body = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.alphaBlend(edge.withOpacity(0.16), tint),
          tint,
          Color.alphaBlend(Colors.black.withOpacity(0.14), tint),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect, body);

    canvas.save();
    canvas.clipRRect(rrect);

    // 2) 顶部入射光：顶边亮、向下渐隐的柔和亮带。
    final topLight = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: const Alignment(0, 0.7),
        colors: [
          edge.withOpacity(0.5),
          edge.withOpacity(0.12),
          edge.withOpacity(0),
        ],
      ).createShader(rect);
    canvas.drawRect(rect, topLight);

    // 3) 流动高光：一条斜向窄带，入场时扫过一次。
    if (sheen > 0 && sheen < 1) {
      final p = sheen * 1.8 - 0.4;
      final band = Paint()
        ..shader = LinearGradient(
          begin: Alignment(p - 0.28, -1),
          end: Alignment(p + 0.28, 1),
          colors: [
            Colors.transparent,
            Colors.white.withOpacity(0.20),
            Colors.transparent,
          ],
        ).createShader(rect);
      canvas.drawRect(rect, band);
    }

    // 4) 内侧厚度暗边：底/右一侧更暗，玻璃有实体感。
    final inner = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.transparent,
          Colors.black.withOpacity(0.16),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect.deflate(1.5), inner);
    canvas.restore();

    // 5) 边缘透镜聚光：扫角渐变描边（左上亮、右下暗）。
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..shader = SweepGradient(
        colors: [
          edge.withOpacity(0.95),
          edge.withOpacity(0.18),
          edge.withOpacity(0.75),
          edge.withOpacity(0.12),
          edge.withOpacity(0.95),
        ],
        stops: const [0.0, 0.22, 0.5, 0.78, 1.0],
        tileMode: TileMode.clamp,
      ).createShader(rect);
    canvas.drawRRect(rrect.deflate(0.75), outline);
  }

  @override
  bool shouldRepaint(_LiquidGlassPainter old) =>
      sheen != old.sheen || tint != old.tint || edge != old.edge;
}
