import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../database_helper.dart';
import '../theme/sen_theme.dart';
import '../widgets/sen_art.dart';
import '../widgets/sen_widgets.dart';
import 'add_homework_page.dart';
import 'agent_chat_page.dart';
import 'agent_page.dart';
import 'files_page.dart';
import 'homework_detail_page.dart';
import 'import_pdf_page.dart';
import 'ledger_page.dart';
import 'settings_page.dart';
import 'week_calendar_page.dart';

/// 首页：森系治愈仪表盘。
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomeData {
  _HomeData({
    required this.prefs,
    required this.tasks,
    required this.materialsDone,
    required this.materialsTotal,
    required this.countdowns,
    required this.focusMinutes,
    required this.urgent,
    required this.todayTasks,
    required this.tomorrowTasks,
  });

  final Map<String, dynamic> prefs;
  final List<Map<String, dynamic>> tasks;
  final Map<int, int> materialsDone;
  final Map<int, int> materialsTotal;
  final List<Map<String, dynamic>> countdowns;
  final int focusMinutes;
  final List<Map<String, dynamic>> urgent;
  final List<Map<String, dynamic>> todayTasks;
  final List<Map<String, dynamic>> tomorrowTasks;

  String get doneStyle => '${prefs['done_style'] ?? 'strikethrough'}';

  String get colorMode => '${prefs['color_mode'] ?? 'category'}';

  int get focusGoal =>
      (prefs['daily_focus_goal'] as num?)?.toInt() ?? 60;

  int get maxTasksPerDay =>
      (prefs['max_tasks_per_day'] as num?)?.toInt() ?? 3;

  List<Map<String, dynamic>> get activeTasks =>
      tasks.where((task) => task['status'] != DatabaseHelper.statusDone).toList();
}

class _HomePageState extends State<HomePage> {
  _HomeData? _data;
  bool _loading = true;
  String? _error;
  bool _loadingSample = false;

  Timer? _focusTimer;
  static const int _focusTotalSeconds = 25 * 60;
  int _focusRemaining = _focusTotalSeconds;
  bool _focusRunning = false;

  @override
  void initState() {
    super.initState();
    _load();
    appDataVersion.addListener(_onDataChanged);
  }

  @override
  void dispose() {
    appDataVersion.removeListener(_onDataChanged);
    _focusTimer?.cancel();
    super.dispose();
  }

  void _onDataChanged() {
    if (mounted) {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final prefs = await DatabaseHelper.instance.getUserPreferences();
      final tasks = await DatabaseHelper.instance.queryAllTasks();
      final countdowns = await DatabaseHelper.instance.queryCountdowns();
      final focusMinutes =
          await DatabaseHelper.instance.queryTodayFocusMinutes();
      final urgent = await DatabaseHelper.instance.getUrgentTasks();

      final done = <int, int>{};
      final total = <int, int>{};
      for (final task in tasks) {
        final id = (task['id'] as num).toInt();
        final materials =
            await DatabaseHelper.instance.queryMaterialsByTask(id);
        total[id] = materials.length;
        done[id] =
            materials.where((m) => (m['is_ready'] as num? ?? 0) == 1).length;
      }

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final tomorrow = today.add(const Duration(days: 1));
      final todayTasks = <Map<String, dynamic>>[];
      final tomorrowTasks = <Map<String, dynamic>>[];
      for (final task in tasks) {
        if (task['status'] == DatabaseHelper.statusDone) {
          continue;
        }
        final deadline = DatabaseHelper.parseDateTime(task['deadline']);
        if (deadline == null) {
          continue;
        }
        final day = DateTime(deadline.year, deadline.month, deadline.day);
        if (day == today) {
          todayTasks.add(task);
        } else if (day == tomorrow) {
          tomorrowTasks.add(task);
        }
      }

      if (!mounted) {
        return;
      }
      setState(() {
        _data = _HomeData(
          prefs: prefs,
          tasks: tasks,
          materialsDone: done,
          materialsTotal: total,
          countdowns: countdowns,
          focusMinutes: focusMinutes,
          urgent: urgent,
          todayTasks: todayTasks,
          tomorrowTasks: tomorrowTasks,
        );
        _loading = false;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = senErrorText(e);
      });
    }
  }

  Future<void> _refresh() async {
    await _load();
  }

  Future<void> _openPage(Widget page) async {
    await Navigator.of(context).push(senRoute<void>(page));
    if (mounted) {
      await _load();
    }
  }

  // ---------------- 专注计时 ----------------

  void _startFocus() {
    if (_focusRunning) {
      return;
    }
    setState(() {
      _focusRunning = true;
    });
    _focusTimer?.cancel();
    _focusTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_focusRemaining <= 1) {
        timer.cancel();
        setState(() {
          _focusRemaining = 0;
          _focusRunning = false;
        });
        unawaited(_finishFocus(_focusTotalSeconds ~/ 60));
      } else {
        setState(() {
          _focusRemaining--;
        });
      }
    });
  }

  void _pauseFocus() {
    _focusTimer?.cancel();
    setState(() {
      _focusRunning = false;
    });
  }

  Future<void> _finishFocus(int minutes) async {
    if (minutes <= 0) {
      return;
    }
    try {
      final now = DateTime.now();
      await DatabaseHelper.instance.insertFocus(<String, dynamic>{
        'minutes': minutes,
        'record_date': DatabaseHelper.formatDateOnly(now),
        'created_at': now.toIso8601String(),
      });
      bumpDataVersion();
      if (!mounted) {
        return;
      }
      setState(() {
        _focusRemaining = _focusTotalSeconds;
      });
      senToast(context, '专注完成，已记录 $minutes 分钟');
    } catch (e) {
      if (!mounted) {
        return;
      }
      senToast(context, '记录专注失败：${senErrorText(e)}');
    }
  }

  // ---------------- 倒计时 ----------------

  Future<void> _addCountdown() async {
    final titleController = TextEditingController();
    final now = DateTime.now();
    var target = now.add(const Duration(days: 7));
    var error = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: SenColors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SenMetrics.radius),
          ),
          title: const Text('添加倒计时'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                decoration: const InputDecoration(
                  labelText: '事件名称',
                  hintText: '如：高数作业 / 纪念日',
                ),
              ),
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(SenMetrics.radiusSmall),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: dialogContext,
                    initialDate: target,
                    firstDate: DateTime(now.year - 1),
                    lastDate: DateTime(now.year + 5),
                  );
                  if (picked != null) {
                    setDialogState(() => target = picked);
                  }
                },
                child: InputDecorator(
                  decoration: const InputDecoration(labelText: '目标日期'),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(DatabaseHelper.formatDateOnly(target)),
                      ),
                      const Icon(Icons.event, size: 18),
                    ],
                  ),
                ),
              ),
              if (error) ...[
                const SizedBox(height: 10),
                const Text(
                  '请填写事件名称',
                  style: TextStyle(fontSize: 12, color: Color(0xFFD98A8A)),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                if (titleController.text.trim().isEmpty) {
                  setDialogState(() => error = true);
                  return;
                }
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text('添加'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    try {
      await DatabaseHelper.instance.insertCountdown(<String, dynamic>{
        'title': titleController.text.trim(),
        'target_date': DatabaseHelper.formatDateOnly(target),
        'icon': '🌱',
        'created_at': DateTime.now().toIso8601String(),
      });
      bumpDataVersion();
    } catch (e) {
      if (!mounted) {
        return;
      }
      senToast(context, '添加倒计时失败：${senErrorText(e)}');
    }
  }

  Future<void> _deleteCountdown(Map<String, dynamic> countdown) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: SenColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SenMetrics.radius),
        ),
        title: const Text('删除倒计时'),
        content: Text('确定删除“${countdown['title']}”吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFD98A8A),
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    try {
      await DatabaseHelper.instance
          .deleteCountdown((countdown['id'] as num).toInt());
      bumpDataVersion();
    } catch (e) {
      if (!mounted) {
        return;
      }
      senToast(context, '删除失败：${senErrorText(e)}');
    }
  }

  // ---------------- 示例数据 ----------------

  Future<void> _loadSampleData() async {
    if (_loadingSample) {
      return;
    }
    setState(() => _loadingSample = true);
    try {
      final now = DateTime.now();
      final createdAt = now.toIso8601String();
      final hwDeadline = DateTime(now.year, now.month, now.day + 2, 23, 59);
      final taskId = await DatabaseHelper.instance.insertTask(<String, dynamic>{
        'course': '高数',
        'title': '第三章作业',
        'deadline': DatabaseHelper.formatDateTime(hwDeadline),
        'submit_format': 'PDF报告+源码',
        'submit_platform': '雨课堂',
        'note': '第三章课后习题全部',
        'status': DatabaseHelper.statusInProgress,
        'type': '作业',
        'priority': '高',
        'location': '',
        'created_at': createdAt,
      });
      for (final material in <String>['PDF报告', '源码', '实验报告']) {
        await DatabaseHelper.instance.insertMaterial(<String, dynamic>{
          'task_id': taskId,
          'material_name': material,
          'is_ready': 0,
          'created_at': createdAt,
        });
      }
      for (var i = 0; i < 4; i++) {
        await DatabaseHelper.instance.insertStep(<String, dynamic>{
          'task_id': taskId,
          'step_title': <String>['读课件', '做课后题', '写代码', '整理报告'][i],
          'is_done': i == 0 ? 1 : 0,
          'sort_order': i + 1,
          'created_at': createdAt,
        });
      }

      var offset = (DateTime.friday - now.weekday) % 7;
      if (offset == 0 && now.hour >= 15) {
        offset = 7;
      }
      final meetingTime = DateTime(now.year, now.month, now.day + offset, 15, 0);
      await DatabaseHelper.instance.insertTask(<String, dynamic>{
        'course': '',
        'title': '班会',
        'deadline': DatabaseHelper.formatDateTime(meetingTime),
        'submit_format': '',
        'submit_platform': '',
        'note': 'A201 教室',
        'status': DatabaseHelper.statusInProgress,
        'type': '会议',
        'priority': '中',
        'location': '教学楼A201',
        'created_at': createdAt,
      });

      final paperDeadline = DateTime(now.year, now.month, now.day + 9, 23, 59);
      await DatabaseHelper.instance.insertTask(<String, dynamic>{
        'course': '大学语文',
        'title': '论文初稿',
        'deadline': DatabaseHelper.formatDateTime(paperDeadline),
        'submit_format': 'Word',
        'submit_platform': '邮箱',
        'note': '发给导师',
        'status': DatabaseHelper.statusInProgress,
        'type': '作业',
        'priority': '中',
        'location': '',
        'created_at': createdAt,
      });

      for (final ledger in <Map<String, dynamic>>[
        <String, dynamic>{'amount': 35.0, 'category': '学习用品', 'note': '打印纸'},
        <String, dynamic>{'amount': 12.5, 'category': '餐饮', 'note': '食堂午饭'},
        <String, dynamic>{'amount': 8.0, 'category': '交通', 'note': '公交'},
      ]) {
        await DatabaseHelper.instance.insertLedger(<String, dynamic>{
          ...ledger,
          'record_date': DatabaseHelper.formatDateOnly(now),
          'created_at': createdAt,
        });
      }

      await DatabaseHelper.instance.insertCountdown(<String, dynamic>{
        'title': '高数第三章作业',
        'target_date': DatabaseHelper.formatDateOnly(hwDeadline),
        'icon': '📚',
        'created_at': createdAt,
      });
      await DatabaseHelper.instance.insertCountdown(<String, dynamic>{
        'title': '期末周开始',
        'target_date': DatabaseHelper.formatDateOnly(
          DateTime(now.year, now.month, now.day + 21),
        ),
        'icon': '🎓',
        'created_at': createdAt,
      });

      bumpDataVersion();
      if (!mounted) {
        return;
      }
      setState(() => _loadingSample = false);
      senToast(context, '示例数据已加载');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() => _loadingSample = false);
      senToast(context, '加载示例失败：${senErrorText(e)}');
    }
  }

  Future<void> _toggleTask(Map<String, dynamic> task) async {
    final done = task['status'] == DatabaseHelper.statusDone;
    try {
      await DatabaseHelper.instance.updateTask(
        (task['id'] as num).toInt(),
        <String, dynamic>{
          'status': done
              ? DatabaseHelper.statusInProgress
              : DatabaseHelper.statusDone,
        },
      );
      bumpDataVersion();
    } catch (e) {
      if (!mounted) {
        return;
      }
      senToast(context, '更新失败：${senErrorText(e)}');
    }
  }

  Future<void> _postponeTask(Map<String, dynamic> task) async {
    final deadline = DatabaseHelper.parseDateTime(task['deadline']);
    if (deadline == null) {
      senToast(context, '该事务未设置截止时间');
      return;
    }
    final newDeadline = deadline.add(const Duration(days: 1));
    try {
      await DatabaseHelper.instance.updateTask(
        (task['id'] as num).toInt(),
        <String, dynamic>{
          'deadline': DatabaseHelper.formatDateTime(newDeadline),
        },
      );
      bumpDataVersion();
      if (!mounted) {
        return;
      }
      senToast(context, '已延期到 ${DatabaseHelper.formatDateTime(newDeadline)}');
    } catch (e) {
      if (!mounted) {
        return;
      }
      senToast(context, '延期失败：${senErrorText(e)}');
    }
  }

  Future<void> _taskMenu(Map<String, dynamic> task) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: SenColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.update, color: SenColors.green),
              title: const Text('延期1天'),
              onTap: () => Navigator.of(sheetContext).pop('postpone'),
            ),
            ListTile(
              leading: const Icon(Icons.visibility_outlined, color: SenColors.green),
              title: const Text('查看详情'),
              onTap: () => Navigator.of(sheetContext).pop('detail'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Color(0xFFD98A8A)),
              title: const Text('删除事务'),
              onTap: () => Navigator.of(sheetContext).pop('delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || action == null) {
      return;
    }
    if (action == 'postpone') {
      await _postponeTask(task);
    } else if (action == 'detail') {
      await _openTask(task);
    } else if (action == 'delete') {
      await _deleteTask(task);
    }
  }

  Future<void> _deleteTask(Map<String, dynamic> task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: SenColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SenMetrics.radius),
        ),
        title: const Text('删除事务'),
        content: const Text('删除后步骤与材料也会一并删除，确定吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD98A8A)),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    try {
      await DatabaseHelper.instance.deleteTask((task['id'] as num).toInt());
      bumpDataVersion();
      if (!mounted) {
        return;
      }
      senToast(context, '已删除');
    } catch (e) {
      if (!mounted) {
        return;
      }
      senToast(context, '删除失败：${senErrorText(e)}');
    }
  }

  Future<void> _openTask(Map<String, dynamic> task) {
    return _openPage(
      HomeworkDetailPage(taskId: (task['id'] as num).toInt()),
    );
  }

  // ---------------- 构建 ----------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('个人事务与作业管家'),
        actions: [
          IconButton(
            tooltip: '设置',
            onPressed: () => _openPage(const SettingsPage()),
            icon: const Icon(Icons.settings_outlined, size: 21),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: SenColors.green,
        onRefresh: _refresh,
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return ListView(
        padding: const EdgeInsets.all(SenMetrics.page),
        children: const <Widget>[
          SizedBox(height: 60),
          SenPulseLoading(text: '正在整理今天的事务…'),
        ],
      );
    }
    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.all(SenMetrics.page),
        children: <Widget>[
          SenErrorCard(
            title: '首页加载失败',
            message: _error!,
            onRetry: _load,
          ),
        ],
      );
    }
    final data = _data!;
    if (data.tasks.isEmpty && data.countdowns.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(SenMetrics.page),
        children: <Widget>[
          const SizedBox(height: 40),
          SenEmptyState(
            message: '还没有任何事务\n让小猫帮你把通知变成计划吧',
            actionLabel: '加载示例数据',
            onAction: _loadingSample ? null : _loadSampleData,
          ),
          const SizedBox(height: SenMetrics.gap),
          _buildQuickEntries(),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.all(SenMetrics.page),
      children: <Widget>[
        StaggeredEntry(index: 0, child: _buildGreeting(data)),
        const SizedBox(height: SenMetrics.gap),
        StaggeredEntry(index: 1, child: _buildCountdowns(data)),
        const SizedBox(height: SenMetrics.gap),
        StaggeredEntry(index: 2, child: _buildFocus(data)),
        const SizedBox(height: SenMetrics.gap),
        StaggeredEntry(index: 3, child: _buildTimeline(data)),
        const SizedBox(height: SenMetrics.gap),
        StaggeredEntry(index: 4, child: _buildQuadrants(data)),
        const SizedBox(height: SenMetrics.gap),
        StaggeredEntry(index: 5, child: _buildMaterials(data)),
        const SizedBox(height: SenMetrics.gap),
        StaggeredEntry(index: 6, child: _buildReminders(data)),
        const SizedBox(height: SenMetrics.gap),
        StaggeredEntry(index: 7, child: _buildQuickEntries()),
        const SizedBox(height: 28),
      ],
    );
  }

  /// 顶部森系问候区。
  Widget _buildGreeting(_HomeData data) {
    final now = DateTime.now();
    const weekdays = <String>['一', '二', '三', '四', '五', '六', '日'];
    final dateText =
        '${now.month}月${now.day}日 周${weekdays[now.weekday - 1]}';
    final progress = data.focusGoal == 0
        ? 0.0
        : (data.focusMinutes / data.focusGoal).clamp(0.0, 1.0);
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFFF2F7EE), Color(0xFFFFFDF9)],
        ),
        borderRadius: BorderRadius.circular(SenMetrics.radius),
        border: Border.all(color: SenColors.line),
        boxShadow: const <BoxShadow>[
          BoxShadow(color: SenColors.shadow, blurRadius: 18, offset: Offset(0, 6)),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const SenLeafDecor(width: 40, height: 14),
                    const SizedBox(width: 6),
                    Text(
                      dateText,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: SenColors.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  '你好，今天也要从容一点',
                  style: TextStyle(
                    fontSize: 17,
                    height: 1.35,
                    fontWeight: FontWeight.w700,
                    color: SenColors.textDark,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  data.focusMinutes == 0
                      ? '今天还没有专注记录，先来 25 分钟吧'
                      : '今天已专注 ${data.focusMinutes} 分钟 / 目标 ${data.focusGoal} 分钟',
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: SenColors.textBody,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Stack(
            alignment: Alignment.center,
            children: [
              SenProgressRing(
                value: progress,
                size: 82,
                stroke: 8,
                center: SenCat(size: 46, showBowl: false),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 倒计时横向卡片。
  Widget _buildCountdowns(_HomeData data) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SenSectionTitle(
          title: '倒计时',
          icon: Icons.hourglass_bottom,
          trailing: TextButton.icon(
            onPressed: _addCountdown,
            icon: const Icon(Icons.add, size: 16),
            label: const Text('添加', style: TextStyle(fontSize: 12)),
          ),
        ),
        if (data.countdowns.isEmpty)
          SenCard(
            child: Row(
              children: [
                const SenCat(size: 40, showBowl: false),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    '还没有倒计时，添加一个纪念日或作业截止吧',
                    style: TextStyle(fontSize: 12.5, color: SenColors.textBody),
                  ),
                ),
                TextButton(
                  onPressed: _addCountdown,
                  child: const Text('去添加'),
                ),
              ],
            ),
          )
        else
          SizedBox(
            height: 84,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: data.countdowns.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final item = data.countdowns[index];
                final target =
                    DatabaseHelper.parseDateTime(item['target_date']);
                final days =
                    target == null ? null : DatabaseHelper.daysUntil(target);
                final isNear = days != null && days <= 3;
                return StaggeredEntry(
                  index: index,
                  child: SenPress(
                    onTap: () => _showCountdownSheet(item, days),
                    onLongPress: () => _deleteCountdown(item),
                    child: Container(
                      width: 132,
                      decoration: BoxDecoration(
                        color: isNear ? SenColors.warm : SenColors.sky,
                        borderRadius: BorderRadius.circular(SenMetrics.radius),
                        boxShadow: const <BoxShadow>[
                          BoxShadow(
                            color: SenColors.shadow,
                            blurRadius: 10,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${item['icon'] ?? '🌱'} ${item['title'] ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: SenColors.textDark,
                            ),
                          ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                days == null
                                    ? '—'
                                    : days >= 0
                                        ? '$days'
                                        : '${-days}',
                                style: const TextStyle(
                                  fontSize: 22,
                                  height: 1,
                                  fontWeight: FontWeight.w800,
                                  color: SenColors.textDark,
                                ),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                days == null
                                    ? ''
                                    : days >= 0
                                        ? '天后'
                                        : '天前',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: SenColors.textBody,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  void _showCountdownSheet(Map<String, dynamic> item, int? days) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: SenColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${item['icon'] ?? '🌱'} ${item['title'] ?? ''}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: SenColors.textDark,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                days == null
                    ? '目标日期：${item['target_date'] ?? ''}'
                    : days >= 0
                        ? '距离目标还有 $days 天（${item['target_date']}）'
                        : '已过去 ${-days} 天（${item['target_date']}）',
                style: const TextStyle(fontSize: 13, color: SenColors.textBody),
              ),
              const SizedBox(height: 16),
              FilledButton.tonalIcon(
                onPressed: () {
                  Navigator.of(sheetContext).pop();
                  _deleteCountdown(item);
                },
                icon: const Icon(Icons.delete_outline, size: 17),
                label: const Text('删除这个倒计时'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 今日专注：圆环计时。
  Widget _buildFocus(_HomeData data) {
    final remaining = _focusRemaining;
    final minutes = remaining ~/ 60;
    final seconds = remaining % 60;
    final progress = 1 - remaining / _focusTotalSeconds;
    return SenCard(
      child: Row(
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: progress),
            duration: const Duration(milliseconds: 600),
            builder: (context, value, child) => SenProgressRing(
              value: value,
              size: 72,
              stroke: 7,
              color: _focusRunning ? SenColors.green : SenColors.greenLight,
              center: Text(
                '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: SenColors.textDark,
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '今日专注',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: SenColors.textDark,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '已累计 ${data.focusMinutes} 分钟 · 目标 ${data.focusGoal} 分钟',
                  style: const TextStyle(
                    fontSize: 12,
                    color: SenColors.textBody,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    FilledButton.icon(
                      onPressed: _focusRunning ? _pauseFocus : _startFocus,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      icon: Icon(
                        _focusRunning ? Icons.pause : Icons.play_arrow,
                        size: 18,
                      ),
                      label: Text(_focusRunning ? '暂停' : '开始专注'),
                    ),
                    const SizedBox(width: 8),
                    if (remaining != _focusTotalSeconds)
                      TextButton(
                        onPressed: () {
                          _focusTimer?.cancel();
                          final used =
                              ((_focusTotalSeconds - remaining) / 60).ceil();
                          setState(() {
                            _focusRunning = false;
                            _focusRemaining = _focusTotalSeconds;
                          });
                          unawaited(_finishFocus(used));
                        },
                        child: const Text('提前完成'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 今日/明日时间轴。
  Widget _buildTimeline(_HomeData data) {
    final groups = <_TimeGroup>[
      _TimeGroup('今天', data.todayTasks),
      _TimeGroup('明天', data.tomorrowTasks),
    ];
    final hasAny = data.todayTasks.isNotEmpty || data.tomorrowTasks.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SenSectionTitle(title: '事务时间轴', icon: Icons.timeline),
        if (!hasAny)
          SenCard(
            child: Row(
              children: [
                const Icon(Icons.wb_sunny_outlined, size: 20, color: SenColors.green),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    '今天和明天暂时没有安排，去添加一件吧',
                    style: TextStyle(fontSize: 12.5, color: SenColors.textBody),
                  ),
                ),
                TextButton(
                  onPressed: () => _openPage(const AddHomeworkPage()),
                  child: const Text('添加'),
                ),
              ],
            ),
          )
        else
          for (final group in groups)
            if (group.tasks.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(left: 2, bottom: 8),
                child: Text(
                  '${group.label} · ${group.tasks.length} 件',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: SenColors.textMuted,
                  ),
                ),
              ),
              for (var i = 0; i < group.tasks.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: StaggeredEntry(
                    index: i,
                    child: _buildTimelineRow(data, group.tasks[i]),
                  ),
                ),
            ],
      ],
    );
  }

  Widget _buildTimelineRow(_HomeData data, Map<String, dynamic> task) {
    final id = (task['id'] as num).toInt();
    final type = '${task['type'] ?? '作业'}';
    final priority = '${task['priority'] ?? '中'}';
    final deadline = DatabaseHelper.parseDateTime(task['deadline']);
    final timeText = deadline == null
        ? '--:--'
        : '${deadline.hour.toString().padLeft(2, '0')}:'
            '${deadline.minute.toString().padLeft(2, '0')}';
    final total = data.materialsTotal[id] ?? 0;
    final done = data.materialsDone[id] ?? 0;
    final barColor = senTaskColor(
      mode: data.colorMode,
      type: type,
      priority: priority,
    );
    return SenCard(
      padding: const EdgeInsets.all(12),
      onTap: () => _openTask(task),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 5,
            height: 46,
            decoration: BoxDecoration(
              color: barColor,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      timeText,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: SenColors.textDark,
                      ),
                    ),
                    const SizedBox(width: 8),
                    SenTag(
                      text: type,
                      color: senTypeColor(type),
                    ),
                    if (total > 0) ...[
                      const SizedBox(width: 6),
                      SenTag(
                        text: '材料 $done/$total',
                        color: done < total ? SenColors.warm : SenColors.done,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _taskLabel(task),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: SenColors.textDark,
                  ),
                ),
                if ('${task['location'] ?? ''}'.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.place_outlined,
                        size: 13,
                        color: SenColors.textMuted,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '${task['location']}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: SenColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          Icon(Icons.chevron_right, size: 18, color: SenColors.textMuted),
        ],
      ),
    );
  }

  /// 四象限待办。
  Widget _buildQuadrants(_HomeData data) {
    final buckets = <SenQuadrant, List<Map<String, dynamic>>>{
      SenQuadrant.urgentImportant: <Map<String, dynamic>>[],
      SenQuadrant.important: <Map<String, dynamic>>[],
      SenQuadrant.urgentOnly: <Map<String, dynamic>>[],
      SenQuadrant.normal: <Map<String, dynamic>>[],
    };
    for (final task in data.activeTasks) {
      buckets[_quadrantOf(task)]!.add(task);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SenSectionTitle(
          title: '四象限待办',
          icon: Icons.grid_view_rounded,
          trailing: TextButton.icon(
            onPressed: () => _openPage(const AddHomeworkPage()),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('新增', style: TextStyle(fontSize: 12)),
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _buildQuadrantCard(
                data,
                SenQuadrant.urgentImportant,
                buckets[SenQuadrant.urgentImportant]!,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildQuadrantCard(
                data,
                SenQuadrant.important,
                buckets[SenQuadrant.important]!,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _buildQuadrantCard(
                data,
                SenQuadrant.urgentOnly,
                buckets[SenQuadrant.urgentOnly]!,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildQuadrantCard(
                data,
                SenQuadrant.normal,
                buckets[SenQuadrant.normal]!,
              ),
            ),
          ],
        ),
      ],
    );
  }

  SenQuadrant _quadrantOf(Map<String, dynamic> task) {
    final type = '${task['type'] ?? '作业'}';
    final priority = '${task['priority'] ?? '中'}';
    final deadline = DatabaseHelper.parseDateTime(task['deadline']);
    final within3 = deadline != null &&
        deadline.difference(DateTime.now()) <= DatabaseHelper.urgentWindow;
    final meetingOrLife = type == '会议' || type == '生活';
    if (meetingOrLife && within3) {
      return SenQuadrant.urgentOnly;
    }
    if (priority == '高' || (within3 && !meetingOrLife)) {
      return SenQuadrant.urgentImportant;
    }
    if (priority == '高' || priority == '中') {
      return SenQuadrant.important;
    }
    return SenQuadrant.normal;
  }

  Widget _buildQuadrantCard(
    _HomeData data,
    SenQuadrant quadrant,
    List<Map<String, dynamic>> tasks,
  ) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      decoration: BoxDecoration(
        color: quadrant.color.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(SenMetrics.radius),
        border: Border.all(color: quadrant.color),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  quadrant.title,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: SenColors.textDark,
                  ),
                ),
              ),
              Text(
                '${tasks.length}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: SenColors.textBody,
                ),
              ),
              const SizedBox(width: 4),
              GestureDetector(
                onTap: () => _openPage(const AddHomeworkPage()),
                child: const Icon(Icons.add_circle_outline, size: 16),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (tasks.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                quadrant.tip,
                style: const TextStyle(
                  fontSize: 10.5,
                  height: 1.5,
                  color: SenColors.textMuted,
                ),
              ),
            )
          else
            for (final task in tasks)
              _buildQuadrantTask(data, task),
        ],
      ),
    );
  }

  Widget _buildQuadrantTask(_HomeData data, Map<String, dynamic> task) {
    final done = task['status'] == DatabaseHelper.statusDone;
    final doneStyle = data.doneStyle;
    final titleStyle = _doneTextStyle(doneStyle, done, fontSize: 11.5);
    final days = DatabaseHelper.daysLeft(task['deadline']);
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 260),
      opacity: done ? 0.65 : 1,
      child: SenPress(
        onTap: () => _openTask(task),
        onLongPress: () => _taskMenu(task),
        scale: 0.97,
        borderRadius: 10,
        child: Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.86),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: () => _toggleTask(task),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutBack,
                  width: 17,
                  height: 17,
                  margin: const EdgeInsets.only(top: 1),
                  decoration: BoxDecoration(
                    color: done ? SenColors.green : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: done ? SenColors.green : SenColors.greenLight,
                      width: 1.6,
                    ),
                  ),
                  child: AnimatedScale(
                    scale: done ? 1 : 0,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    child: const Icon(Icons.check, size: 12, color: Colors.white),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (done && doneStyle == 'checkmark') ...[
                          const Icon(
                            Icons.verified_outlined,
                            size: 12,
                            color: SenColors.green,
                          ),
                          const SizedBox(width: 3),
                        ],
                        Expanded(
                          child: Text(
                            _taskLabel(task),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: titleStyle,
                          ),
                        ),
                      ],
                    ),
                    if (days != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          days < 0
                              ? '已逾期'
                              : days == 0
                                  ? '今天截止'
                                  : '还有 $days 天',
                          style: TextStyle(
                            fontSize: 10,
                            color: days <= 1
                                ? const Color(0xFFC97B7B)
                                : SenColors.textMuted,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  TextStyle _doneTextStyle(String doneStyle, bool done, {double fontSize = 13}) {
    if (!done) {
      return TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
        color: SenColors.textDark,
        height: 1.4,
      );
    }
    switch (doneStyle) {
      case 'gray':
        return TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w500,
          color: SenColors.textMuted,
          height: 1.4,
        );
      case 'checkmark':
        return TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w500,
          color: SenColors.textBody,
          height: 1.4,
        );
      default:
        return TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w500,
          color: SenColors.textMuted,
          height: 1.4,
          decoration: TextDecoration.lineThrough,
          decorationColor: SenColors.textMuted,
        );
    }
  }

  /// 材料打卡格子。
  Widget _buildMaterials(_HomeData data) {
    final tasks = data.activeTasks
        .where((task) => (data.materialsTotal[(task['id'] as num).toInt()] ?? 0) > 0)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SenSectionTitle(title: '材料打卡', icon: Icons.inventory_2_outlined),
        if (tasks.isEmpty)
          SenCard(
            child: Row(
              children: [
                const SenCat(size: 40, showBowl: false),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    '还没有需要准备材料的事务\n导入文档时会自动生成材料清单',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.5,
                      color: SenColors.textBody,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          SenCard(
            child: Column(
              children: [
                for (var i = 0; i < tasks.length; i++) ...[
                  _buildMaterialRow(data, tasks[i]),
                  if (i < tasks.length - 1)
                    const Divider(height: 18, color: SenColors.line),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildMaterialRow(_HomeData data, Map<String, dynamic> task) {
    final id = (task['id'] as num).toInt();
    final total = data.materialsTotal[id] ?? 0;
    final done = data.materialsDone[id] ?? 0;
    final ratio = total == 0 ? 0.0 : done / total;
    return SenPress(
      onTap: () => _openTask(task),
      scale: 0.98,
      borderRadius: 12,
      child: Row(
        children: [
          SenProgressRing(
            value: ratio,
            size: 44,
            stroke: 5,
            color: done == total ? SenColors.green : SenColors.greenLight,
            center: Text(
              '$done/$total',
              style: const TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                color: SenColors.textDark,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _taskLabel(task),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: SenColors.textDark,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  children: [
                    for (var i = 0; i < total; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 260),
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: i < done ? SenColors.green : SenColors.line,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: i < done
                            ? const Icon(Icons.check, size: 11, color: Colors.white)
                            : null,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, size: 18, color: SenColors.textMuted),
        ],
      ),
    );
  }

  /// 近3天紧急、单日过载、材料缺失提醒。
  Widget _buildReminders(_HomeData data) {
    final unready = data.activeTasks.where((task) {
      final id = (task['id'] as num).toInt();
      final total = data.materialsTotal[id] ?? 0;
      final done = data.materialsDone[id] ?? 0;
      return total > 0 && done < total;
    }).toList();
    final cards = <Widget>[];
    if (data.urgent.isNotEmpty) {
      cards.add(
        _buildReminderCard(
          color: SenColors.urgent,
          icon: Icons.notifications_active_outlined,
          title: '近 3 天有 ${data.urgent.length} 件事务到期',
          message: data.urgent
              .take(3)
              .map(
                (task) =>
                    '${_taskLabel(task)} ${DatabaseHelper.countdownLabel(task['deadline'])}',
              )
              .join('；'),
          onTap: () => _openTask(data.urgent.first),
        ),
      );
    }
    if (data.todayTasks.length > data.maxTasksPerDay) {
      cards.add(
        _buildReminderCard(
          color: SenColors.warm,
          icon: Icons.event_busy_outlined,
          title: '今天安排了 ${data.todayTasks.length} 件事务',
          message: '超过你设置的每天最多 ${data.maxTasksPerDay} 件，可去日程页顺延',
          onTap: () => _openPage(const AgentPage()),
        ),
      );
    }
    if (unready.isNotEmpty) {
      cards.add(
        _buildReminderCard(
          color: SenColors.sky,
          icon: Icons.inventory_2_outlined,
          title: '有 ${unready.length} 个事务材料未备齐',
          message: unready.take(3).map(_taskLabel).join('、'),
          onTap: () => _openTask(unready.first),
        ),
      );
    }
    if (cards.isEmpty) {
      return SenCard(
        child: Row(
          children: [
            const Icon(Icons.eco_outlined, size: 20, color: SenColors.green),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                '一切从容，暂时没有需要提醒的事',
                style: TextStyle(fontSize: 12.5, color: SenColors.textBody),
              ),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SenSectionTitle(title: '温柔提醒', icon: Icons.eco_outlined),
        for (var i = 0; i < cards.length; i++) ...[
          cards[i],
          if (i < cards.length - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildReminderCard({
    required Color color,
    required IconData icon,
    required String title,
    required String message,
    required VoidCallback onTap,
  }) {
    return SenCard(
      color: color.withValues(alpha: 0.28),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: SenColors.textDark),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: SenColors.textDark,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: const TextStyle(
                    fontSize: 11.5,
                    height: 1.5,
                    color: SenColors.textBody,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, size: 17, color: SenColors.textMuted),
        ],
      ),
    );
  }

  /// 快捷入口。
  Widget _buildQuickEntries() {
    final entries = <_QuickEntry>[
      _QuickEntry(
        '智能体指令',
        '一句话安排全部',
        Icons.auto_awesome,
        SenColors.green,
        () => _openPage(const AgentChatPage()),
      ),
      _QuickEntry(
        '粘贴通知',
        'AI识别多事务',
        Icons.auto_fix_high_outlined,
        SenColors.sky,
        () => _openPage(const ImportPdfPage()),
      ),
      _QuickEntry(
        '文件管家',
        '分类归档作业',
        Icons.folder_open,
        SenColors.lilac,
        () => _openPage(const FilesPage()),
      ),
      _QuickEntry(
        '周历视图',
        '时间块排布',
        Icons.calendar_month,
        SenColors.warm,
        () => _openPage(const WeekCalendarPage()),
      ),
      _QuickEntry(
        '记账',
        '花销一目了然',
        Icons.account_balance_wallet_outlined,
        SenColors.warm,
        () => _openPage(const LedgerPage()),
      ),
      _QuickEntry(
        '打卡设置',
        '样式与颜色',
        Icons.tune,
        SenColors.done,
        () => _openPage(const SettingsPage()),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SenSectionTitle(title: '快捷入口', icon: Icons.bolt_outlined),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 1.02,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          children: [
            for (var i = 0; i < entries.length; i++)
              StaggeredEntry(
                index: i,
                child: SenPress(
                  onTap: entries[i].onTap,
                  borderRadius: SenMetrics.radius,
                  child: Container(
                    decoration: senCardDecoration(),
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: entries[i].color.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            entries[i].icon,
                            size: 17,
                            color: SenColors.textDark,
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entries[i].title,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: SenColors.textDark,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              entries[i].subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 9.5,
                                color: SenColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  String _taskLabel(Map<String, dynamic> task) {
    final course = '${task['course'] ?? ''}'.trim();
    final title = '${task['title'] ?? ''}'.trim();
    return course.isEmpty ? title : '$course · $title';
  }
}

class _TimeGroup {
  _TimeGroup(this.label, this.tasks);

  final String label;
  final List<Map<String, dynamic>> tasks;
}

class _QuickEntry {
  _QuickEntry(this.title, this.subtitle, this.icon, this.color, this.onTap);

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
}
