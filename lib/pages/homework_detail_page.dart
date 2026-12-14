import 'package:material_ui/material_ui.dart';

import '../database_helper.dart';
import '../services/ai_service.dart';
import 'add_homework_page.dart';

/// 作业详情：基础信息、进度步骤勾选、AI 拆解、紧急提醒与删除。
class HomeworkDetailPage extends StatefulWidget {
  const HomeworkDetailPage({super.key, required this.taskId});

  final int taskId;

  @override
  State<HomeworkDetailPage> createState() => _HomeworkDetailPageState();
}

class _HomeworkDetailPageState extends State<HomeworkDetailPage> {
  final AIService _aiService = AIService();

  late Future<_DetailData> _detailFuture;
  bool _isBusy = false;
  bool _isSplitting = false;
  bool _reminderHidden = false;
  String? _splitError;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  void _loadData() {
    _detailFuture = _fetchDetail();
  }

  Future<_DetailData> _fetchDetail() async {
    final helper = DatabaseHelper.instance;
    final task = await helper.queryTaskById(widget.taskId);
    if (task == null) {
      throw Exception('作业不存在或已被删除');
    }
    final steps = await helper.queryStepsByTask(widget.taskId);
    return _DetailData(task: task, steps: steps);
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

  Future<void> _toggleStatus(Map<String, dynamic> task) async {
    if (_isBusy) {
      return;
    }
    final currentStatus =
        (task['status'] as String?) ?? DatabaseHelper.statusInProgress;
    final nextStatus = currentStatus == DatabaseHelper.statusDone
        ? DatabaseHelper.statusInProgress
        : DatabaseHelper.statusDone;
    setState(() {
      _isBusy = true;
    });
    try {
      await DatabaseHelper.instance.updateTask(widget.taskId, <String, dynamic>{
        'status': nextStatus,
      });
      if (!mounted) {
        return;
      }
      setState(() {
        _isBusy = false;
        _loadData();
      });
      _showMessage(
        nextStatus == DatabaseHelper.statusDone ? '已标记为已完成' : '已恢复为进行中',
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isBusy = false;
      });
      _showMessage('操作失败：$e');
    }
  }

  Future<void> _toggleStep(Map<String, dynamic> step) async {
    final stepId = (step['id'] as num).toInt();
    final isDone = (step['is_done'] as num?)?.toInt() == 1;
    try {
      await DatabaseHelper.instance.updateStepDone(stepId, !isDone);
      if (!mounted) {
        return;
      }
      setState(_loadData);
    } catch (e) {
      if (!mounted) {
        return;
      }
      _showMessage('更新步骤失败：$e');
    }
  }

  Future<void> _splitSteps(Map<String, dynamic> task) async {
    if (_isSplitting) {
      return;
    }
    setState(() {
      _isSplitting = true;
      _splitError = null;
    });
    try {
      final newSteps = await _aiService.splitSteps(task);
      final helper = DatabaseHelper.instance;
      await helper.deleteUnfinishedStepsByTask(widget.taskId);
      final remaining = await helper.queryStepsByTask(widget.taskId);
      var maxOrder = 0;
      for (final step in remaining) {
        final value = (step['sort_order'] as num?)?.toInt() ?? 0;
        if (value > maxOrder) {
          maxOrder = value;
        }
      }
      final now = DateTime.now().toIso8601String();
      for (var i = 0; i < newSteps.length; i++) {
        await helper.insertStep(<String, dynamic>{
          'task_id': widget.taskId,
          'step_title': newSteps[i],
          'is_done': 0,
          'sort_order': maxOrder + i + 1,
          'created_at': now,
        });
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _isSplitting = false;
        _loadData();
      });
      _showMessage('已生成 ${newSteps.length} 条拆解步骤');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSplitting = false;
        _splitError = _errorMessage(e);
      });
    }
  }

  Future<void> _editTask(Map<String, dynamic> task) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => AddHomeworkPage(task: task)),
    );
    if (!mounted) {
      return;
    }
    if (saved == true) {
      setState(_loadData);
    }
  }

  Future<void> _deleteTask() async {
    if (_isBusy) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除作业'),
        content: const Text('删除后该作业及其进度步骤都会移除，确定继续吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() {
      _isBusy = true;
    });
    try {
      await DatabaseHelper.instance.deleteTask(widget.taskId);
      if (!mounted) {
        return;
      }
      _showMessage('作业已删除');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isBusy = false;
      });
      _showMessage('删除失败：$e');
    }
  }

  bool _shouldRemind(Map<String, dynamic> task) {
    if (task['status'] == DatabaseHelper.statusDone) {
      return false;
    }
    final days = DatabaseHelper.daysLeft(task['deadline']);
    return days != null && days <= 3;
  }

  String _reminderText(Map<String, dynamic> task) {
    final days = DatabaseHelper.daysLeft(task['deadline']);
    final remaining = days == null
        ? '时间未设置'
        : (days <= 0 ? '已经逾期' : '还剩 $days 天');
    return '距离【${task['course'] ?? ''}-${task['title'] ?? ''}】截止$remaining，'
        '我检测到进度还没完成，需要我帮你拆解剩余进度吗？';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('作业详情')),
      body: FutureBuilder<_DetailData>(
        future: _detailFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _buildErrorView('作业详情加载失败：${snapshot.error}');
          }
          final data = snapshot.data!;
          final task = data.task;
          final status =
              (task['status'] as String?) ?? DatabaseHelper.statusInProgress;
          final isDone = status == DatabaseHelper.statusDone;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (!_reminderHidden && _shouldRemind(task)) ...[
                _buildReminderCard(task),
                const SizedBox(height: 16),
              ],
              _buildInfoCard(task, status),
              const SizedBox(height: 16),
              _buildActionCard(task, isDone),
              const SizedBox(height: 16),
              _buildStepsCard(task, data.steps),
            ],
          );
        },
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

  Widget _buildReminderCard(Map<String, dynamic> task) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.teal.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.auto_awesome, size: 20, color: Colors.teal),
                SizedBox(width: 8),
                Text(
                  '进度提醒',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Colors.teal,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              _reminderText(task),
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: Colors.grey[800],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                FilledButton.icon(
                  onPressed: _isSplitting ? null : () => _splitSteps(task),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.teal,
                    foregroundColor: Colors.white,
                  ),
                  icon: _isSplitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.auto_awesome, size: 18),
                  label: Text(_isSplitting ? '拆解中…' : '帮我拆解'),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: _isSplitting
                      ? null
                      : () {
                          setState(() {
                            _reminderHidden = true;
                          });
                        },
                  child: const Text('暂不需要'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard(Map<String, dynamic> task, String status) {
    final isDone = status == DatabaseHelper.statusDone;
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${task['course'] ?? ''}',
                  style: const TextStyle(fontSize: 13, color: Colors.grey),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: (isDone ? Colors.grey : Colors.teal).withValues(
                    alpha: 0.12,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isDone ? Colors.grey[700] : Colors.teal,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${task['title'] ?? ''}',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          _buildInfoRow(
            Icons.timer_outlined,
            '倒计时',
            isDone ? '已完成' : DatabaseHelper.countdownLabel(task['deadline']),
          ),
          _buildInfoRow(
            Icons.event_outlined,
            '截止时间',
            '${task['deadline'] ?? ''}',
          ),
          _buildInfoRow(
            Icons.description_outlined,
            '提交格式',
            _valueOf(task['submit_format']),
          ),
          _buildInfoRow(
            Icons.cloud_upload_outlined,
            '提交平台',
            _valueOf(task['submit_platform']),
          ),
          _buildInfoRow(Icons.notes_outlined, '备注', _valueOf(task['note'])),
        ],
      ),
    );
  }

  String _valueOf(Object? value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? '未填写' : text;
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: Colors.grey[500]),
          const SizedBox(width: 8),
          SizedBox(
            width: 64,
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: Colors.grey[600]),
            ),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(fontSize: 13)),
          ),
        ],
      ),
    );
  }

  Widget _buildActionCard(Map<String, dynamic> task, bool isDone) {
    return _buildCard(
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _isBusy ? null : () => _editTask(task),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('编辑作业'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _isBusy ? null : () => _toggleStatus(task),
                  style: FilledButton.styleFrom(
                    backgroundColor: isDone ? Colors.grey : Colors.teal,
                    foregroundColor: Colors.white,
                  ),
                  icon: Icon(
                    isDone ? Icons.replay : Icons.check_circle_outline,
                    size: 18,
                  ),
                  label: Text(isDone ? '恢复进行中' : '标记已完成'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _isBusy ? null : _deleteTask,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red[400],
              side: BorderSide(color: Colors.red[200]!),
              minimumSize: const Size.fromHeight(44),
            ),
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('删除作业'),
          ),
        ],
      ),
    );
  }

  Widget _buildStepsCard(
    Map<String, dynamic> task,
    List<Map<String, dynamic>> steps,
  ) {
    final doneCount = steps
        .where((step) => (step['is_done'] as num?)?.toInt() == 1)
        .length;
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '进度步骤',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 8),
              Text(
                steps.isEmpty ? '' : '$doneCount/${steps.length}',
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (steps.isEmpty)
            Text(
              '还没有拆解步骤，可点击下方按钮由 AI 拆解',
              style: TextStyle(fontSize: 13, color: Colors.grey[600]),
            )
          else
            Column(
              children: [
                for (final step in steps) _buildStepItem(step),
              ],
            ),
          if (_splitError != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'AI拆解失败：$_splitError',
                    style: TextStyle(fontSize: 12, color: Colors.red[400]),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    onPressed: _isSplitting ? null : () => _splitSteps(task),
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('重试'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.tonalIcon(
            onPressed: _isSplitting ? null : () => _splitSteps(task),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
            ),
            icon: _isSplitting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome, size: 18),
            label: Text(_isSplitting ? '正在拆解…' : 'AI拆解进度'),
          ),
        ],
      ),
    );
  }

  Widget _buildStepItem(Map<String, dynamic> step) {
    final isDone = (step['is_done'] as num?)?.toInt() == 1;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Checkbox(
          value: isDone,
          activeColor: Colors.teal,
          onChanged: (_) => _toggleStep(step),
        ),
        Expanded(
          child: Text(
            '${step['step_title'] ?? ''}',
            style: TextStyle(
              fontSize: 13,
              decoration: isDone ? TextDecoration.lineThrough : null,
              color: isDone ? Colors.grey[500] : Colors.black87,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildErrorView(String message) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline, size: 56, color: Colors.red[300]),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey[700]),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: () => setState(_loadData),
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('重试'),
          ),
        ],
      ),
    );
  }
}

/// 作业详情加载结果。
class _DetailData {
  const _DetailData({required this.task, required this.steps});

  final Map<String, dynamic> task;
  final List<Map<String, dynamic>> steps;
}
