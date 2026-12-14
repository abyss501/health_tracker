import 'package:material_ui/material_ui.dart';

import '../database_helper.dart';

/// 进度提醒：汇总近 3 天紧急任务与各任务的步骤完成情况。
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
              _buildUrgentSection(data.urgentTasks),
              const SizedBox(height: 16),
              _buildProgressSection(data),
            ],
          );
        },
      ),
    );
  }

  Widget _buildUrgentSection(List<Map<String, dynamic>> urgentTasks) {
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
                Icon(
                  Icons.warning_amber_rounded,
                  size: 20,
                  color: Colors.orange[700],
                ),
                const SizedBox(width: 8),
                const Text(
                  '近 3 天紧急 DDL',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (urgentTasks.isEmpty)
              Text(
                '近 3 天没有紧急 DDL',
                style: TextStyle(fontSize: 13, color: Colors.grey[600]),
              )
            else
              Column(
                children: [
                  for (var i = 0; i < urgentTasks.length; i++) ...[
                    _buildUrgentItem(urgentTasks[i]),
                    if (i < urgentTasks.length - 1) const SizedBox(height: 10),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildUrgentItem(Map<String, dynamic> task) {
    final label = DatabaseHelper.countdownLabel(task['deadline']);
    final isOverdue = label == '已逾期';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.schedule,
          size: 18,
          color: isOverdue ? Colors.red[400] : Colors.orange[700],
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${task['course'] ?? ''} · ${task['title'] ?? ''}',
                style: const TextStyle(fontSize: 14),
              ),
              const SizedBox(height: 2),
              Text(
                '${task['deadline'] ?? ''}（$label）',
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProgressSection(_AgentData data) {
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
              '任务进度汇总',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            Column(
              children: [
                for (var i = 0; i < data.tasks.length; i++) ...[
                  _buildProgressItem(data, data.tasks[i]),
                  if (i < data.tasks.length - 1) const SizedBox(height: 16),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressItem(_AgentData data, Map<String, dynamic> task) {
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

    return Column(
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
              isTaskDone ? '已完成' : DatabaseHelper.countdownLabel(task['deadline']),
              style: TextStyle(
                fontSize: 12,
                color: isTaskDone ? Colors.grey[500] : Colors.teal,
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
            color: Colors.teal,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          total == 0 ? '暂无拆解步骤' : '步骤完成 $doneCount/$total',
          style: TextStyle(fontSize: 12, color: Colors.grey[600]),
        ),
      ],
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
