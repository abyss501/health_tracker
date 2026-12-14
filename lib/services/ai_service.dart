import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../secrets.dart';

/// 通义千问（OpenAI 兼容接口）对话服务。
///
/// 第 1 轮暂未接入页面，供下一轮的作业拆解与文件分类复用。
class AIService {
  static final Uri _endpoint = Uri.parse(
    'https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions',
  );

  static const String _placeholderKey = '在这里填你的千问Key';
  static const String _model = 'qwen-turbo';

  /// 向大模型发送一次对话请求并返回纯文本结果。
  Future<String> sendMessage({
    required String systemPrompt,
    required String userPrompt,
  }) async {
    final apiKey = kQwenApiKey.trim();
    if (apiKey.isEmpty || apiKey == _placeholderKey) {
      throw Exception('未配置AI密钥，请先在secrets.dart中填写');
    }

    try {
      final response = await http
          .post(
            _endpoint,
            headers: <String, String>{
              'Authorization': 'Bearer $apiKey',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(<String, dynamic>{
              'model': _model,
              'messages': <Map<String, String>>[
                <String, String>{'role': 'system', 'content': systemPrompt},
                <String, String>{'role': 'user', 'content': userPrompt},
              ],
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode != 200) {
        throw Exception('AI请求失败，状态码：${response.statusCode}');
      }

      final responseBody = jsonDecode(utf8.decode(response.bodyBytes));
      if (responseBody is! Map<String, dynamic>) {
        throw Exception('AI返回格式异常');
      }
      final choices = responseBody['choices'];
      if (choices is! List || choices.isEmpty) {
        throw Exception('AI未返回有效内容');
      }
      final firstChoice = choices.first;
      if (firstChoice is! Map) {
        throw Exception('AI返回格式异常');
      }
      final message = firstChoice['message'];
      if (message is! Map) {
        throw Exception('AI返回格式异常');
      }
      final content = message['content'];
      if (content is! String || content.trim().isEmpty) {
        throw Exception('AI返回内容为空');
      }
      return content.trim();
    } on TimeoutException {
      throw Exception('AI请求超时，请稍后重试');
    } on SocketException {
      throw Exception('网络连接失败，请检查网络后重试');
    }
  }
}
