import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/services/ai_service.dart';

/// 一条聊天消息。
class ChatMessage {
  final String role; // user / assistant
  final String content;

  const ChatMessage({required this.role, required this.content});
}

/// AI 助手状态：API Key（加密存储）+ 会话消息 + 发送中标记。
class AiProvider extends ChangeNotifier {
  static const _keyApiKey = 'ai_deepseek_api_key';
  static const _keyModel = 'ai_deepseek_model';
  static const _storage = FlutterSecureStorage();

  final AiService _service;

  AiProvider({AiService? service}) : _service = service ?? AiService();

  String _apiKey = '';
  // 默认官方满血 V3，绝不默认轻量/蒸馏模型。
  DeepSeekModel _model = DeepSeekModel.v3;
  bool _loaded = false;
  bool _sending = false;
  String? _error;
  final List<ChatMessage> _messages = <ChatMessage>[];

  String get apiKey => _apiKey;
  DeepSeekModel get model => _model;
  bool get hasApiKey => _apiKey.trim().isNotEmpty;
  bool get loaded => _loaded;
  bool get sending => _sending;
  String? get error => _error;
  List<ChatMessage> get messages => List.unmodifiable(_messages);

  Future<void> load() async {
    if (_loaded) return;
    try {
      _apiKey = await _storage.read(key: _keyApiKey) ?? '';
      final modelId = await _storage.read(key: _keyModel);
      _model = DeepSeekModel.fromId(modelId);
    } catch (e) {
      debugPrint('读取 AI 配置失败: $e');
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> setApiKey(String value) async {
    _apiKey = value.trim();
    notifyListeners();
    try {
      if (_apiKey.isEmpty) {
        await _storage.delete(key: _keyApiKey);
      } else {
        await _storage.write(key: _keyApiKey, value: _apiKey);
      }
    } catch (e) {
      debugPrint('保存 AI API Key 失败: $e');
    }
  }

  /// 切换满血模型（V3 / R1），持久化选择。
  Future<void> setModel(DeepSeekModel model) async {
    if (_model == model) return;
    _model = model;
    notifyListeners();
    try {
      await _storage.write(key: _keyModel, value: model.id);
    } catch (e) {
      debugPrint('保存 AI 模型失败: $e');
    }
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  void clearConversation() {
    _messages.clear();
    _error = null;
    notifyListeners();
  }

  /// 发送一条用户消息并追加助手回复。
  Future<void> send(String text) async {
    final prompt = text.trim();
    if (prompt.isEmpty || _sending) return;

    // 先快照历史（不含本条），避免把当前问题重复放进 history。
    final history = _messages
        .skip(_messages.length > 12 ? _messages.length - 12 : 0)
        .map((m) => {'role': m.role, 'content': m.content})
        .toList();

    _error = null;
    _messages.add(ChatMessage(role: 'user', content: prompt));
    _sending = true;
    notifyListeners();

    try {
      final reply = await _service.chat(
        apiKey: _apiKey,
        prompt: prompt,
        history: history,
        model: _model,
      );
      _messages.add(ChatMessage(role: 'assistant', content: reply));
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _sending = false;
      notifyListeners();
    }
  }
}
