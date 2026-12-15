import 'package:material_ui/material_ui.dart';

import '../database_helper.dart';
import 'add_homework_page.dart';
import 'agent_page.dart';
import 'homework_detail_page.dart';
import 'import_pdf_page.dart';

/// 作业看板：问候与最近DDL摘要、紧急提醒、事务列表与各功能入口。
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<_HomeData> _homeFuture;
  int _reloadKey = 0;
  bool _isLoadingSample = false;

  @override
  void initState() {
    super.initState();
    _homeFuture = _loadHomeData();
  }

  void _reload() {
    setState(() {
      _reloadKey++;
      _homeFuture = _loadHomeData();
    });
  }

  Future<_HomeData> _loadHomeData() async {
    final prefs = await DatabaseHelper.instance.getUserPreferences();
    final tasks = await DatabaseHelper.instance.queryAllTasks();
    final now = DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);

    final urgent = <Map<String, dynamic>>[];
    final materialReady = <int, int>{};
    final materialTotal = <int, int>{};
    final unreadyMaterialTasks = <Map<String, dynamic>>[];
    var todayCount = 0;
    Map<String, dynamic>? nearestTask;

    for (final task in tasks) {
      final id = (task['id'] as num).toInt();
      final done = task['status'] == DatabaseHelper.statusDone;
      final deadline = DatabaseHelper.parseDateTime(task['deadline']);
      if (!done && deadline != null) {
        if (deadline.difference(now) <= DatabaseHelper.urgentWindow) {
          urgent.add(task);
        }
        final deadlineDate =
            DateTime(deadline.year, deadline.month, deadline.day);
        if (deadlineDate.isAtSameMomentAs(todayDate)) {
          todayCount++;
        }
        nearestTask ??= task;
      }
      final materials = await DatabaseHelper.instance.queryMaterialsByTask(id);
      materialTotal[id] = materials.length;
      final ready =
          materials.where((m) => (m['is_ready'] as num? ?? 0) == 1).length;
      materialReady[id] = ready;
      if (!done && materials.isNotEmpty && ready < materials.length) {
        unreadyMaterialTasks.add(task);
      }
    }

    return _HomeData(
      prefs: prefs,
      tasks: tasks,
      urgent: urgent,
      materialReady: materialReady,
      materialTotal: materialTotal,
      unreadyMaterialTasks: unreadyMaterialTasks,
      todayCount: todayCount,
      nearestTask: nearestTask,
    );
  }

  Future<void> _openPage(Widget page) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => page),
    );
    if (mounted) {
      _reload();
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  // ---------------- 示例事务 ----------------

  Future<void> _loadSampleTasks() async {
    if (_isLoadingSample) {
      return;
    }
    setState(() {
      _isLoadingSample = true;
    });
    try {
      final now = DateTime.now();
      final createdAt = now.toIso8601String();
      final deadline = DateTime(now.year, now.month, now.day + 2, 23, 59);
      final taskId = await DatabaseHelper.instance.insertTask(
        <String, dynamic>{
          'course': '高数',
          'title': '第三章作业',
          'deadline': DatabaseHelper.formatDateTime(deadline),
          'submit_format': 'PDF报告+源码',
          'submit_platform': '学习通',
          'note': '',
          'status': DatabaseHelper.statusInProgress,
          'type': '作业',
          'priority': '高',
          'location': '',
          'created_at': createdAt,
        },
      );
      const materials = <String>['PDF报告', '源码', '实验报告'];
      for (final material in materials) {
        await DatabaseHelper.instance.insertMaterial(<String, dynamic>{
          'task_id': taskId,
          'material_name': material,
          'is_ready': 0,
          'created_at': createdAt,
        });
      }
      const steps = <String>[
        '阅读第三章课件',
        '完成课后习题1-5',
        '编写实验代码',
        '撰写实验报告',
        '打包源码并上传学习通',
      ];
      for (var i = 0; i < steps.length; i++) {
        await DatabaseHelper.instance.insertStep(<String, dynamic>{
          'task_id': taskId,
          'step_title': steps[i],
          'is_done': 0,
          'sort_order': i + 1,
          'created_at': createdAt,
        });
      }

      var offset = (DateTime.friday - now.weekday) % 7;
      if (offset == 0) {
        offset = now.hour >= 15 ? 7 : 0;
      }
      final meetingTime =
          DateTime(now.year, now.month, now.day + offset, 15, 0);
      await DatabaseHelper.instance.insertTask(<String, dynamic>{
        'course': '',
        'title': '班会',
        'deadline': DatabaseHelper.formatDateTime(meetingTime),
        'submit_format': '',
        'submit_platform': '',
        'note': '每周例会，请准时参加',
        'status': DatabaseHelper.statusInProgress,
        'type': '会议',
        'priority': '中',
        'location': '教学楼A201',
        'created_at': createdAt,
      });
      if (!mounted) {
        return;
      }
      setState(() {
        _isLoadingSample = false;
        _reloadKey++;
        _homeFuture = _loadHomeData();
      });
      _showMessage('已加载2条示例事务');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isLoadingSample = false;
      });
      _showMessage('加载示例事务失败：$e');
    }
  }

  // ---------------- 界面 ----------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('个人事务与作业管家')),
      body: FutureBuilder<_HomeData>(
        key: ValueKey<int>(_reloadKey),
        future: _homeFuture,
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

  Widget _buildBody(_HomeData data) {
    final maxTasks = (data.prefs['max_tasks_per_day'] as num?)?.toInt() ??
        DatabaseHelper.defaultMaxTasksPerDay;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildGreetingCard(data),
        const SizedBox(height: 16),
        _buildActionButtons(),
        if (data.urgent.isNotEmpty) ...[
          const SizedBox(height: 16),
          _buildSectionTitle('近3天紧急提醒'),
          const SizedBox(height: 12),
          for (var i = 0; i < data.urgent.length; i++) ...[
            _buildUrgentCard(data.urgent[i]),
            if (i < data.urgent.length - 1) const SizedBox(height: 10),
          ],
        ],
        if (data.todayCount > maxTasks) ...[
          const SizedBox(height: 16),
          _buildOverloadCard(data.todayCount, maxTasks),
        ],
        if (data.unreadyMaterialTasks.isNotEmpty) ...[
          const SizedBox(height: 16),
          _buildMaterialReminderCard(data),
        ],
        const SizedBox(height: 24),
        _buildSectionTitle('全部事务（${data.tasks.length}）'),
        const SizedBox(height: 12),
        if (data.tasks.isEmpty)
          _buildEmptyView()
        else
          for (var i = 0; i < data.tasks.length; i++) ...[
            _buildTaskCard(data, data.tasks[i]),
            if (i < data.tasks.length - 1) const SizedBox(height: 12),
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

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
    );
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) {
      return '上午好';
    }
    if (hour < 18) {
      return '下午好';
    }
    return '晚上好';
  }

  Widget _buildGreetingCard(_HomeData data) {
    final nearest = data.nearestTask;
    final nearestText = nearest == null
        ? '近期没有待办的截止任务，轻松一下'
        : '最近截止：${_taskLabel(nearest)} · '
            '${(nearest['deadline'] as String?) ?? ''}'
            '（${DatabaseHelper.countdownLabel(nearest['deadline'])}）';
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_greeting()}，今天也要按计划推进',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            nearestText,
            style: TextStyle(fontSize: 13, height: 1.5, color: Colors.grey[700]),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons() {
    return Column(
      children: [
        FilledButton.icon(
          onPressed: _isLoadingSample
              ? null
              : () => _openPage(const ImportPdfPage()),
          style: FilledButton.styleFrom(
            backgroundColor: Colors.teal,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(48),
          ),
          icon: const Icon(Icons.auto_awesome, size: 18),
          label: const Text('粘贴通知/导入文档'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _isLoadingSample
              ? null
              : () => _openPage(const AddHomeworkPage()),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(44),
          ),
          icon: const Icon(Icons.edit_note, size: 18),
          label: const Text('手动添加事务'),
        ),
      ],
    );
  }

  String _taskLabel(Map<String, dynamic> task) {
    final course = ((task['course'] as String?) ?? '').trim();
    final title = ((task['title'] as String?) ?? '').trim();
    return course.isEmpty ? title : '$course · $title';
  }

  Widget _buildUrgentCard(Map<String, dynamic> task) {
    return _buildCard(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openTaskDetail(task),
        child: Row(
          children: [
            Icon(Icons.notifications_active, size: 20, color: Colors.red[400]),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${_taskLabel(task)} · ${DatabaseHelper.countdownLabel(task['deadline'])}',
                style: const TextStyle(fontSize: 13),
              ),
            ),
            Icon(Icons.chevron_right, size: 18, color: Colors.grey[400]),
          ],
        ),
      ),
    );
  }

  Widget _buildOverloadCard(int todayCount, int maxTasks) {
    return _buildCard(
      child: Row(
        children: [
          Icon(Icons.event_busy, size: 20, color: Colors.orange[700]),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '今天有 $todayCount 件事务，超过你设置的每天最多 $maxTasks 件，建议查看日程页顺延部分事务',
              style: TextStyle(fontSize: 13, height: 1.5, color: Colors.grey[700]),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => _openPage(const AgentPage()),
            child: const Text('去日程页'),
          ),
        ],
      ),
    );
  }

  Widget _buildMaterialReminderCard(_HomeData data) {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.inventory_2_outlined, size: 20, color: Colors.orange[700]),
              const SizedBox(width: 8),
              Text(
                '有 ${data.unreadyMaterialTasks.length} 个任务材料未备齐',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < data.unreadyMaterialTasks.length; i++) ...[
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _openTaskDetail(data.unreadyMaterialTasks[i]),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _taskLabel(data.unreadyMaterialTasks[i]),
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    Text(
                      '材料 ${data.materialReady[(data.unreadyMaterialTasks[i]['id'] as num).toInt()]}/${data.materialTotal[(data.unreadyMaterialTasks[i]['id'] as num).toInt()]}',
                      style: TextStyle(fontSize: 12, color: Colors.orange[700]),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openTaskDetail(Map<String, dynamic> task) {
    return _openPage(
      HomeworkDetailPage(taskId: (task['id'] as num).toInt()),
    );
  }

  Widget _buildTaskCard(_HomeData data, Map<String, dynamic> task) {
    final id = (task['id'] as num).toInt();
    final type = ((task['type'] as String?) ?? '作业').trim();
    final priority = ((task['priority'] as String?) ?? '中').trim();
    final done = task['status'] == DatabaseHelper.statusDone;
    final total = data.materialTotal[id] ?? 0;
    final ready = data.materialReady[id] ?? 0;
    return _buildCard(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openTaskDetail(task),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _buildBadge(
                  type,
                  Colors.teal.withValues(alpha: 0.12),
                  Colors.teal,
                ),
                const SizedBox(width: 8),
                _buildBadge(
                  '$priority优先级',
                  _priorityColor(priority).withValues(alpha: 0.12),
                  _priorityColor(priority),
                ),
                if (done) ...[
                  const SizedBox(width: 8),
                  _buildBadge(
                    '已完成',
                    Colors.green.withValues(alpha: 0.12),
                    Colors.green,
                  ),
                ],
                const Spacer(),
                Text(
                  DatabaseHelper.countdownLabel(task['deadline']),
                  style: TextStyle(
                    fontSize: 12,
                    color: done ? Colors.grey[500] : Colors.red[400],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              _taskLabel(task),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                decoration: done ? TextDecoration.lineThrough : null,
                color: done ? Colors.grey[500] : Colors.black,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '截止：${(task['deadline'] as String?) ?? '未设置'}',
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
            if (total > 0) ...[
              const SizedBox(height: 6),
              Text(
                '材料进度：$ready/$total${ready < total && !done ? '（材料未齐）' : ''}',
                style: TextStyle(
                  fontSize: 12,
                  color: ready < total && !done
                      ? Colors.orange[700]
                      : Colors.grey[600],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBadge(String text, Color background, Color foreground) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }

  Color _priorityColor(String priority) {
    if (priority == '高') {
      return Colors.red;
    }
    if (priority == '低') {
      return Colors.green;
    }
    return Colors.orange;
  }

  Widget _buildEmptyView() {
    return _buildCard(
      child: Column(
        children: [
          Icon(Icons.assignment_outlined, size: 48, color: Colors.grey[400]),
          const SizedBox(height: 12),
          Text(
            '还没有事务记录\n点击上方按钮粘贴通知让AI识别，或手动添加',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, height: 1.6, color: Colors.grey[700]),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _isLoadingSample ? null : _loadSampleTasks,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.teal,
              foregroundColor: Colors.white,
            ),
            icon: _isLoadingSample
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.lightbulb_outline, size: 18),
            label: Text(_isLoadingSample ? '正在加载示例…' : '加载示例事务'),
          ),
        ],
      ),
    );
  }
}

/// 首页一次加载得到的数据集合。
class _HomeData {
  _HomeData({
    required this.prefs,
    required this.tasks,
    required this.urgent,
    required this.materialReady,
    required this.materialTotal,
    required this.unreadyMaterialTasks,
    required this.todayCount,
    required this.nearestTask,
  });

  final Map<String, dynamic> prefs;
  final List<Map<String, dynamic>> tasks;
  final List<Map<String, dynamic>> urgent;
  final Map<int, int> materialReady;
  final Map<int, int> materialTotal;
  final List<Map<String, dynamic>> unreadyMaterialTasks;
  final int todayCount;
  final Map<String, dynamic>? nearestTask;
}
