import 'package:material_ui/material_ui.dart';

import '../database_helper.dart';

/// 手动添加或编辑作业。
class AddHomeworkPage extends StatefulWidget {
  const AddHomeworkPage({super.key, this.task});

  /// 传入任务表示编辑，为空表示新增。
  final Map<String, dynamic>? task;

  @override
  State<AddHomeworkPage> createState() => _AddHomeworkPageState();
}

class _AddHomeworkPageState extends State<AddHomeworkPage> {
  final TextEditingController _courseController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _formatController = TextEditingController();
  final TextEditingController _platformController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  final TextEditingController _deadlineController = TextEditingController();

  DateTime? _deadline;
  bool _isSaving = false;

  bool get _isEditing => widget.task != null;

  @override
  void initState() {
    super.initState();
    final task = widget.task;
    if (task == null) {
      return;
    }
    _courseController.text = (task['course'] as String?) ?? '';
    _titleController.text = (task['title'] as String?) ?? '';
    _formatController.text = (task['submit_format'] as String?) ?? '';
    _platformController.text = (task['submit_platform'] as String?) ?? '';
    _noteController.text = (task['note'] as String?) ?? '';
    _deadline = DatabaseHelper.parseDateTime(task['deadline']);
    _deadlineController.text = _deadline == null
        ? ''
        : DatabaseHelper.formatDateTime(_deadline!);
  }

  @override
  void dispose() {
    _courseController.dispose();
    _titleController.dispose();
    _formatController.dispose();
    _platformController.dispose();
    _noteController.dispose();
    _deadlineController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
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

  Future<void> _save() async {
    if (_isSaving) {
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
      final data = <String, dynamic>{
        'course': course,
        'title': title,
        'deadline': DatabaseHelper.formatDateTime(deadline),
        'submit_format': _formatController.text.trim(),
        'submit_platform': _platformController.text.trim(),
        'note': _noteController.text.trim(),
        'status':
            (widget.task?['status'] as String?) ??
            DatabaseHelper.statusInProgress,
      };
      if (_isEditing) {
        final id = (widget.task!['id'] as num).toInt();
        await helper.updateTask(id, data);
      } else {
        data['created_at'] = DateTime.now().toIso8601String();
        await helper.insertTask(data);
      }
      if (!mounted) {
        return;
      }
      _showMessage(_isEditing ? '作业已更新' : '作业已保存');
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
      appBar: AppBar(title: Text(_isEditing ? '编辑作业' : '手动添加作业')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
                controller: _noteController,
                enabled: !_isSaving,
                minLines: 3,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: '备注',
                  hintText: '选填，记录要求细节',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _isSaving ? null : _save,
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
                    : const Text('保存'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
