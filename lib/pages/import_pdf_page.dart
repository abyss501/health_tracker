import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../database_helper.dart';
import '../services/ai_service.dart';
import '../services/document_parser.dart';

/// 粘贴口头通知或导入作业要求文档，AI 识别全部事务后确认保存。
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

  bool _isParsing = false;
  bool _isExtracting = false;
  bool _isSaving = false;
  String? _parseError;
  String? _extractError;
  String? _saveError;

  bool get _isBusy => _isParsing || _isExtracting || _isSaving;

  @override
  void dispose() {
    _noticeController.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _errorMessage(Object error) {
    final message = error.toString();
    if (message.startsWith('Exception: ')) {
      return message.substring('Exception: '.length);
    }
    return message;
  }

  String _todayText() {
    final now = DateTime.now();
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    return '${now.year}-$month-$day';
  }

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

  // ---------------- 文档提取 ----------------

  Future<void> _pickDocuments() async {
    if (_isBusy) {
      return;
    }
    setState(() {
      _isExtracting = true;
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
        setState(() {
          _isExtracting = false;
        });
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
        _isExtracting = false;
        _extractError = '选择文件失败：${_errorMessage(e)}';
      });
    }
  }

  Future<void> _extractAll() async {
    setState(() {
      _isExtracting = true;
      _extractError = null;
    });
    final failures = <String>[];
    for (final doc in _docs) {
      if (doc.text != null) {
        continue;
      }
      try {
        final bytes = await doc.readBytes();
        final text = await DocumentParser.extractTextFromBytes(doc.name, bytes);
        doc.text = text;
      } catch (e) {
        doc.error = _errorMessage(e);
        failures.add('${doc.name}：${doc.error}');
      }
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _isExtracting = false;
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

  // ---------------- AI 识别 ----------------

  Future<void> _parse() async {
    if (_isBusy) {
      return;
    }
    final text = _combinedText();
    if (text.isEmpty) {
      _showMessage('请先粘贴通知文字或导入文档');
      return;
    }
    setState(() {
      _isParsing = true;
      _parseError = null;
    });
    try {
      final result = await _aiService.parseNoticeOrDocument(text, _todayText());
      if (!mounted) {
        return;
      }
      setState(() {
        _isParsing = false;
        _items
          ..clear()
          ..addAll(result.map(_EditableItem.fromParsed));
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isParsing = false;
        _parseError = _errorMessage(e);
      });
    }
  }

  // ---------------- 保存 ----------------

  Future<void> _save() async {
    if (_items.isEmpty || _isSaving) {
      return;
    }
    for (final item in _items) {
      item.syncFromControllers();
    }
    final ambiguousCount =
        _items.where((item) => item.data['ambiguous'] == true).length;
    if (ambiguousCount > 0) {
      _showMessage('还有 $ambiguousCount 条事务的时间待确认，请先修改或确认');
      return;
    }
    for (final item in _items) {
      if (item.data['title'].toString().trim().isEmpty) {
        _showMessage('事务标题不能为空，请补全后保存');
        return;
      }
      if (DatabaseHelper.parseDateTime(item.data['deadline']) == null) {
        _showMessage('“${item.data['title']}”的截止时间无效，请重新选择');
        return;
      }
    }
    setState(() {
      _isSaving = true;
      _saveError = null;
    });
    try {
      final createdAt = DateTime.now().toIso8601String();
      for (final item in _items) {
        final data = item.data;
        final taskId = await DatabaseHelper.instance.insertTask(
          <String, dynamic>{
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
          },
        );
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
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已保存${_items.length}个事务')),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSaving = false;
        _saveError = '保存失败：${_errorMessage(e)}，已保留全部内容，可重试';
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
      lastDate: DateTime(now.year + 2),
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

  void _confirmAmbiguous(_EditableItem item) {
    setState(() {
      item.data['ambiguous'] = false;
    });
  }

  void _addMaterial(_EditableItem item) {
    final text = item.materialInputController.text.trim();
    if (text.isEmpty) {
      _showMessage('请输入材料名称');
      return;
    }
    setState(() {
      item.materials.add(text);
      item.materialInputController.clear();
    });
  }

  void _removeMaterial(_EditableItem item, int index) {
    setState(() {
      item.materials.removeAt(index);
    });
  }

  // ---------------- 界面 ----------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('粘贴通知/导入要求')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildInputCard(),
            const SizedBox(height: 16),
            _buildButtons(),
            if (_isExtracting) ...[
              const SizedBox(height: 16),
              _buildLoadingCard('正在提取文档文字…'),
            ],
            if (_extractError != null) ...[
              const SizedBox(height: 16),
              _buildErrorCard(
                title: '文档提取失败',
                message: _extractError!,
                onRetry: _isBusy ? null : _retryExtract,
              ),
            ],
            if (_docs.isNotEmpty) ...[
              const SizedBox(height: 16),
              _buildDocList(),
            ],
            if (_isParsing) ...[
              const SizedBox(height: 16),
              _buildLoadingCard('正在调用AI识别事务…'),
            ],
            if (_parseError != null) ...[
              const SizedBox(height: 16),
              _buildErrorCard(
                title: 'AI识别失败',
                message: _parseError!,
                onRetry: _isBusy ? null : _parse,
              ),
            ],
            const SizedBox(height: 24),
            if (_items.isEmpty)
              _buildGuideCard()
            else ...[
              _buildSectionTitle(
                '识别到 ${_items.length} 条事务（可编辑后保存）',
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < _items.length; i++) ...[
                _buildItemCard(_items[i]),
                if (i < _items.length - 1) const SizedBox(height: 16),
              ],
              const SizedBox(height: 16),
              if (_saveError != null) ...[
                _buildErrorCard(
                  title: '保存失败',
                  message: _saveError!,
                  onRetry: _isBusy ? null : _save,
                ),
                const SizedBox(height: 16),
              ],
              if (_hasAmbiguous) ...[
                Text(
                  '有事务时间待确认，确认后才能保存',
                  style: TextStyle(fontSize: 13, color: Colors.orange[700]),
                ),
                const SizedBox(height: 12),
              ],
              FilledButton.icon(
                onPressed: _isSaving ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.teal,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                ),
                icon: _isSaving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_outlined, size: 18),
                label: Text(_isSaving ? '正在保存…' : '确认保存'),
              ),
              const SizedBox(height: 24),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCard({required Widget child}) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey[200]!),
      ),
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
    );
  }

  Widget _buildLoadingCard(String text) {
    return _buildCard(
      child: Row(
        children: [
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }

  Widget _buildErrorCard({
    required String title,
    required String message,
    required VoidCallback? onRetry,
  }) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.red.withValues(alpha: 0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.error_outline, size: 20, color: Colors.red[400]),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              message,
              style: TextStyle(fontSize: 13, height: 1.5, color: Colors.grey[700]),
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputCard() {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '口头通知',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            '示例：下周三高数交第三章作业，需要PDF报告和源码；周五15:00在A201开班会',
            style: TextStyle(fontSize: 12, height: 1.5, color: Colors.grey[600]),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _noticeController,
            maxLines: 6,
            decoration: InputDecoration(
              hintText: '把老师发的口头通知、群消息或作业要求粘贴到这里…',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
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
          onPressed: _isBusy ? null : _parse,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.teal,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(48),
          ),
          icon: const Icon(Icons.auto_awesome, size: 18),
          label: const Text('AI识别粘贴文字'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _isBusy ? null : _pickDocuments,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(44),
          ),
          icon: const Icon(Icons.upload_file, size: 18),
          label: const Text('选择文档(PDF/Word/PPT/TXT)'),
        ),
      ],
    );
  }

  Widget _buildDocList() {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '已导入文档（${_docs.length}）',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < _docs.length; i++) ...[
            _buildDocItem(_docs[i]),
            if (i < _docs.length - 1) const SizedBox(height: 12),
          ],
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
              size: 18,
              color: doc.error != null ? Colors.red[400] : Colors.teal,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                doc.name,
                style: const TextStyle(fontSize: 13),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              doc.error != null
                  ? '提取失败'
                  : text != null
                      ? '${text.length}字'
                      : '待提取',
              style: TextStyle(
                fontSize: 12,
                color: doc.error != null ? Colors.red[400] : Colors.grey[600],
              ),
            ),
          ],
        ),
        if (doc.error != null) ...[
          const SizedBox(height: 6),
          Text(
            doc.error!,
            style: TextStyle(fontSize: 12, color: Colors.red[400]),
          ),
        ] else if (text != null) ...[
          const SizedBox(height: 6),
          Text(
            text.length > 120 ? '${text.substring(0, 120)}…' : text,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, height: 1.5, color: Colors.grey[600]),
          ),
        ],
      ],
    );
  }

  Widget _buildGuideCard() {
    return _buildCard(
      child: Column(
        children: [
          Icon(Icons.chat_bubble_outline, size: 48, color: Colors.grey[400]),
          const SizedBox(height: 12),
          Text(
            _combinedText().isEmpty
                ? '粘贴口头通知或导入作业要求文档\nAI会自动识别其中的作业、会议和生活事务'
                : '内容已就绪，点击上方“AI识别粘贴文字”开始识别',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, height: 1.6, color: Colors.grey[700]),
          ),
        ],
      ),
    );
  }

  Widget _buildItemCard(_EditableItem item) {
    final ambiguous = item.data['ambiguous'] == true;
    final deadlineText = DatabaseHelper.parseDateTime(item.data['deadline']) ==
            null
        ? '时间无效，请重新选择'
        : '${item.data['deadline']}';
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (ambiguous) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.help_outline,
                        size: 18,
                        color: Colors.orange[700],
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        '时间待确认',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${item.data['clarify_question'] ?? 'AI不确定截止时间，请确认'}',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      color: Colors.grey[700],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => _confirmAmbiguous(item),
                        child: const Text('我已确认该时间'),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () => _pickDeadline(item),
                        child: const Text('修改时间'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: item.courseController,
            decoration: InputDecoration(
              labelText: '课程',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: item.titleController,
            decoration: InputDecoration(
              labelText: '标题',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 12),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _pickDeadline(item),
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: '截止时间',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Row(
                children: [
                  Expanded(child: Text(deadlineText)),
                  Icon(Icons.access_time, size: 18, color: Colors.grey[500]),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: '${item.data['type']}',
                  decoration: InputDecoration(
                    labelText: '类型',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  items: const ['作业', '会议', '生活']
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
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: '${item.data['priority']}',
                  decoration: InputDecoration(
                    labelText: '优先级',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  items: const ['高', '中', '低']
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
          const SizedBox(height: 12),
          TextField(
            controller: item.locationController,
            decoration: InputDecoration(
              labelText: '地点',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: item.formatController,
            decoration: InputDecoration(
              labelText: '提交格式',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: item.platformController,
            decoration: InputDecoration(
              labelText: '提交平台',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: item.summaryController,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: '摘要',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '材料清单（保存后可在详情页勾选备齐状态）',
            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
          ),
          const SizedBox(height: 8),
          if (item.materials.isEmpty)
            Text('没有识别到材料要求', style: TextStyle(fontSize: 12, color: Colors.grey[500]))
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < item.materials.length; i++)
                  InputChip(
                    label: Text(item.materials[i]),
                    onDeleted: () => _removeMaterial(item, i),
                  ),
              ],
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: item.materialInputController,
                  decoration: InputDecoration(
                    hintText: '补充材料名称',
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: () => _addMaterial(item),
                icon: const Icon(Icons.add_circle_outline),
                color: Colors.teal,
                tooltip: '添加材料',
              ),
            ],
          ),
          if (item.steps.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              '步骤预览',
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < item.steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '${i + 1}. ${item.steps[i]}',
                  style: const TextStyle(fontSize: 12),
                ),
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
