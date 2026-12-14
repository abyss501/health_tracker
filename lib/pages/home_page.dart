import 'package:material_ui/material_ui.dart';

import '../database_helper.dart';
import 'add_homework_page.dart';
import 'homework_detail_page.dart';
import 'import_pdf_page.dart';

/// 作业看板首页：问候语、最近 DDL、紧急提醒、任务列表与两个入口。
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<_BoardData> _boardFuture;
  bool _isSeeding = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  void _loadData() {
    _boardFuture = _fetchBoard();
  }

  Future<_BoardData> _fetchBoard() async {
    final helper = DatabaseHelper.instance;
    final tasks = await helper.queryAllTasks();
    final urgentTasks = await helper.getUrgentTasks();
    return _BoardData(tasks: tasks, urgentTasks: urgentTasks);
  }

  void _reload() {
    setState(_loadData);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 9) {
      return '早上好';
    }
    if (hour >= 9 && hour < 12) {
      return '上午好';
    }
    if (hour >= 12 && hour < 14) {
      return '中午好';
    }
    if (hour >= 14 && hour < 18) {
      return '下午好';
    }
    return '晚上好';
  }

  String _nearestDeadlineText(List<Map<String, dynamic>> tasks) {
    Map<String, dynamic>? nearest;
    for (final task in tasks) {
      if (task['status'] == DatabaseHelper.statusDone) {
        continue;
      }
      nearest = task;
      break;
    }
    if (nearest == null) {
      return '暂无进行中的作业 DDL';
    }
    final days = DatabaseHelper.daysLeft(nearest['deadline']);
    if (days == null) {
      return '最近 DDL 未设置截止时间';
    }
    if (days <= 0) {
      return '最近 DDL 已逾期';
    }
    if (days == 1) {
      return '最近 DDL 今天截止';
    }
    return '距离最近 DDL 还有 $days 天';
  }

  Future<void> _openDetail(Map<String, dynamic> task) async {
    final id = (task['id'] as num).toInt();
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => HomeworkDetailPage(taskId: id)),
    );
    if (!mounted) {
      return;
    }
    if (changed == true) {
      _reload();
    }
  }

  Future<void> _openAddHomework() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const AddHomeworkPage()),
    );
    if (!mounted) {
      return;
    }
    if (saved == true) {
      _reload();
    }
  }

  Future<void> _openImportPdf() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const ImportPdfPage()),
    );
    if (!mounted) {
      return;
    }
    if (saved == true) {
      _reload();
    }
  }

  Future<void> _loadSampleTask() async {
    if (_isSeeding) {
      return;
    }
    setState(() {
      _isSeeding = true;
    });
    try {
      final now = DateTime.now();
      final deadline = now.add(const Duration(days: 2));
      await DatabaseHelper.instance.insertTask(<String, dynamic>{
        'course': '高等数学',
        'title': '第三章作业',
        'deadline': DatabaseHelper.formatDateTime(deadline),
        'submit_format': 'PDF',
        'submit_platform': '学习通',
        'note': '示例任务：用于演示近 3 天紧急提醒',
        'status': DatabaseHelper.statusInProgress,
        'created_at': now.toIso8601String(),
      });
      if (!mounted) {
        return;
      }
      setState(() {
        _isSeeding = false;
        _loadData();
      });
      _showMessage('已加载示例作业');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSeeding = false;
      });
      _showMessage('加载示例作业失败：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('作业看板')),
      body: FutureBuilder<_BoardData>(
        future: _boardFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _buildErrorView('作业看板加载失败：${snapshot.error}');
          }
          final data =
              snapshot.data ??
              const _BoardData(
                tasks: <Map<String, dynamic>>[],
                urgentTasks: <Map<String, dynamic>>[],
              );
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _buildHeader(data.tasks),
              const SizedBox(height: 16),
              _buildUrgentCard(data.urgentTasks),
              const SizedBox(height: 16),
              _buildEntryButtons(),
              const SizedBox(height: 16),
              _buildTaskSection(data.tasks),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHeader(List<Map<String, dynamic>> tasks) {
    final now = DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _greeting(),
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          '${now.month} 月 ${now.day} 日 · ${_nearestDeadlineText(tasks)}',
          style: TextStyle(fontSize: 13, color: Colors.grey[600]),
        ),
      ],
    );
  }

  Widget _buildUrgentCard(List<Map<String, dynamic>> urgentTasks) {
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
                  Icons.notifications_active_outlined,
                  size: 20,
                  color: Colors.orange[700],
                ),
                const SizedBox(width: 8),
                const Text(
                  '近 3 天紧急提醒',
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
                    if (i < urgentTasks.length - 1)
                      const SizedBox(height: 10),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildUrgentItem(Map<String, dynamic> task) {
    final deadline = DatabaseHelper.parseDateTime(task['deadline']);
    final isOverdue =
        deadline != null && deadline.difference(DateTime.now()).isNegative;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          isOverdue ? Icons.warning_amber_rounded : Icons.schedule,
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
                '${task['deadline'] ?? ''}（${DatabaseHelper.countdownLabel(task['deadline'])}）',
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEntryButtons() {
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: _openImportPdf,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.teal,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(48),
            ),
            icon: const Icon(Icons.upload_file),
            label: const Text('导入PDF要求'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.tonalIcon(
            onPressed: _openAddHomework,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            icon: const Icon(Icons.add_task),
            label: const Text('手动添加作业'),
          ),
        ),
      ],
    );
  }

  Widget _buildTaskSection(List<Map<String, dynamic>> tasks) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              '作业任务',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(width: 8),
            Text(
              '共 ${tasks.length} 条',
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (tasks.isEmpty)
          _buildEmptyTasks()
        else
          Column(
            children: [
              for (var i = 0; i < tasks.length; i++) ...[
                _buildTaskCard(tasks[i]),
                if (i < tasks.length - 1) const SizedBox(height: 16),
              ],
            ],
          ),
      ],
    );
  }

  Widget _buildEmptyTasks() {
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
            Icon(
              Icons.assignment_outlined,
              size: 48,
              color: Colors.grey[400],
            ),
            const SizedBox(height: 12),
            Text(
              '还没有作业任务，点击下方【导入PDF要求】或【手动添加作业】开始',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey[700]),
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: _isSeeding ? null : _loadSampleTask,
              icon: _isSeeding
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome, size: 18),
              label: Text(_isSeeding ? '正在加载…' : '加载示例作业'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTaskCard(Map<String, dynamic> task) {
    final status =
        (task['status'] as String?) ?? DatabaseHelper.statusInProgress;
    final isDone = status == DatabaseHelper.statusDone;
    final countdown = isDone
        ? '已完成'
        : DatabaseHelper.countdownLabel(task['deadline']);
    final isOverdue = !isDone && countdown == '已逾期';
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
        onTap: () => _openDetail(task),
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
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  _buildStatusChip(status),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${task['title'] ?? ''}',
                style: const TextStyle(fontSize: 14),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    Icons.event_outlined,
                    size: 16,
                    color: Colors.grey[500],
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '截止 ${task['deadline'] ?? ''}',
                      style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                    ),
                  ),
                  Text(
                    countdown,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDone
                          ? Colors.grey[500]
                          : (isOverdue ? Colors.red[400] : Colors.teal),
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

  Widget _buildStatusChip(String status) {
    final isDone = status == DatabaseHelper.statusDone;
    final color = isDone ? Colors.grey : Colors.teal;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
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

/// 作业看板一次性加载的数据集合。
class _BoardData {
  const _BoardData({required this.tasks, required this.urgentTasks});

  final List<Map<String, dynamic>> tasks;
  final List<Map<String, dynamic>> urgentTasks;
}
