import 'package:material_ui/material_ui.dart';

import '../database_helper.dart';

/// 手动添加/编辑事务页面。
class AddHomeworkPage extends StatefulWidget {
  const AddHomeworkPage({super.key, this.task});

  /// 传入已有任务表示编辑模式。
  final Map<String, dynamic>? task;

  @override
  State<AddHomeworkPage> createState() => _AddHomeworkPageState();
}

class _AddHomeworkPageState extends State<AddHomeworkPage> {
  late final TextEditingController _courseController;
  late final TextEditingController _titleController;
  late final TextEditingController _locationController;
  late final TextEditingController _formatController;
  late final TextEditingController _platformController;
  late final TextEditingController _noteController;

  DateTime? _deadline;
  late String _type;
  late String _priority;
  bool _isSaving = false;
  String? _error;

  static const List<String> _types = <String>['作业', '会议', '生活'];
  static const List<String> _priorities = <String>['高', '中', '低'];

  bool get _isEditing => widget.task != null;

  @override
  void initState() {
    super.initState();
    final task = widget.task;
    _courseController =
        TextEditingController(text: '${task?['course'] ?? ''}');
    _titleController = TextEditingController(text: '${task?['title'] ?? ''}');
    _locationController =
        TextEditingController(text: '${task?['location'] ?? ''}');
    _formatController =
        TextEditingController(text: '${task?['submit_format'] ?? ''}');
    _platformController =
        TextEditingController(text: '${task?['submit_platform'] ?? ''}');
    _noteController = TextEditingController(text: '${task?['note'] ?? ''}');
    _deadline = DatabaseHelper.parseDateTime(task?['deadline']);
    _type = '${task?['type'] ?? '作业'}';
    _priority = '${task?['priority'] ?? '中'}';
  }

  @override
  void dispose() {
    _courseController.dispose();
    _titleController.dispose();
    _locationController.dispose();
    _formatController.dispose();
    _platformController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _deadline ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
    );
    if (date == null || !mounted) {
      return;
    }
    final time = await showTimePicker(
      context: context,
      initialTime: _deadline != null
          ? TimeOfDay.fromDateTime(_deadline!)
          : const TimeOfDay(hour: 23, minute: 59),
    );
    if (time == null || !mounted) {
      return;
    }
    setState(() {
      _deadline = DateTime(date.year, date.month, date.day, time.hour, time.minute);
      _error = null;
    });
  }

  Future<void> _save() async {
    final course = _courseController.text.trim();
    final title = _titleController.text.trim();
    if (course.isEmpty || title.isEmpty || _deadline == null) {
      setState(() {
        _error = '请填写课程、标题并选择截止时间';
      });
      return;
    }
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      final row = <String, dynamic>{
        'course': course,
        'title': title,
        'deadline': DatabaseHelper.formatDateTime(_deadline!),
        'submit_format': _formatController.text.trim(),
        'submit_platform': _platformController.text.trim(),
        'note': _noteController.text.trim(),
        'type': _type,
        'priority': _priority,
        'location': _locationController.text.trim(),
      };
      if (_isEditing) {
        await DatabaseHelper.instance
            .updateTask((widget.task!['id'] as num).toInt(), row);
      } else {
        row['status'] = DatabaseHelper.statusInProgress;
        row['created_at'] = DateTime.now().toIso8601String();
        await DatabaseHelper.instance.insertTask(row);
      }
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_isEditing ? '已保存修改' : '已添加事务')),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSaving = false;
        _error = '保存失败：$e，已保留输入内容';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? '编辑事务' : '手动添加事务')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTextField('课程', _courseController, '如：高数'),
              const SizedBox(height: 16),
              _buildTextField('标题', _titleController, '如：第三章作业'),
              const SizedBox(height: 16),
              _buildDeadlineField(),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: _buildDropdown('类型', _type, _types, (value) {
                    setState(() => _type = value);
                  })),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _buildDropdown('优先级', _priority, _priorities,
                        (value) {
                      setState(() => _priority = value);
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildTextField('地点', _locationController, '如：教学楼A201（可选）'),
              const SizedBox(height: 16),
              _buildTextField('提交格式', _formatController, '如：PDF报告+源码（可选）'),
              const SizedBox(height: 16),
              _buildTextField('提交平台', _platformController, '如：学习通（可选）'),
              const SizedBox(height: 16),
              _buildTextField('备注', _noteController, '补充说明（可选）', maxLines: 3),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(
                  _error!,
                  style: TextStyle(fontSize: 13, color: Colors.red[400]),
                ),
              ],
              const SizedBox(height: 24),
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
                label: Text(_isSaving ? '正在保存…' : '保存'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextField(
    String label,
    TextEditingController controller,
    String hint, {
    int maxLines = 1,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Widget _buildDeadlineField() {
    final text = _deadline == null
        ? '选择截止时间'
        : DatabaseHelper.formatDateTime(_deadline!);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: _pickDeadline,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: '截止时间',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Row(
          children: [
            Expanded(child: Text(text)),
            Icon(Icons.access_time, size: 18, color: Colors.grey[500]),
          ],
        ),
      ),
    );
  }

  Widget _buildDropdown(
    String label,
    String value,
    List<String> options,
    ValueChanged<String> onChanged,
  ) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
      items: options
          .map(
            (option) => DropdownMenuItem<String>(
              value: option,
              child: Text(option),
            ),
          )
          .toList(),
      onChanged: (selected) {
        if (selected != null) {
          onChanged(selected);
        }
      },
    );
  }
}
