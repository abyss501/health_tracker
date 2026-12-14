import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../secrets.dart';

/// 通义千问健康分析服务。
class AIService {
  static final Uri _endpoint = Uri.parse(
    'https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions',
  );

  static const String _placeholderKey = '在这里填你的千问Key';
  static const String _systemPrompt =
      '你是一个面向大学生的健康助手。根据用户提供的一周数据，用中文给出2到3句具体、可执行的建议。不要输出列表，不要输出与数据无关的套话。';

  /// 根据一周健康数据生成 2 到 3 句中文建议。
  Future<String> analyzeWeek(Map summary) async {
    final apiKey = kQwenApiKey.trim();
    if (apiKey.isEmpty || apiKey == _placeholderKey) {
      throw Exception('未配置AI密钥，请先在secrets.dart中填写');
    }

    final totalCaloriesIn = _readNumber(summary, 'totalCaloriesIn');
    final totalCaloriesBurned = _readNumber(summary, 'totalCaloriesBurned');
    final totalExerciseMinutes = _readNumber(summary, 'totalExerciseMinutes');
    final avgSleepHours = _readNumber(summary, 'avgSleepHours');
    final userPrompt =
        '本周总摄入热量为$totalCaloriesIn千卡，运动消耗为$totalCaloriesBurned千卡，'
        '运动总时长为$totalExerciseMinutes分钟，平均睡眠为'
        '${avgSleepHours.toStringAsFixed(1)}小时。请根据这些数据给出建议。';

    try {
      final response = await http
          .post(
            _endpoint,
            headers: <String, String>{
              'Authorization': 'Bearer $apiKey',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(<String, dynamic>{
              'model': 'qwen-turbo',
              'messages': <Map<String, String>>[
                <String, String>{'role': 'system', 'content': _systemPrompt},
                <String, String>{'role': 'user', 'content': userPrompt},
              ],
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode != 200) {
        throw Exception('AI分析请求失败，状态码：${response.statusCode}');
      }

      final responseBody = jsonDecode(utf8.decode(response.bodyBytes));
      if (responseBody is! Map<String, dynamic>) {
        throw Exception('AI分析返回格式异常');
      }
      final choices = responseBody['choices'];
      if (choices is! List || choices.isEmpty) {
        throw Exception('AI分析未返回有效内容');
      }
      final firstChoice = choices.first;
      if (firstChoice is! Map) {
        throw Exception('AI分析返回格式异常');
      }
      final message = firstChoice['message'];
      if (message is! Map) {
        throw Exception('AI分析返回格式异常');
      }
      final content = message['content'];
      if (content is! String || content.trim().isEmpty) {
        throw Exception('AI分析返回内容为空');
      }
      return content.trim();
    } on TimeoutException {
      throw Exception('AI分析请求超时，请稍后重试');
    } on SocketException {
      throw Exception('网络连接失败，请检查网络后重试');
    }
  }

  num _readNumber(Map summary, String key) {
    final value = summary[key];
    return value is num ? value : 0;
  }
}
