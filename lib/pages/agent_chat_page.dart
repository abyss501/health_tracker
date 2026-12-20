import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../database_helper.dart';
import '../services/ai_service.dart';
import '../services/backend_service.dart';
import '../theme/sen_theme.dart';
import '../widgets/sen_art.dart';
import '../widgets/fx_effects.dart';
import '../widgets/sen_widgets.dart';
import 'agent_log_page.dart';

/// 个人事务协同智能体：自然语言指令 → 意图解析 → 工具调用 → 本地写库 → 可撤销。
class AgentChatPage extends StatefulWidget {
  const AgentChatPage({super.key, this.embedded = false});

  /// true 表示嵌入「智能体·文件」页签，不再自带 AppBar。
  final bool embedded;

  @override
  State<AgentChatPage> createState() => _AgentChatPageState();
}

/// 智能体待执行事务（可编辑）。
class _AgentItem {
  _AgentItem.fromMap(Map<String, dynamic> source)
      : data = source,
        courseController = TextEditingController(text: '${source['course'] ?? ''}'),
        titleController = TextEditingController(text: '${source['title'] ?? ''}'),
        locationController =
            TextEditingController(text: '${source['location'] ?? ''}'),
        summaryController =
            TextEditingController(text: '${source['summary'] ?? ''}') {
    for (final item in (source['materials'] as List? ?? <dynamic>[])) {
      final text = item.toString().trim();
      if (text.isNotEmpty) {
        materials.add(text);
      }
    }
    for (final item in (source['steps'] as List? ?? <dynamic>[])) {
      final text = item.toString().trim();
      if (text.isNotEmpty) {
        steps.add(text);
      }
    }
  }

  final Map<String, dynamic> data;
  final TextEditingController courseController;
  final TextEditingController titleController;
  final TextEditingController locationController;
  final TextEditingController summaryController;
  final List<String> materials = <String>[];
  final List<String> steps = <String>[];

  void sync() {
    data['course'] = courseController.text.trim();
    data['title'] = titleController.text.trim();
    data['location'] = locationController.text.trim();
    data['summary'] = summaryController.text.trim();
  }

  void dispose() {
    courseController.dispose();
    titleController.dispose();
    locationController.dispose();
    summaryController.dispose();
  }
}

class _AgentChatPageState extends State<AgentChatPage> {
  static const List<String> _examples = <String>[
    '下周三前把高数第三章作业PDF交到雨课堂，需要PDF报告和源码',
    '周五15:00在A201开班会',
    '买打印纸35元',
    '周五前提醒我把论文初稿发给导师',
  ];

  static const List<List<String>> _pipeline = <List<String>>[
    <String>['parse', '意图解析'],
    <String>['decompose', '任务分解'],
    <String>['judge', '时间与优先级判定'],
    <String>['tools', '调用本地工具写库'],
    <String>['result', '结果反馈'],
  ];

  final AIService _aiService = AIService();
  final TextEditingController _instructionController = TextEditingController();

  bool _parsing = false;
  bool _executing = false;
  String? _parseError;
  String? _executeError;
  String? _intentSummary;
  List<_AgentItem> _items = <_AgentItem>[];
  List<Map<String, dynamic>> _ledgers = <Map<String, dynamic>>[];
  List<String> _toolPlan = <String>[];
  final Set<String> _revealed = <String>{};
  String? _resultSummary;
  bool _canUndo = false;

  @override
  void dispose() {
    _instructionController.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  String _today() => DatabaseHelper.formatDateOnly(DateTime.now());

  bool get _hasAmbiguous => _items.any((item) => item.data['ambiguous'] == true);

  /// 解析/执行阶段的小花庆祝：不阻塞、离线也安全。
  void _celebrate() {
    if (!mounted) {
      return;
    }
    final size = MediaQuery.sizeOf(context);
    showFlowerBurst(context, Offset(size.width / 2, size.height * 0.42));
  }

  Future<void> _parse() async {
    final text = _instructionController.text.trim();
    if (text.isEmpty) {
      senToast(context, '先输入一句指令，或点下方示例');
      return;
    }
    if (_parsing || _executing) {
      return;
    }
    setState(() {
      _parsing = true;
      _parseError = null;
      _executeError = null;
      _resultSummary = null;
      _revealed.clear();
      _revealed.add('parse');
    });
    try {
      final plan = await _aiService.parseAgentInstruction(text, _today());
      if (!mounted) {
        return;
      }
      for (final item in _items) {
        item.dispose();
      }
      final rawItems = plan['items'] as List<dynamic>? ?? <dynamic>[];
      setState(() {
        _parsing = false;
        _intentSummary = '${plan['intent_summary'] ?? ''}';
        _items = rawItems
            .whereType<Map<String, dynamic>>()
            .map(_AgentItem.fromMap)
            .toList();
        _ledgers = (plan['ledgers'] as List<dynamic>? ?? <dynamic>[])
            .whereType<Map<String, dynamic>>()
            .toList();
        _toolPlan = (plan['tool_plan'] as List<dynamic>? ?? <dynamic>[])
            .map((item) => '$item')
            .toList();
        _revealed.add('decompose');
        _celebrate();
        _revealed.add('judge');
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _parsing = false;
        _revealed.clear();
        _parseError = senErrorText(e);
      });
    }
  }

  Future<void> _execute() async {
    if (_executing || _parsing) {
      return;
    }
    for (final item in _items) {
      item.sync();
    }
    if (_hasAmbiguous) {
      senToast(context, '还有事务时间待确认，请先修改或确认');
      return;
    }
    for (final item in _items) {
      if (item.data['title'].toString().trim().isEmpty) {
        senToast(context, '事务标题不能为空');
        return;
      }
      if (DatabaseHelper.parseDateTime(item.data['deadline']) == null) {
        senToast(context, '“${item.data['title']}”的截止时间无效');
        return;
      }
    }
    setState(() {
      _executing = true;
      _executeError = null;
      _resultSummary = null;
      _revealed.add('tools');
      _celebrate();
    });
    final createdTaskIds = <int>[];
    final createdLedgerIds = <int>[];
    final createdAt = DateTime.now().toIso8601String();
    try {
      final now = DateTime.now();
      for (final item in _items) {
        final data = item.data;
        final taskId = await DatabaseHelper.instance.insertTask(<String, dynamic>{
          'course': data['course'],
          'title': data['title'],
          'deadline': data['deadline'],
          'submit_format': data['submit_format'],
          'submit_platform': data['submit_platform'],
          'note': data['summary'],
          'status': DatabaseHelper.statusInProgress,
          'type': data['type'],
          'priority': data['priority'],
          'location': data['location'],
          'created_at': createdAt,
        });
        createdTaskIds.add(taskId);
        for (var i = 0; i < item.steps.length; i++) {
          await DatabaseHelper.instance.insertStep(<String, dynamic>{
            'task_id': taskId,
            'step_title': item.steps[i],
            'is_done': 0,
            'sort_order': i + 1,
            'created_at': createdAt,
          });
        }
        for (final material in item.materials) {
          await DatabaseHelper.instance.insertMaterial(<String, dynamic>{
            'task_id': taskId,
            'material_name': material,
            'is_ready': 0,
            'created_at': createdAt,
          });
        }
      }
      for (final ledger in _ledgers) {
        final ledgerId = await DatabaseHelper.instance.insertLedger(<String, dynamic>{
          'amount': (ledger['amount'] as num?)?.toDouble() ?? 0,
          'category': '${ledger['category'] ?? '其他'}',
          'note': '${ledger['note'] ?? '智能体记账'}',
          'record_date': DatabaseHelper.formatDateOnly(now),
          'created_at': createdAt,
        });
        createdLedgerIds.add(ledgerId);
      }

      // 写入撤销快照：记录本次新建的 id，撤销时按 id 删除。
      await DatabaseHelper.instance.insertUndoRecord(<String, dynamic>{
        'action_type': 'agent',
        'snapshot_json': jsonEncode(<String, dynamic>{
          'created_task_ids': createdTaskIds,
          'created_ledger_ids': createdLedgerIds,
        }),
        'created_at': createdAt,
      });

      final summary = '已创建 ${createdTaskIds.length} 个事务、'
          '${_items.fold<int>(0, (sum, item) => sum + item.steps.length)} 个步骤、'
          '${_items.fold<int>(0, (sum, item) => sum + item.materials.length)} 个材料、'
          '${createdLedgerIds.length} 笔记账';

      await DatabaseHelper.instance.insertAgentLog(<String, dynamic>{
        'instruction': _instructionController.text.trim(),
        'steps_json': jsonEncode(
          _pipeline.map((step) => step[1]).toList(),
        ),
        'tool_calls_json': jsonEncode(<String, dynamic>{
          'tool_plan': _toolPlan,
          'created_task_ids': createdTaskIds,
          'created_ledger_ids': createdLedgerIds,
        }),
        'result_summary': summary,
        'created_at': createdAt,
      });

      bumpDataVersion();
      if (!mounted) {
        return;
      }
      setState(() {
        _executing = false;
        _revealed.add('result');
        _celebrate();
        _resultSummary = summary;
        _canUndo = true;
      });
      senToast(context, '智能体已执行完成');
      // 静默同步到后端；离线时不影响本地数据。
      unawaited(BackendService.instance.syncSilently());
    } catch (e) {
      // 写库失败时回滚已创建的数据，避免半成品。
      for (final id in createdTaskIds) {
        try {
          await DatabaseHelper.instance.deleteTask(id);
        } catch (_) {
          // 回滚失败不影响错误提示。
        }
      }
      for (final id in createdLedgerIds) {
        try {
          await DatabaseHelper.instance.deleteLedger(id);
        } catch (_) {
          // 同上。
        }
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _executing = false;
        _revealed.remove('tools');
        _executeError = senErrorText(e);
      });
    }
  }

  Future<void> _undo() async {
    if (_executing) {
      return;
    }
    try {
      final record =
          await DatabaseHelper.instance.getLatestUndoRecordByType('agent');
      if (record == null) {
        if (!mounted) {
          return;
        }
        senToast(context, '没有可撤销的智能体操作');
        return;
      }
      final decoded = jsonDecode('${record['snapshot_json']}');
      if (decoded is Map) {
        for (final id in (decoded['created_task_ids'] as List? ?? <dynamic>[])) {
          if (id is num) {
            await DatabaseHelper.instance.deleteTask(id.toInt());
          }
        }
        for (final id in (decoded['created_ledger_ids'] as List? ?? <dynamic>[])) {
          if (id is num) {
            await DatabaseHelper.instance.deleteLedger(id.toInt());
          }
        }
      }
      await DatabaseHelper.instance
          .deleteUndoRecord((record['id'] as num).toInt());
      bumpDataVersion();
      if (!mounted) {
        return;
      }
      setState(() {
        _canUndo = false;
        _resultSummary = null;
        _revealed.remove('result');
      });
      senToast(context, '已撤销本次智能体操作');
    } catch (e) {
      if (!mounted) {
        return;
      }
      senToast(context, '撤销失败：${senErrorText(e)}');
    }
  }

  Future<void> _pickDeadline(_AgentItem item) async {
    final current = DatabaseHelper.parseDateTime(item.data['deadline']);
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (date == null || !mounted) {
      return;
    }
    final time = await showTimePicker(
      context: context,
      initialTime: current != null
          ? TimeOfDay.fromDateTime(current)
          : const TimeOfDay(hour: 23, minute: 59),
    );
    if (time == null || !mounted) {
      return;
    }
    setState(() {
      item.data['deadline'] = DatabaseHelper.formatDateTime(
        DateTime(date.year, date.month, date.day, time.hour, time.minute),
      );
      item.data['ambiguous'] = false;
      item.data['clarify_question'] = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: widget.embedded ? Colors.transparent : null,
      appBar: widget.embedded
          ? null
          : AppBar(
        title: const Text('智能体'),
        actions: [
          IconButton(
            tooltip: '调用日志',
            onPressed: () => Navigator.of(context).push(
              senRoute<void>(const AgentLogPage()),
            ),
            icon: const Icon(Icons.receipt_long_outlined, size: 21),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, widget.embedded ? 4 : 16, 16, 24),
        children: [
          StaggeredEntry(index: 0, child: _buildInputCard()),
          if (_parsing) ...[
            const SizedBox(height: SenMetrics.gap),
            const SenPulseLoading(text: '智能体思考中…'),
          ],
          if (_parseError != null) ...[
            const SizedBox(height: SenMetrics.gap),
            SenErrorCard(
              title: '指令解析失败',
              message: _parseError!,
              onRetry: _parse,
            ),
          ],
          if (_intentSummary != null && !_parsing) ...[
            const SizedBox(height: SenMetrics.gap),
            StaggeredEntry(index: 1, child: _buildPipelineCard()),
            const SizedBox(height: SenMetrics.gap),
            StaggeredEntry(index: 2, child: _buildIntentCard()),
            if (_items.isNotEmpty) ...[
              const SizedBox(height: SenMetrics.gap),
              const SenSectionTitle(title: '待创建事务', icon: Icons.assignment_outlined),
              for (var i = 0; i < _items.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: StaggeredEntry(index: 3 + i, child: _buildItemCard(_items[i])),
                ),
            ],
            if (_ledgers.isNotEmpty) ...[
              const SizedBox(height: SenMetrics.gap),
              const SenSectionTitle(
                title: '待记账',
                icon: Icons.account_balance_wallet_outlined,
              ),
              for (var i = 0; i < _ledgers.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _buildLedgerCard(i),
                ),
            ],
            if (_toolPlan.isNotEmpty) ...[
              const SizedBox(height: SenMetrics.gap),
              _buildToolPlanCard(),
            ],
            if (_executeError != null) ...[
              const SizedBox(height: SenMetrics.gap),
              SenErrorCard(
                title: '执行失败',
                message: '$_executeError（已回滚本次写入）',
                onRetry: _execute,
              ),
            ],
            if (_resultSummary != null) ...[
              const SizedBox(height: SenMetrics.gap),
              _buildResultCard(),
            ],
            const SizedBox(height: SenMetrics.gap),
            if (_hasAmbiguous) ...[
              const Text(
                '有事务时间待确认，确认后才能执行',
                style: TextStyle(fontSize: 12, color: Color(0xFFC99A4B)),
              ),
              const SizedBox(height: 10),
            ],
            FilledButton.icon(
              onPressed: _executing ? null : _execute,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              icon: _executing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.play_circle_outline, size: 19),
              label: Text(_executing ? '正在执行工具调用…' : '确认执行'),
            ),
            if (_canUndo) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _undo,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                ),
                icon: const Icon(Icons.undo, size: 18),
                label: const Text('撤销本次智能体操作'),
              ),
            ],
          ],
          const SizedBox(height: 28),
        ],
      ),
    );
  }

  Widget _buildInputCard() {
    return SenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SenCat(size: 46, showBowl: false),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const <Widget>[
                    Text(
                      '跟我说一句话',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: SenColors.textDark,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      '作业、会议、提醒、记账都能一起安排',
                      style: TextStyle(fontSize: 11.5, color: SenColors.textBody),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _instructionController,
            maxLines: 4,
            decoration: const InputDecoration(
              hintText: '例如：下周三前把高数第三章作业交到雨课堂，需要PDF报告和源码；'
                  '周五15:00在A201开班会；买打印纸35元',
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final example in _examples)
                GestureDetector(
                  onTap: () => setState(() {
                    _instructionController.text = example;
                  }),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: SenColors.done.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      example.length > 18
                          ? '${example.substring(0, 18)}…'
                          : example,
                      style: const TextStyle(
                        fontSize: 11,
                        color: SenColors.textBody,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _parsing || _executing ? null : _parse,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
            icon: const Icon(Icons.auto_awesome, size: 18),
            label: Text(_parsing ? '解析中…' : '让智能体解析'),
          ),
        ],
      ),
    );
  }

  Widget _buildPipelineCard() {
    return SenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '执行链路',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: SenColors.textDark,
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < _pipeline.length; i++)
            _buildPipelineStep(i, _pipeline[i][0], _pipeline[i][1]),
        ],
      ),
    );
  }

  Widget _buildPipelineStep(int index, String key, String label) {
    final done = _revealed.contains(key);
    final active = _executing && done;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: done ? SenColors.green : SenColors.line,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: active
                ? const SizedBox(
                    width: 11,
                    height: 11,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.6,
                      color: Colors.white,
                    ),
                  )
                : AnimatedScale(
                    scale: done ? 1 : 0.6,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      done ? Icons.check : Icons.circle,
                      size: done ? 12 : 6,
                      color: done ? Colors.white : SenColors.textMuted,
                    ),
                  ),
          ),
          const SizedBox(width: 10),
          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 220),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: done ? FontWeight.w600 : FontWeight.w400,
              color: done ? SenColors.textDark : SenColors.textMuted,
            ),
            child: Text('${index + 1}. $label'),
          ),
        ],
      ),
    );
  }

  Widget _buildIntentCard() {
    return SenCard(
      color: SenColors.done.withValues(alpha: 0.4),
      child: Row(
        children: [
          const Icon(Icons.tips_and_updates_outlined, size: 19, color: SenColors.green),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '$_intentSummary',
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.5,
                fontWeight: FontWeight.w600,
                color: SenColors.textDark,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItemCard(_AgentItem item) {
    final ambiguous = item.data['ambiguous'] == true;
    final deadlineText = item.data['deadline'] == null ||
            '${item.data['deadline']}'.trim().isEmpty
        ? '请选择时间'
        : '${item.data['deadline']}';
    return SenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (ambiguous) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: SenColors.warm.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '时间待确认',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: SenColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${item.data['clarify_question'] ?? 'AI不确定具体时间，请确认'}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      height: 1.5,
                      color: SenColors.textBody,
                    ),
                  ),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => setState(() {
                          item.data['ambiguous'] = false;
                        }),
                        child: const Text('我已确认'),
                      ),
                      TextButton(
                        onPressed: () => _pickDeadline(item),
                        child: const Text('修改时间'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: item.courseController,
                  decoration: const InputDecoration(labelText: '课程'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: item.titleController,
                  decoration: const InputDecoration(labelText: '标题'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(SenMetrics.radiusSmall),
            onTap: () => _pickDeadline(item),
            child: InputDecorator(
              decoration: const InputDecoration(labelText: '截止时间'),
              child: Row(
                children: [
                  Expanded(child: Text(deadlineText)),
                  const Icon(Icons.access_time, size: 17, color: SenColors.textMuted),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: '${item.data['type'] ?? '作业'}',
                  decoration: const InputDecoration(labelText: '类型'),
                  items: const <String>['作业', '会议', '生活', '提醒']
                      .map(
                        (option) => DropdownMenuItem<String>(
                          value: option,
                          child: Text(option),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => item.data['type'] = value);
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: '${item.data['priority'] ?? '中'}',
                  decoration: const InputDecoration(labelText: '优先级'),
                  items: const <String>['高', '中', '低']
                      .map(
                        (option) => DropdownMenuItem<String>(
                          value: option,
                          child: Text(option),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => item.data['priority'] = value);
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: item.locationController,
            decoration: const InputDecoration(labelText: '地点'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: item.summaryController,
            decoration: const InputDecoration(labelText: '摘要'),
          ),
          if (item.materials.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final material in item.materials)
                  SenTag(text: material, color: SenColors.sky),
              ],
            ),
          ],
          if (item.steps.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '步骤：${item.steps.join(' → ')}',
              style: const TextStyle(fontSize: 11, color: SenColors.textMuted),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLedgerCard(int index) {
    final ledger = _ledgers[index];
    final amount = (ledger['amount'] as num?)?.toDouble() ?? 0;
    return SenCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          const Icon(
            Icons.account_balance_wallet_outlined,
            size: 18,
            color: SenColors.green,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${ledger['note'] ?? ''} · ${ledger['category'] ?? '其他'}',
              style: const TextStyle(fontSize: 12.5, color: SenColors.textDark),
            ),
          ),
          Text(
            '¥${amount.toStringAsFixed(2)}',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFFC97B7B),
            ),
          ),
          IconButton(
            onPressed: () => setState(() => _ledgers.removeAt(index)),
            icon: const Icon(Icons.close, size: 16),
            color: SenColors.textMuted,
            tooltip: '不记这笔',
          ),
        ],
      ),
    );
  }

  Widget _buildToolPlanCard() {
    return SenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '计划调用的本地工具',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: SenColors.textDark,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final tool in _toolPlan)
                SenTag(
                  text: tool,
                  color: _revealed.contains('tools')
                      ? SenColors.done
                      : SenColors.line,
                  icon: _revealed.contains('tools') ? Icons.check : Icons.build,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildResultCard() {
    return SenCard(
      color: SenColors.done.withValues(alpha: 0.55),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.eco, size: 20, color: SenColors.green),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '执行完成',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: SenColors.textDark,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$_resultSummary',
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: SenColors.textBody,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  '已写入本地数据库，并记录到调用日志',
                  style: TextStyle(fontSize: 10.5, color: SenColors.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
