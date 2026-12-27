import 'package:material_ui/material_ui.dart';

/// Apple 风格液态玻璃壳（Liquid Glass）。
///
/// 苹果 Liquid Glass 的观感由多层叠加的光学效果构成，这里逐层还原：
///  1. 通透玻璃体 —— 左上微亮、右下微暗，靠调用方的背景模糊透出内容；
///  2. 顶部入射光 —— 顶边向下渐隐的柔和亮带，模拟光从上方入射；
///  3. 镜面高光带 —— 一条常驻的斜向窄亮带，模拟玻璃表面的镜面反射；
///  4. 边缘色散 —— 青 / 品红 / 暖白三道错位描边，模拟厚玻璃边缘的分色
///     （这是苹果液态玻璃最标志性、也最容易被忽略的一层）；
///  5. 透镜聚光 —— 扫角渐变描边，左上亮、右下暗，形成厚玻璃边缘；
///  6. 内侧厚度暗边 —— 让玻璃看起来有实体厚度而非一张半透明纸；
///  7. 流动高光 —— 入场时斜向扫过一次，模拟光泽流动。
///
/// 说明：Flutter 的 BackdropFilter 只接受 ImageFilter，无法对背景做非线性
/// 位移折射（那需要 fragment shader 作为 backdrop 输入，标准 API 不支持）。
/// 因此这里聚焦可稳定还原的「色散 + 镜面 + 透镜边缘 + 厚度」，
/// 与苹果静态观感一致，且兼容 Flutter 3.24 稳定 API、无需平台通道。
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
        duration: const Duration(milliseconds: 1150),
      )..forward();
    }
  }

  @override
  void didUpdateWidget(LiquidGlass oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animateSheen && !oldWidget.animateSheen) {
      _ctrl ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1150),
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

  // 色散三色：冷青、品红、暖白，错位叠出玻璃边缘的分色。
  static const Color _cyan = Color(0xFF6FE3FF);
  static const Color _magenta = Color(0xFFFF8FD8);
  static const Color _warm = Color(0xFFFFF4E2);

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

    // 1) 通透玻璃体：左上微亮 → 右下微暗，形成厚度感。
    final body = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.alphaBlend(edge.withValues(alpha: 0.16), tint),
          tint,
          Color.alphaBlend(Colors.black.withValues(alpha: 0.12), tint),
        ],
        stops: const [0.0, 0.52, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect, body);

    canvas.save();
    canvas.clipRRect(rrect);

    // 2) 顶部入射光：顶边亮、向下渐隐的柔和亮带。
    final topLight = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: const Alignment(0, 0.72),
        colors: [
          edge.withValues(alpha: 0.52),
          edge.withValues(alpha: 0.14),
          edge.withValues(alpha: 0),
        ],
        stops: const [0.0, 0.42, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, topLight);

    // 3) 镜面高光带：一条常驻的斜向窄亮带，模拟玻璃表面的镜面反射。
    //    苹果玻璃即使静止，表面也有一道柔和反光，而非纯色块。
    final specular = Paint()
      ..shader = LinearGradient(
        begin: const Alignment(-1.1, -1),
        end: const Alignment(0.6, 1),
        colors: [
          Colors.white.withValues(alpha: 0),
          Colors.white.withValues(alpha: 0.13),
          Colors.white.withValues(alpha: 0.03),
          Colors.white.withValues(alpha: 0),
        ],
        stops: const [0.0, 0.36, 0.58, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, specular);

    // 4) 流动高光：一条更亮的斜向窄带，入场时扫过一次。
    if (sheen > 0 && sheen < 1) {
      final p = sheen * 1.8 - 0.4;
      final band = Paint()
        ..shader = LinearGradient(
          begin: Alignment(p - 0.30, -1),
          end: Alignment(p + 0.30, 1),
          colors: [
            Colors.transparent,
            Colors.white.withValues(alpha: 0.24),
            Colors.transparent,
          ],
        ).createShader(rect);
      canvas.drawRect(rect, band);
    }

    // 5) 内侧厚度暗边：底/右一侧更暗，玻璃有实体感。
    final inner = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.transparent,
          Colors.black.withValues(alpha: 0.18),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect.deflate(1.5), inner);
    canvas.restore();

    // 6) 边缘色散：青 / 品红 / 暖白三道错位的扫角描边。
    //    三道描边用不同的 deflate 与 stops，让分色只在不同角显现，
    //    模拟白光穿过厚玻璃边缘被折射成光谱的效果。
    final cyanEdge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..shader = SweepGradient(
        colors: [
          _cyan.withValues(alpha: 0),
          _cyan.withValues(alpha: 0.85),
          _cyan.withValues(alpha: 0),
          _cyan.withValues(alpha: 0.55),
          _cyan.withValues(alpha: 0),
        ],
        stops: const [0.0, 0.16, 0.40, 0.72, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect.deflate(0.4), cyanEdge);

    final magentaEdge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..shader = SweepGradient(
        colors: [
          _magenta.withValues(alpha: 0.45),
          _magenta.withValues(alpha: 0),
          _magenta.withValues(alpha: 0.75),
          _magenta.withValues(alpha: 0),
          _magenta.withValues(alpha: 0.45),
        ],
        stops: const [0.0, 0.24, 0.52, 0.80, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect.deflate(1.4), magentaEdge);

    final warmEdge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..shader = SweepGradient(
        colors: [
          _warm.withValues(alpha: 0.9),
          _warm.withValues(alpha: 0.1),
          _warm.withValues(alpha: 0.65),
          _warm.withValues(alpha: 0.1),
          _warm.withValues(alpha: 0.9),
        ],
        stops: const [0.0, 0.28, 0.5, 0.72, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect.deflate(0.9), warmEdge);

    // 7) 透镜聚光：高光基色的扫角描边（左上亮、右下暗），
    //    叠在色散之上收住边缘，形成清晰明亮的玻璃轮廓。
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..shader = SweepGradient(
        colors: [
          edge.withValues(alpha: 0.95),
          edge.withValues(alpha: 0.12),
          edge.withValues(alpha: 0.70),
          edge.withValues(alpha: 0.10),
          edge.withValues(alpha: 0.95),
        ],
        stops: const [0.0, 0.22, 0.5, 0.78, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect.deflate(0.65), outline);
  }

  @override
  bool shouldRepaint(_LiquidGlassPainter old) =>
      sheen != old.sheen || tint != old.tint || edge != old.edge;
}
