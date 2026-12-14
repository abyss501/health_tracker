import 'package:material_ui/material_ui.dart';

import '../database_helper.dart';
import 'add_diet_page.dart';
import 'add_exercise_page.dart';

/// 首页：问候语、今日摘要、快捷入口与最近饮食记录。
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.onGoTab});

  /// 切换底部导航 Tab（1 = 记录，2 = 统计）。
  final ValueChanged<int> onGoTab;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<Map<String, dynamic>> _todaySummaryFuture;
  late Future<List<Map<String, dynamic>>> _recentDietFuture;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  void _loadData() {
    final helper = DatabaseHelper.instance;
    _todaySummaryFuture = helper.getTodaySummary();
    _recentDietFuture = helper
        .queryAllDietRecords()
        .then((rows) => rows.take(3).toList());
  }

  void _reload() {
    setState(_loadData);
  }

  Future<void> _openAddPage(Widget addPage) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => addPage),
    );
    if (!mounted || saved != true) {
      return;
    }
    _reload();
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

  String _todayLabel() {
    final now = DateTime.now();
    const weekdays = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
    return '${now.month}月${now.day}日 ${weekdays[now.weekday - 1]}';
  }

  String _text(Object? value) => value?.toString() ?? '';

  String _mealName(Object? mealType) {
    final value = _text(mealType);
    return value.isEmpty ? '未分类' : value;
  }

  String _formatHours(double hours) {
    if (hours == hours.roundToDouble()) {
      return hours.toInt().toString();
    }
    return hours.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('健康打卡')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _greeting(),
              style: theme.textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              _todayLabel(),
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: Colors.grey[600]),
            ),
            const SizedBox(height: 16),
            _buildTodaySummaryCard(),
            const SizedBox(height: 16),
            _buildEntryCards(),
            const SizedBox(height: 24),
            _buildRecentDietSection(),
          ],
        ),
      ),
    );
  }

  Widget _buildTodaySummaryCard() {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey[200]!),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FutureBuilder<Map<String, dynamic>>(
          future: _todaySummaryFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const SizedBox(
                height: 88,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError) {
              return _buildErrorBlock('今日摘要加载失败');
            }
            final summary = snapshot.data ?? const <String, dynamic>{};
            final dietCount = (summary['dietCount'] as num?)?.toInt() ?? 0;
            final exerciseMinutes =
                (summary['exerciseMinutes'] as num?)?.toInt() ?? 0;
            final sleepHours = (summary['sleepHours'] as num?)?.toDouble() ?? 0;
            if (dietCount == 0 && exerciseMinutes == 0 && sleepHours == 0) {
              return SizedBox(
                height: 88,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.lightbulb_outline, color: Colors.teal),
                      const SizedBox(height: 8),
                      Text(
                        '今天还没有记录，点击下方卡片开始',
                        style: TextStyle(color: Colors.grey[700]),
                      ),
                    ],
                  ),
                ),
              );
            }
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildSummaryItem(
                    Icons.restaurant_menu, Colors.orange, '$dietCount', '餐'),
                _buildSummaryItem(Icons.directions_run, Colors.blue,
                    '$exerciseMinutes', '分钟'),
                _buildSummaryItem(Icons.bedtime, Colors.indigo,
                    _formatHours(sleepHours), '小时'),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildSummaryItem(
      IconData icon, Color color, String value, String unit) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: color, size: 22),
        ),
        const SizedBox(height: 8),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: value,
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold),
              ),
              TextSpan(
                text: ' $unit',
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildErrorBlock(String message) {
    return SizedBox(
      height: 88,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, style: TextStyle(color: Colors.grey[700])),
            TextButton.icon(
              onPressed: _reload,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEntryCards() {
    return Row(
      children: [
        Expanded(
          child: _EntryCard(
            icon: Icons.restaurant,
            color: Colors.orange,
            label: '添加饮食',
            onTap: () => _openAddPage(const AddDietPage()),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _EntryCard(
            icon: Icons.directions_run,
            color: Colors.blue,
            label: '添加运动',
            onTap: () => _openAddPage(const AddExercisePage()),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _EntryCard(
            icon: Icons.auto_awesome,
            color: Colors.purple,
            label: '查看AI建议',
            onTap: () => widget.onGoTab(2),
          ),
        ),
      ],
    );
  }

  Widget _buildRecentDietSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              '最近饮食',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            TextButton(
              onPressed: () => widget.onGoTab(1),
              child: const Text('查看全部'),
            ),
          ],
        ),
        Card(
          elevation: 0,
          color: Colors.white,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: Colors.grey[200]!),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _recentDietFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const SizedBox(
                    height: 120,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return _buildErrorBlock('记录加载失败');
                }
                final rows = snapshot.data ?? const <Map<String, dynamic>>[];
                if (rows.isEmpty) {
                  return SizedBox(
                    height: 120,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.no_meals_outlined,
                              size: 40, color: Colors.grey[400]),
                          const SizedBox(height: 8),
                          Text(
                            '暂无记录，去添加第一条吧',
                            style: TextStyle(color: Colors.grey[600]),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (var i = 0; i < rows.length; i++) ...[
                      _buildDietTile(rows[i]),
                      if (i < rows.length - 1)
                        const Divider(height: 1, indent: 16, endIndent: 16),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDietTile(Map<String, dynamic> row) {
    final calories = (row['calories'] as num?)?.toInt() ?? 0;
    return ListTile(
      leading: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.orange.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.restaurant_menu,
            color: Colors.orange, size: 20),
      ),
      title: Text(
        _text(row['food_name']),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        '${_mealName(row['meal_type'])} · ${_text(row['record_date'])}',
        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
      ),
      trailing: Text(
        '$calories 千卡',
        style: const TextStyle(color: Colors.teal, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// 首页快捷入口卡片。
class _EntryCard extends StatelessWidget {
  const _EntryCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey[200]!),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color),
              ),
              const SizedBox(height: 10),
              Text(
                label,
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
