import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../database_helper.dart';
import '../theme/sen_theme.dart';
import '../widgets/fx_effects.dart';
import '../widgets/screen_background.dart';
import '../widgets/sen_widgets.dart';
import 'homework_detail_page.dart';
import 'settings_page.dart';
import 'week_calendar_page.dart';

/// 日程 / 进度提醒：列表与周历切换、冲突检测、可撤销顺延、延期1天。
class AgentPage extends StatefulWidget {
  const AgentPage({super.key});

  @override
  State<AgentPage> createState() => _AgentPageState();
}

class _Clock {
  const _Clock(this.hour, this.minute);

  final int hour;
  final int minute;
}

class _Conflict {
  _Conflict({
    required this.title,
    required this.reason,
    required this.suggestion,
    required this.taskIds,
  });

  final String title;
  final String reason;
  final String suggestion;
  final List<int> taskIds;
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
  _DayGroup({required this.label, required this.tasks});

  final String label;
  final List<_ScheduleTask> tasks;
}

class _ScheduleData {
  _ScheduleData({
    required this.tasks,
    required this.prefs,
    required this.groups,
    required this.urgent,
    required this.conflicts,
    required this.undoAvailable,
  });

  final List<Map<String, dynamic>> tasks;
  final Map<String, dynamic> prefs;
  final List<_DayGroup> groups;
  final List<Map<String, dynamic>> urgent;
  final List<_Conflict> conflicts;
  final bool undoAvailable;
}

class _AgentPageState extends State<AgentPage> {
  late Future<_ScheduleData> _future;
  int _reloadKey = 0;
  int _viewIndex = 0;
  bool _busy = false;
  _ScheduleData? _data;

  @override
  void initState() {
    super.initState();
    _future = _load();
    appDataVersion.addListener(_onDataChanged);
  }

  @override
  void dispose() {
    appDataVersion.removeListener(_onDataChanged);
    super.dispose();
  }

  void _onDataChanged() {
    if (mounted) {
      _reload();
    }
  }

  void _reload() {
    setState(() {
      _reloadKey++;
      _future = _load();
    });
  }

  Future<_ScheduleData> _load() async {
    final tasks = await DatabaseHelper.instance.queryAllTasks();
    final urgent = await DatabaseHelper.instance.getUrgentTasks();
    final prefs = await DatabaseHelper.instance.getUserPreferences();
    final latestUndo = await DatabaseHelper.instance.getLatestUndoRecord();

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final end = today.add(const Duration(days: 7));
    final stepTotal = <int, int>{};
    final stepDone = <int, int>{};
    final byDay = <DateTime, List<Map<String, dynamic>>>{};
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
      final day = DateTime(deadline.year, deadline.month, deadline.day);
      if (day.isBefore(today) || !day.isBefore(end)) {
        continue;
      }
      byDay.putIfAbsent(day, () => <Map<String, dynamic>>[]).add(task);
    }
    final days = byDay.keys.toList()..sort();
    final groups = <_DayGroup>[];
    for (final day in days) {
      final dayTasks = byDay[day]!
        ..sort((a, b) => '${a['deadline']}'.compareTo('${b['deadline']}'));
      groups.add(
        _DayGroup(
          label: _dayLabel(day, now),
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
    return _ScheduleData(
      tasks: tasks,
      prefs: prefs,
      groups: groups,
      urgent: urgent,
      conflicts: _detectConflicts(tasks, prefs),
      undoAvailable: latestUndo != null,
    );
  }

  static const List<String> _weekNames = <String>['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

  String _dayLabel(DateTime day, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final diff = day.difference(today).inDays;
    final text = '${day.month}月${day.day}日 ${_weekNames[day.weekday - 1]}';
    if (diff == 0) {
      return '今天 · $text';
    }
    if (diff == 1) {
      return '明天 · $text';
    }
    return text;
  }

  // ---------------- 冲突检测 ----------------

  int _movableRank(Map<String, dynamic> task) {
    final type = '${task['type'] ?? ''}';
    final priority = '${task['priority'] ?? ''}';
    if (type == '生活') {
      return 0;
    }
    if (priority == '低') {
      return 1;
    }
    if (priority == '中') {
      return 2;
    }
    if (type == '会议') {
      return 3;
    }
    return 4;
  }

  int _movableFirst(Map<String, dynamic> a, Map<String, dynamic> b) {
    final rank = _movableRank(a).compareTo(_movableRank(b));
    if (rank != 0) {
      return rank;
    }
    return '${b['deadline']}'.compareTo('${a['deadline']}');
  }

  bool _isMediumHigh(Map<String, dynamic> task) {
    final priority = '${task['priority'] ?? ''}';
    return priority == '高' || priority == '中';
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _label(Map<String, dynamic> task) {
    final course = '${task['course'] ?? ''}'.trim();
    final title = '${task['title'] ?? ''}'.trim();
    return course.isEmpty ? title : '$course-$title';
  }

  List<_Conflict> _detectConflicts(
    List<Map<String, dynamic>> tasks,
    Map<String, dynamic> prefs,
  ) {
    final buffer = (prefs['buffer_minutes'] as num?)?.toInt() ??
        DatabaseHelper.defaultBufferMinutes;
    final maxPerDay = (prefs['max_tasks_per_day'] as num?)?.toInt() ??
        DatabaseHelper.defaultMaxTasksPerDay;
    final active = tasks.where((task) {
      return task['status'] != DatabaseHelper.statusDone &&
          DatabaseHelper.parseDateTime(task['deadline']) != null;
    }).toList();

    final conflicts = <_Conflict>[];

    final byDay = <DateTime, List<Map<String, dynamic>>>{};
    for (final task in active) {
      final deadline = DatabaseHelper.parseDateTime(task['deadline'])!;
      final day = DateTime(deadline.year, deadline.month, deadline.day);
      byDay.putIfAbsent(day, () => <Map<String, dynamic>>[]).add(task);
    }
    final dayKeys = byDay.keys.toList()..sort();
    for (final day in dayKeys) {
      final dayTasks = byDay[day]!;
      if (dayTasks.length <= maxPerDay) {
        continue;
      }
      final sorted = <Map<String, dynamic>>[...dayTasks]..sort(_movableFirst);
      final toMove = sorted.take(dayTasks.length - maxPerDay).toList();
      conflicts.add(
        _Conflict(
          title: '${day.month}月${day.day}日有 ${dayTasks.length} 件事务',
          reason: '超过偏好设置中每天最多 $maxPerDay 件',
          suggestion: '建议把 ${toMove.map(_label).join('、')} 顺延到之后的空闲时段',
          taskIds: toMove.map((task) => (task['id'] as num).toInt()).toList(),
        ),
      );
    }

    final mediumHigh = active.where(_isMediumHigh).toList()
      ..sort((a, b) => '${a['deadline']}'.compareTo('${b['deadline']}'));
    for (var i = 0; i + 1 < mediumHigh.length; i++) {
      final a = mediumHigh[i];
      final b = mediumHigh[i + 1];
      final gap = DatabaseHelper.parseDateTime(b['deadline'])!
          .difference(DatabaseHelper.parseDateTime(a['deadline'])!);
      if (gap >= Duration(minutes: buffer)) {
        continue;
      }
      final mover = <Map<String, dynamic>>[a, b]..sort(_movableFirst);
      conflicts.add(
        _Conflict(
          title: '${_label(a)} 与 ${_label(b)} 间隔仅 ${gap.inMinutes} 分钟',
          reason: '小于偏好缓冲时间 $buffer 分钟',
          suggestion: '建议将 ${_label(mover.first)} 顺延到下一个空闲时段',
          taskIds: <int>[(mover.first['id'] as num).toInt()],
        ),
      );
    }

    final meetings =
        active.where((task) => '${task['type'] ?? ''}' == '会议').toList();
    final highHomework = active
        .where(
          (task) =>
              '${task['type'] ?? ''}' == '作业' &&
              '${task['priority'] ?? ''}' == '高',
        )
        .toList();
    for (final meeting in meetings) {
      final meetingDeadline = DatabaseHelper.parseDateTime(meeting['deadline'])!;
      for (final homework in highHomework) {
        final homeworkDeadline =
            DatabaseHelper.parseDateTime(homework['deadline'])!;
        if (!_sameDay(meetingDeadline, homeworkDeadline)) {
          continue;
        }
        final gap = homeworkDeadline.difference(meetingDeadline).abs();
        if (gap > const Duration(minutes: 120)) {
          continue;
        }
        conflicts.add(
          _Conflict(
            title: '${_label(meeting)} 与 ${_label(homework)} 时间冲突',
            reason: '会议与高优先级作业同一天且间隔不超过2小时',
            suggestion: '建议将会议 ${_label(meeting)} 顺延到其他空闲时段',
            taskIds: <int>[(meeting['id'] as num).toInt()],
          ),
        );
      }
    }
    return conflicts;
  }

  // ---------------- 顺延与撤销 ----------------

  _Clock _parseClock(String? value) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value?.trim() ?? '');
    if (match == null) {
      return const _Clock(7, 30);
    }
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      return const _Clock(7, 30);
    }
    return _Clock(hour, minute);
  }

  DateTime? _effectiveDeadline(
    Map<String, dynamic> task,
    Map<int, DateTime> overlay,
  ) {
    final id = (task['id'] as num).toInt();
    return overlay[id] ?? DatabaseHelper.parseDateTime(task['deadline']);
  }

  DateTime _findNextSlot(
    Map<String, dynamic> task,
    List<Map<String, dynamic>> activeTasks,
    Map<String, dynamic> prefs,
    Map<int, DateTime> overlay,
  ) {
    final buffer = (prefs['buffer_minutes'] as num?)?.toInt() ??
        DatabaseHelper.defaultBufferMinutes;
    final maxPerDay = (prefs['max_tasks_per_day'] as num?)?.toInt() ??
        DatabaseHelper.defaultMaxTasksPerDay;
    final wake = _parseClock('${prefs['wake_time']}');
    final sleep = _parseClock('${prefs['sleep_time']}');
    final taskId = (task['id'] as num).toInt();
    final current = _effectiveDeadline(task, overlay) ?? DateTime.now();

    var candidate = DateTime(
      current.year,
      current.month,
      current.day,
      current.hour,
      current.minute,
    ).add(const Duration(days: 1));

    for (var attempt = 0; attempt < 30; attempt++) {
      if (candidate.hour < wake.hour ||
          (candidate.hour == wake.hour && candidate.minute < wake.minute)) {
        candidate = DateTime(
          candidate.year,
          candidate.month,
          candidate.day,
          wake.hour,
          wake.minute,
        );
      } else if (candidate.hour > sleep.hour ||
          (candidate.hour == sleep.hour && candidate.minute >= sleep.minute)) {
        candidate = DateTime(
          candidate.year,
          candidate.month,
          candidate.day + 1,
          wake.hour,
          wake.minute,
        );
      }

      var ok = true;
      var dayCount = 0;
      for (final other in activeTasks) {
        final otherId = (other['id'] as num).toInt();
        if (otherId == taskId) {
          continue;
        }
        final otherDeadline = _effectiveDeadline(other, overlay);
        if (otherDeadline == null) {
          continue;
        }
        if (_sameDay(otherDeadline, candidate)) {
          dayCount++;
        }
        if (_isMediumHigh(other) &&
            candidate.difference(otherDeadline).abs() <
                Duration(minutes: buffer)) {
          ok = false;
        }
      }
      if (ok && dayCount < maxPerDay) {
        return candidate;
      }
      candidate = DateTime(
        candidate.year,
        candidate.month,
        candidate.day + 1,
        candidate.hour,
        candidate.minute,
      );
    }
    return candidate;
  }

  Future<void> _writeSnapshot(List<Map<String, dynamic>> tasks) async {
    final snapshot = <Map<String, dynamic>>[
      for (final task in tasks)
        <String, dynamic>{
          'id': (task['id'] as num).toInt(),
          'deadline': '${task['deadline'] ?? ''}',
        },
    ];
    await DatabaseHelper.instance.insertUndoRecord(<String, dynamic>{
      'action_type': 'reschedule',
      'snapshot_json': jsonEncode(snapshot),
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<void> _applyAdjustment(_Conflict conflict) async {
    final data = _data;
    if (_busy || data == null) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: SenColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SenMetrics.radius),
        ),
        title: const Text('应用调整'),
        content: Text(
          '${conflict.suggestion}。\n\n顺延会避开睡觉时间、不早于起床时间，'
          '并遵守每天最多件数与缓冲间隔。执行前会保存快照，可撤销。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('应用调整'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() => _busy = true);
    try {
      await _writeSnapshot(data.tasks);
      final overlay = <int, DateTime>{};
      for (final id in conflict.taskIds) {
        Map<String, dynamic>? task;
        for (final candidate in data.tasks) {
          if ((candidate['id'] as num).toInt() == id) {
            task = candidate;
            break;
          }
        }
        if (task == null) {
          continue;
        }
        final slot = _findNextSlot(task, data.tasks, data.prefs, overlay);
        overlay[id] = slot;
        await DatabaseHelper.instance.updateTask(id, <String, dynamic>{
          'deadline': DatabaseHelper.formatDateTime(slot),
        });
      }
      bumpDataVersion();
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      _reload();
      senToast(context, '已顺延 ${overlay.length} 个事务，可撤销');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      senToast(context, '调整失败：${senErrorText(e)}');
    }
  }

  Future<void> _undoLast() async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      final record = await DatabaseHelper.instance.getLatestUndoRecord();
      if (record == null) {
        if (!mounted) {
          return;
        }
        setState(() => _busy = false);
        senToast(context, '没有可撤销的调整');
        return;
      }
      if ('${record['action_type']}' == 'agent') {
        if (!mounted) {
          return;
        }
        setState(() => _busy = false);
        senToast(context, '最近一条是智能体操作，请到智能体页撤销');
        return;
      }
      final snapshot = jsonDecode('${record['snapshot_json']}') as List;
      for (final item in snapshot) {
        if (item is! Map) {
          continue;
        }
        final id = (item['id'] as num?)?.toInt();
        final deadline = '${item['deadline'] ?? ''}';
        if (id == null || deadline.isEmpty) {
          continue;
        }
        await DatabaseHelper.instance
            .updateTask(id, <String, dynamic>{'deadline': deadline});
      }
      await DatabaseHelper.instance
          .deleteUndoRecord((record['id'] as num).toInt());
      bumpDataVersion();
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      _reload();
      senToast(context, '已撤销上次调整');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      senToast(context, '撤销失败：${senErrorText(e)}');
    }
  }

  Future<void> _postponeOneDay(_ScheduleTask scheduleTask) async {
    if (_busy) {
      return;
    }
    final task = scheduleTask.task;
    final deadline = DatabaseHelper.parseDateTime(task['deadline']);
    if (deadline == null) {
      senToast(context, '该事务未设置截止时间');
      return;
    }
    final newDeadline = deadline.add(const Duration(days: 1));
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: SenColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SenMetrics.radius),
        ),
        title: const Text('延期1天'),
        content: Text(
          '“${_label(task)}”将从\n${DatabaseHelper.formatDateTime(deadline)}\n'
          '延期到\n${DatabaseHelper.formatDateTime(newDeadline)}。\n'
          '未完成步骤保持不变，可撤销。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('延期1天'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() => _busy = true);
    try {
      await _writeSnapshot(_data?.tasks ?? <Map<String, dynamic>>[task]);
      await DatabaseHelper.instance.updateTask(
        (task['id'] as num).toInt(),
        <String, dynamic>{'deadline': DatabaseHelper.formatDateTime(newDeadline)},
      );
      bumpDataVersion();
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      _reload();
      senToast(context, '已延期1天');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      senToast(context, '延期失败：${senErrorText(e)}');
    }
  }

  Future<void> _openTask(int taskId) async {
    await Navigator.of(context).push(
      senRoute<void>(HomeworkDetailPage(taskId: taskId)),
    );
    if (mounted) {
      _reload();
    }
  }

  // ---------------- 界面 ----------------

  @override
  Widget build(BuildContext context) {
    return NatureScaffold(
      asset: AppImages.schedule,
      appBar: AppBar(
        title: const Text('日程'),
        actions: [
          IconButton(
            tooltip: '设置',
            onPressed: () async {
              await Navigator.of(context).push(senRoute<void>(const SettingsPage()));
              if (mounted) {
                _reload();
              }
            },
            icon: const Icon(Icons.settings_outlined, size: 21),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: SenSegmented(
              labels: const <String>['列表', '周历'],
              icons: const <IconData>[Icons.view_list_outlined, Icons.calendar_view_week],
              index: _viewIndex,
              onChanged: (index) => setState(() => _viewIndex = index),
            ),
          ),
          Expanded(
            child: _viewIndex == 1
                ? const WeekCalendarView()
                : FutureBuilder<_ScheduleData>(
                    key: ValueKey<int>(_reloadKey),
                    future: _future,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Padding(
                          padding: EdgeInsets.all(SenMetrics.page),
                          child: SenPulseLoading(text: '正在梳理你的日程…'),
                        );
                      }
                      if (snapshot.hasError) {
                        return Padding(
                          padding: const EdgeInsets.all(SenMetrics.page),
                          child: SenErrorCard(
                            title: '日程加载失败',
                            message: senErrorText('${snapshot.error}'),
                            onRetry: _reload,
                          ),
                        );
                      }
                      _data = snapshot.data;
                      return _buildList(snapshot.data!);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(_ScheduleData data) {
    return RefreshIndicator(
      color: SenColors.green,
      onRefresh: () async => _reload(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          _buildPrefsCard(data),
          if (data.conflicts.isNotEmpty) ...[
            const SizedBox(height: SenMetrics.gap),
            SenSectionTitle(
              title: '冲突检测（${data.conflicts.length}）',
              icon: Icons.warning_amber_rounded,
            ),
            for (var i = 0; i < data.conflicts.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: StaggeredEntry(index: i, child: _buildConflictCard(data.conflicts[i])),
              ),
          ],
          if (data.urgent.isNotEmpty) ...[
            const SizedBox(height: SenMetrics.gap),
            const SenSectionTitle(title: '紧急提醒（3天内）', icon: Icons.notifications_active_outlined),
            for (var i = 0; i < data.urgent.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: StaggeredEntry(
                  index: i,
                  child: SenCard(
                    color: SenColors.urgent.withValues(alpha: 0.3),
                    onTap: () => _openTask((data.urgent[i]['id'] as num).toInt()),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.notifications_active,
                          size: 18,
                          color: SenColors.textDark,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${_label(data.urgent[i])} · '
                            '${DatabaseHelper.countdownLabel(data.urgent[i]['deadline'])}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: SenColors.textDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
          const SizedBox(height: SenMetrics.gap),
          if (data.groups.isEmpty)
            SenEmptyState(
              message: '未来7天没有安排事务\n去首页粘贴通知或手动添加吧',
              actionLabel: '刷新',
              onAction: _reload,
            )
          else ...[
            const SenSectionTitle(title: '未来7天日程', icon: Icons.event_note_outlined),
            for (var i = 0; i < data.groups.length; i++) ...[
              StaggeredEntry(index: i, child: _buildGroup(data.groups[i])),
              if (i < data.groups.length - 1) const SizedBox(height: 12),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildPrefsCard(_ScheduleData data) {
    final wake = _parseClock('${data.prefs['wake_time']}');
    final sleep = _parseClock('${data.prefs['sleep_time']}');
    final maxPerDay = (data.prefs['max_tasks_per_day'] as num?)?.toInt() ??
        DatabaseHelper.defaultMaxTasksPerDay;
    final buffer = (data.prefs['buffer_minutes'] as num?)?.toInt() ??
        DatabaseHelper.defaultBufferMinutes;
    String two(int value) => value.toString().padLeft(2, '0');
    return SenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.tune, size: 17, color: SenColors.green),
              const SizedBox(width: 6),
              const Text(
                '个人偏好',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: SenColors.textDark,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () async {
                  await Navigator.of(context).push(senRoute<void>(const SettingsPage()));
                  if (mounted) {
                    _reload();
                  }
                },
                child: const Text('编辑'),
              ),
            ],
          ),
          Text(
            '起床 ${two(wake.hour)}:${two(wake.minute)} · '
            '睡觉 ${two(sleep.hour)}:${two(sleep.minute)} · '
            '每天最多 $maxPerDay 件 · 间隔缓冲 $buffer 分钟',
            style: const TextStyle(
              fontSize: 11.5,
              height: 1.6,
              color: SenColors.textBody,
            ),
          ),
          const SizedBox(height: 6),
          Tactile3DStickerButton(
            onTap: data.undoAvailable && !_busy ? _undoLast : null,
            enabled: data.undoAvailable && !_busy,
            color: SenColors.warm,
            foregroundColor: SenColors.textDark,
            radius: 12,
            depth: 3,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.undo, size: 15),
                SizedBox(width: 5),
                Text('撤销上次调整', style: TextStyle(fontSize: 12.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConflictCard(_Conflict conflict) {
    return SenCard(
      color: SenColors.warm.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                size: 18,
                color: Color(0xFFC99A4B),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  conflict.title,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: SenColors.textDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '原因：${conflict.reason}',
            style: const TextStyle(fontSize: 11.5, height: 1.5, color: SenColors.textBody),
          ),
          const SizedBox(height: 3),
          Text(
            '建议：${conflict.suggestion}',
            style: const TextStyle(fontSize: 11.5, height: 1.5, color: SenColors.textBody),
          ),
          const SizedBox(height: 8),
          Tactile3DStickerButton(
            onTap: _busy ? null : () => _applyAdjustment(conflict),
            enabled: !_busy,
            radius: 12,
            depth: 4,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.schedule_send, size: 15),
                SizedBox(width: 6),
                Text('应用调整', style: TextStyle(fontSize: 12.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroup(_DayGroup group) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8, left: 2),
          child: Text(
            '${group.label}（${group.tasks.length}）',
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
            child: _buildTaskCard(group.tasks[i]),
          ),
      ],
    );
  }

  Widget _buildTaskCard(_ScheduleTask scheduleTask) {
    final task = scheduleTask.task;
    final type = '${task['type'] ?? '作业'}';
    final priority = '${task['priority'] ?? '中'}';
    final deadline = DatabaseHelper.parseDateTime(task['deadline']);
    final timeText = deadline == null
        ? '--:--'
        : '${deadline.hour.toString().padLeft(2, '0')}:'
            '${deadline.minute.toString().padLeft(2, '0')}';
    final done = task['status'] == DatabaseHelper.statusDone;
    return SenCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 5,
                height: 44,
                decoration: BoxDecoration(
                  color: senTaskColor(mode: 'category', type: type, priority: priority),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: () => _openTask((task['id'] as num).toInt()),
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
                          SenTag(text: type, color: senTypeColor(type)),
                          const SizedBox(width: 6),
                          SenTag(
                            text: '$priority优先',
                            color: senPriorityColor(priority),
                          ),
                          if (done) ...[
                            const SizedBox(width: 6),
                            const SenTag(text: '已完成', color: SenColors.done),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _label(task),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: done ? SenColors.textMuted : SenColors.textDark,
                          decoration: done ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      if (scheduleTask.stepTotal > 0) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: scheduleTask.progress,
                                  minHeight: 5,
                                  backgroundColor: SenColors.line,
                                  color: senTaskColor(
                                    mode: 'category',
                                    type: type,
                                    priority: priority,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${(scheduleTask.progress * 100).round()}%',
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: SenColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Tactile3DStickerButton(
              onTap: _busy ? null : () => _postponeOneDay(scheduleTask),
              enabled: !_busy,
              color: SenColors.sky,
              foregroundColor: SenColors.textDark,
              radius: 11,
              depth: 3,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.update, size: 14),
                  SizedBox(width: 4),
                  Text('延期1天', style: TextStyle(fontSize: 12)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
