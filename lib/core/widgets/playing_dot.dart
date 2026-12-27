import 'package:material_ui/material_ui.dart';

/// 播放中呼吸光点：叠在导航图标右上角，提示后台正在播放。
///
/// 底部胶囊与平板侧边导航共用，保证两种布局行为一致。
class PlayingDot extends StatefulWidget {
  final Color color;
  const PlayingDot({super.key, required this.color});

  @override
  State<PlayingDot> createState() => _PlayingDotState();
}

class _PlayingDotState extends State<PlayingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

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
        final glow = 0.25 + 0.4 * _ctrl.value;
        return Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color,
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: glow),
                blurRadius: 5,
                spreadRadius: 1.5,
              ),
            ],
          ),
        );
      },
    );
  }
}
