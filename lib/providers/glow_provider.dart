import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 光晕（Glow）外观开关。
///
/// 开启后在页面底层叠加一层柔和的主题色光晕（跟随当前强调色），
/// 与液态玻璃相互独立：两者可同时开启，玻璃负责模糊、光晕负责氛围。
class GlowProvider extends ChangeNotifier {
  static const String _key = 'glow_enabled';

  bool _enabled = false;

  bool get enabled => _enabled;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(_key) ?? false;
    } catch (e) {
      debugPrint('读取光晕设置失败: $e');
    }
    notifyListeners();
  }

  Future<void> setEnabled(bool value) async {
    if (_enabled == value) return;
    _enabled = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, value);
    } catch (e) {
      debugPrint('保存光晕设置失败: $e');
    }
  }
}
