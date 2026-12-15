import 'package:material_ui/material_ui.dart';

import '../database_helper.dart';
import 'homework_detail_page.dart';

/// 进度提醒：未来7天事务按日期分组、紧急任务与步骤进度百分比。
class AgentPage extends StatefulWidget {
  const AgentPage({super.key});

  @override
  State<AgentPage> createState() => _AgentPageState();
}

class _ScheduleTask {
  _ScheduleTask({
    required this.task,
    required this.stepDone,
    required this.stepTotal,
  });

  final Map<String, dynamic> task;
  final int stepDone;
  final int stepTotal;

  double get progress => stepTotal == 0 ? 0 : stepDone / stepTotal;
}

class _DayGroup {
  _DayGroup({required this.date, required this.label, required this.tasks});

  final DateTime date;
  final String label;
  final List<_ScheduleTask> tasks;
}

class _ScheduleData {
  _ScheduleData({required this.groups, required this.urgent});

  final List<_DayGroup> groups;
  final List<Map<String, dynamic>> urgent;
}

class _AgentPageState extends State<AgentPage> {
  late Future<_ScheduleData> _scheduleFuture;
  int _reloadKey = 0;

  @override
  void initState() {
    super.initState();
    _scheduleFuture = _loadSchedule();
  }

  void _reload() {
    setState(() {
      _reloadKey++;
      _scheduleFuture = _loadSchedule();
    });
  }

  Future<_ScheduleData> _loadSchedule() async {
    final tasks = await DatabaseHelper.instance.queryAllTasks();
    final urgent = await DatabaseHelper.instance.getUrgentTasks();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final end = today.add(const Duration(days: 7));

    final stepTotal = <int, int>{};
    final stepDone = <int, int>{};
    final byDate = <DateTime, List<Map<String, dynamic>>>{};
    for (final task in tasks) {
      final id = (task['id'] as num).toInt();
      final steps = await DatabaseHelper.instance.queryStepsByTask(id);
      stepTotal[id] = steps.length;
      stepDone[id] =
          steps.where((s) => (s['is_done'] as num? ?? 0) == 1).length;
      final deadline = DatabaseHelper.parseDateTime(task['deadline']);
      if (deadline == null) {
        continue;
      }
      final date = DateTime(deadline.year, deadline.month, deadline.day);
      if (date.isBefore(today) || !date.isBefore(end)) {
        continue;
      }
      byDate.putIfAbsent(date, () => <Map<String, dynamic>>[]).add(task);
    }

    final dates = byDate.keys.toList()..sort();
    final groups = <_DayGroup>[];
    for (final date in dates) {
      final dayTasks = byDate[date]!
        ..sort(
          (a, b) => '${a['deadline']}'.compareTo('${b['deadline']}'),
        );
      groups.add(
        _DayGroup(
          date: date,
          label: _labelFor(date, now),
          tasks: dayTasks
              .map(
                (task) => _ScheduleTask(
                  task: task,
                  stepDone: stepDone[(task['id'] as num).toInt()] ?? 0,
                  stepTotal: stepTotal[(task['id'] as num).toInt()] ?? 0,
                ),
              )
              .toList(),
        ),
      );
    }
    return _ScheduleData(groups: groups, urgent: urgent);
  }

  static const List<String> _weekdayNames = <String>[
    '周一',
    '周二',
    '周三',
    '周四',
    '周五',
    '周六',
    '周日',
  ];

  String _labelFor(DateTime date, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final diff = date.difference(today).inDays;
    final dateText =
        '${date.month}月${date.day}日 ${_weekdayNames[date.weekday - 1]}';
    if (diff == 0) {
      return '今天 · $dateText';
    }
    if (diff == 1) {
      return '明天 · $dateText';
    }
    return dateText;
  }

  Future<void> _openTask(int taskId) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HomeworkDetailPage(taskId: taskId),
      ),
    );
    if (mounted) {
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('进度提醒')),
      body: FutureBuilder<_ScheduleData>(
        key: ValueKey<int>(_reloadKey),
        future: _scheduleFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _buildErrorView('${snapshot.error}');
          }
          return _buildBody(snapshot.data!);
        },
      ),
    );
  }

  Widget _buildErrorView(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: Colors.red[400]),
            const SizedBox(height: 12),
            Text(
              '加载失败：$message',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey[700]),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _reload,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(_ScheduleData data) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (data.urgent.isNotEmpty) ...[
          const Text(
            '紧急提醒（3天内截止）',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < data.urgent.length; i++) ...[
            _buildUrgentCard(data.urgent[i]),
            if (i < data.urgent.length - 1) const SizedBox(height: 10),
          ],
          const SizedBox(height: 24),
        ],
        if (data.groups.isEmpty)
          _buildEmptyView()
        else ...[
          const Text(
            '未来7天日程',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < data.groups.length; i++) ...[
            _buildGroup(data.groups[i]),
            if (i < data.groups.length - 1) const SizedBox(height: 16),
          ],
        ],
      ],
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
    final course = ((task['course'] as String?) ?? '').trim();
    final title = ((task['title'] as String?) ?? '').trim();
    return _buildCard(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openTask((task['id'] as num).toInt()),
        child: Row(
          children: [
            Icon(Icons.notifications_active, size: 20, color: Colors.red[400]),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${course.isEmpty ? title : '$course · $title'} · '
                '${DatabaseHelper.countdownLabel(task['deadline'])}',
                style: const TextStyle(fontSize: 13),
              ),
            ),
            Icon(Icons.chevron_right, size: 18, color: Colors.grey[400]),
          ],
        ),
      ),
    );
  }

  Widget _buildGroup(_DayGroup group) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${group.label}（${group.tasks.length}）',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < group.tasks.length; i++) ...[
          _buildTaskCard(group.tasks[i]),
          if (i < group.tasks.length - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildTaskCard(_ScheduleTask scheduleTask) {
    final task = scheduleTask.task;
    final course = ((task['course'] as String?) ?? '').trim();
    final title = ((task['title'] as String?) ?? '').trim();
    final done = task['status'] == DatabaseHelper.statusDone;
    final deadline = DatabaseHelper.parseDateTime(task['deadline']);
    final timeText = deadline == null
        ? '未设置'
        : '${deadline.hour.toString().padLeft(2, '0')}:'
            '${deadline.minute.toString().padLeft(2, '0')}';
    return _buildCard(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openTask((task['id'] as num).toInt()),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  timeText,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: done ? Colors.grey[500] : Colors.teal,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.teal.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${task['type'] ?? '作业'}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.teal,
                    ),
                  ),
                ),
                if (done) ...[
                  const SizedBox(width: 8),
                  Text(
                    '已完成',
                    style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                  ),
                ],
                const Spacer(),
                Icon(Icons.chevron_right, size: 18, color: Colors.grey[400]),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              course.isEmpty ? title : '$course · $title',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                decoration: done ? TextDecoration.lineThrough : null,
                color: done ? Colors.grey[500] : Colors.black,
              ),
            ),
            if (scheduleTask.stepTotal > 0) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: LinearProgressIndicator(
                      value: scheduleTask.progress,
                      backgroundColor: Colors.grey[200],
                      color: done ? Colors.grey[400] : Colors.teal,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '步骤 ${(scheduleTask.stepDone * 100 / scheduleTask.stepTotal).round()}%',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyView() {
    return _buildCard(
      child: Column(
        children: [
          Icon(Icons.event_available, size: 48, color: Colors.grey[400]),
          const SizedBox(height: 12),
          Text(
            '未来7天没有安排事务\n去首页粘贴通知或手动添加吧',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.6,
              color: Colors.grey[700],
            ),
          ),
        ],
      ),
    );
  }
}
