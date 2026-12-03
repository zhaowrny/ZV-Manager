import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

/// DeepSeek 聊天助手服务。
///
/// 只做一件事：把「系统提示词 + 用户消息」发给 DeepSeek Chat Completions
/// 接口，返回助手回复。API Key 由调用方传入（来自本地加密存储），
/// 本类不持有、不打印、不上报任何凭据。
/// DeepSeek 官方满血模型。
///
/// 两者都是官方 API 的完整参数模型，**不是**本地蒸馏版 / lite / 轻量版
/// （蒸馏版只用于自建部署，官方 API 不提供）。V3 通用对话更快，R1 深度推理更强。
enum DeepSeekModel {
  v3('deepseek-chat', '满血 V3', '通用对话，响应更快'),
  r1('deepseek-reasoner', '满血 R1', '深度推理，复杂问题更强');

  const DeepSeekModel(this.id, this.label, this.desc);
  final String id;
  final String label;
  final String desc;

  static DeepSeekModel fromId(String? id) => values.firstWhere(
        (m) => m.id == id,
        orElse: () => DeepSeekModel.v3,
      );
}

class AiService {
  static const _endpoint = 'https://api.deepseek.com/v1/chat/completions';

  /// 让助手以「Minecraft 服务器管理专家」身份回答问题。
  static const _systemPrompt = '你是 ZV Manager 应用内的 Minecraft 服务器管理助手。'
      '你熟悉 RCON、SSH/SFTP、服务器运维、Modrinth 模组、性能优化。'
      '回答请用简体中文，简洁、可操作，必要时给出命令示例。';

  final Dio _dio;

  AiService({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 60),
            ));

  /// 发送一轮对话，返回助手文本。
  ///
  /// [history] 为历史消息，每项含 role（user/assistant）与 content。
  /// 抛出的异常由调用方决定如何展示，不含 API Key。
  Future<String> chat({
    required String apiKey,
    required String prompt,
    List<Map<String, String>> history = const [],
    DeepSeekModel model = DeepSeekModel.v3,
  }) async {
    if (apiKey.trim().isEmpty) {
      throw const AiException('尚未填写 API Key');
    }

    final messages = <Map<String, String>>[
      {'role': 'system', 'content': _systemPrompt},
      ...history,
      {'role': 'user', 'content': prompt},
    ];

    final response = await _dio.post(
      _endpoint,
      data: {
        'model': model.id,
        'messages': messages,
        'stream': false,
        'temperature': 0.6,
        'max_tokens': 1024,
      },
      options: Options(headers: {
        'Authorization': 'Bearer $apiKey',
        'Content-Type': 'application/json',
      }),
    );

    final data = response.data;
    final map = data is String
        ? jsonDecode(data) as Map<String, dynamic>
        : data as Map<String, dynamic>;
    final choices = map['choices'] as List<dynamic>? ?? [];
    if (choices.isEmpty) {
      throw const AiException('DeepSeek 未返回内容');
    }
    final message = (choices.first as Map<String, dynamic>)['message']
        as Map<String, dynamic>?;
    final content = message?['content'] as String? ?? '';
    if (content.trim().isEmpty) {
      throw const AiException('DeepSeek 返回为空');
    }
    return content.trim();
  }
}

class AiException implements Exception {
  final String message;
  const AiException(this.message);

  @override
  String toString() => message;
}
