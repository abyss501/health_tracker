import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../database_helper.dart';
import '../theme/sen_theme.dart';
import '../widgets/screen_background.dart';
import '../widgets/sen_widgets.dart';
import 'homework_detail_page.dart';

/// 周历时间块页面：7 天切换 + 全天事务条 + 08:00–22:00 时间网格。
class WeekCalendarPage extends StatelessWidget {
  const WeekCalendarPage({super.key});

  @override
  Widget build(BuildContext context) {
    return NatureScaffold(
      asset: AppImages.week,
      appBar: AppBar(title: const Text('周历视图')),
      body: const SafeArea(child: WeekCalendarView()),
    );
  }
}

/// 可复用的周历视图组件（日程页也会用到）。
class WeekCalendarView extends StatefulWidget {
  const WeekCalendarView({super.key});

  @override
  State<WeekCalendarView> createState() => _WeekCalendarViewState();
}

class _WeekCalendarViewState extends State<WeekCalendarView> {
  static const List<String> _weekNames = <String>['一', '二', '三', '四', '五', '六', '日'];
  static const double _hourHeight = 58;
  static const int _startHour = 8;
  static const int _endHour = 22;

  int _weekOffset = 0;
  int _selectedIndex = DateTime.now().weekday - 1;
  List<Map<String, dynamic>> _tasks = <Map<String, dynamic>>[];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    appDataVersion.addListener(_load);
  }

  @override
  void dispose() {
    appDataVersion.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final tasks = await DatabaseHelper.instance.queryAllTasks();
      if (!mounted) {
        return;
      }
      setState(() {
        _tasks = tasks;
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

  DateTime get _weekStart {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final monday = today.subtract(Duration(days: today.weekday - 1));
    return monday.add(Duration(days: _weekOffset * 7));
  }

  DateTime get _selectedDay => _weekStart.add(Duration(days: _selectedIndex));

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  List<Map<String, dynamic>> _tasksOf(DateTime day) {
    final result = <Map<String, dynamic>>[];
    for (final task in _tasks) {
      final deadline = DatabaseHelper.parseDateTime(task['deadline']);
      if (deadline == null) {
        continue;
      }
      if (_isSameDay(deadline, day)) {
        result.add(task);
      }
    }
    result.sort(
      (a, b) => '${a['deadline']}'.compareTo('${b['deadline']}'),
    );
    return result;
  }

  Future<void> _openTask(Map<String, dynamic> task) async {
    await Navigator.of(context).push(
      senRoute<void>(
        HomeworkDetailPage(taskId: (task['id'] as num).toInt()),
      ),
    );
    if (mounted) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(SenMetrics.page),
        child: SenPulseLoading(text: '正在铺开这一周…'),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(SenMetrics.page),
        child: SenErrorCard(title: '周历加载失败', message: _error!, onRetry: _load),
      );
    }
    final selectedTasks = _tasksOf(_selectedDay);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: _buildWeekHeader(),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              _buildDayStrip(),
              const SizedBox(height: 14),
              _buildAllDaySection(selectedTasks),
              const SizedBox(height: 14),
              _buildTimeGrid(selectedTasks),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWeekHeader() {
    final start = _weekStart;
    final end = start.add(const Duration(days: 6));
    final label =
        '${start.month}月${start.day}日 - ${end.month}月${end.day}日';
    return Row(
      children: [
        IconButton(
          onPressed: () => setState(() => _weekOffset--),
          icon: const Icon(Icons.chevron_left, color: SenColors.textDark),
          tooltip: '上一周',
        ),
        Expanded(
          child: Center(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              child: Text(
                label,
                key: ValueKey<String>(label),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: SenColors.textDark,
                ),
              ),
            ),
          ),
        ),
        TextButton(
          onPressed: () => setState(() {
            _weekOffset = 0;
            _selectedIndex = DateTime.now().weekday - 1;
          }),
          child: const Text('回到今'),
        ),
        IconButton(
          onPressed: () => setState(() => _weekOffset++),
          icon: const Icon(Icons.chevron_right, color: SenColors.textDark),
          tooltip: '下一周',
        ),
      ],
    );
  }

  Widget _buildDayStrip() {
    final now = DateTime.now();
    return Row(
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _selectedIndex = i),
              behavior: HitTestBehavior.opaque,
              child: Column(
                children: [
                  Text(
                    _weekNames[i],
                    style: TextStyle(
                      fontSize: 11.5,
                      color: i == _selectedIndex
                          ? SenColors.textDark
                          : SenColors.textMuted,
                      fontWeight: i == _selectedIndex
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 6),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutBack,
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: i == _selectedIndex
                          ? SenColors.green
                          : Colors.transparent,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '${_weekStart.add(Duration(days: i)).day}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: i == _selectedIndex
                            ? Colors.white
                            : SenColors.textBody,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 220),
                    opacity: _isSameDay(
                      _weekStart.add(Duration(days: i)),
                      now,
                    )
                        ? 1
                        : 0,
                    child: const Text(
                      '今',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: SenColors.green,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildAllDaySection(List<Map<String, dynamic>> tasks) {
    return SenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.wb_sunny_outlined, size: 16, color: SenColors.green),
              const SizedBox(width: 6),
              const Text(
                '全天',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: SenColors.textDark,
                ),
              ),
              const Spacer(),
              Text(
                '${_selectedDay.month}月${_selectedDay.day}日 · ${tasks.length} 件',
                style: const TextStyle(fontSize: 11, color: SenColors.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (tasks.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text(
                '这一天还没有安排，点首页“新增”添加一件事吧',
                style: TextStyle(fontSize: 12, color: SenColors.textMuted),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final task in tasks)
                  SenPress(
                    onTap: () => _openTask(task),
                    borderRadius: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: senTaskColor(
                          mode: 'category',
                          type: '${task['type'] ?? '作业'}',
                          priority: '${task['priority'] ?? '中'}',
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _label(task),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: SenColors.textDark,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildTimeGrid(List<Map<String, dynamic>> tasks) {
    final timed = <Map<String, dynamic>>[];
    for (final task in tasks) {
      final deadline = DatabaseHelper.parseDateTime(task['deadline']);
      if (deadline == null) {
        continue;
      }
      if (deadline.hour >= _startHour && deadline.hour <= _endHour) {
        timed.add(task);
      }
    }
    final totalHeight = (_endHour - _startHour) * _hourHeight;
    return SenCard(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.schedule, size: 16, color: SenColors.green),
              const SizedBox(width: 6),
              const Text(
                '时间块',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: SenColors.textDark,
                ),
              ),
              const Spacer(),
              const Text(
                '08:00 - 22:00',
                style: TextStyle(fontSize: 11, color: SenColors.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: totalHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 42,
                  child: Column(
                    children: [
                      for (var h = _startHour; h < _endHour; h++)
                        SizedBox(
                          height: _hourHeight,
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: Text(
                              '${h.toString().padLeft(2, '0')}:00',
                              style: const TextStyle(
                                fontSize: 9.5,
                                color: SenColors.textMuted,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Stack(
                    children: [
                      for (var h = _startHour; h <= _endHour; h++)
                        Positioned(
                          top: (h - _startHour) * _hourHeight,
                          left: 0,
                          right: 0,
                          child: Container(height: 1, color: SenColors.line),
                        ),
                      for (var i = 0; i < timed.length; i++)
                        _buildTimeBlock(timed[i], i),
                      if (timed.isEmpty)
                        const Positioned(
                          top: 40,
                          left: 0,
                          right: 0,
                          child: Center(
                            child: Text(
                              '这一天没有带具体时间的事务',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: SenColors.textMuted,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeBlock(Map<String, dynamic> task, int index) {
    final deadline = DatabaseHelper.parseDateTime(task['deadline'])!;
    // deadline 视为结束时间，默认持续 1 小时。
    final startHour = deadline.hour - 1 + deadline.minute / 60;
    final top = (startHour - _startHour).clamp(0.0, 14.0) * _hourHeight;
    final color = senTaskColor(
      mode: 'category',
      type: '${task['type'] ?? '作业'}',
      priority: '${task['priority'] ?? '中'}',
    );
    final left = (index % 2) * 6.0;
    return Positioned(
      top: top + 2,
      left: left,
      right: 8,
      height: _hourHeight - 6,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: 1),
        duration: Duration(milliseconds: 320 + index * 60),
        curve: Curves.easeOutCubic,
        builder: (context, value, child) => Opacity(
          opacity: value,
          child: Transform.scale(
            scale: 0.96 + 0.04 * value,
            alignment: Alignment.centerLeft,
            child: child,
          ),
        ),
        child: SenPress(
          onTap: () => _openTask(task),
          borderRadius: 10,
          child: Container(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white.withValues(alpha: 0.7)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${deadline.hour.toString().padLeft(2, '0')}:'
                  '${deadline.minute.toString().padLeft(2, '0')}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: SenColors.textDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _label(task),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: SenColors.textDark,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _label(Map<String, dynamic> task) {
    final course = '${task['course'] ?? ''}'.trim();
    final title = '${task['title'] ?? ''}'.trim();
    return course.isEmpty ? title : '$course · $title';
  }
}
