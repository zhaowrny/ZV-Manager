import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:zv_manager/core/theme/app_theme.dart';
import 'package:zv_manager/core/widgets/liquid_glass.dart';
import 'package:zv_manager/core/widgets/z_widgets.dart';
import 'package:zv_manager/features/shell/pill_nav_bar.dart';
import 'package:zv_manager/providers/wallpaper_provider.dart';

void main() {
  testWidgets('液态玻璃面板与顶栏可正常构建', (tester) async {
    kZGlass = true;
    addTearDown(() => kZGlass = false);

    final scheme =
        AppTheme.lightThemeForSeed(const Color(0xFF4CAF50)).colorScheme;
    final st = ZStyle(hasWallpaper: false, scheme: scheme);

    await tester.pumpWidget(
      ChangeNotifierProvider<WallpaperProvider>(
        create: (_) => WallpaperProvider(),
        child: LiquidGlassWidgets.wrap(
          adaptiveQuality: false,
          child: MaterialApp(
            theme: AppTheme.lightThemeForSeed(const Color(0xFF4CAF50)),
            home: Scaffold(
              body: Column(
                children: [
                  ZPanel(
                    style: st,
                    children: const [
                      Padding(padding: EdgeInsets.all(12), child: Text('面板'))
                    ],
                  ),
                  const SizedBox(
                    height: 80,
                    child: LiquidGlass(
                      borderRadius: BorderRadius.zero,
                      tint: Colors.black26,
                      quality: GlassQuality.premium,
                      child: Center(child: Text('玻璃')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('面板'), findsOneWidget);
    expect(find.text('玻璃'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('玻璃模式下开关/图标按钮/输入框直接使用库控件', (tester) async {
    kZGlass = true;
    addTearDown(() => kZGlass = false);
    var value = false;
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      LiquidGlassWidgets.wrap(
        adaptiveQuality: false,
        child: MaterialApp(
          theme: AppTheme.lightThemeForSeed(const Color(0xFF4CAF50)),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Column(
                children: [
                  ZSwitch(
                    value: value,
                    size: 40,
                    onChanged: (v) => setState(() => value = v),
                  ),
                  ZIconButton(
                    icon: const Icon(Icons.add),
                    tooltip: 'add',
                    onPressed: () {},
                  ),
                  ZIconButton.filled(
                    icon: const Icon(Icons.send),
                    onPressed: () {},
                  ),
                  SizedBox(
                    width: 300,
                    child: ZTextField(
                      controller: controller,
                      placeholder: 'x',
                    ),
                  ),
                  SizedBox(
                    width: 300,
                    child: ZSearchBar(
                      controller: controller,
                      placeholder: 'search',
                    ),
                  ),
                  ZSegmentedControl<int>(
                    segments: const [
                      ZSegmentOption(value: 0, label: 'A'),
                      ZSegmentOption(value: 1, label: 'B'),
                    ],
                    selected: 0,
                    onChanged: (_) {},
                  ),
                  ZButton(onPressed: () {}, child: const Text('ok')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(GlassSwitch), findsOneWidget);
    expect(find.byType(GlassIconButton), findsNWidgets(2));
    expect(find.byType(GlassTextField), findsNWidgets(2));
    expect(find.byType(GlassSearchBar), findsOneWidget);
    expect(find.byType(GlassSegmentedControl), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.drag(find.byType(GlassSwitch), const Offset(50, 0));
    await tester.pumpAndSettle();
    expect(value, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('玻璃模式下底部导航使用库的 GlassTabBar', (tester) async {
    kZGlass = true;
    addTearDown(() => kZGlass = false);
    var selected = 0;

    await tester.pumpWidget(
      LiquidGlassWidgets.wrap(
        adaptiveQuality: false,
        child: MaterialApp(
          theme: AppTheme.lightThemeForSeed(const Color(0xFF4CAF50)),
          home: Scaffold(
            bottomNavigationBar: StatefulBuilder(
              builder: (context, setState) => PillNavBar(
                selectedIndex: selected,
                labels: const ['服务器', '控制台', '玩家'],
                selectedIcons: const [
                  Icons.dns,
                  Icons.terminal,
                  Icons.group,
                ],
                unselectedIcons: const [
                  Icons.dns_outlined,
                  Icons.terminal_outlined,
                  Icons.group_outlined,
                ],
                onSelected: (i) => setState(() => selected = i),
                hasWallpaper: false,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(GlassTabBar), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('控制台').first);
    await tester.pumpAndSettle();
    expect(selected, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('关闭液态玻璃时输入框/开关/按钮退回 Material 样式', (tester) async {
    kZGlass = false;
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightThemeForSeed(const Color(0xFF4CAF50)),
        home: Scaffold(
          body: Column(
            children: [
              ZSwitch(value: false, size: 40, onChanged: (_) {}),
              ZIconButton(icon: const Icon(Icons.add), onPressed: () {}),
              ZTextField(controller: controller, placeholder: 'x'),
              ZSearchBar(controller: controller, placeholder: 'search'),
              ZSegmentedControl<int>(
                segments: const [
                  ZSegmentOption(value: 0, label: 'A'),
                  ZSegmentOption(value: 1, label: 'B'),
                ],
                selected: 0,
                onChanged: (_) {},
              ),
              ZButton(onPressed: () {}, child: const Text('ok')),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(GlassSwitch), findsNothing);
    expect(find.byType(GlassIconButton), findsNothing);
    expect(find.byType(GlassTextField), findsNothing);
    expect(find.byType(GlassSearchBar), findsNothing);
    expect(find.byType(GlassSegmentedControl), findsNothing);
    expect(find.byType(GlassButton), findsNothing);
    expect(find.byType(TextField), findsAtLeastNWidgets(2));
    expect(find.byType(SegmentedButton<int>), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('切换玻璃作用域后已挂载的控件立即刷新，无需再点击', (tester) async {
    kZGlass = true;
    addTearDown(() => kZGlass = false);
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    var enabled = true;
    late StateSetter rebuild;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightThemeForSeed(const Color(0xFF4CAF50)),
        home: StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            kZGlass = enabled;
            return ZGlassModeScope(
              enabled: enabled,
              child: Scaffold(
                body: Column(
                  children: [
                    ZSegmentedControl<int>(
                      segments: const [
                        ZSegmentOption(value: 0, label: 'A'),
                        ZSegmentOption(value: 1, label: 'B'),
                      ],
                      selected: 0,
                      onChanged: (_) {},
                    ),
                    ZTextField(controller: controller, placeholder: 'x'),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(GlassSegmentedControl), findsOneWidget);
    expect(find.byType(GlassTextField), findsOneWidget);

    rebuild(() => enabled = false);
    await tester.pump();
    expect(find.byType(GlassSegmentedControl), findsNothing);
    expect(find.byType(SegmentedButton<int>), findsOneWidget);
    expect(find.byType(GlassTextField), findsNothing);
    expect(find.byType(TextField), findsOneWidget);

    rebuild(() => enabled = true);
    await tester.pump();
    expect(find.byType(GlassSegmentedControl), findsOneWidget);
    expect(find.byType(GlassTextField), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('弹窗操作按钮的 outline 与 primary 尺寸一致', (tester) async {
    addTearDown(() => kZGlass = false);
    for (final glass in [true, false]) {
      kZGlass = glass;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightThemeForSeed(const Color(0xFF4CAF50)),
          home: Scaffold(
            body: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ZButton.outline(
                  height: kZDialogActionHeight,
                  minWidth: kZDialogActionMinWidth,
                  padding: kZDialogActionPadding,
                  onPressed: () {},
                  child: const Text('取消'),
                ),
                ZButton(
                  height: kZDialogActionHeight,
                  minWidth: kZDialogActionMinWidth,
                  padding: kZDialogActionPadding,
                  onPressed: () {},
                  child: const Text('保存'),
                ),
                ZButton(
                  height: kZDialogActionHeight,
                  minWidth: kZDialogActionMinWidth,
                  padding: kZDialogActionPadding,
                  onPressed: () {},
                  child: const Text('立即更新'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final cancel = tester.getSize(find.widgetWithText(ZButton, '取消'));
      final save = tester.getSize(find.widgetWithText(ZButton, '保存'));
      final update = tester.getSize(find.widgetWithText(ZButton, '立即更新'));
      expect(cancel, save, reason: 'glass=$glass');
      expect(cancel.height, kZDialogActionHeight, reason: 'glass=$glass');
      expect(cancel.width, kZDialogActionMinWidth, reason: 'glass=$glass');
      expect(update.height, kZDialogActionHeight, reason: 'glass=$glass');
      expect(update.width, greaterThanOrEqualTo(kZDialogActionMinWidth),
          reason: 'glass=$glass');
      expect(tester.takeException(), isNull);
    }
  });
}
