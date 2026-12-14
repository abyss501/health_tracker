import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../secrets.dart';

/// 通义千问（OpenAI 兼容接口）服务。
///
/// 负责作业要求文本解析、进度拆解与文件分类，所有方法都要求模型只输出 JSON，
/// 解析失败统一抛出「AI返回内容无法解析，请重试」。
class AIService {
  static final Uri _endpoint = Uri.parse(
    'https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions',
  );

  static const String _placeholderKey = '在这里填你的千问Key';
  static const String _model = 'qwen-turbo';
  static const String _parseErrorMessage = 'AI返回内容无法解析，请重试';

  static const String _extractSystemPrompt =
      '你是大学生作业要求解析助手，根据老师发的作业要求文本提取信息。只输出JSON对象，不要解释。'
      '格式：{"course":"课程名","title":"作业标题","deadline":"yyyy-MM-dd HH:mm",'
      '"submit_format":"格式要求","submit_platform":"提交平台","summary":"一句话要求摘要",'
      '"steps":["步骤1","步骤2","步骤3"]}。'
      '如果原文只说下周三之类，请结合今天日期推算具体日期，默认时间23:59。';

  static const String _splitSystemPrompt =
      '你是学习进度规划助手，根据作业课程、标题、截止日期、要求给出4到6步可执行拆解。'
      '只输出JSON数组字符串，例如["步骤1","步骤2"]，不要解释。';

  static const String _classifySystemPrompt =
      '你是作业文件整理助手，根据文件名判断所属课程和作业，生成规范新文件名。'
      '只输出JSON数组，每项包含 original_name、course、new_name、category。'
      'new_name格式如【高数】第三章作业_草稿.docx，保留原扩展名。不要编造原文件名。';

  /// 从作业要求文本中提取课程、标题、截止时间、格式、平台、摘要与步骤。
  Future<Map<String, dynamic>> extractHomeworkFromText(String pdfText) async {
    final today = _formatDate(DateTime.now());
    final preview = pdfText.length > 6000 ? pdfText.substring(0, 6000) : pdfText;
    final content = await _chat(
      systemPrompt: _extractSystemPrompt,
      userPrompt: '今天是 $today。作业要求原文如下：\n$preview',
    );
    final decoded = _decodeJson(content);
    if (decoded is! Map) {
      throw Exception(_parseErrorMessage);
    }
    return <String, dynamic>{
      'course': _asText(decoded['course']),
      'title': _asText(decoded['title']),
      'deadline': _asText(decoded['deadline']),
      'submit_format': _asText(decoded['submit_format']),
      'submit_platform': _asText(decoded['submit_platform']),
      'summary': _asText(decoded['summary']),
      'steps': _asStringList(decoded['steps']),
    };
  }

  /// 根据作业信息生成 4 到 6 条可执行步骤。
  Future<List<String>> splitSteps(Map task) async {
    final userPrompt =
        '课程：${_asText(task['course'])}\n'
        '标题：${_asText(task['title'])}\n'
        '截止时间：${_asText(task['deadline'])}\n'
        '提交格式：${_asText(task['submit_format'])}\n'
        '提交平台：${_asText(task['submit_platform'])}\n'
        '备注：${_asText(task['note'])}\n'
        '请给出拆解步骤。';
    final content = await _chat(
      systemPrompt: _splitSystemPrompt,
      userPrompt: userPrompt,
    );
    final decoded = _decodeJson(content);
    final steps = decoded is List
        ? _asStringList(decoded)
        : (decoded is Map ? _asStringList(decoded['steps']) : <String>[]);
    if (steps.isEmpty) {
      throw Exception(_parseErrorMessage);
    }
    return steps;
  }

  /// 根据文件名批量生成归档建议：原始名、课程、规范新文件名、分类。
  Future<List<Map<String, dynamic>>> classifyFiles(
    List<String> fileNames,
    String today,
  ) async {
    if (fileNames.isEmpty) {
      return <Map<String, dynamic>>[];
    }
    final buffer = StringBuffer('今天是 $today。文件名列表：\n');
    for (var i = 0; i < fileNames.length; i++) {
      buffer.writeln('${i + 1}. ${fileNames[i]}');
    }
    final content = await _chat(
      systemPrompt: _classifySystemPrompt,
      userPrompt: buffer.toString(),
    );
    final decoded = _decodeJson(content);
    final rawItems = decoded is List
        ? decoded
        : (decoded is Map ? decoded['files'] : null);
    if (rawItems is! List) {
      throw Exception(_parseErrorMessage);
    }
    final result = <Map<String, dynamic>>[];
    for (final item in rawItems) {
      if (item is! Map) {
        continue;
      }
      result.add(<String, dynamic>{
        'original_name': _asText(item['original_name']),
        'course': _asText(item['course']),
        'new_name': _asText(item['new_name']),
        'category': _asText(item['category']),
      });
    }
    if (result.isEmpty) {
      throw Exception(_parseErrorMessage);
    }
    return result;
  }

  // ---------------- 内部实现 ----------------

  Future<String> _chat({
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

  /// 清理 ```json 代码块后再解析。
  Object? _decodeJson(String rawContent) {
    final cleaned = _stripCodeFence(rawContent);
    if (cleaned.isEmpty) {
      throw Exception(_parseErrorMessage);
    }
    try {
      return jsonDecode(cleaned);
    } catch (_) {
      throw Exception(_parseErrorMessage);
    }
  }

  String _stripCodeFence(String rawContent) {
    var cleaned = rawContent.trim();
    if (cleaned.startsWith('```')) {
      final firstLineEnd = cleaned.indexOf('\n');
      cleaned = firstLineEnd == -1
          ? cleaned.replaceFirst('```', '')
          : cleaned.substring(firstLineEnd + 1);
    }
    if (cleaned.endsWith('```')) {
      cleaned = cleaned.substring(0, cleaned.length - 3);
    }
    return cleaned.trim();
  }

  List<String> _asStringList(Object? value) {
    if (value is! List) {
      return <String>[];
    }
    final result = <String>[];
    for (final item in value) {
      final text = _asText(item);
      if (text.isNotEmpty) {
        result.add(text);
      }
    }
    return result;
  }

  String _asText(Object? value) => value?.toString().trim() ?? '';

  String _formatDate(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }
}
