import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../theme/theme_controller.dart';
import 'ai_key_store.dart';

/// AI 请求失败（带状态码与百炼错误码，便于区分密钥、模型、额度问题）。
class AiRequestException implements Exception {
  AiRequestException(
    this.message, {
    this.statusCode = 0,
    this.code = '',
  });

  final String message;
  final int statusCode;
  final String code;

  /// 404 表示模型名不存在或该账号未开通此模型，可自动换下一个模型重试。
  bool get isModelNotFound => statusCode == 404 || code.contains('model_not_found');

  @override
  String toString() => message;
}

/// 通义千问（OpenAI 兼容接口）服务。
///
/// 负责口头通知/文档要求解析、进度拆解与文件分类，所有方法都要求模型只输出
/// JSON，解析失败统一抛出「AI返回内容无法解析，请重试」。
class AIService {
  static final Uri _endpoint = Uri.parse(
    'https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions',
  );

  String get _model => ThemeController.instance.aiModel;
  static const String _parseErrorMessage = 'AI返回内容无法解析，请重试';

  /// 用户所选模型返回 404 时依次回退的模型（都在百炼免费额度内）。
  static const List<String> modelFallbacks = <String>[
    'qwen-turbo',
    'qwen-plus',
    'qwen-flash',
  ];

  /// 后台管理里「测试 AI 连接」用：真实请求一次，返回模型回复。
  Future<String> testConnection() {
    return _chat(
      systemPrompt: '你是连通性测试助手，只回复四个字：连接正常。',
      userPrompt: '请回复：连接正常',
      maxTokens: 32,
    );
  }

  static const String _noticeSystemPrompt =
      '你是大学生的个人事务助手，从老师口头通知或作业要求文档中识别所有待办事务。'
      '只输出JSON对象，不要解释，不要输出markdown代码块。'
      '格式：{"items":[{"type":"作业/会议/生活","course":"课程名或空",'
      '"title":"事务标题","deadline":"yyyy-MM-dd HH:mm","location":"地点或空",'
      '"priority":"高/中/低","submit_format":"提交格式或空","submit_platform":"提交平台或空",'
      '"summary":"一句话摘要","materials":["需要的材料，没有则空数组"],'
      '"steps":["初步步骤，没有则空数组"],"ambiguous":false,"clarify_question":""}]}。'
      '规则：1.一条通知里可能包含多个事务，全部识别到items里；'
      '2.结合今天日期推算明天/后天/下周/下周三/周五/尽快等模糊时间，'
      '无法确定具体日期时ambiguous=true并在clarify_question写出需要确认的问题；'
      '3.deadline默认时间23:59，会议按通知里的具体时间；'
      '4.作业布置为type=作业，班会/讲座/开会为type=会议，其他日常事务type=生活；'
      '5.临近截止或强调必须完成的priority=高，普通priority=中，可延后priority=低。';

  static const String _splitSystemPrompt =
      '你是学习进度规划助手，根据作业课程、标题、截止日期、要求给出4到6步可执行拆解。'
      '只输出JSON数组字符串，例如["步骤1","步骤2"]，不要解释。';

  static const String _classifySystemPrompt =
      '你是作业文件整理助手，根据文件名判断所属课程和作业，生成规范新文件名。'
      '只输出JSON数组，每项包含 original_name、course、new_name、category。'
      'new_name格式如【高数】第三章作业_草稿.docx，保留原扩展名。不要编造原文件名。';

  static const String _agentSystemPrompt =
      '你是个人事务协同智能体，负责把用户的一句话指令拆成可执行的本地工具调用计划。'
      '只输出JSON对象，不要解释，不要输出markdown代码块。格式：'
      '{"intent_summary":"一句话概括",'
      '"items":[{"type":"作业/会议/生活/提醒","course":"课程名或空","title":"事务标题",'
      '"deadline":"yyyy-MM-dd HH:mm","location":"地点或空","priority":"高/中/低",'
      '"submit_format":"提交格式或空","submit_platform":"提交平台或空",'
      '"summary":"一句话摘要","materials":["材料"],"steps":["步骤"],'
      '"ambiguous":false,"clarify_question":""}],'
      '"ledgers":[{"amount":35,"category":"学习用品","note":"打印纸"}],'
      '"tool_plan":["create_task","create_steps","create_materials","create_ledger","create_reminder"]}。'
      '规则：1.一句话里可能同时含作业、会议、生活、提醒和记账，全部拆进items或ledgers；'
      '2.结合今天日期推算明天/后天/下周/下周三/周五前/尽快等模糊时间，'
      '无法确定时ambiguous=true并在clarify_question写出确认问题；'
      '3.deadline默认时间23:59，会议用通知里的具体时间；'
      '4.金额从自然语言抽取为数字（如“买打印纸35元”→amount=35，category=学习用品）；'
      '5.tool_plan按实际需要输出，只能取create_task/create_steps/create_materials/'
      'create_ledger/create_reminder/create_countdown。';

  /// 同时解析口头通知与文档要求，识别其中全部事务（作业/会议/生活）。
  ///
  /// 返回每条事务的字段：type、course、title、deadline、location、priority、
  /// submit_format、submit_platform、summary、materials、steps、ambiguous、
  /// clarify_question。模糊时间无法确定时 ambiguous=true。
  Future<List<Map<String, dynamic>>> parseNoticeOrDocument(
    String text,
    String today,
  ) async {
    final preview = text.length > 6000 ? text.substring(0, 6000) : text;
    final content = await _chat(
      systemPrompt: _noticeSystemPrompt,
      userPrompt: '今天是 $today。通知或要求原文如下：\n$preview',
    );
    final decoded = _decodeJson(content);
    final rawItems = decoded is Map
        ? decoded['items']
        : (decoded is List ? decoded : null);
    if (rawItems is! List || rawItems.isEmpty) {
      throw Exception(_parseErrorMessage);
    }
    final result = <Map<String, dynamic>>[];
    for (final item in rawItems) {
      if (item is! Map) {
        continue;
      }
      final title = _asText(item['title']);
      if (title.isEmpty) {
        continue;
      }
      result.add(<String, dynamic>{
        'type': _normalizeType(item['type']),
        'course': _asText(item['course']),
        'title': title,
        'deadline': _asText(item['deadline']),
        'location': _asText(item['location']),
        'priority': _normalizePriority(item['priority']),
        'submit_format': _asText(item['submit_format']),
        'submit_platform': _asText(item['submit_platform']),
        'summary': _asText(item['summary']),
        'materials': _asStringList(item['materials']),
        'steps': _asStringList(item['steps']),
        'ambiguous': item['ambiguous'] == true,
        'clarify_question': _asText(item['clarify_question']),
      });
    }
    if (result.isEmpty) {
      throw Exception(_parseErrorMessage);
    }
    return result;
  }

  /// 解析智能体自然语言指令：事务 + 记账 + 工具调用计划。
  Future<Map<String, dynamic>> parseAgentInstruction(
    String text,
    String today,
  ) async {
    final preview = text.length > 6000 ? text.substring(0, 6000) : text;
    final content = await _chat(
      systemPrompt: _agentSystemPrompt,
      userPrompt: '今天是 $today。用户指令：\n$preview',
    );
    final decoded = _decodeJson(content);
    if (decoded is! Map) {
      throw Exception(_parseErrorMessage);
    }
    final items = <Map<String, dynamic>>[];
    final rawItems = decoded['items'];
    if (rawItems is List) {
      for (final item in rawItems) {
        if (item is! Map) {
          continue;
        }
        final title = _asText(item['title']);
        if (title.isEmpty) {
          continue;
        }
        items.add(<String, dynamic>{
          'type': _normalizeType(item['type']),
          'course': _asText(item['course']),
          'title': title,
          'deadline': _asText(item['deadline']),
          'location': _asText(item['location']),
          'priority': _normalizePriority(item['priority']),
          'submit_format': _asText(item['submit_format']),
          'submit_platform': _asText(item['submit_platform']),
          'summary': _asText(item['summary']),
          'materials': _asStringList(item['materials']),
          'steps': _asStringList(item['steps']),
          'ambiguous': item['ambiguous'] == true,
          'clarify_question': _asText(item['clarify_question']),
        });
      }
    }
    final ledgers = <Map<String, dynamic>>[];
    final rawLedgers = decoded['ledgers'];
    if (rawLedgers is List) {
      for (final item in rawLedgers) {
        if (item is! Map) {
          continue;
        }
        final amount = _asDouble(item['amount']);
        if (amount <= 0) {
          continue;
        }
        final note = _asText(item['note']);
        ledgers.add(<String, dynamic>{
          'amount': amount,
          'category': _asText(item['category']).isEmpty
              ? '其他'
              : _asText(item['category']),
          'note': note.isEmpty ? '智能体记账' : note,
        });
      }
    }
    if (items.isEmpty && ledgers.isEmpty) {
      throw Exception(_parseErrorMessage);
    }
    return <String, dynamic>{
      'intent_summary': _asText(decoded['intent_summary']).isEmpty
          ? '已解析你的指令'
          : _asText(decoded['intent_summary']),
      'items': items,
      'ledgers': ledgers,
      'tool_plan': _asStringList(decoded['tool_plan']),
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
    int? maxTokens,
  }) async {
    final apiKey = AiKeyStore.effective;
    if (apiKey.isEmpty) {
      throw Exception('未配置AI密钥，请在后台管理「AI 状态」里填写');
    }

    final tried = <String>[];
    final ordered = <String>[
      _model,
      ...modelFallbacks.where((model) => model != _model),
    ];
    AiRequestException? lastError;
    for (final model in ordered) {
      tried.add(model);
      try {
        return await _requestOnce(
          model: model,
          apiKey: apiKey,
          systemPrompt: systemPrompt,
          userPrompt: userPrompt,
          maxTokens: maxTokens,
        );
      } on AiRequestException catch (e) {
        lastError = e;
        // 只有“模型不存在/未开通”才换下一个模型；密钥错误、额度用尽直接报给用户。
        if (!e.isModelNotFound) {
          rethrow;
        }
      }
    }
    throw Exception(
      '${lastError?.message ?? 'AI请求失败'}（已尝试模型：${tried.join('、')}）',
    );
  }

  Future<String> _requestOnce({
    required String model,
    required String apiKey,
    required String systemPrompt,
    required String userPrompt,
    int? maxTokens,
  }) async {
    http.Response response;
    try {
      response = await http
          .post(
            _endpoint,
            headers: <String, String>{
              'Authorization': 'Bearer $apiKey',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(<String, dynamic>{
              'model': model,
              'messages': <Map<String, String>>[
                <String, String>{'role': 'system', 'content': systemPrompt},
                <String, String>{'role': 'user', 'content': userPrompt},
              ],
              'max_tokens': ?maxTokens,
            }),
          )
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw Exception('网络连接失败，请检查网络后重试');
    } on SocketException {
      throw Exception('网络连接失败，请检查网络后重试');
    }

    if (response.statusCode != 200) {
      throw _errorFrom(response);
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
  }

  /// 把百炼返回的 error.code / error.message 翻成能直接照着做的中文提示。
  AiRequestException _errorFrom(http.Response response) {
    Map<String, dynamic>? body;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic>) {
        body = decoded;
      }
    } catch (_) {
      body = null;
    }
    final error = body?['error'];
    final code = error is Map ? '${error['code'] ?? ''}' : '';
    final rawMessage = error is Map ? '${error['message'] ?? ''}' : '';
    final requestId = '${body?['request_id'] ?? ''}';
    final detail = rawMessage.isNotEmpty
        ? rawMessage
        : (code.isNotEmpty ? code : '服务器未返回原因');
    final status = response.statusCode;
    final String friendly;
    switch (status) {
      case 401:
        friendly = 'AI密钥无效（401）：请在后台管理「AI 状态」重新填写千问 Key';
        break;
      case 403:
        friendly = '无权使用该模型（403）：请到阿里云百炼控制台开通并授权';
        break;
      case 404:
        friendly = '模型不存在或未开通（404）：$detail';
        break;
      case 429:
        friendly = '免费额度用尽或请求太频繁（429）：请稍后再试，或到百炼控制台查看免费额度';
        break;
      default:
        friendly = 'AI请求失败（$status）：$detail';
    }
    // 正规接口一定会带 request_id；没有说明请求可能被网络工具（加速器/代理）拦截了。
    final suffix = requestId.isEmpty ? ' · 未返回 request_id，可能被代理拦截' : '';
    return AiRequestException(
      '$friendly$suffix',
      statusCode: status,
      code: code,
    );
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

  String _normalizeType(Object? value) {
    final text = value?.toString().trim() ?? '';
    if (text == '会议' || text == '生活' || text == '提醒') {
      return text;
    }
    return '作业';
  }

  /// 金额可能是 35、35.5、"35元" 等形式。
  double _asDouble(Object? value) {
    if (value is num) {
      return value.toDouble();
    }
    final text = value?.toString() ?? '';
    final match = RegExp(r'-?\d+(\.\d+)?').firstMatch(text);
    if (match == null) {
      return 0;
    }
    return double.tryParse(match.group(0)!) ?? 0;
  }

  String _normalizePriority(Object? value) {
    final text = value?.toString().trim() ?? '';
    if (text == '高' || text == '低') {
      return text;
    }
    return '中';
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
}
