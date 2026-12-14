import 'package:material_ui/material_ui.dart';

import '../database_helper.dart';
import 'add_homework_page.dart';

/// 作业详情：基础信息、状态切换、删除，以及第 2 轮接入的进度步骤区域。
class HomeworkDetailPage extends StatefulWidget {
  const HomeworkDetailPage({super.key, required this.taskId});

  final int taskId;

  @override
  State<HomeworkDetailPage> createState() => _HomeworkDetailPageState();
}

class _HomeworkDetailPageState extends State<HomeworkDetailPage> {
  late Future<_DetailData> _detailFuture;
  bool _isBusy = false;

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

  void _onAiBreakdown() {
    _showMessage('AI 拆解进度将在下一轮接入');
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
              _buildInfoCard(task, status),
              const SizedBox(height: 16),
              _buildActionCard(task, isDone),
              const SizedBox(height: 16),
              _buildStepsCard(data.steps),
            ],
          );
        },
      ),
    );
  }

  Widget _buildInfoCard(Map<String, dynamic> task, String status) {
    final isDone = status == DatabaseHelper.statusDone;
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey[200]!),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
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
            _buildInfoRow(Icons.description_outlined, '提交格式', _valueOf(task['submit_format'])),
            _buildInfoRow(Icons.cloud_upload_outlined, '提交平台', _valueOf(task['submit_platform'])),
            _buildInfoRow(Icons.notes_outlined, '备注', _valueOf(task['note'])),
          ],
        ),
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
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey[200]!),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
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
      ),
    );
  }

  Widget _buildStepsCard(List<Map<String, dynamic>> steps) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey[200]!),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '进度步骤',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            if (steps.isEmpty)
              Text(
                '还没有拆解步骤，可点击下方按钮由 AI 拆解',
                style: TextStyle(fontSize: 13, color: Colors.grey[600]),
              )
            else
              Column(
                children: [
                  for (var i = 0; i < steps.length; i++) ...[
                    _buildStepItem(steps[i]),
                    if (i < steps.length - 1) const SizedBox(height: 10),
                  ],
                ],
              ),
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
              onPressed: _onAiBreakdown,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
              ),
              icon: const Icon(Icons.auto_awesome, size: 18),
              label: const Text('AI拆解进度'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepItem(Map<String, dynamic> step) {
    final isDone = (step['is_done'] as num?)?.toInt() == 1;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          isDone ? Icons.check_circle : Icons.radio_button_unchecked,
          size: 18,
          color: isDone ? Colors.teal : Colors.grey[400],
        ),
        const SizedBox(width: 8),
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
