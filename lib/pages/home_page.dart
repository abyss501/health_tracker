import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../database_helper.dart';
import '../services/backend_service.dart';
import '../services/sample_data_service.dart';
import '../theme/app_theme.dart';
import '../theme/sen_theme.dart';
import '../theme/theme_controller.dart';
import '../widgets/fx.dart';
import '../widgets/fx_effects.dart';
import '../widgets/sen_art.dart';
import '../widgets/sen_widgets.dart';
import '../widgets/sticker_decor.dart';
import 'admin_page.dart';
import 'agent_hub_page.dart';
import 'agent_page.dart';
import 'homework_detail_page.dart';
import 'import_pdf_page.dart';
import 'ledger_page.dart';
import 'settings_page.dart';
import 'week_calendar_page.dart';

/// 首页看板：Hero + 提醒条 + 倒计时 + 四象限 + 时间轴 + 材料 + 快捷入口。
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

  int get focusGoal => (prefs['daily_focus_goal'] as num?)?.toInt() ?? 60;

  int get maxTasksPerDay =>
      (prefs['max_tasks_per_day'] as num?)?.toInt() ?? 3;

  List<Map<String, dynamic>> get activeTasks => tasks
      .where((task) => task['status'] != DatabaseHelper.statusDone)
      .toList();
}

class _HomePageState extends State<HomePage> {
  _HomeData? _data;
  bool _loading = true;
  String? _error;
  bool _loadingSample = false;
  bool _backendChecked = false;
  bool _backendOffline = false;

  Timer? _focusTimer;
  int get _focusTotalSeconds => _focusMinutes * 60;
  int _focusRemaining = 25 * 60;
  bool _focusRunning = false;
  int _focusMinutes = 25;

  final Map<String, bool> _quadrantExpanded = <String, bool>{};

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
      _checkBackendOnce();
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

  Future<void> _openPage(Widget page) async {
    await Navigator.of(context).push(senRoute<void>(page));
    if (mounted) {
      await _load();
    }
  }

  /// 首次进入时探测一次后端：离线只轻提示，不阻塞任何本地功能。
  Future<void> _checkBackendOnce() async {
    if (_backendChecked) {
      return;
    }
    _backendChecked = true;
    final health = await BackendService.instance.checkHealth();
    if (!mounted) {
      return;
    }
    setState(() => _backendOffline = !health.online);
    if (health.online) {
      return;
    }
    senToast(context, BackendService.offlineMessage);
  }

  // ---------------- 专注 ----------------

  void _startFocus() {
    if (_focusRunning) {
      return;
    }
    setState(() => _focusRunning = true);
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
        setState(() => _focusRemaining--);
      }
    });
  }

  void _pauseFocus() {
    _focusTimer?.cancel();
    setState(() => _focusRunning = false);
  }

  Future<void> _pickFocusMinutes() async {
    final controller = TextEditingController(text: '$_focusMinutes');
    final picked = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: ThemeController.instance.palette.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('设置专注时长'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final minutes in <int>[15, 25, 45, 60, 90])
                  ChoiceChip(
                    label: Text('$minutes 分钟'),
                    selected: _focusMinutes == minutes,
                    onSelected: (_) => Navigator.of(dialogContext).pop(minutes),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: '自定义分钟数（1~180）',
                prefixIcon: Icon(Icons.timer_outlined, size: 18),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final value = int.tryParse(controller.text.trim());
              if (value == null || value < 1 || value > 180) {
                Navigator.of(dialogContext).pop();
                return;
              }
              Navigator.of(dialogContext).pop(value);
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
    if (!mounted || picked == null || picked == _focusMinutes) {
      return;
    }
    _focusTimer?.cancel();
    setState(() {
      _focusMinutes = picked;
      _focusRunning = false;
      _focusRemaining = _focusTotalSeconds;
    });
    senToast(context, '专注时长已设为 $_focusMinutes 分钟');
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
      setState(() => _focusRemaining = _focusTotalSeconds);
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
          backgroundColor: ThemeController.instance.palette.card,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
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
                borderRadius: BorderRadius.circular(12),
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
                  style: TextStyle(fontSize: 12, color: Color(0xFFC97B7B)),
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
        backgroundColor: ThemeController.instance.palette.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('删除倒计时'),
        content: Text('确定删除“${countdown['title']}”吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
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
      await SampleDataService.load();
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

  Future<void> _deleteTask(Map<String, dynamic> task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: ThemeController.instance.palette.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('删除事务'),
        content: const Text('删除后步骤与材料也会一并删除，确定吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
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

  Future<void> _taskMenu(Map<String, dynamic> task) async {
    final palette = ThemeController.instance.palette;
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: palette.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: Icon(Icons.update, color: palette.primary),
              title: const Text('延期1天'),
              onTap: () => Navigator.of(sheetContext).pop('postpone'),
            ),
            ListTile(
              leading: Icon(Icons.visibility_outlined, color: palette.primary),
              title: const Text('查看详情'),
              onTap: () => Navigator.of(sheetContext).pop('detail'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Color(0xFFC97B7B)),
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

  Future<void> _openTask(Map<String, dynamic> task) {
    return _openPage(
      HomeworkDetailPage(taskId: (task['id'] as num).toInt()),
    );
  }

  // ---------------- 构建 ----------------

  @override
  Widget build(BuildContext context) {
    final palette = ThemeController.instance.palette;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('个人事务与作业管家'),
        actions: [
          IconButton(
            tooltip: '主题与外观',
            onPressed: () => _openPage(const AdminPage()),
            icon: const Icon(Icons.palette_outlined, size: 21),
          ),
          IconButton(
            tooltip: '后台管理',
            onPressed: () => _openPage(const AdminPage()),
            icon: const Icon(Icons.settings_outlined, size: 21),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: palette.primary,
        onRefresh: _load,
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: const <Widget>[
          SizedBox(height: 40),
          SenPulseLoading(text: '正在整理今天的事务…'),
        ],
      );
    }
    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          SenErrorCard(title: '首页加载失败', message: _error!, onRetry: _load),
        ],
      );
    }
    final data = _data!;
    if (data.tasks.isEmpty && data.countdowns.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          const SizedBox(height: 30),
          SenEmptyState(
            message: '还没有任何事务\n让小猫帮你把通知变成计划吧',
            actionLabel: _loadingSample ? null : '加载示例数据',
            onAction: _loadingSample ? null : _loadSampleData,
          ),
          const SizedBox(height: 16),
          _buildQuickEntries(),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        StaggeredEntry(index: 0, child: _buildHero(data)),
        const SizedBox(height: 12),
        StaggeredEntry(index: 1, child: _buildReminderBar(data)),
        const SizedBox(height: 12),
        StaggeredEntry(index: 2, child: _buildCountdowns(data)),
        const SizedBox(height: 12),
        StaggeredEntry(index: 3, child: _buildQuadrants(data)),
        const SizedBox(height: 12),
        StaggeredEntry(index: 4, child: _buildTimeline(data)),
        const SizedBox(height: 12),
        StaggeredEntry(index: 5, child: _buildMaterials(data)),
        const SizedBox(height: 12),
        StaggeredEntry(index: 6, child: _buildQuickEntries()),
      ],
    );
  }

  /// Hero：背景图 + 小猫 + 问候 + 专注环。
  Widget _buildHero(_HomeData data) {
    final palette = ThemeController.instance.palette;
    final controller = ThemeController.instance;
    final now = DateTime.now();
    const weekdays = <String>['一', '二', '三', '四', '五', '六', '日'];
    final dateText = '${now.month}月${now.day}日 周${weekdays[now.weekday - 1]}';
    final progress =
        data.focusGoal == 0 ? 0.0 : (data.focusMinutes / data.focusGoal).clamp(0.0, 1.0);
    final minutes = _focusRemaining ~/ 60;
    final seconds = _focusRemaining % 60;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[palette.gradientStart, palette.gradientEnd],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Container(color: palette.card.withValues(alpha: 0.72)),
          ),
          Positioned(
            right: -8,
            bottom: -6,
            child: DecorSticker(
              asset: elementStickerFor('四叶草'),
              size: 54,
              angle: -0.2,
              opacity: 0.5,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const SenLeafDecor(width: 34, height: 12),
                          const SizedBox(width: 6),
                          Text(
                            dateText,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: palette.textMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '你好，今天也要从容一点',
                        style: TextStyle(
                          fontSize: 16.5,
                          height: 1.35,
                          fontWeight: FontWeight.w700,
                          color: palette.textDark,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        data.focusMinutes == 0
                            ? '今天还没有专注记录，先来 $_focusMinutes 分钟吧'
                            : '今天已专注 ${data.focusMinutes} 分钟 / 目标 ${data.focusGoal} 分钟',
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.5,
                          color: palette.textBody,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Bouncy3DButton(
                            onTap: _focusRunning ? _pauseFocus : _startFocus,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            radius: 12,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _focusRunning ? Icons.pause : Icons.play_arrow,
                                  size: 16,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _focusRunning ? '暂停专注' : '开始专注',
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (_focusRemaining != _focusTotalSeconds)
                            TextButton(
                              onPressed: () {
                                _focusTimer?.cancel();
                                final used =
                                    ((_focusTotalSeconds - _focusRemaining) / 60)
                                        .ceil();
                                setState(() {
                                  _focusRunning = false;
                                  _focusRemaining = _focusTotalSeconds;
                                });
                                unawaited(_finishFocus(used));
                              },
                              child: const Text(
                                '提前完成',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Column(
                  children: [
                    if (controller.stickerEnabled)
                      const CatSticker(size: 46)
                    else
                      const SizedBox(height: 46),
                    const SizedBox(height: 4),
                    GestureDetector(
                      onTap: _pickFocusMinutes,
                      child: BreathingPulse(
                      active: _focusRunning,
                      minScale: 1,
                      maxScale: 1.06,
                      child: SenProgressRing(
                      value: progress,
                      size: 62,
                      stroke: 7,
                      color: palette.primary,
                      trackColor: palette.done,
                      center: Text(
                        _focusRunning || _focusRemaining != _focusTotalSeconds
                            ? '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}'
                            : '${(progress * 100).round()}%',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: palette.textDark,
                        ),
                      ),
                    ),
                    ),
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

  /// 温柔提醒条：最多两条，合并紧急/过载/材料缺失。
  Widget _buildReminderBar(_HomeData data) {
    final palette = ThemeController.instance.palette;
    final items = <_ReminderItem>[];
    if (data.urgent.isNotEmpty) {
      items.add(
        _ReminderItem(
          icon: Icons.notifications_active_outlined,
          color: palette.urgent,
          text:
              '近3天 ${data.urgent.length} 件事务到期：${_label(data.urgent.first)}',
          onTap: () => _openTask(data.urgent.first),
        ),
      );
    }
    if (data.todayTasks.length > data.maxTasksPerDay) {
      items.add(
        _ReminderItem(
          icon: Icons.event_busy_outlined,
          color: palette.warm,
          text: '今天 ${data.todayTasks.length} 件事务，超过每天 ${data.maxTasksPerDay} 件',
          onTap: () => _openPage(const AgentPage()),
        ),
      );
    }
    final unready = data.activeTasks.where((task) {
      final id = (task['id'] as num).toInt();
      final totalCount = data.materialsTotal[id] ?? 0;
      final doneCount = data.materialsDone[id] ?? 0;
      return totalCount > 0 && doneCount < totalCount;
    }).toList();
    if (unready.isNotEmpty) {
      items.add(
        _ReminderItem(
          icon: Icons.inventory_2_outlined,
          color: palette.sky,
          text: '${unready.length} 个事务材料未备齐：${_label(unready.first)}',
          onTap: () => _openTask(unready.first),
        ),
      );
    }
    if (_backendOffline) {
      items.insert(
        0,
        _ReminderItem(
          icon: Icons.cloud_off_outlined,
          color: palette.lilac,
          text: '后端未连接，已使用本地离线模式（点此查看）',
          onTap: () => _openPage(const AdminPage()),
        ),
      );
    }
    if (items.isEmpty) {
      return StickerCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        showSticker: false,
        child: Row(
          children: [
            Icon(Icons.eco_outlined, size: 17, color: palette.primaryDark),
            const SizedBox(width: 8),
            Text(
              '今天节奏很稳，没有需要提醒的事',
              style: TextStyle(fontSize: 12, color: palette.textBody),
            ),
          ],
        ),
      );
    }
    final visible = items.take(2).toList();
    return StickerCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      showSticker: false,
      child: Column(
        children: [
          for (var i = 0; i < visible.length; i++) ...[
            ParticleTap(
              onTap: visible[i].onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: visible[i].color.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(
                        visible[i].icon,
                        size: 15,
                        color: palette.textDark,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        visible[i].text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: palette.textBody,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      size: 16,
                      color: palette.textMuted,
                    ),
                  ],
                ),
              ),
            ),
            if (i < visible.length - 1)
              Divider(height: 1, color: palette.line),
          ],
        ],
      ),
    );
  }

  /// 倒计时：最多 3 个 + 添加。
  Widget _buildCountdowns(_HomeData data) {
    final palette = ThemeController.instance.palette;
    final visible = data.countdowns.take(3).toList();
    return SectionBox(
      title: '倒计时',
      icon: Icons.hourglass_bottom,
      trailing: TextButton.icon(
        onPressed: _addCountdown,
        icon: const Icon(Icons.add, size: 15),
        label: const Text('添加', style: TextStyle(fontSize: 11.5)),
      ),
      child: SizedBox(
        height: 78,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: visible.length + 1,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            if (index == visible.length) {
              return GestureDetector(
                onTap: _addCountdown,
                child: Container(
                  width: 74,
                  decoration: BoxDecoration(
                    color: palette.done.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: palette.line),
                  ),
                  child: Icon(Icons.add, size: 20, color: palette.primaryDark),
                ),
              );
            }
            final item = visible[index];
            final target = DatabaseHelper.parseDateTime(item['target_date']);
            final days = target == null ? null : DatabaseHelper.daysUntil(target);
            final near = days != null && days <= 3;
            return ParticleTap(
              onTap: () => _deleteCountdown(item),
              onLongPress: () => _deleteCountdown(item),
              child: Container(
                width: 116,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: near ? palette.warm : palette.sky,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: palette.shadow,
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${item['icon'] ?? '🌱'} ${item['title'] ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: palette.textDark,
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        PopSwitcher(
                          value: days ?? '—',
                          child: Text(
                            days == null ? '—' : '${days.abs()}',
                            style: TextStyle(
                              fontSize: 19,
                              height: 1,
                              fontWeight: FontWeight.w800,
                              color: palette.textDark,
                            ),
                          ),
                        ),
                        const SizedBox(width: 3),
                        Text(
                          days == null ? '' : (days >= 0 ? '天后' : '天前'),
                          style: TextStyle(
                            fontSize: 10,
                            color: palette.textBody,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// 四象限：每个象限默认 2 条，可展开。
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
    return SectionBox(
      title: '四象限待办',
      icon: Icons.grid_view_rounded,
      trailing: TextButton.icon(
        onPressed: () => _openPage(const ImportPdfPage()),
        icon: const Icon(Icons.add, size: 15),
        label: const Text('新增', style: TextStyle(fontSize: 11.5)),
      ),
      child: Column(
        children: [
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
              const SizedBox(width: 8),
              Expanded(
                child: _buildQuadrantCard(
                  data,
                  SenQuadrant.important,
                  buckets[SenQuadrant.important]!,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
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
              const SizedBox(width: 8),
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
      ),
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
    final palette = ThemeController.instance.palette;
    final expanded = _quadrantExpanded[quadrant.title] ?? false;
    final visible = expanded ? tasks : tasks.take(2).toList();
    return AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      decoration: BoxDecoration(
        color: quadrant.color.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: quadrant.color),
      ),
      padding: const EdgeInsets.all(9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: tasks.length > 2
                ? () => setState(
                      () => _quadrantExpanded[quadrant.title] = !expanded,
                    )
                : null,
            behavior: HitTestBehavior.opaque,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    quadrant.title,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: palette.textDark,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${tasks.length}',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: palette.textDark,
                    ),
                  ),
                ),
                if (tasks.length > 2)
                  Icon(
                    expanded ? Icons.expand_less : Icons.expand_more,
                    size: 14,
                    color: palette.textDark,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          if (tasks.isEmpty)
            Text(
              quadrant.tip,
              style: TextStyle(
                fontSize: 9.5,
                height: 1.5,
                color: palette.textMuted,
              ),
            )
          else
            for (final task in visible) _buildQuadrantTask(data, task),
        ],
      ),
    );
  }

  Widget _buildQuadrantTask(_HomeData data, Map<String, dynamic> task) {
    final palette = ThemeController.instance.palette;
    final done = task['status'] == DatabaseHelper.statusDone;
    final days = DatabaseHelper.daysLeft(task['deadline']);
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 240),
      opacity: done ? 0.62 : 1,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: ParticleTap(
          onTap: () => _openTask(task),
          onLongPress: () => _taskMenu(task),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.86),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FxTapBurst(
                  onTap: () => _toggleTask(task),
                  color: palette.primary,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutBack,
                    width: 15,
                    height: 15,
                    margin: const EdgeInsets.only(top: 1),
                    decoration: BoxDecoration(
                      color: done ? palette.primary : Colors.transparent,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: done ? palette.primary : palette.textMuted,
                        width: 1.4,
                      ),
                    ),
                    child: AnimatedScale(
                      scale: done ? 1 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: const Icon(
                        Icons.check,
                        size: 10,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (done && data.doneStyle == 'checkmark') ...[
                            Icon(
                              Icons.verified_outlined,
                              size: 10,
                              color: palette.primaryDark,
                            ),
                            const SizedBox(width: 2),
                          ],
                          Expanded(
                            child: Text(
                              _label(task),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _doneTextStyle(
                                data.doneStyle,
                                done,
                                palette,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (days != null)
                        Text(
                          days < 0
                              ? '已逾期'
                              : days == 0
                                  ? '今天截止'
                                  : '还有 $days 天',
                          style: TextStyle(
                            fontSize: 9,
                            color: days <= 1
                                ? const Color(0xFFC97B7B)
                                : palette.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  TextStyle _doneTextStyle(
    String doneStyle,
    bool done,
    AppPalette palette,
  ) {
    if (!done) {
      return TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w600,
        color: palette.textDark,
        height: 1.35,
      );
    }
    switch (doneStyle) {
      case 'gray':
        return TextStyle(
          fontSize: 10.5,
          color: palette.textMuted,
          height: 1.35,
        );
      case 'checkmark':
        return TextStyle(
          fontSize: 10.5,
          color: palette.textBody,
          height: 1.35,
        );
      default:
        return TextStyle(
          fontSize: 10.5,
          color: palette.textMuted,
          height: 1.35,
          decoration: TextDecoration.lineThrough,
          decorationColor: palette.textMuted,
        );
    }
  }

  /// 今天/明天时间轴：最多 3 条。
  Widget _buildTimeline(_HomeData data) {
    final palette = ThemeController.instance.palette;
    final all = <_TimeGroup>[
      _TimeGroup('今天', data.todayTasks),
      _TimeGroup('明天', data.tomorrowTasks),
    ];
    final flat = <Map<String, dynamic>>[
      ...data.todayTasks,
      ...data.tomorrowTasks,
    ];
    return SectionBox(
      title: '事务时间轴',
      icon: Icons.timeline,
      trailing: TextButton(
        onPressed: () => _openPage(const AgentPage()),
        child: const Text('查看全部', style: TextStyle(fontSize: 11.5)),
      ),
      child: flat.isEmpty
          ? Row(
              children: [
                Icon(
                  Icons.wb_sunny_outlined,
                  size: 17,
                  color: palette.primaryDark,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '今天和明天暂时没有安排，去添加一件吧',
                    style: TextStyle(fontSize: 11.5, color: palette.textBody),
                  ),
                ),
                TextButton(
                  onPressed: () => _openPage(const ImportPdfPage()),
                  child: const Text('添加'),
                ),
              ],
            )
          : Column(
              children: [
                for (final group in all)
                  if (group.tasks.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5, left: 2),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${group.label} · ${group.tasks.length} 件',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                    ),
                    for (final task in group.tasks.take(2))
                      _buildTimelineRow(data, task),
                  ],
              ],
            ),
    );
  }

  Widget _buildTimelineRow(_HomeData data, Map<String, dynamic> task) {
    final palette = ThemeController.instance.palette;
    final id = (task['id'] as num).toInt();
    final type = '${task['type'] ?? '作业'}';
    final priority = '${task['priority'] ?? '中'}';
    final deadline = DatabaseHelper.parseDateTime(task['deadline']);
    final timeText = deadline == null
        ? '--:--'
        : '${deadline.hour.toString().padLeft(2, '0')}:'
            '${deadline.minute.toString().padLeft(2, '0')}';
    final totalCount = data.materialsTotal[id] ?? 0;
    final doneCount = data.materialsDone[id] ?? 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: ParticleTap(
        onTap: () => _openTask(task),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: palette.line),
          ),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 30,
                decoration: BoxDecoration(
                  color: palette.taskColor(
                    mode: data.colorMode,
                    type: type,
                    priority: priority,
                  ),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                timeText,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: palette.textDark,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _label(task),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: palette.textDark),
                ),
              ),
              if (totalCount > 0)
                Text(
                  '材料 $doneCount/$totalCount',
                  style: TextStyle(
                    fontSize: 9.5,
                    color: doneCount < totalCount
                        ? const Color(0xFFC99A4B)
                        : palette.textMuted,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 材料打卡：最多 3 条。
  Widget _buildMaterials(_HomeData data) {
    final palette = ThemeController.instance.palette;
    final tasks = data.activeTasks
        .where(
          (task) =>
              (data.materialsTotal[(task['id'] as num).toInt()] ?? 0) > 0,
        )
        .take(3)
        .toList();
    return SectionBox(
      title: '材料打卡',
      icon: Icons.inventory_2_outlined,
      child: tasks.isEmpty
          ? Text(
              '还没有需要准备材料的事务\n导入文档时会自动生成材料清单',
              style: TextStyle(fontSize: 11.5, height: 1.6, color: palette.textBody),
            )
          : Column(
              children: [
                for (var i = 0; i < tasks.length; i++) ...[
                  _buildMaterialRow(data, tasks[i]),
                  if (i < tasks.length - 1)
                    Divider(height: 14, color: palette.line),
                ],
              ],
            ),
    );
  }

  Widget _buildMaterialRow(_HomeData data, Map<String, dynamic> task) {
    final palette = ThemeController.instance.palette;
    final id = (task['id'] as num).toInt();
    final totalCount = data.materialsTotal[id] ?? 0;
    final doneCount = data.materialsDone[id] ?? 0;
    final ratio = totalCount == 0 ? 0.0 : doneCount / totalCount;
    return ParticleTap(
      onTap: () => _openTask(task),
      child: Row(
        children: [
          SenProgressRing(
            value: ratio,
            size: 38,
            stroke: 4.5,
            color: palette.primary,
            trackColor: palette.done,
            center: Text(
              '$doneCount/$totalCount',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                color: palette.textDark,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _label(task),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: palette.textDark,
              ),
            ),
          ),
          Wrap(
            spacing: 4,
            children: [
              for (var i = 0; i < totalCount && i < 6; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: 13,
                  height: 13,
                  decoration: BoxDecoration(
                    color: i < doneCount ? palette.primary : palette.line,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// 快捷入口：2x3 立体网格。
  Widget _buildQuickEntries() {
    final palette = ThemeController.instance.palette;
    final entries = <_QuickEntry>[
      _QuickEntry('智能体·文件', Icons.auto_awesome, palette.primary,
          () => _openPage(const AgentHubEntry())),
      _QuickEntry('日程·周历', Icons.calendar_month, palette.sky,
          () => _openPage(const WeekCalendarPage())),
      _QuickEntry('记账', Icons.account_balance_wallet_outlined, palette.warm,
          () => _openPage(const LedgerPage())),
      _QuickEntry('打卡与样式', Icons.verified_outlined, palette.done,
          () => _openPage(const SettingsPage())),
      _QuickEntry('后台管理', Icons.settings_outlined, palette.lilac,
          () => _openPage(const AdminPage())),
      _QuickEntry('粘贴通知', Icons.note_add_outlined, palette.urgent,
          () => _openPage(const ImportPdfPage())),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            '快捷入口',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: palette.textDark,
            ),
          ),
        ),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 1.18,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          children: [
            for (var i = 0; i < entries.length; i++)
              StaggeredEntry(
                index: i,
                child: Tactile3DStickerButton(
                  onTap: entries[i].onTap,
                  color: palette.card.withValues(alpha: 0.84),
                  foregroundColor: palette.textDark,
                  radius: 16,
                  depth: 4,
                  padding: const EdgeInsets.all(10),
                  child: SizedBox(
                    width: double.infinity,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: entries[i].color.withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Icon(
                                entries[i].icon,
                                size: 16,
                                color: palette.textDark,
                              ),
                            ),
                            Positioned(
                              right: -9,
                              top: -9,
                              child: DecorSticker(
                                asset: elementStickerFor(entries[i].label),
                                size: 18,
                                angle: 0.22,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          entries[i].label,
                          maxLines: 2,
                          style: TextStyle(
                            fontSize: 11,
                            height: 1.3,
                            fontWeight: FontWeight.w700,
                            color: palette.textDark,
                          ),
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

  String _label(Map<String, dynamic> task) {
    final course = '${task['course'] ?? ''}'.trim();
    final title = '${task['title'] ?? ''}'.trim();
    return course.isEmpty ? title : '$course · $title';
  }
}

/// 快捷入口跳转的「智能体·文件」页（带返回栈，独立于底部 Tab）。
class AgentHubEntry extends StatelessWidget {
  const AgentHubEntry({super.key});

  @override
  Widget build(BuildContext context) {
    return const AgentHubPage();
  }
}

class _TimeGroup {
  _TimeGroup(this.label, this.tasks);

  final String label;
  final List<Map<String, dynamic>> tasks;
}

class _ReminderItem {
  _ReminderItem({
    required this.icon,
    required this.color,
    required this.text,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String text;
  final VoidCallback onTap;
}

class _QuickEntry {
  _QuickEntry(this.label, this.icon, this.color, this.onTap);

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
}
