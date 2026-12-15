import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../database_helper.dart';
import 'homework_detail_page.dart';

/// 进度提醒（个人事务协同智能体）：
/// 未来7天日程、紧急提醒、冲突检测、可撤销顺延、延期1天与偏好设置。
class AgentPage extends StatefulWidget {
  const AgentPage({super.key});

  @override
  State<AgentPage> createState() => _AgentPageState();
}

/// 时刻（时:分），用于起床/睡觉时间解析。
class _Clock {
  const _Clock(this.hour, this.minute);

  final int hour;
  final int minute;
}

/// 冲突检测结果：涉及事务、原因、建议与建议顺延的任务。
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
  _DayGroup({required this.date, required this.label, required this.tasks});

  final DateTime date;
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
  late Future<_ScheduleData> _scheduleFuture;
  int _reloadKey = 0;
  bool _isApplying = false;
  bool _isUndoing = false;
  bool _isPostponing = false;
  bool _isSavingPrefs = false;

  bool get _isBusy =>
      _isApplying || _isUndoing || _isPostponing || _isSavingPrefs;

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

  Future<_ScheduleData> _loadSchedule() async {
    final tasks = await DatabaseHelper.instance.queryAllTasks();
    final urgent = await DatabaseHelper.instance.getUrgentTasks();
    final prefs = await DatabaseHelper.instance.getUserPreferences();
    final latestUndo = await DatabaseHelper.instance.getLatestUndoRecord();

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
    return _ScheduleData(
      tasks: tasks,
      prefs: prefs,
      groups: groups,
      urgent: urgent,
      conflicts: _detectConflicts(tasks, prefs),
      undoAvailable: latestUndo != null,
    );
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

  /// 越靠前越可移动：生活/低优先级先动，高优先级作业最后动。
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

  bool _sameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  String _dayLabel(DateTime date) {
    return '${date.month}月${date.day}日';
  }

  String _taskLabel(Map<String, dynamic> task) {
    final course = ('${task['course'] ?? ''}').trim();
    final title = ('${task['title'] ?? ''}').trim();
    return course.isEmpty ? title : '$course-$title';
  }

  /// 用代码规则检测三类冲突：单日过载、缓冲间隔不足、会议撞高优先级作业。
  List<_Conflict> _detectConflicts(
    List<Map<String, dynamic>> tasks,
    Map<String, dynamic> prefs,
  ) {
    final bufferMinutes = (prefs['buffer_minutes'] as num?)?.toInt() ??
        DatabaseHelper.defaultBufferMinutes;
    final maxPerDay = (prefs['max_tasks_per_day'] as num?)?.toInt() ??
        DatabaseHelper.defaultMaxTasksPerDay;
    final active = <Map<String, dynamic>>[];
    for (final task in tasks) {
      if (task['status'] == DatabaseHelper.statusDone) {
        continue;
      }
      if (DatabaseHelper.parseDateTime(task['deadline']) == null) {
        continue;
      }
      active.add(task);
    }

    final conflicts = <_Conflict>[];

    // 规则1：同一天事务数超过每天最多件数。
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
          title: '${_dayLabel(day)}有 ${dayTasks.length} 件事务',
          reason: '超过偏好设置中每天最多 $maxPerDay 件',
          suggestion:
              '建议把 ${toMove.map(_taskLabel).join('、')} 顺延到之后的空闲时段',
          taskIds: toMove
              .map((task) => (task['id'] as num).toInt())
              .toList(),
        ),
      );
    }

    // 规则2：两个中/高优先级任务间隔小于缓冲分钟数。
    final mediumHigh = active.where(_isMediumHigh).toList()
      ..sort(
        (a, b) => '${a['deadline']}'.compareTo('${b['deadline']}'),
      );
    for (var i = 0; i + 1 < mediumHigh.length; i++) {
      final a = mediumHigh[i];
      final b = mediumHigh[i + 1];
      final gap = DatabaseHelper.parseDateTime(b['deadline'])!
          .difference(DatabaseHelper.parseDateTime(a['deadline'])!);
      if (gap >= Duration(minutes: bufferMinutes)) {
        continue;
      }
      final mover = <Map<String, dynamic>>[a, b]..sort(_movableFirst);
      conflicts.add(
        _Conflict(
          title:
              '${_taskLabel(a)} 与 ${_taskLabel(b)} 间隔仅 ${gap.inMinutes} 分钟',
          reason: '小于偏好缓冲时间 $bufferMinutes 分钟',
          suggestion: '建议将 ${_taskLabel(mover.first)} 顺延到下一个空闲时段',
          taskIds: [(mover.first['id'] as num).toInt()],
        ),
      );
    }

    // 规则3：会议与高优先级作业同一天且间隔不超过2小时。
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
      final meetingDeadline =
          DatabaseHelper.parseDateTime(meeting['deadline'])!;
      for (final high in highHomework) {
        final highDeadline = DatabaseHelper.parseDateTime(high['deadline'])!;
        if (!_sameDay(meetingDeadline, highDeadline)) {
          continue;
        }
        final gap = highDeadline.difference(meetingDeadline).abs();
        if (gap > const Duration(minutes: 120)) {
          continue;
        }
        conflicts.add(
          _Conflict(
            title: '${_taskLabel(meeting)} 与 ${_taskLabel(high)} 时间冲突',
            reason: '会议与高优先级作业在同一天且间隔不超过2小时',
            suggestion: '建议将会议 ${_taskLabel(meeting)} 顺延到其他空闲时段',
            taskIds: [(meeting['id'] as num).toInt()],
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

  /// 找下一个可用空闲时段：顺延一天起步，避开睡觉时间、不早于起床时间，
  /// 同时满足每天最多件数与中/高优先级任务的缓冲间隔。
  DateTime _findNextFreeSlot(
    Map<String, dynamic> task,
    List<Map<String, dynamic>> activeTasks,
    Map<String, dynamic> prefs,
    Map<int, DateTime> overlay,
  ) {
    final bufferMinutes = (prefs['buffer_minutes'] as num?)?.toInt() ??
        DatabaseHelper.defaultBufferMinutes;
    final maxPerDay = (prefs['max_tasks_per_day'] as num?)?.toInt() ??
        DatabaseHelper.defaultMaxTasksPerDay;
    final wake = _parseClock('${prefs['wake_time']}');
    final sleep = _parseClock('${prefs['sleep_time']}');
    final taskId = (task['id'] as num).toInt();
    final current =
        _effectiveDeadline(task, overlay) ?? DateTime.now();

    var candidate = DateTime(
      current.year,
      current.month,
      current.day,
      current.hour,
      current.minute,
    ).add(const Duration(days: 1));

    for (var attempt = 0; attempt < 30; attempt++) {
      if (candidate.hour < wake.hour ||
          (candidate.hour == wake.hour &&
              candidate.minute < wake.minute)) {
        candidate = DateTime(
          candidate.year,
          candidate.month,
          candidate.day,
          wake.hour,
          wake.minute,
        );
      } else if (candidate.hour > sleep.hour ||
          (candidate.hour == sleep.hour &&
              candidate.minute >= sleep.minute)) {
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
                Duration(minutes: bufferMinutes)) {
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

  Future<void> _writeUndoSnapshot(
    String actionType,
    List<Map<String, dynamic>> tasks,
  ) async {
    final snapshot = <Map<String, dynamic>>[
      for (final task in tasks)
        <String, dynamic>{
          'id': (task['id'] as num).toInt(),
          'deadline': '${task['deadline'] ?? ''}',
        },
    ];
    await DatabaseHelper.instance.insertUndoRecord(<String, dynamic>{
      'action_type': actionType,
      'snapshot_json': jsonEncode(snapshot),
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<void> _applyAdjustment(_Conflict conflict) async {
    if (_isBusy || _data == null) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('应用调整'),
        content: Text(
          '${conflict.suggestion}。\n\n顺延将避开睡觉时间、不早于起床时间，'
          '并遵守每天最多件数与缓冲间隔偏好。执行前会保存快照，可撤销。',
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
    setState(() {
      _isApplying = true;
    });
    try {
      await _writeUndoSnapshot('reschedule', _data!.tasks);
      final overlay = <int, DateTime>{};
      for (final id in conflict.taskIds) {
        Map<String, dynamic>? task;
        for (final candidate in _data!.tasks) {
          if ((candidate['id'] as num).toInt() == id) {
            task = candidate;
            break;
          }
        }
        if (task == null) {
          continue;
        }
        final slot = _findNextFreeSlot(task, _data!.tasks, _data!.prefs, overlay);
        overlay[id] = slot;
        await DatabaseHelper.instance
            .updateTask(id, <String, dynamic>{
          'deadline': DatabaseHelper.formatDateTime(slot),
        });
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _isApplying = false;
      });
      _reload();
      _showMessage('已顺延 ${overlay.length} 个事务，可点击“撤销上次调整”恢复');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isApplying = false;
      });
      _showMessage('调整失败：${_errorMessage(e)}');
    }
  }

  Future<void> _undoLast() async {
    if (_isBusy) {
      return;
    }
    setState(() {
      _isUndoing = true;
    });
    try {
      final record = await DatabaseHelper.instance.getLatestUndoRecord();
      if (record == null) {
        if (!mounted) {
          return;
        }
        setState(() {
          _isUndoing = false;
        });
        _showMessage('没有可撤销的调整');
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
      if (!mounted) {
        return;
      }
      setState(() {
        _isUndoing = false;
      });
      _reload();
      _showMessage('已撤销上次调整');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isUndoing = false;
      });
      _showMessage('撤销失败：${_errorMessage(e)}');
    }
  }

  Future<void> _postponeOneDay(_ScheduleTask scheduleTask) async {
    if (_isBusy) {
      return;
    }
    final task = scheduleTask.task;
    final deadline = DatabaseHelper.parseDateTime(task['deadline']);
    if (deadline == null) {
      _showMessage('该事务未设置截止时间，无法延期');
      return;
    }
    final newDeadline = deadline.add(const Duration(days: 1));
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('延期1天'),
        content: Text(
          '“${_taskLabel(task)}”的截止时间将从\n'
          '${DatabaseHelper.formatDateTime(deadline)}\n'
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
    setState(() {
      _isPostponing = true;
    });
    try {
      await _writeUndoSnapshot('postpone', _data?.tasks ?? <Map<String, dynamic>>[task]);
      await DatabaseHelper.instance.updateTask(
        (task['id'] as num).toInt(),
        <String, dynamic>{
          'deadline': DatabaseHelper.formatDateTime(newDeadline),
        },
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _isPostponing = false;
      });
      _reload();
      _showMessage('已延期1天，可在顶部撤销');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isPostponing = false;
      });
      _showMessage('延期失败：${_errorMessage(e)}');
    }
  }

  // ---------------- 偏好设置 ----------------

  bool _isValidClock(String value) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value.trim());
    if (match == null) {
      return false;
    }
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    return hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59;
  }

  bool _isValidPositiveInt(String value) {
    final parsed = int.tryParse(value.trim());
    return parsed != null && parsed > 0;
  }

  Future<void> _editPreferences() async {
    if (_data == null || _isBusy) {
      return;
    }
    final prefs = _data!.prefs;
    final wakeController = TextEditingController(text: '${prefs['wake_time']}');
    final sleepController =
        TextEditingController(text: '${prefs['sleep_time']}');
    final maxController =
        TextEditingController(text: '${prefs['max_tasks_per_day']}');
    final bufferController =
        TextEditingController(text: '${prefs['buffer_minutes']}');
    String? error;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('偏好设置'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: wakeController,
                  decoration: const InputDecoration(
                    labelText: '起床时间（HH:mm）',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: sleepController,
                  decoration: const InputDecoration(
                    labelText: '睡觉时间（HH:mm）',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: maxController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: '每天最多事务数',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: bufferController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: '事务间隔缓冲（分钟）',
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    error!,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.red[400],
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final wake = wakeController.text.trim();
                final sleep = sleepController.text.trim();
                final max = maxController.text.trim();
                final buffer = bufferController.text.trim();
                if (!_isValidClock(wake) || !_isValidClock(sleep)) {
                  setDialogState(() {
                    error = '起床/睡觉时间格式应为 HH:mm，例如 07:30';
                  });
                  return;
                }
                if (!_isValidPositiveInt(max) || !_isValidPositiveInt(buffer)) {
                  setDialogState(() {
                    error = '每天最多事务数与缓冲分钟应为大于0的整数';
                  });
                  return;
                }
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) {
      return;
    }
    setState(() {
      _isSavingPrefs = true;
    });
    try {
      await DatabaseHelper.instance.saveUserPreferences(<String, dynamic>{
        'wake_time': wakeController.text.trim(),
        'sleep_time': sleepController.text.trim(),
        'max_tasks_per_day': int.parse(maxController.text.trim()),
        'buffer_minutes': int.parse(bufferController.text.trim()),
      });
      if (!mounted) {
        return;
      }
      setState(() {
        _isSavingPrefs = false;
      });
      _reload();
      _showMessage('偏好已保存，冲突检测已按新规则刷新');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSavingPrefs = false;
      });
      _showMessage('保存偏好失败：${_errorMessage(e)}');
    }
  }

  // ---------------- 界面 ----------------

  _ScheduleData? get _data => _scheduleData;

  _ScheduleData? _scheduleData;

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
          _scheduleData = snapshot.data;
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
    final wake = _parseClock('${data.prefs['wake_time']}');
    final sleep = _parseClock('${data.prefs['sleep_time']}');
    final maxPerDay = (data.prefs['max_tasks_per_day'] as num?)?.toInt() ??
        DatabaseHelper.defaultMaxTasksPerDay;
    final bufferMinutes = (data.prefs['buffer_minutes'] as num?)?.toInt() ??
        DatabaseHelper.defaultBufferMinutes;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildPrefsCard(data, wake, sleep, maxPerDay, bufferMinutes),
        if (data.conflicts.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            '冲突检测（${data.conflicts.length}）',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < data.conflicts.length; i++) ...[
            _buildConflictCard(data.conflicts[i]),
            if (i < data.conflicts.length - 1) const SizedBox(height: 10),
          ],
        ],
        if (data.urgent.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            '紧急提醒（3天内截止）',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < data.urgent.length; i++) ...[
            _buildUrgentCard(data.urgent[i]),
            if (i < data.urgent.length - 1) const SizedBox(height: 10),
          ],
        ],
        const SizedBox(height: 16),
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
        const SizedBox(height: 24),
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

  Widget _buildPrefsCard(
    _ScheduleData data,
    _Clock wake,
    _Clock sleep,
    int maxPerDay,
    int bufferMinutes,
  ) {
    String two(int value) => value.toString().padLeft(2, '0');
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.tune, size: 18, color: Colors.teal),
              const SizedBox(width: 8),
              const Text(
                '个人偏好',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              TextButton(
                onPressed: _isBusy ? null : _editPreferences,
                child: const Text('编辑偏好'),
              ),
            ],
          ),
          Text(
            '起床 ${two(wake.hour)}:${two(wake.minute)} · '
            '睡觉 ${two(sleep.hour)}:${two(sleep.minute)} · '
            '每天最多 $maxPerDay 件 · 间隔缓冲 $bufferMinutes 分钟',
            style: TextStyle(fontSize: 12, height: 1.5, color: Colors.grey[700]),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: data.undoAvailable && !_isBusy ? _undoLast : null,
            icon: const Icon(Icons.undo, size: 16),
            label: const Text('撤销上次调整'),
          ),
        ],
      ),
    );
  }

  Widget _buildConflictCard(_Conflict conflict) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.orange.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, size: 20, color: Colors.orange[700]),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    conflict.title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '原因：${conflict.reason}',
              style: TextStyle(fontSize: 12, height: 1.5, color: Colors.grey[700]),
            ),
            const SizedBox(height: 4),
            Text(
              '建议：${conflict.suggestion}',
              style: TextStyle(fontSize: 12, height: 1.5, color: Colors.grey[700]),
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: _isBusy ? null : () => _applyAdjustment(conflict),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.orange.withValues(alpha: 0.15),
                foregroundColor: Colors.orange[800],
              ),
              icon: const Icon(Icons.schedule_send, size: 16),
              label: const Text('应用调整'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUrgentCard(Map<String, dynamic> task) {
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
    final course = ('${task['course'] ?? ''}').trim();
    final title = ('${task['title'] ?? ''}').trim();
    final done = task['status'] == DatabaseHelper.statusDone;
    final deadline = DatabaseHelper.parseDateTime(task['deadline']);
    final timeText = deadline == null
        ? '未设置'
        : '${deadline.hour.toString().padLeft(2, '0')}:'
            '${deadline.minute.toString().padLeft(2, '0')}';
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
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
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _isBusy ? null : () => _postponeOneDay(scheduleTask),
              icon: const Icon(Icons.update, size: 16),
              label: const Text('延期1天'),
            ),
          ),
        ],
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
}
