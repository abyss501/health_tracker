import 'package:material_ui/material_ui.dart';

import '../database_helper.dart';

/// 记录页：饮食 / 运动 / 睡眠三个 Tab 的完整记录列表。
class RecordsPage extends StatefulWidget {
  const RecordsPage({super.key});

  @override
  State<RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends State<RecordsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late Future<List<Map<String, dynamic>>> _dietFuture;
  late Future<List<Map<String, dynamic>>> _exerciseFuture;
  late Future<List<Map<String, dynamic>>> _sleepFuture;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _loadData() {
    final helper = DatabaseHelper.instance;
    _dietFuture = helper.queryAllDietRecords();
    _exerciseFuture = helper.queryAllExerciseRecords();
    _sleepFuture = helper.queryAllSleepRecords();
  }

  void _reload() {
    setState(_loadData);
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('健康记录'),
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.teal,
          unselectedLabelColor: Colors.grey[600],
          indicatorColor: Colors.teal,
          tabs: const [
            Tab(text: '饮食'),
            Tab(text: '运动'),
            Tab(text: '睡眠'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildRecordList(
            future: _dietFuture,
            emptyMessage: '暂无饮食记录',
            emptyHint: '去首页添加第一笔饮食吧',
            tileBuilder: _buildDietTile,
          ),
          _buildRecordList(
            future: _exerciseFuture,
            emptyMessage: '暂无运动记录',
            emptyHint: '去首页添加第一笔运动吧',
            tileBuilder: _buildExerciseTile,
          ),
          _buildRecordList(
            future: _sleepFuture,
            emptyMessage: '暂无睡眠记录',
            emptyHint: '去首页添加第一笔睡眠吧',
            tileBuilder: _buildSleepTile,
          ),
        ],
      ),
    );
  }

  Widget _buildRecordList({
    required Future<List<Map<String, dynamic>>> future,
    required String emptyMessage,
    required String emptyHint,
    required Widget Function(Map<String, dynamic> row) tileBuilder,
  }) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _buildErrorView('记录加载失败');
        }
        final rows = snapshot.data ?? const <Map<String, dynamic>>[];
        if (rows.isEmpty) {
          return _buildEmptyView(emptyMessage, emptyHint);
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          itemCount: rows.length,
          itemBuilder: (context, index) => Card(
            elevation: 0,
            color: Colors.white,
            margin: const EdgeInsets.only(bottom: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: Colors.grey[200]!),
            ),
            child: tileBuilder(rows[index]),
          ),
        );
      },
    );
  }

  Widget _buildTileIcon(IconData icon, Color color) {
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: color, size: 20),
    );
  }

  Widget _buildDietTile(Map<String, dynamic> row) {
    final calories = (row['calories'] as num?)?.toInt() ?? 0;
    return ListTile(
      leading: _buildTileIcon(Icons.restaurant_menu, Colors.orange),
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
        style:
            const TextStyle(color: Colors.teal, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildExerciseTile(Map<String, dynamic> row) {
    final minutes = (row['duration_minutes'] as num?)?.toInt() ?? 0;
    final burned = (row['calories_burned'] as num?)?.toInt() ?? 0;
    return ListTile(
      leading: _buildTileIcon(Icons.fitness_center, Colors.blue),
      title: Text(
        _text(row['exercise_name']),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        '${_text(row['record_date'])} · 消耗 $burned 千卡',
        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
      ),
      trailing: Text(
        '$minutes 分钟',
        style:
            const TextStyle(color: Colors.teal, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildSleepTile(Map<String, dynamic> row) {
    final hours = (row['sleep_hours'] as num?)?.toDouble() ?? 0;
    return ListTile(
      leading: _buildTileIcon(Icons.bedtime, Colors.indigo),
      title: Text(
        '睡眠 ${_formatHours(hours)} 小时',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        '${_text(row['quality'])} · ${_text(row['record_date'])}',
        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
      ),
    );
  }

  Widget _buildEmptyView(String message, String hint) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.inbox_outlined, size: 56, color: Colors.grey[400]),
          const SizedBox(height: 12),
          Text(
            message,
            style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Colors.black87),
          ),
          const SizedBox(height: 6),
          Text(hint, style: TextStyle(fontSize: 13, color: Colors.grey[600])),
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
