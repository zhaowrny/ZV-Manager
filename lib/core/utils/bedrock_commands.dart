import 'package:shared_preferences/shared_preferences.dart';
import 'command_preset_service.dart';
import '../l10n/strings.dart';

/// 基岩版命令差异适配。
///
/// 基岩版与 Java 版的命令大多通用（list / say / op / deop / kick / ban /
/// save-all / time / weather / difficulty / seed / stop），但有几处关键区别：
/// - `whitelist` → `allowlist`（基岩版 1.21+ 改名为 allowlist）
/// - `list uuids` 不支持，基岩版 `list` 只返回玩家名
class BedrockCommands {
  /// 把 Java 版风格的命令转换为基岩版等价命令；无需转换时原样返回。
  static String adapt(String command) {
    final trimmed = command.trim();
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('whitelist ')) {
      return 'allowlist${trimmed.substring('whitelist'.length)}';
    }
    if (lower.startsWith('list uuids')) return 'list';
    return trimmed;
  }

  /// Tab 补全候选（基岩版）。
  static const List<String> completions = <String>[
    'help',
    'list',
    'stop',
    'say',
    'op',
    'deop',
    'kick',
    'ban',
    'pardon',
    'gamemode',
    'allowlist',
    'save-all',
    'time set',
    'weather',
    'difficulty',
    'seed',
  ];

  /// 基岩版默认快捷指令（首次使用或清空后恢复）。
  static List<QuickCommandPreset> get defaultPresets =>
      <QuickCommandPreset>[
        QuickCommandPreset(label: S.t('在线列表'), command: 'list'),
        QuickCommandPreset(label: S.t('立即存档'), command: 'save-all'),
        QuickCommandPreset(label: S.t('允许名单'), command: 'allowlist list'),
        QuickCommandPreset(label: S.t('查看种子'), command: 'seed'),
        QuickCommandPreset(label: S.t('晴天'), command: 'weather clear'),
        QuickCommandPreset(label: S.t('设为白天'), command: 'time set day'),
        QuickCommandPreset(label: S.t('设为黑夜'), command: 'time set night'),
        QuickCommandPreset(
            label: S.t('在线公告'), command: 'say 服务器已在线，欢迎游玩！'),
      ];

  /// 加载快捷指令：未自定义过时给基岩专用默认集，已自定义则逐条适配。
  static Future<List<QuickCommandPreset>> loadPresets() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(CommandPresetService.key) == null) {
      return List.of(defaultPresets);
    }
    final stored = await CommandPresetService.load();
    return stored
        .map((p) => QuickCommandPreset(label: p.label, command: adapt(p.command)))
        .toList();
  }
}
