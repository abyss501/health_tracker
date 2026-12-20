import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// 《个人事务与作业管家》的本地 SQLite 单例。
///
/// 十张表：
/// homework_tasks（事务）、task_steps（步骤）、file_records（归档文件）、
/// task_materials（材料）、user_preferences（偏好）、undo_records（撤销快照）、
/// ledger_records（记账）、countdown_events（倒计时）、focus_records（专注）、
/// agent_logs（智能体工具调用日志）。
/// 数据库异常一律向上抛出，由调用方提示用户。
class DatabaseHelper {
  DatabaseHelper._internal();

  static final DatabaseHelper _instance = DatabaseHelper._internal();

  factory DatabaseHelper() => _instance;

  static DatabaseHelper get instance => _instance;

  static const String _databaseName = 'personal_agent.db';

  /// v4：新增后端地址、设备标识与上次同步时间。
  static const int _databaseVersion = 5;

  static const String statusInProgress = '进行中';
  static const String statusDone = '已完成';

  static const Duration urgentWindow = Duration(days: 3);

  static const String defaultWakeTime = '07:30';
  static const String defaultSleepTime = '23:30';
  static const int defaultMaxTasksPerDay = 3;
  static const int defaultBufferMinutes = 60;
  static const String defaultDoneStyle = 'strikethrough';
  static const String defaultColorMode = 'category';
  static const int defaultDailyFocusGoal = 60;

  Database? _database;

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
      onUpgrade: _onUpgrade,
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
        type TEXT DEFAULT '作业',
        priority TEXT DEFAULT '中',
        location TEXT DEFAULT '',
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
    await db.execute('''
      CREATE TABLE task_materials (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id INTEGER,
        material_name TEXT,
        is_ready INTEGER DEFAULT 0,
        created_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE user_preferences (
        id INTEGER PRIMARY KEY,
        wake_time TEXT DEFAULT '07:30',
        sleep_time TEXT DEFAULT '23:30',
        max_tasks_per_day INTEGER DEFAULT 3,
        buffer_minutes INTEGER DEFAULT 60,
        done_style TEXT DEFAULT 'strikethrough',
        color_mode TEXT DEFAULT 'category',
        daily_focus_goal INTEGER DEFAULT 60,
        theme_id TEXT DEFAULT 'sage',
        custom_primary_color TEXT DEFAULT '#8FB996',
        custom_bg_color TEXT DEFAULT '#FAF7F2',
        background_image TEXT DEFAULT 'none',
        sticker_enabled INTEGER DEFAULT 1,
        particle_enabled INTEGER DEFAULT 1,
        shake_enabled INTEGER DEFAULT 1,
        press_3d_enabled INTEGER DEFAULT 1,
        ai_model TEXT DEFAULT 'qwen-turbo',
        ai_api_key TEXT DEFAULT '',
        backend_url TEXT DEFAULT 'http://10.0.2.2:8000',
        device_id TEXT DEFAULT '',
        device_name TEXT DEFAULT '我的手机',
        last_sync_time TEXT DEFAULT '',
        updated_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE undo_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        action_type TEXT,
        snapshot_json TEXT,
        created_at TEXT
      )
    ''');
    await _createV2Tables(db);
  }

  Future<void> _createV2Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ledger_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        amount REAL,
        category TEXT,
        note TEXT,
        record_date TEXT,
        created_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS countdown_events (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT,
        target_date TEXT,
        icon TEXT,
        created_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS focus_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        minutes INTEGER,
        record_date TEXT,
        created_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS agent_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        instruction TEXT,
        steps_json TEXT,
        tool_calls_json TEXT,
        result_summary TEXT,
        created_at TEXT
      )
    ''');
  }

  /// v1 → v3：补建新表并补齐偏好列，旧数据完整保留。
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS user_preferences (
        id INTEGER PRIMARY KEY,
        wake_time TEXT DEFAULT '07:30',
        sleep_time TEXT DEFAULT '23:30',
        max_tasks_per_day INTEGER DEFAULT 3,
        buffer_minutes INTEGER DEFAULT 60,
        updated_at TEXT
      )
    ''');
    await _createV2Tables(db);
    await _ensurePreferenceColumns(db);
  }

  /// 逐列检查并补齐偏好列：老库升级不会丢数据。
  Future<void> _ensurePreferenceColumns(Database db) async {
    final columns = await db.rawQuery('PRAGMA table_info(user_preferences)');
    final names = columns.map((row) => '${row['name']}').toSet();
    const additions = <String, String>{
      'done_style': "done_style TEXT DEFAULT 'strikethrough'",
      'color_mode': "color_mode TEXT DEFAULT 'category'",
      'daily_focus_goal': 'daily_focus_goal INTEGER DEFAULT 60',
      'theme_id': "theme_id TEXT DEFAULT 'sage'",
      'custom_primary_color': "custom_primary_color TEXT DEFAULT '#8FB996'",
      'custom_bg_color': "custom_bg_color TEXT DEFAULT '#FAF7F2'",
      'background_image': "background_image TEXT DEFAULT 'none'",
      'sticker_enabled': 'sticker_enabled INTEGER DEFAULT 1',
      'particle_enabled': 'particle_enabled INTEGER DEFAULT 1',
      'shake_enabled': 'shake_enabled INTEGER DEFAULT 1',
      'press_3d_enabled': 'press_3d_enabled INTEGER DEFAULT 1',
      'ai_model': "ai_model TEXT DEFAULT 'qwen-turbo'",
      'ai_api_key': "ai_api_key TEXT DEFAULT ''",
      'backend_url': "backend_url TEXT DEFAULT 'http://10.0.2.2:8000'",
      'device_id': "device_id TEXT DEFAULT ''",
      'device_name': "device_name TEXT DEFAULT '我的手机'",
      'last_sync_time': "last_sync_time TEXT DEFAULT ''",
    };
    for (final entry in additions.entries) {
      if (!names.contains(entry.key)) {
        await db.execute('ALTER TABLE user_preferences ADD COLUMN ${entry.value}');
      }
    }
  }

  // ---------------- 事务 ----------------

  Future<int> insertTask(Map<String, dynamic> row) async {
    final db = await database;
    return db.insert('homework_tasks', row);
  }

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
    return db.update('homework_tasks', row, where: 'id = ?', whereArgs: [id]);
  }

  /// 删除事务，并级联删除其步骤与材料。
  Future<int> deleteTask(int id) async {
    final db = await database;
    return db.transaction((txn) async {
      await txn.delete('task_steps', where: 'task_id = ?', whereArgs: [id]);
      await txn.delete('task_materials', where: 'task_id = ?', whereArgs: [id]);
      return txn.delete('homework_tasks', where: 'id = ?', whereArgs: [id]);
    });
  }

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

  // ---------------- 步骤 ----------------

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
    return db.delete('task_steps', where: 'task_id = ?', whereArgs: [taskId]);
  }

  Future<int> deleteUnfinishedStepsByTask(int taskId) async {
    final db = await database;
    return db.delete(
      'task_steps',
      where: 'task_id = ? AND is_done = 0',
      whereArgs: [taskId],
    );
  }

  // ---------------- 材料 ----------------

  Future<int> insertMaterial(Map<String, dynamic> row) async {
    final db = await database;
    return db.insert('task_materials', row);
  }

  Future<List<Map<String, dynamic>>> queryMaterialsByTask(int taskId) async {
    final db = await database;
    return db.query(
      'task_materials',
      where: 'task_id = ?',
      whereArgs: [taskId],
      orderBy: 'id ASC',
    );
  }

  Future<int> updateMaterialReady(int id, bool isReady) async {
    final db = await database;
    return db.update(
      'task_materials',
      <String, dynamic>{'is_ready': isReady ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteMaterialsByTask(int taskId) async {
    final db = await database;
    return db.delete(
      'task_materials',
      where: 'task_id = ?',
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
    return db.delete('file_records', where: 'id = ?', whereArgs: [id]);
  }

  // ---------------- 记账 ----------------

  Future<int> insertLedger(Map<String, dynamic> row) async {
    final db = await database;
    return db.insert('ledger_records', row);
  }

  Future<List<Map<String, dynamic>>> queryLedgers() async {
    final db = await database;
    return db.query(
      'ledger_records',
      orderBy: 'record_date DESC, id DESC',
    );
  }

  Future<int> deleteLedger(int id) async {
    final db = await database;
    return db.delete('ledger_records', where: 'id = ?', whereArgs: [id]);
  }

  /// 按分类汇总金额与笔数。
  Future<List<Map<String, dynamic>>> queryLedgerSummary() async {
    final db = await database;
    return db.rawQuery(
      'SELECT category, SUM(amount) AS total, COUNT(*) AS count '
      'FROM ledger_records GROUP BY category ORDER BY total DESC',
    );
  }

  // ---------------- 倒计时 ----------------

  Future<int> insertCountdown(Map<String, dynamic> row) async {
    final db = await database;
    return db.insert('countdown_events', row);
  }

  Future<List<Map<String, dynamic>>> queryCountdowns() async {
    final db = await database;
    return db.query('countdown_events', orderBy: 'target_date ASC');
  }

  Future<int> deleteCountdown(int id) async {
    final db = await database;
    return db.delete('countdown_events', where: 'id = ?', whereArgs: [id]);
  }

  // ---------------- 专注 ----------------

  Future<int> insertFocus(Map<String, dynamic> row) async {
    final db = await database;
    return db.insert('focus_records', row);
  }

  Future<List<Map<String, dynamic>>> queryFocusRecords() async {
    final db = await database;
    return db.query('focus_records', orderBy: 'created_at DESC');
  }

  /// 今日累计专注分钟数。
  Future<int> queryTodayFocusMinutes() async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT SUM(minutes) AS total FROM focus_records WHERE record_date = ?',
      <Object?>[formatDateOnly(DateTime.now())],
    );
    final total = rows.isEmpty ? null : rows.first['total'];
    return (total as num?)?.toInt() ?? 0;
  }

  // ---------------- 智能体日志 ----------------

  Future<int> insertAgentLog(Map<String, dynamic> row) async {
    final db = await database;
    return db.insert('agent_logs', row);
  }

  Future<List<Map<String, dynamic>>> queryAgentLogs() async {
    final db = await database;
    return db.query('agent_logs', orderBy: 'id DESC');
  }

  Future<int> clearAgentLogs() async {
    final db = await database;
    return db.delete('agent_logs');
  }

  // ---------------- 偏好 ----------------

  Future<Map<String, dynamic>> getUserPreferences() async {
    final db = await database;
    final rows = await db.query(
      'user_preferences',
      where: 'id = ?',
      whereArgs: <Object?>[1],
      limit: 1,
    );
    if (rows.isNotEmpty) {
      final row = Map<String, dynamic>.from(rows.first);
      row['done_style'] = row['done_style'] ?? defaultDoneStyle;
      row['color_mode'] = row['color_mode'] ?? defaultColorMode;
      row['daily_focus_goal'] = row['daily_focus_goal'] ?? defaultDailyFocusGoal;
      row['theme_id'] = row['theme_id'] ?? 'sage';
      row['custom_primary_color'] = row['custom_primary_color'] ?? '#8FB996';
      row['custom_bg_color'] = row['custom_bg_color'] ?? '#FAF7F2';
      row['background_image'] = row['background_image'] ?? 'none';
      row['sticker_enabled'] = row['sticker_enabled'] ?? 1;
      row['particle_enabled'] = row['particle_enabled'] ?? 1;
      row['shake_enabled'] = row['shake_enabled'] ?? 1;
      row['press_3d_enabled'] = row['press_3d_enabled'] ?? 1;
      row['ai_model'] = row['ai_model'] ?? 'qwen-turbo';
      row['ai_api_key'] = row['ai_api_key'] ?? '';
      row['backend_url'] = row['backend_url'] ?? 'http://10.0.2.2:8000';
      row['device_id'] = row['device_id'] ?? '';
      row['device_name'] = row['device_name'] ?? '我的手机';
      row['last_sync_time'] = row['last_sync_time'] ?? '';
      return row;
    }
    final defaults = <String, dynamic>{
      'id': 1,
      'wake_time': defaultWakeTime,
      'sleep_time': defaultSleepTime,
      'max_tasks_per_day': defaultMaxTasksPerDay,
      'buffer_minutes': defaultBufferMinutes,
      'done_style': defaultDoneStyle,
      'color_mode': defaultColorMode,
      'daily_focus_goal': defaultDailyFocusGoal,
      'theme_id': 'sage',
      'custom_primary_color': '#8FB996',
      'custom_bg_color': '#FAF7F2',
      'background_image': 'none',
      'sticker_enabled': 1,
      'particle_enabled': 1,
      'shake_enabled': 1,
      'press_3d_enabled': 1,
      'ai_model': 'qwen-turbo',
      'ai_api_key': '',
      'backend_url': 'http://10.0.2.2:8000',
      'device_id': '',
      'device_name': '我的手机',
      'last_sync_time': '',
      'updated_at': DateTime.now().toIso8601String(),
    };
    await db.insert('user_preferences', defaults);
    return defaults;
  }

  /// 保存偏好：只更新传入的字段，其余保留原值。
  Future<void> saveUserPreferences(Map<String, dynamic> row) async {
    final db = await database;
    final current = await getUserPreferences();
    final data = <String, dynamic>{
      'id': 1,
      'wake_time': '${row['wake_time'] ?? current['wake_time'] ?? defaultWakeTime}',
      'sleep_time':
          '${row['sleep_time'] ?? current['sleep_time'] ?? defaultSleepTime}',
      'max_tasks_per_day':
          (row['max_tasks_per_day'] as num?)?.toInt() ??
              (current['max_tasks_per_day'] as num?)?.toInt() ??
              defaultMaxTasksPerDay,
      'buffer_minutes':
          (row['buffer_minutes'] as num?)?.toInt() ??
              (current['buffer_minutes'] as num?)?.toInt() ??
              defaultBufferMinutes,
      'done_style':
          '${row['done_style'] ?? current['done_style'] ?? defaultDoneStyle}',
      'color_mode':
          '${row['color_mode'] ?? current['color_mode'] ?? defaultColorMode}',
      'daily_focus_goal':
          (row['daily_focus_goal'] as num?)?.toInt() ??
              (current['daily_focus_goal'] as num?)?.toInt() ??
              defaultDailyFocusGoal,
      'theme_id': '${row['theme_id'] ?? current['theme_id'] ?? 'sage'}',
      'custom_primary_color':
          '${row['custom_primary_color'] ?? current['custom_primary_color'] ?? '#8FB996'}',
      'custom_bg_color':
          '${row['custom_bg_color'] ?? current['custom_bg_color'] ?? '#FAF7F2'}',
      'background_image':
          '${row['background_image'] ?? current['background_image'] ?? 'none'}',
      'sticker_enabled': _asIntFlag(row['sticker_enabled'], current['sticker_enabled']),
      'particle_enabled': _asIntFlag(row['particle_enabled'], current['particle_enabled']),
      'shake_enabled': _asIntFlag(row['shake_enabled'], current['shake_enabled']),
      'press_3d_enabled':
          _asIntFlag(row['press_3d_enabled'], current['press_3d_enabled']),
      'ai_model': '${row['ai_model'] ?? current['ai_model'] ?? 'qwen-turbo'}',
      'ai_api_key': '${row['ai_api_key'] ?? current['ai_api_key'] ?? ''}',
      'backend_url': '${row['backend_url'] ?? current['backend_url'] ?? 'http://10.0.2.2:8000'}',
      'device_id': '${row['device_id'] ?? current['device_id'] ?? ''}',
      'device_name': '${row['device_name'] ?? current['device_name'] ?? '我的手机'}',
      'last_sync_time':
          '${row['last_sync_time'] ?? current['last_sync_time'] ?? ''}',
      'updated_at': DateTime.now().toIso8601String(),
    };
    final count = await db.update(
      'user_preferences',
      data,
      where: 'id = ?',
      whereArgs: <Object?>[1],
    );
    if (count == 0) {
      await db.insert('user_preferences', data);
    }
  }

  // ---------------- 快照与设备（后端同步） ----------------

  /// 导出本地全部业务数据，供后端同步使用。
  Future<Map<String, dynamic>> exportSnapshot() async {
    final db = await database;
    return <String, dynamic>{
      'tasks': await db.query('homework_tasks'),
      'steps': await db.query('task_steps'),
      'materials': await db.query('task_materials'),
      'ledgers': await db.query('ledger_records'),
      'files': await db.query('file_records'),
      'agent_logs': await db.query('agent_logs'),
    };
  }

  /// 设备标识：首次调用时生成随机串并写入偏好。
  Future<String> ensureDeviceId() async {
    final prefs = await getUserPreferences();
    final existing = '${prefs['device_id'] ?? ''}'.trim();
    if (existing.isNotEmpty) {
      return existing;
    }
    final now = DateTime.now();
    final id =
        'dev-${now.millisecondsSinceEpoch.toRadixString(16)}-${now.microsecond % 100000}';
    await saveUserPreferences(<String, dynamic>{'device_id': id});
    return id;
  }

  /// 用后端快照覆盖本地业务数据（偏好与主题设置保持本地不变）。
  Future<Map<String, int>> importSnapshot(Map<String, dynamic> data) async {
    final db = await database;
    List<Map<String, Object?>> rowsOf(String key) {
      final raw = data[key];
      if (raw is! List) {
        return <Map<String, Object?>>[];
      }
      return raw
          .whereType<Map>()
          .map((row) => Map<String, Object?>.from(row))
          .toList();
    }

    final tasks = rowsOf('tasks');
    final steps = rowsOf('steps');
    final materials = rowsOf('materials');
    final ledgers = rowsOf('ledgers');
    final files = rowsOf('files');
    final logs = rowsOf('agent_logs');

    await db.transaction((txn) async {
      await txn.delete('task_steps');
      await txn.delete('task_materials');
      await txn.delete('homework_tasks');
      await txn.delete('ledger_records');
      await txn.delete('file_records');
      await txn.delete('agent_logs');

      for (final row in tasks) {
        await txn.insert('homework_tasks', row,
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final row in steps) {
        await txn.insert('task_steps', row,
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final row in materials) {
        await txn.insert('task_materials', row,
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final row in ledgers) {
        await txn.insert('ledger_records', row,
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final row in files) {
        await txn.insert('file_records', row,
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final log in logs) {
        await txn.insert(
          'agent_logs',
          <String, Object?>{
            'instruction': '${log['instruction'] ?? ''}',
            'steps_json': '${log['steps_json'] ?? '[]'}',
            'tool_calls_json': '${log['tool_calls_json'] ?? jsonEncode(log['tool_calls'] ?? <dynamic>[])}',
            'result_summary': '${log['result_summary'] ?? log['result'] ?? ''}',
            'created_at': '${log['created_at'] ?? DateTime.now().toIso8601String()}',
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });

    return <String, int>{
      'tasks': tasks.length,
      'steps': steps.length,
      'materials': materials.length,
      'ledgers': ledgers.length,
      'files': files.length,
      'agent_logs': logs.length,
    };
  }

  // ---------------- 撤销 ----------------

  Future<int> insertUndoRecord(Map<String, dynamic> row) async {
    final db = await database;
    return db.insert('undo_records', row);
  }

  Future<Map<String, dynamic>?> getLatestUndoRecord() async {
    final db = await database;
    final rows = await db.query('undo_records', orderBy: 'id DESC', limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<Map<String, dynamic>?> getLatestUndoRecordByType(String actionType) async {
    final db = await database;
    final rows = await db.query(
      'undo_records',
      where: 'action_type = ?',
      whereArgs: <Object?>[actionType],
      orderBy: 'id DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<int> deleteUndoRecord(int id) async {
    final db = await database;
    return db.delete('undo_records', where: 'id = ?', whereArgs: <Object?>[id]);
  }

  /// 开关字段：传入 null 时沿用当前值，1/0 归一化。
  int _asIntFlag(Object? next, Object? current) {
    final value = next is num ? next.toInt() : (next is bool ? (next ? 1 : 0) : null);
    if (value != null) {
      return value == 0 ? 0 : 1;
    }
    final fallback = current is num ? current.toInt() : 1;
    return fallback == 0 ? 0 : 1;
  }

  /// 后台管理用：清空业务数据（保留偏好与主题设置）。
  Future<void> clearAllData() async {
    final db = await database;
    await db.transaction((txn) async {
      for (final table in <String>[
        'task_steps',
        'task_materials',
        'homework_tasks',
        'file_records',
        'ledger_records',
        'countdown_events',
        'focus_records',
        'agent_logs',
        'undo_records',
      ]) {
        await txn.delete(table);
      }
    });
  }

  /// 后台管理用：各表行数统计。
  Future<Map<String, int>> tableCounts() async {
    final db = await database;
    const tables = <String>[
      'homework_tasks',
      'task_steps',
      'task_materials',
      'file_records',
      'ledger_records',
      'countdown_events',
      'focus_records',
      'agent_logs',
      'undo_records',
    ];
    final result = <String, int>{};
    for (final table in tables) {
      final rows = await db.rawQuery('SELECT COUNT(*) AS c FROM $table');
      final value = rows.isEmpty ? null : rows.first['c'];
      result[table] = (value as num?)?.toInt() ?? 0;
    }
    return result;
  }

  // ---------------- 日期工具 ----------------

  /// 格式化为 yyyy-MM-dd HH:mm。
  static String formatDateTime(DateTime time) {
    final month = time.month.toString().padLeft(2, '0');
    final day = time.day.toString().padLeft(2, '0');
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '${time.year}-$month-$day $hour:$minute';
  }

  /// 格式化为 yyyy-MM-dd。
  static String formatDateOnly(DateTime time) {
    final month = time.month.toString().padLeft(2, '0');
    final day = time.day.toString().padLeft(2, '0');
    return '${time.year}-$month-$day';
  }

  static DateTime? parseDateTime(Object? value) {
    if (value == null) {
      return null;
    }
    final text = value.toString().trim();
    if (text.isEmpty) {
      return null;
    }
    final match =
        RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})[ T](\d{1,2}):(\d{2})')
            .firstMatch(text);
    if (match != null) {
      return DateTime(
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
        int.parse(match.group(4)!),
        int.parse(match.group(5)!),
      );
    }
    final singleDate =
        RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(text);
    if (singleDate != null) {
      return DateTime(
        int.parse(singleDate.group(1)!),
        int.parse(singleDate.group(2)!),
        int.parse(singleDate.group(3)!),
      );
    }
    return DateTime.tryParse(text);
  }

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

  /// 整天数差（目标日期 - 今天），按自然日计算。
  static int daysUntil(DateTime target) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(target.year, target.month, target.day);
    return day.difference(today).inDays;
  }
}
