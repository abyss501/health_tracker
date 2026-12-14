import 'package:material_ui/material_ui.dart';

import '../database_helper.dart';

/// 统计页：本周数据汇总卡片与「生成AI分析」按钮占位。
class StatsPage extends StatefulWidget {
  const StatsPage({super.key});

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  late DateTime _weekStart;
  late Future<Map<String, dynamic>> _weeklyFuture;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _weekStart = today.subtract(Duration(days: now.weekday - 1));
    _loadData();
  }

  void _loadData() {
    _weeklyFuture = DatabaseHelper.instance.getWeeklySummary(_weekStart);
  }

  void _reload() {
    setState(_loadData);
  }

  String _formatDay(DateTime date) => '${date.month}/${date.day}';

  String _formatHours(double hours) {
    if (hours == hours.roundToDouble()) {
      return hours.toInt().toString();
    }
    return hours.toStringAsFixed(1);
  }

  void _showAiPlaceholder() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('AI 分析功能即将上线，敬请期待')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final weekEnd = _weekStart.add(const Duration(days: 6));
    return Scaffold(
      appBar: AppBar(title: const Text('本周统计')),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _weeklyFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _buildErrorView('本周统计加载失败');
          }
          final summary = snapshot.data ?? const <String, dynamic>{};
          final totalCaloriesIn =
              (summary['totalCaloriesIn'] as num?)?.toInt() ?? 0;
          final totalCaloriesBurned =
              (summary['totalCaloriesBurned'] as num?)?.toInt() ?? 0;
          final totalExerciseMinutes =
              (summary['totalExerciseMinutes'] as num?)?.toInt() ?? 0;
          final avgSleepHours =
              (summary['avgSleepHours'] as num?)?.toDouble() ?? 0;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              Text(
                '本周（${_formatDay(_weekStart)} - ${_formatDay(weekEnd)}）',
                style: TextStyle(fontSize: 13, color: Colors.grey[600]),
              ),
              const SizedBox(height: 12),
              _StatCard(
                icon: Icons.restaurant_menu,
                color: Colors.orange,
                label: '本周总摄入热量',
                value: '$totalCaloriesIn',
                unit: '千卡',
              ),
              const SizedBox(height: 10),
              _StatCard(
                icon: Icons.local_fire_department,
                color: Colors.redAccent,
                label: '本周运动总时长',
                value: '$totalExerciseMinutes',
                unit: '分钟',
                sub: '总消耗 $totalCaloriesBurned 千卡',
              ),
              const SizedBox(height: 10),
              _StatCard(
                icon: Icons.bedtime,
                color: Colors.indigo,
                label: '平均睡眠时长',
                value: _formatHours(avgSleepHours),
                unit: '小时',
                sub: '基于本周睡眠记录平均值',
              ),
              if (totalCaloriesIn == 0 &&
                  totalCaloriesBurned == 0 &&
                  totalExerciseMinutes == 0 &&
                  avgSleepHours == 0) ...[
                const SizedBox(height: 10),
                _buildEmptyBanner(),
              ],
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _showAiPlaceholder,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.teal,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                ),
                icon: const Icon(Icons.auto_awesome),
                label: const Text('生成AI分析'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildEmptyBanner() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.teal.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline, color: Colors.teal, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '本周还没有记录，先去添加几条数据吧',
              style: TextStyle(fontSize: 13, color: Colors.grey[700]),
            ),
          ),
        ],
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
          Text(message, style: TextStyle(color: Colors.grey[700])),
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

/// 本周统计卡片。
class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.unit,
    this.sub,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String unit;
  final String? sub;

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
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                  ),
                  const SizedBox(height: 4),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: value,
                          style: const TextStyle(
                              fontSize: 22, fontWeight: FontWeight.bold),
                        ),
                        TextSpan(
                          text: ' $unit',
                          style: TextStyle(
                              fontSize: 13, color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  ),
                  if (sub != null && sub!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      sub!,
                      style:
                          TextStyle(fontSize: 12, color: Colors.grey[500]),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
