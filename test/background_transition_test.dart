import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zv_manager/core/theme/app_theme.dart';

/// 回归测试：进出子页面的转场期间，全局壁纸层不能被页面转场底色遮挡。
///
/// 本应用的页面是「透明画布」：壁纸由 `BackgroundWidget` 挂在 Navigator 之下
/// 统一绘制。Flutter 默认的转场 builder 会在转场期间给路由垫一层不透明的
/// `colorScheme.surface`（见 `FadeForwardsPageTransitionsBuilder._delegatedTransition`
/// 与 `ZoomPageTransitionsBuilder` 的 scrim），这层底色会盖住壁纸，表现为
/// 「进子页面时背景消失、转场结束才重新出现」。
Widget _app({required GlobalKey boundaryKey}) {
  return RepaintBoundary(
    key: boundaryKey,
    child: MaterialApp(
      theme: AppTheme.lightThemeForSeed(const Color(0xFF4CAF50)),
      builder: (context, child) => Stack(
        fit: StackFit.expand,
        children: [
          // 模拟全局壁纸层：固定纯红，方便用像素断言是否被遮挡
          const ColoredBox(color: Color(0xFFFF0000)),
          child!,
        ],
      ),
      home: Builder(
        builder: (context) => Scaffold(
          backgroundColor: Colors.transparent,
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    backgroundColor: Colors.transparent,
                    body: Center(
                      child: ElevatedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('返回'),
                      ),
                    ),
                  ),
                ),
              ),
              child: const Text('进入子页面'),
            ),
          ),
        ),
      ),
    ),
  );
}

Color? _pixelAt(ByteData data, int width, int x, int y) {
  final offset = (y * width + x) * 4;
  final r = data.getUint8(offset);
  final g = data.getUint8(offset + 1);
  final b = data.getUint8(offset + 2);
  final a = data.getUint8(offset + 3);
  return Color.fromARGB(a, r, g, b);
}

/// 采样左上角像素：远离页面文字/按钮，只会是 壁纸层 / 转场底色。
Future<Color?> _sampleCorner(WidgetTester tester, GlobalKey boundaryKey) async {
  final boundary =
      boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  Color? corner;
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    corner = _pixelAt(data!, image.width, 8, 8);
    image.dispose();
  });
  return corner;
}

void main() {
  // 这些平台的默认 Material 转场均会绘制不透明底色/遮罩，逐一覆盖
  for (final platform in const [
    TargetPlatform.android,
    TargetPlatform.linux,
    TargetPlatform.windows,
  ]) {
    testWidgets('${platform.name}: 进入/返回子页面转场期间背景层保持可见', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      final boundaryKey = GlobalKey();
      await tester.pumpWidget(_app(boundaryKey: boundaryKey));
      expect(await _sampleCorner(tester, boundaryKey), const Color(0xFFFF0000));

      // 进入子页面：转场中段背景必须仍然透出
      await tester.tap(find.text('进入子页面'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(
        await _sampleCorner(tester, boundaryKey),
        const Color(0xFFFF0000),
        reason: 'push 转场中段壁纸被转场底色遮挡',
      );

      // 转场结束后背景同样保持可见
      await tester.pumpAndSettle();
      expect(await _sampleCorner(tester, boundaryKey), const Color(0xFFFF0000));
      expect(find.text('返回'), findsOneWidget);

      // 返回：pop 转场中段背景也不能被遮挡
      await tester.tap(find.text('返回'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(
        await _sampleCorner(tester, boundaryKey),
        const Color(0xFFFF0000),
        reason: 'pop 转场中段壁纸被转场底色遮挡',
      );

      await tester.pumpAndSettle();
      expect(await _sampleCorner(tester, boundaryKey), const Color(0xFFFF0000));
    });
  }
}
