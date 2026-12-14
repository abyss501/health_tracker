import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// 本地 SQLite 数据库单例。
///
/// 负责饮食、运动、睡眠三张记录表的增删改查，以及今日/本周数据汇总。
/// 所有数据库异常不做捕获吞掉，直接向上抛出由调用方处理。
class DatabaseHelper {
  DatabaseHelper._internal();

  static final DatabaseHelper _instance = DatabaseHelper._internal();

  /// 获取单例实例。
  factory DatabaseHelper() => _instance;

  /// 获取单例实例（与 [DatabaseHelper()] 等价）。
  static DatabaseHelper get instance => _instance;

  static const String _databaseName = 'health_tracker.db';
  static const int _databaseVersion = 1;

  Database? _database;

  /// 获取数据库连接，首次访问时打开数据库并按需建表。
  Future<Database> get database async {
    final db = _database;
    if (db != null) {
      return db;
    }
    final opened = await _openDatabase();
    _database = opened;
    return opened;
  }

  Future<Database> _openDatabase() async {
    final databasesPath = await getDatabasesPath();
    final dbPath = p.join(databasesPath, _databaseName);
    return openDatabase(
      dbPath,
      version: _databaseVersion,
      onCreate: _onCreate,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE diet_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        food_name TEXT,
        meal_type TEXT,
        calories INTEGER,
        record_date TEXT,
        created_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE exercise_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        exercise_name TEXT,
        duration_minutes INTEGER,
        calories_burned INTEGER,
        record_date TEXT,
        created_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE sleep_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sleep_hours REAL,
        quality TEXT,
        record_date TEXT,
        created_at TEXT
      )
    ''');
  }

  // ---------------- 饮食记录 ----------------

  Future<int> insertDietRecord(Map<String, dynamic> row) async {
    final db = await database;
    return db.insert('diet_records', row);
  }

  Future<List<Map<String, dynamic>>> queryAllDietRecords() async {
    final db = await database;
    return db.query(
      'diet_records',
      orderBy: 'record_date DESC, created_at DESC',
    );
  }

  Future<List<Map<String, dynamic>>> queryDietRecordsByDate(
      String recordDate) async {
    final db = await database;
    return db.query(
      'diet_records',
      where: 'record_date = ?',
      whereArgs: [recordDate],
      orderBy: 'id DESC',
    );
  }

  Future<int> updateDietRecord(int id, Map<String, dynamic> row) async {
    final db = await database;
    return db.update(
      'diet_records',
      row,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteDietRecord(int id) async {
    final db = await database;
    return db.delete(
      'diet_records',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ---------------- 运动记录 ----------------

  Future<int> insertExerciseRecord(Map<String, dynamic> row) async {
    final db = await database;
    return db.insert('exercise_records', row);
  }

  Future<List<Map<String, dynamic>>> queryAllExerciseRecords() async {
    final db = await database;
    return db.query(
      'exercise_records',
      orderBy: 'record_date DESC, created_at DESC',
    );
  }

  Future<List<Map<String, dynamic>>> queryExerciseRecordsByDate(
      String recordDate) async {
    final db = await database;
    return db.query(
      'exercise_records',
      where: 'record_date = ?',
      whereArgs: [recordDate],
      orderBy: 'id DESC',
    );
  }

  Future<int> updateExerciseRecord(int id, Map<String, dynamic> row) async {
    final db = await database;
    return db.update(
      'exercise_records',
      row,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteExerciseRecord(int id) async {
    final db = await database;
    return db.delete(
      'exercise_records',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ---------------- 睡眠记录 ----------------

  Future<int> insertSleepRecord(Map<String, dynamic> row) async {
    final db = await database;
    return db.insert('sleep_records', row);
  }

  Future<List<Map<String, dynamic>>> queryAllSleepRecords() async {
    final db = await database;
    return db.query(
      'sleep_records',
      orderBy: 'record_date DESC, created_at DESC',
    );
  }

  Future<List<Map<String, dynamic>>> querySleepRecordsByDate(
      String recordDate) async {
    final db = await database;
    return db.query(
      'sleep_records',
      where: 'record_date = ?',
      whereArgs: [recordDate],
      orderBy: 'id DESC',
    );
  }

  Future<int> updateSleepRecord(int id, Map<String, dynamic> row) async {
    final db = await database;
    return db.update(
      'sleep_records',
      row,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteSleepRecord(int id) async {
    final db = await database;
    return db.delete(
      'sleep_records',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ---------------- 统计汇总 ----------------

  /// 返回今日摘要：饮食餐数、运动总分钟、睡眠小时。
  Future<Map<String, dynamic>> getTodaySummary() async {
    final today = formatDate(DateTime.now());
    final dietRows = await queryDietRecordsByDate(today);
    final exerciseRows = await queryExerciseRecordsByDate(today);
    final sleepRows = await querySleepRecordsByDate(today);

    var exerciseMinutes = 0;
    for (final row in exerciseRows) {
      exerciseMinutes += _toInt(row['duration_minutes']);
    }
    var sleepHours = 0.0;
    for (final row in sleepRows) {
      sleepHours += _toDouble(row['sleep_hours']);
    }

    return <String, dynamic>{
      'dietCount': dietRows.length,
      'exerciseMinutes': exerciseMinutes,
      'sleepHours': sleepHours,
    };
  }

  /// 统计从 [startDate] 起、连续 7 天（含当天）的数据：
  /// 总摄入热量、总运动消耗、总运动分钟、平均睡眠小时。
  Future<Map<String, dynamic>> getWeeklySummary(DateTime startDate) async {
    final start = formatDate(startDate);
    final end = formatDate(startDate.add(const Duration(days: 7)));

    final dietRows = await _queryDietRecordsBetween(start, end);
    final exerciseRows = await _queryExerciseRecordsBetween(start, end);
    final sleepRows = await _querySleepRecordsBetween(start, end);

    var totalCaloriesIn = 0;
    for (final row in dietRows) {
      totalCaloriesIn += _toInt(row['calories']);
    }

    var totalCaloriesBurned = 0;
    var totalExerciseMinutes = 0;
    for (final row in exerciseRows) {
      totalCaloriesBurned += _toInt(row['calories_burned']);
      totalExerciseMinutes += _toInt(row['duration_minutes']);
    }

    var sleepHoursSum = 0.0;
    for (final row in sleepRows) {
      sleepHoursSum += _toDouble(row['sleep_hours']);
    }
    final avgSleepHours =
        sleepRows.isEmpty ? 0.0 : sleepHoursSum / sleepRows.length;

    return <String, dynamic>{
      'totalCaloriesIn': totalCaloriesIn,
      'totalCaloriesBurned': totalCaloriesBurned,
      'totalExerciseMinutes': totalExerciseMinutes,
      'avgSleepHours': avgSleepHours,
    };
  }

  Future<List<Map<String, dynamic>>> _queryDietRecordsBetween(
      String start, String end) async {
    final db = await database;
    return db.query(
      'diet_records',
      where: 'record_date >= ? AND record_date < ?',
      whereArgs: [start, end],
      orderBy: 'id DESC',
    );
  }

  Future<List<Map<String, dynamic>>> _queryExerciseRecordsBetween(
      String start, String end) async {
    final db = await database;
    return db.query(
      'exercise_records',
      where: 'record_date >= ? AND record_date < ?',
      whereArgs: [start, end],
      orderBy: 'id DESC',
    );
  }

  Future<List<Map<String, dynamic>>> _querySleepRecordsBetween(
      String start, String end) async {
    final db = await database;
    return db.query(
      'sleep_records',
      where: 'record_date >= ? AND record_date < ?',
      whereArgs: [start, end],
      orderBy: 'id DESC',
    );
  }

  /// 将日期格式化为 yyyy-MM-dd，保证 TEXT 日期比较按字典序正确进行。
  String formatDate(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }

  static int _toInt(Object? value) => value is num ? value.toInt() : 0;

  static double _toDouble(Object? value) =>
      value is num ? value.toDouble() : 0.0;
}
