import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// 大作业进度与文件管家的本地 SQLite 单例。
///
/// 负责作业任务、任务步骤、归档文件三张表的读写。
/// 数据库异常一律向上抛出，由调用方决定如何提示用户。
class DatabaseHelper {
  DatabaseHelper._internal();

  static final DatabaseHelper _instance = DatabaseHelper._internal();

  /// 获取单例实例。
  factory DatabaseHelper() => _instance;

  /// 获取单例实例（与 [DatabaseHelper()] 等价）。
  static DatabaseHelper get instance => _instance;

  static const String _databaseName = 'homework_agent.db';
  static const int _databaseVersion = 1;

  /// 任务状态：进行中。
  static const String statusInProgress = '进行中';

  /// 任务状态：已完成。
  static const String statusDone = '已完成';

  /// 紧急任务的时间窗口：截止时间在 3 天以内。
  static const Duration urgentWindow = Duration(days: 3);

  Database? _database;

  /// 获取数据库连接，首次访问时打开数据库并建表。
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
      CREATE TABLE homework_tasks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        course TEXT,
        title TEXT,
        deadline TEXT,
        submit_format TEXT,
        submit_platform TEXT,
        note TEXT,
        status TEXT DEFAULT '进行中',
        created_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE task_steps (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id INTEGER,
        step_title TEXT,
        is_done INTEGER DEFAULT 0,
        sort_order INTEGER,
        created_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE file_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        original_name TEXT,
        archived_path TEXT,
        new_name TEXT,
        course_category TEXT,
        file_type TEXT,
        created_at TEXT
      )
    ''');
  }

  // ---------------- 作业任务 ----------------

  Future<int> insertTask(Map<String, dynamic> row) async {
    final db = await database;
    return db.insert('homework_tasks', row);
  }

  /// 按截止时间升序返回全部作业任务。
  Future<List<Map<String, dynamic>>> queryAllTasks() async {
    final db = await database;
    return db.query('homework_tasks', orderBy: 'deadline ASC');
  }

  Future<Map<String, dynamic>?> queryTaskById(int id) async {
    final db = await database;
    final rows = await db.query(
      'homework_tasks',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<int> updateTask(int id, Map<String, dynamic> row) async {
    final db = await database;
    return db.update(
      'homework_tasks',
      row,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// 删除作业任务，同时删除该任务下的所有进度步骤。
  Future<int> deleteTask(int id) async {
    final db = await database;
    return db.transaction((txn) async {
      await txn.delete(
        'task_steps',
        where: 'task_id = ?',
        whereArgs: [id],
      );
      return txn.delete(
        'homework_tasks',
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  /// 截止时间在 3 天以内且未完成的任务（含已逾期任务），按截止时间升序。
  Future<List<Map<String, dynamic>>> getUrgentTasks() async {
    final tasks = await queryAllTasks();
    final now = DateTime.now();
    final urgent = <Map<String, dynamic>>[];
    for (final task in tasks) {
      if (task['status'] == statusDone) {
        continue;
      }
      final deadline = parseDateTime(task['deadline']);
      if (deadline == null) {
        continue;
      }
      if (deadline.difference(now) <= urgentWindow) {
        urgent.add(task);
      }
    }
    return urgent;
  }

  // ---------------- 任务步骤 ----------------

  Future<int> insertStep(Map<String, dynamic> row) async {
    final db = await database;
    return db.insert('task_steps', row);
  }

  Future<List<Map<String, dynamic>>> queryStepsByTask(int taskId) async {
    final db = await database;
    return db.query(
      'task_steps',
      where: 'task_id = ?',
      whereArgs: [taskId],
      orderBy: 'sort_order ASC',
    );
  }

  Future<int> updateStepDone(int id, bool isDone) async {
    final db = await database;
    return db.update(
      'task_steps',
      <String, dynamic>{'is_done': isDone ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteStepsByTask(int taskId) async {
    final db = await database;
    return db.delete(
      'task_steps',
      where: 'task_id = ?',
      whereArgs: [taskId],
    );
  }

  /// 仅删除该任务中尚未完成的步骤，保留已完成标记。
  Future<int> deleteUnfinishedStepsByTask(int taskId) async {
    final db = await database;
    return db.delete(
      'task_steps',
      where: 'task_id = ? AND is_done = 0',
      whereArgs: [taskId],
    );
  }

  // ---------------- 归档文件 ----------------

  Future<int> insertFileRecord(Map<String, dynamic> row) async {
    final db = await database;
    return db.insert('file_records', row);
  }

  Future<List<Map<String, dynamic>>> queryAllFileRecords() async {
    final db = await database;
    return db.query('file_records', orderBy: 'created_at DESC');
  }

  Future<int> deleteFileRecord(int id) async {
    final db = await database;
    return db.delete(
      'file_records',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ---------------- 日期工具 ----------------

  /// 格式化为 yyyy-MM-dd HH:mm，供 deadline 字段统一存储与展示。
  static String formatDateTime(DateTime time) {
    final month = time.month.toString().padLeft(2, '0');
    final day = time.day.toString().padLeft(2, '0');
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '${time.year}-$month-$day $hour:$minute';
  }

  /// 解析 yyyy-MM-dd HH:mm 形式的截止时间，无法解析时返回 null。
  static DateTime? parseDateTime(Object? value) {
    if (value == null) {
      return null;
    }
    final text = value.toString().trim();
    if (text.isEmpty) {
      return null;
    }
    final match = RegExp(
      r'^(\d{4})-(\d{1,2})-(\d{1,2})[ T](\d{1,2}):(\d{2})',
    ).firstMatch(text);
    if (match != null) {
      return DateTime(
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
        int.parse(match.group(4)!),
        int.parse(match.group(5)!),
      );
    }
    final singleDate = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(text);
    if (singleDate != null) {
      return DateTime(
        int.parse(singleDate.group(1)!),
        int.parse(singleDate.group(2)!),
        int.parse(singleDate.group(3)!),
      );
    }
    return DateTime.tryParse(text);
  }

  /// 距离截止时间的天数（按 24 小时向上取整）；已逾期返回 0 或负数，无法解析返回 null。
  static int? daysLeft(Object? deadline) {
    final time = parseDateTime(deadline);
    if (time == null) {
      return null;
    }
    final diff = time.difference(DateTime.now());
    if (diff.isNegative) {
      return -1;
    }
    return (diff.inHours / 24).ceil();
  }

  /// 面向界面的倒计时文案。
  static String countdownLabel(Object? deadline) {
    final time = parseDateTime(deadline);
    if (time == null) {
      return '未设置截止';
    }
    final diff = time.difference(DateTime.now());
    if (diff.isNegative) {
      return '已逾期';
    }
    if (diff.inMinutes < 60) {
      return '不足 1 小时';
    }
    if (diff.inHours < 24) {
      return '今天截止';
    }
    return '剩 ${(diff.inHours / 24).ceil()} 天';
  }
}
