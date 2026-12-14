import 'package:material_ui/material_ui.dart';

import '../database_helper.dart';
import 'homework_detail_page.dart';

/// 进度提醒：汇总近 3 天紧急任务与所有任务的步骤完成百分比。
class AgentPage extends StatefulWidget {
  const AgentPage({super.key});

  @override
  State<AgentPage> createState() => _AgentPageState();
}

class _AgentPageState extends State<AgentPage> {
  late Future<_AgentData> _agentFuture;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  void _loadData() {
    _agentFuture = _fetchData();
  }

  Future<_AgentData> _fetchData() async {
    final helper = DatabaseHelper.instance;
    final tasks = await helper.queryAllTasks();
    final urgentTasks = await helper.getUrgentTasks();
    final stepsByTask = <int, List<Map<String, dynamic>>>{};
    for (final task in tasks) {
      final id = (task['id'] as num).toInt();
      stepsByTask[id] = await helper.queryStepsByTask(id);
    }
    return _AgentData(
      tasks: tasks,
      urgentTasks: urgentTasks,
      stepsByTask: stepsByTask,
    );
  }

  void _reload() {
    setState(_loadData);
  }

  Future<void> _openDetail(int taskId) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => HomeworkDetailPage(taskId: taskId)),
    );
    if (!mounted) {
      return;
    }
    if (changed == true) {
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('进度提醒')),
      body: FutureBuilder<_AgentData>(
        future: _agentFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _buildErrorView('进度提醒加载失败：${snapshot.error}');
          }
          final data = snapshot.data;
          if (data == null || data.tasks.isEmpty) {
            return _buildEmptyView();
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                '近 3 天紧急 DDL',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              if (data.urgentTasks.isEmpty)
                _buildCard(
                  child: Text(
                    '近 3 天没有紧急 DDL',
                    style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                  ),
                )
              else
                Column(
                  children: [
                    for (final task in data.urgentTasks) ...[
                      _buildUrgentCard(task),
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
              const SizedBox(height: 4),
              const Text(
                '任务进度',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Column(
                children: [
                  for (final task in data.tasks) ...[
                    _buildProgressCard(data, task),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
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

  Widget _buildUrgentCard(Map<String, dynamic> task) {
    final label = DatabaseHelper.countdownLabel(task['deadline']);
    final isOverdue = label == '已逾期';
    final id = (task['id'] as num).toInt();
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: (isOverdue ? Colors.red : Colors.orange).withValues(
            alpha: 0.3,
          ),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openDetail(id),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isOverdue ? Icons.warning_amber_rounded : Icons.schedule,
                size: 20,
                color: isOverdue ? Colors.red[400] : Colors.orange[700],
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${task['course'] ?? ''} · ${task['title'] ?? ''}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${task['deadline'] ?? ''}（$label）',
                      style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, size: 20, color: Colors.grey[400]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProgressCard(_AgentData data, Map<String, dynamic> task) {
    final id = (task['id'] as num).toInt();
    final steps = data.stepsByTask[id] ?? const <Map<String, dynamic>>[];
    final doneCount = steps
        .where((step) => (step['is_done'] as num?)?.toInt() == 1)
        .length;
    final total = steps.length;
    final progress = total == 0 ? 0.0 : doneCount / total;
    final status =
        (task['status'] as String?) ?? DatabaseHelper.statusInProgress;
    final isTaskDone = status == DatabaseHelper.statusDone;
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey[200]!),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openDetail(id),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${task['course'] ?? ''} · ${task['title'] ?? ''}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    total == 0 ? '未拆解' : '${(progress * 100).round()}%',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: total == 0 ? Colors.grey[500] : Colors.teal,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: Colors.grey[200],
                  color: isTaskDone ? Colors.grey[500] : Colors.teal,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      total == 0
                          ? '暂无拆解步骤，进入详情可让 AI 拆解'
                          : '已完成 $doneCount/$total 步',
                      style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                    ),
                  ),
                  Text(
                    isTaskDone
                        ? '已完成'
                        : DatabaseHelper.countdownLabel(task['deadline']),
                    style: TextStyle(
                      fontSize: 12,
                      color: isTaskDone ? Colors.grey[500] : Colors.teal,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.notifications_none_outlined,
              size: 56,
              color: Colors.grey[400],
            ),
            const SizedBox(height: 12),
            const Text(
              '暂无进度提醒',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              '先在作业看板添加作业，这里会显示紧急 DDL 与步骤进度',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey[600]),
            ),
          ],
        ),
      ),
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
            onPressed: _reload,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('重试'),
          ),
        ],
      ),
    );
  }
}

/// 进度提醒页面的聚合数据。
class _AgentData {
  const _AgentData({
    required this.tasks,
    required this.urgentTasks,
    required this.stepsByTask,
  });

  final List<Map<String, dynamic>> tasks;
  final List<Map<String, dynamic>> urgentTasks;
  final Map<int, List<Map<String, dynamic>>> stepsByTask;
}
