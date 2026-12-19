import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../database_helper.dart';
import '../theme/sen_theme.dart';
import '../widgets/sen_art.dart';
import '../widgets/sen_widgets.dart';

/// 手动添加 / 编辑事务。
class AddHomeworkPage extends StatefulWidget {
  const AddHomeworkPage({super.key, this.task});

  /// 传入已有事务表示编辑模式。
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
  bool _saving = false;
  String? _error;

  static const List<String> _types = <String>['作业', '会议', '生活'];
  static const List<String> _priorities = <String>['高', '中', '低'];

  bool get _isEditing => widget.task != null;

  @override
  void initState() {
    super.initState();
    final task = widget.task;
    _courseController = TextEditingController(text: '${task?['course'] ?? ''}');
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
      lastDate: DateTime(now.year + 3),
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
      _deadline =
          DateTime(date.year, date.month, date.day, time.hour, time.minute);
      _error = null;
    });
  }

  Future<void> _save() async {
    final course = _courseController.text.trim();
    final title = _titleController.text.trim();
    if (title.isEmpty || _deadline == null) {
      setState(() => _error = '请填写标题并选择截止时间');
      return;
    }
    setState(() {
      _saving = true;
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
      bumpDataVersion();
      if (!mounted) {
        return;
      }
      senToast(context, _isEditing ? '已保存修改' : '已添加事务');
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _error = '保存失败：${senErrorText(e)}，输入已保留';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? '编辑事务' : '添加事务')),
      body: ListView(
        padding: const EdgeInsets.all(SenMetrics.page),
        children: [
          StaggeredEntry(index: 0, child: _buildFormCard()),
          const SizedBox(height: 20),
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
            label: Text(_saving ? '正在保存…' : '保存'),
          ),
          const SizedBox(height: 28),
        ],
      ),
    );
  }

  Widget _buildFormCard() {
    return SenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SenCat(size: 44, showBowl: false),
              const SizedBox(width: 10),
              Text(
                _isEditing ? '修改这件事' : '记下一件事',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: SenColors.textDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _courseController,
                  decoration: const InputDecoration(
                    labelText: '课程',
                    hintText: '如：高数（可空）',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _titleController,
                  decoration: const InputDecoration(
                    labelText: '标题',
                    hintText: '如：第三章作业',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          InkWell(
            borderRadius: BorderRadius.circular(SenMetrics.radiusSmall),
            onTap: _pickDeadline,
            child: InputDecorator(
              decoration: const InputDecoration(labelText: '截止时间'),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _deadline == null
                          ? '选择截止时间'
                          : DatabaseHelper.formatDateTime(_deadline!),
                    ),
                  ),
                  const Icon(Icons.access_time, size: 17, color: SenColors.textMuted),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _buildDropdown('类型', _type, _types, (value) {
                setState(() => _type = value);
              })),
              const SizedBox(width: 10),
              Expanded(child: _buildDropdown('优先级', _priority, _priorities, (value) {
                setState(() => _priority = value);
              })),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _locationController,
            decoration: const InputDecoration(
              labelText: '地点',
              hintText: '如：教学楼A201',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _formatController,
            decoration: const InputDecoration(
              labelText: '提交格式',
              hintText: '如：PDF报告+源码',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _platformController,
            decoration: const InputDecoration(
              labelText: '提交平台',
              hintText: '如：雨课堂',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _noteController,
            maxLines: 3,
            decoration: const InputDecoration(labelText: '备注'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: const TextStyle(fontSize: 12, color: Color(0xFFD98A8A)),
            ),
          ],
        ],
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
      decoration: InputDecoration(labelText: label),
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
