import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../database_helper.dart';
import '../services/ai_service.dart';
import '../services/document_parser.dart';
import '../theme/sen_theme.dart';
import '../widgets/sen_art.dart';
import '../widgets/sen_widgets.dart';

/// 粘贴口头通知或导入要求文档，AI 识别多个事务后确认保存。
class ImportPdfPage extends StatefulWidget {
  const ImportPdfPage({super.key});

  @override
  State<ImportPdfPage> createState() => _ImportPdfPageState();
}

class _ImportPdfPageState extends State<ImportPdfPage> {
  final AIService _aiService = AIService();
  final TextEditingController _noticeController = TextEditingController();

  final List<_PickedDoc> _docs = <_PickedDoc>[];
  final List<_EditableItem> _items = <_EditableItem>[];

  bool _parsing = false;
  bool _extracting = false;
  bool _saving = false;
  String? _parseError;
  String? _extractError;
  String? _saveError;

  bool get _busy => _parsing || _extracting || _saving;

  @override
  void dispose() {
    _noticeController.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  String _today() => DatabaseHelper.formatDateOnly(DateTime.now());

  String _combinedText() {
    final buffer = StringBuffer();
    final notice = _noticeController.text.trim();
    if (notice.isNotEmpty) {
      buffer.writeln(notice);
    }
    for (final doc in _docs) {
      final text = doc.text?.trim() ?? '';
      if (text.isNotEmpty) {
        buffer.writeln(text);
      }
    }
    return buffer.toString().trim();
  }

  bool get _hasAmbiguous =>
      _items.any((item) => item.data['ambiguous'] == true);

  Future<void> _pickDocuments() async {
    if (_busy) {
      return;
    }
    setState(() {
      _extracting = true;
      _extractError = null;
    });
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: <String>['pdf', 'doc', 'docx', 'ppt', 'pptx', 'txt'],
      );
      if (!mounted) {
        return;
      }
      if (files.isEmpty) {
        setState(() => _extracting = false);
        return;
      }
      for (final file in files) {
        _docs.add(
          _PickedDoc(name: file.name, readBytes: file.xFile.readAsBytes),
        );
      }
      await _extractAll();
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _extracting = false;
        _extractError = '选择文件失败：${senErrorText(e)}';
      });
    }
  }

  Future<void> _extractAll() async {
    setState(() {
      _extracting = true;
      _extractError = null;
    });
    final failures = <String>[];
    for (final doc in _docs) {
      if (doc.text != null) {
        continue;
      }
      try {
        final bytes = await doc.readBytes();
        doc.text = await DocumentParser.extractTextFromBytes(doc.name, bytes);
      } catch (e) {
        doc.error = senErrorText(e);
        failures.add('${doc.name}：${doc.error}');
      }
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _extracting = false;
      _extractError = failures.isEmpty ? null : failures.join('\n');
    });
  }

  Future<void> _retryExtract() async {
    for (final doc in _docs) {
      if (doc.error != null) {
        doc.error = null;
        doc.text = null;
      }
    }
    await _extractAll();
  }

  Future<void> _parse() async {
    if (_busy) {
      return;
    }
    final text = _combinedText();
    if (text.isEmpty) {
      senToast(context, '请先粘贴通知文字或导入文档');
      return;
    }
    setState(() {
      _parsing = true;
      _parseError = null;
    });
    try {
      final result = await _aiService.parseNoticeOrDocument(text, _today());
      if (!mounted) {
        return;
      }
      for (final item in _items) {
        item.dispose();
      }
      setState(() {
        _parsing = false;
        _items
          ..clear()
          ..addAll(result.map(_EditableItem.fromParsed));
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _parsing = false;
        _parseError = senErrorText(e);
      });
    }
  }

  Future<void> _save() async {
    if (_items.isEmpty || _saving) {
      return;
    }
    for (final item in _items) {
      item.syncFromControllers();
    }
    final ambiguousCount =
        _items.where((item) => item.data['ambiguous'] == true).length;
    if (ambiguousCount > 0) {
      senToast(context, '还有 $ambiguousCount 条事务时间待确认');
      return;
    }
    for (final item in _items) {
      if ('${item.data['title']}'.trim().isEmpty) {
        senToast(context, '事务标题不能为空');
        return;
      }
      if (DatabaseHelper.parseDateTime(item.data['deadline']) == null) {
        senToast(context, '“${item.data['title']}”的截止时间无效');
        return;
      }
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final createdAt = DateTime.now().toIso8601String();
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
      bumpDataVersion();
      if (!mounted) {
        return;
      }
      senToast(context, '已保存 ${_items.length} 个事务');
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _saveError = '保存失败：${senErrorText(e)}，内容已保留';
      });
    }
  }

  Future<void> _pickDeadline(_EditableItem item) async {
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

  void _addMaterial(_EditableItem item) {
    final text = item.materialInputController.text.trim();
    if (text.isEmpty) {
      senToast(context, '请输入材料名称');
      return;
    }
    setState(() {
      item.materials.add(text);
      item.materialInputController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('粘贴通知 / 导入要求')),
      body: ListView(
        padding: const EdgeInsets.all(SenMetrics.page),
        children: [
          StaggeredEntry(index: 0, child: _buildInputCard()),
          const SizedBox(height: SenMetrics.gap),
          _buildButtons(),
          if (_extracting) ...[
            const SizedBox(height: SenMetrics.gap),
            const SenPulseLoading(text: '正在提取文档文字…'),
          ],
          if (_extractError != null) ...[
            const SizedBox(height: SenMetrics.gap),
            SenErrorCard(
              title: '文档提取失败',
              message: _extractError!,
              onRetry: _busy ? null : _retryExtract,
            ),
          ],
          if (_docs.isNotEmpty) ...[
            const SizedBox(height: SenMetrics.gap),
            _buildDocList(),
          ],
          if (_parsing) ...[
            const SizedBox(height: SenMetrics.gap),
            const SenPulseLoading(text: '智能体思考中…正在识别事务'),
          ],
          if (_parseError != null) ...[
            const SizedBox(height: SenMetrics.gap),
            SenErrorCard(
              title: 'AI识别失败',
              message: '$_parseError\n粘贴的文字与已选文件都已保留',
              onRetry: _busy ? null : _parse,
            ),
          ],
          const SizedBox(height: 24),
          if (_items.isEmpty)
            _buildGuideCard()
          else ...[
            SenSectionTitle(
              title: '识别到 ${_items.length} 条事务',
              icon: Icons.checklist_rtl,
            ),
            for (var i = 0; i < _items.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: StaggeredEntry(index: i, child: _buildItemCard(_items[i])),
              ),
            if (_saveError != null) ...[
              SenErrorCard(
                title: '保存失败',
                message: _saveError!,
                onRetry: _busy ? null : _save,
              ),
              const SizedBox(height: 14),
            ],
            if (_hasAmbiguous) ...[
              const Text(
                '有事务时间待确认，确认后才能保存',
                style: TextStyle(fontSize: 12, color: Color(0xFFC99A4B)),
              ),
              const SizedBox(height: 10),
            ],
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.save_outlined, size: 18),
              label: Text(_saving ? '正在保存…' : '确认保存'),
            ),
            const SizedBox(height: 28),
          ],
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
              const SenCat(size: 44, showBowl: false),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  '把通知粘给我',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: SenColors.textDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            '示例：下周三高数交第三章作业，需要PDF报告和源码；周五15:00在A201开班会',
            style: TextStyle(fontSize: 11, height: 1.5, color: SenColors.textMuted),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _noticeController,
            maxLines: 6,
            decoration: const InputDecoration(
              hintText: '粘贴老师的口头通知、群消息或作业要求…',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildButtons() {
    return Column(
      children: [
        FilledButton.icon(
          onPressed: _busy ? null : _parse,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          icon: const Icon(Icons.auto_awesome, size: 18),
          label: const Text('AI识别粘贴文字'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _busy ? null : _pickDocuments,
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
          icon: const Icon(Icons.upload_file, size: 18),
          label: const Text('选择文档(PDF/Word/PPT/TXT)'),
        ),
      ],
    );
  }

  Widget _buildDocList() {
    return SenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '已导入文档（${_docs.length}）',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: SenColors.textDark,
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < _docs.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildDocItem(_docs[i]),
            ),
        ],
      ),
    );
  }

  Widget _buildDocItem(_PickedDoc doc) {
    final text = doc.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.insert_drive_file_outlined,
              size: 16,
              color: doc.error != null ? const Color(0xFFD98A8A) : SenColors.green,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                doc.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: SenColors.textDark),
              ),
            ),
            Text(
              doc.error != null
                  ? '提取失败'
                  : text != null
                      ? '${text.length}字'
                      : '待提取',
              style: TextStyle(
                fontSize: 10.5,
                color: doc.error != null
                    ? const Color(0xFFD98A8A)
                    : SenColors.textMuted,
              ),
            ),
          ],
        ),
        if (doc.error != null) ...[
          const SizedBox(height: 4),
          Text(
            doc.error!,
            style: const TextStyle(fontSize: 11, color: Color(0xFFD98A8A)),
          ),
        ] else if (text != null) ...[
          const SizedBox(height: 4),
          Text(
            text.length > 110 ? '${text.substring(0, 110)}…' : text,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, height: 1.5, color: SenColors.textMuted),
          ),
        ],
      ],
    );
  }

  Widget _buildGuideCard() {
    return SenEmptyState(
      message: _combinedText().isEmpty
          ? '粘贴口头通知或导入作业要求文档\nAI 会自动识别其中的作业、会议和生活事务'
          : '内容已就绪，点上方“AI识别粘贴文字”开始识别',
      actionLabel: _combinedText().isEmpty ? null : '开始识别',
      onAction: _combinedText().isEmpty ? null : _parse,
    );
  }

  Widget _buildItemCard(_EditableItem item) {
    final ambiguous = item.data['ambiguous'] == true;
    final deadlineText =
        '${item.data['deadline'] ?? ''}'.trim().isEmpty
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
                    '${item.data['clarify_question'] ?? 'AI不确定截止时间，请确认'}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      height: 1.5,
                      color: SenColors.textBody,
                    ),
                  ),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => setState(
                          () => item.data['ambiguous'] = false,
                        ),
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
                  items: const <String>['作业', '会议', '生活']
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
            controller: item.formatController,
            decoration: const InputDecoration(labelText: '提交格式'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: item.platformController,
            decoration: const InputDecoration(labelText: '提交平台'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: item.summaryController,
            decoration: const InputDecoration(labelText: '摘要'),
          ),
          const SizedBox(height: 12),
          Text(
            '材料清单（保存后可在详情页勾选）',
            style: TextStyle(fontSize: 11, color: SenColors.textMuted),
          ),
          const SizedBox(height: 8),
          if (item.materials.isEmpty)
            Text(
              '没有识别到材料要求',
              style: TextStyle(fontSize: 11, color: SenColors.textMuted),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < item.materials.length; i++)
                  InputChip(
                    label: Text(
                      item.materials[i],
                      style: const TextStyle(fontSize: 11),
                    ),
                    backgroundColor: SenColors.sky.withValues(alpha: 0.5),
                    side: BorderSide.none,
                    onDeleted: () => setState(() => item.materials.removeAt(i)),
                  ),
              ],
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: item.materialInputController,
                  decoration: const InputDecoration(
                    hintText: '补充材料名称',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                onPressed: () => _addMaterial(item),
                icon: const Icon(Icons.add_circle_outline, size: 20),
                color: SenColors.green,
                tooltip: '添加材料',
              ),
            ],
          ),
          if (item.steps.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              '步骤预览',
              style: TextStyle(fontSize: 11, color: SenColors.textMuted),
            ),
            const SizedBox(height: 4),
            for (var i = 0; i < item.steps.length; i++)
              Text(
                '${i + 1}. ${item.steps[i]}',
                style: const TextStyle(fontSize: 11, height: 1.6, color: SenColors.textBody),
              ),
          ],
        ],
      ),
    );
  }
}

/// 已选择待提取的文档。
class _PickedDoc {
  _PickedDoc({required this.name, required this.readBytes});

  final String name;
  final Future<Uint8List> Function() readBytes;
  String? text;
  String? error;
}

/// AI 识别出的可编辑事务。
class _EditableItem {
  _EditableItem.fromParsed(Map<String, dynamic> source)
      : data = source,
        courseController =
            TextEditingController(text: '${source['course'] ?? ''}'),
        titleController = TextEditingController(text: '${source['title'] ?? ''}'),
        locationController =
            TextEditingController(text: '${source['location'] ?? ''}'),
        formatController =
            TextEditingController(text: '${source['submit_format'] ?? ''}'),
        platformController =
            TextEditingController(text: '${source['submit_platform'] ?? ''}'),
        summaryController =
            TextEditingController(text: '${source['summary'] ?? ''}'),
        materialInputController = TextEditingController() {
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
  final TextEditingController formatController;
  final TextEditingController platformController;
  final TextEditingController summaryController;
  final TextEditingController materialInputController;
  final List<String> materials = <String>[];
  final List<String> steps = <String>[];

  void syncFromControllers() {
    data['course'] = courseController.text.trim();
    data['title'] = titleController.text.trim();
    data['location'] = locationController.text.trim();
    data['submit_format'] = formatController.text.trim();
    data['submit_platform'] = platformController.text.trim();
    data['summary'] = summaryController.text.trim();
  }

  void dispose() {
    courseController.dispose();
    titleController.dispose();
    locationController.dispose();
    formatController.dispose();
    platformController.dispose();
    summaryController.dispose();
    materialInputController.dispose();
  }
}
