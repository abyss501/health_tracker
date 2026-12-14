import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../database_helper.dart';
import '../services/ai_service.dart';

/// 导入 PDF 要求：选择 PDF → 提取文字 → AI 解析 → 确认保存作业。
class ImportPdfPage extends StatefulWidget {
  const ImportPdfPage({super.key});

  @override
  State<ImportPdfPage> createState() => _ImportPdfPageState();
}

class _ImportPdfPageState extends State<ImportPdfPage> {
  final AIService _aiService = AIService();
  final TextEditingController _courseController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _deadlineController = TextEditingController();
  final TextEditingController _formatController = TextEditingController();
  final TextEditingController _platformController = TextEditingController();
  final TextEditingController _summaryController = TextEditingController();

  DateTime? _deadline;
  String? _pdfName;
  String? _pdfText;
  String? _error;
  List<String> _steps = <String>[];
  bool _isExtracting = false;
  bool _isAnalyzing = false;
  bool _isSaving = false;

  bool get _isBusy => _isExtracting || _isAnalyzing || _isSaving;

  @override
  void dispose() {
    _courseController.dispose();
    _titleController.dispose();
    _deadlineController.dispose();
    _formatController.dispose();
    _platformController.dispose();
    _summaryController.dispose();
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

  Future<void> _pickPdf() async {
    if (_isBusy) {
      return;
    }
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: <String>['pdf'],
      );
      if (files.isEmpty) {
        return;
      }
      final file = files.first;
      final bytes = await file.xFile.readAsBytes();
      if (bytes.isEmpty) {
        if (!mounted) {
          return;
        }
        setState(() {
          _pdfName = file.name;
          _error = '无法读取所选PDF文件，请重新选择';
        });
        return;
      }

      setState(() {
        _pdfName = file.name;
        _pdfText = null;
        _error = null;
        _steps = <String>[];
        _isExtracting = true;
      });

      await Future<void>.value();
      final text = _readPdfText(bytes);
      if (!mounted) {
        return;
      }
      if (text.isEmpty) {
        setState(() {
          _isExtracting = false;
          _error = '没有从PDF中识别出文字，请手动填写作业信息';
        });
        return;
      }

      setState(() {
        _isExtracting = false;
        _pdfText = text;
      });
      await _analyze(text);
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isExtracting = false;
        _error = 'PDF读取失败：${_errorMessage(e)}';
      });
    }
  }

  String _readPdfText(Uint8List bytes) {
    final document = PdfDocument(inputBytes: bytes);
    final buffer = StringBuffer();
    try {
      final extractor = PdfTextExtractor(document);
      for (var i = 0; i < document.pages.count; i++) {
        final text = extractor.extractText(
          startPageIndex: i,
          endPageIndex: i,
        );
        if (text.trim().isNotEmpty) {
          buffer.writeln(text);
        }
      }
    } finally {
      document.dispose();
    }
    return buffer.toString().trim();
  }

  Future<void> _analyze(String text) async {
    setState(() {
      _isAnalyzing = true;
      _error = null;
    });
    try {
      final data = await _aiService.extractHomeworkFromText(text);
      if (!mounted) {
        return;
      }
      setState(() {
        _isAnalyzing = false;
        _applyAiData(data);
      });
      _showMessage('AI 已提取作业信息，请确认后保存');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isAnalyzing = false;
        _error = _errorMessage(e);
      });
    }
  }

  void _applyAiData(Map<String, dynamic> data) {
    _courseController.text = (data['course'] as String?) ?? '';
    _titleController.text = (data['title'] as String?) ?? '';
    _formatController.text = (data['submit_format'] as String?) ?? '';
    _platformController.text = (data['submit_platform'] as String?) ?? '';
    _summaryController.text = (data['summary'] as String?) ?? '';
    final deadline = DatabaseHelper.parseDateTime(data['deadline']);
    _deadline = deadline;
    _deadlineController.text = deadline == null
        ? ''
        : DatabaseHelper.formatDateTime(deadline);
    final steps = data['steps'];
    if (steps is List) {
      _steps = steps.map((step) => step.toString()).toList();
    } else {
      _steps = <String>[];
    }
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final base = _deadline ?? now.add(const Duration(days: 1));
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: base,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
      helpText: '选择截止日期',
    );
    if (pickedDate == null || !mounted) {
      return;
    }
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(base),
      helpText: '选择截止时间',
    );
    final time = pickedTime ?? const TimeOfDay(hour: 23, minute: 59);
    setState(() {
      _deadline = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        time.hour,
        time.minute,
      );
      _deadlineController.text = DatabaseHelper.formatDateTime(_deadline!);
    });
  }

  Future<void> _saveTask() async {
    if (_isBusy) {
      return;
    }
    final course = _courseController.text.trim();
    if (course.isEmpty) {
      _showMessage('请输入课程名称');
      return;
    }
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      _showMessage('请输入作业标题');
      return;
    }
    final deadline = _deadline;
    if (deadline == null) {
      _showMessage('请选择截止日期时间');
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final helper = DatabaseHelper.instance;
      final now = DateTime.now();
      final taskId = await helper.insertTask(<String, dynamic>{
        'course': course,
        'title': title,
        'deadline': DatabaseHelper.formatDateTime(deadline),
        'submit_format': _formatController.text.trim(),
        'submit_platform': _platformController.text.trim(),
        'note': _summaryController.text.trim(),
        'status': DatabaseHelper.statusInProgress,
        'created_at': now.toIso8601String(),
      });
      for (var i = 0; i < _steps.length; i++) {
        await helper.insertStep(<String, dynamic>{
          'task_id': taskId,
          'step_title': _steps[i],
          'is_done': 0,
          'sort_order': i + 1,
          'created_at': now.toIso8601String(),
        });
      }
      if (!mounted) {
        return;
      }
      _showMessage('作业已保存');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSaving = false;
      });
      _showMessage('保存失败：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('导入PDF要求')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildPickerCard(),
            if (_isExtracting || _isAnalyzing) ...[
              const SizedBox(height: 16),
              _buildLoadingCard(),
            ],
            if (_error != null) ...[
              const SizedBox(height: 16),
              _buildErrorCard(_error!),
            ],
            if (_pdfText != null && !_isAnalyzing && _error == null) ...[
              const SizedBox(height: 16),
              _buildSuccessHint(),
            ],
            const SizedBox(height: 16),
            _buildFormCard(),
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

  Widget _buildPickerCard() {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '选择作业要求 PDF',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            _pdfName == null ? '支持 .pdf 文件，可自动提取课程、标题与截止时间' : '已选择：$_pdfName',
            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _isBusy ? null : _pickPdf,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.teal,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(48),
            ),
            icon: const Icon(Icons.upload_file),
            label: Text(_pdfName == null ? '选择PDF文件' : '重新选择PDF'),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingCard() {
    return _buildCard(
      child: Row(
        children: [
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _isExtracting ? '正在提取PDF文字…' : '正在调用AI提取作业要求…',
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorCard(String message) {
    final canRetryWithText = _pdfText != null;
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
                const Text(
                  'AI解析失败',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              message,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: Colors.grey[700],
              ),
            ),
            const SizedBox(height: 12),
            if (canRetryWithText)
              FilledButton.tonalIcon(
                onPressed: _isBusy ? null : () => _analyze(_pdfText!),
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('重试'),
              )
            else
              FilledButton.tonalIcon(
                onPressed: _isBusy ? null : _pickPdf,
                icon: const Icon(Icons.upload_file, size: 18),
                label: const Text('重新选择PDF'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuccessHint() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.teal.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_circle_outline, size: 20, color: Colors.teal),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'AI 已提取作业信息，可修改后保存作业',
              style: TextStyle(fontSize: 13, color: Colors.grey[700]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormCard() {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '作业信息',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _courseController,
            enabled: !_isSaving,
            decoration: const InputDecoration(
              labelText: '课程',
              hintText: '例如：高等数学',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _titleController,
            enabled: !_isSaving,
            decoration: const InputDecoration(
              labelText: '作业标题',
              hintText: '例如：第三章作业',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _deadlineController,
            readOnly: true,
            enabled: !_isSaving,
            onTap: _isSaving ? null : _pickDeadline,
            decoration: const InputDecoration(
              labelText: '截止日期时间',
              hintText: '点击选择',
              border: OutlineInputBorder(),
              suffixIcon: Icon(Icons.calendar_today_outlined),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _formatController,
            enabled: !_isSaving,
            decoration: const InputDecoration(
              labelText: '提交格式',
              hintText: '选填，例如：PDF',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _platformController,
            enabled: !_isSaving,
            decoration: const InputDecoration(
              labelText: '提交平台',
              hintText: '选填，例如：学习通',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _summaryController,
            enabled: !_isSaving,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: '要求摘要',
              hintText: '选填，一句话要求摘要',
              border: OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
          ),
          if (_steps.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text(
              'AI 预拆解步骤',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < _steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${i + 1}.',
                      style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _steps[i],
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _isBusy ? null : _saveTask,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.teal,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(48),
            ),
            child: _isSaving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('确认保存作业'),
          ),
        ],
      ),
    );
  }
}
