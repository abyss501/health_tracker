import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../app_state.dart';
import '../database_helper.dart';
import '../theme/theme_controller.dart';

/// 后端调用失败时抛出的中文异常。
class BackendException implements Exception {
  BackendException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 后端健康状态。
class BackendHealth {
  BackendHealth({
    required this.online,
    required this.message,
    this.serverTime = '',
  });

  final bool online;
  final String message;
  final String serverTime;
}

/// 与 FastAPI 后端（health_tracker_backend）通信的客户端。
///
/// 所有异常都会转换成中文提示；后端不可用时由调用方保持本地离线模式。
class BackendService {
  BackendService._();

  static final BackendService instance = BackendService._();

  /// 安卓模拟器访问电脑本机的默认地址；真机改为电脑局域网 IP。
  static const String defaultBaseUrl = 'http://10.0.2.2:8000';

  static const String offlineMessage = '后端未连接，已使用本地离线模式';

  static const Duration _timeout = Duration(seconds: 5);

  String _baseUrl = defaultBaseUrl;
  String _deviceId = '';
  String _deviceName = '我的手机';
  String _lastSyncTime = '';
  bool loaded = false;

  String get baseUrl => _baseUrl;

  String get deviceId => _deviceId;

  String get deviceName => _deviceName;

  String get lastSyncTime => _lastSyncTime;

  /// 规范化地址：补 http://、去掉末尾斜杠。
  static String normalizeUrl(String raw) {
    var url = raw.trim();
    if (url.isEmpty) {
      return defaultBaseUrl;
    }
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'http://$url';
    }
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  /// 从本地偏好读取后端地址、设备信息（启动时调用一次即可）。
  Future<void> load() async {
    try {
      final prefs = await DatabaseHelper.instance.getUserPreferences();
      _baseUrl = normalizeUrl('${prefs['backend_url'] ?? ''}');
      _deviceName = '${prefs['device_name'] ?? '我的手机'}';
      _deviceId = '${prefs['device_id'] ?? ''}';
      _lastSyncTime = '${prefs['last_sync_time'] ?? ''}';
      if (_deviceId.isEmpty) {
        _deviceId = await DatabaseHelper.instance.ensureDeviceId();
      }
    } catch (_) {
      // 数据库暂不可用时保持默认地址，不影响离线功能。
    }
    loaded = true;
  }

  /// 保存后端地址与设备名称，并确保设备标识存在。
  Future<void> saveSettings({
    required String baseUrl,
    String? deviceName,
  }) async {
    _baseUrl = normalizeUrl(baseUrl);
    if (deviceName != null && deviceName.trim().isNotEmpty) {
      _deviceName = deviceName.trim();
    }
    _deviceId = await DatabaseHelper.instance.ensureDeviceId();
    await DatabaseHelper.instance.saveUserPreferences(<String, dynamic>{
      'backend_url': _baseUrl,
      'device_name': _deviceName,
      'device_id': _deviceId,
    });
    loaded = true;
  }

  Future<void> _ensure() async {
    if (!loaded) {
      await load();
    }
    if (_deviceId.isEmpty) {
      _deviceId = await DatabaseHelper.instance.ensureDeviceId();
    }
  }

  // ---------------- 健康检查 ----------------

  Future<BackendHealth> checkHealth() async {
    await _ensure();
    try {
      final data = await _getJson('/health');
      final time = '${data['time'] ?? ''}';
      return BackendHealth(
        online: true,
        message: time.isEmpty ? '后端在线' : '后端在线（$time）',
        serverTime: time,
      );
    } on BackendException catch (e) {
      return BackendHealth(online: false, message: e.message);
    } catch (_) {
      return BackendHealth(online: false, message: offlineMessage);
    }
  }

  // ---------------- 同步 ----------------

  /// 上传本地全量快照（任务/步骤/材料/记账/文件/日志/主题）。
  Future<Map<String, dynamic>> uploadSnapshot({
    Map<String, dynamic>? themeConfig,
  }) async {
    await _ensure();
    final snapshot = await DatabaseHelper.instance.exportSnapshot();
    final logs = <Map<String, dynamic>>[];
    for (final row in snapshot['agent_logs'] as List<Map<String, dynamic>>) {
      logs.add(<String, dynamic>{
        'instruction': '${row['instruction'] ?? ''}',
        'tool_calls': _decodeList(row['tool_calls_json']),
        'result_summary': '${row['result_summary'] ?? ''}',
        'created_at': '${row['created_at'] ?? ''}',
      });
    }
    final result = await _postJson('/api/sync/upload', <String, dynamic>{
      'device_id': _deviceId,
      'device_name': _deviceName,
      'tasks': snapshot['tasks'],
      'steps': snapshot['steps'],
      'materials': snapshot['materials'],
      'ledgers': snapshot['ledgers'],
      'files': snapshot['files'],
      'agent_logs': logs,
      'theme_config': themeConfig ?? _localThemeConfig(),
    });
    final syncedAt = '${result['synced_at'] ?? ''}';
    if (syncedAt.isNotEmpty) {
      _lastSyncTime = syncedAt;
      await DatabaseHelper.instance
          .saveUserPreferences(<String, dynamic>{'last_sync_time': syncedAt});
    }
    return result;
  }

  /// 拉取后端快照原始数据。
  Future<Map<String, dynamic>> downloadSnapshot() async {
    await _ensure();
    return _getJson(
      '/api/sync/download?device_id=${Uri.encodeQueryComponent(_deviceId)}',
    );
  }

  /// 拉取并写回本地 SQLite，成功后触发首页刷新。
  Future<Map<String, int>> pullAndImport() async {
    final data = await downloadSnapshot();
    var total = 0;
    for (final key in <String>[
      'tasks',
      'steps',
      'materials',
      'ledgers',
      'files',
      'agent_logs',
    ]) {
      final value = data[key];
      if (value is List) {
        total += value.length;
      }
    }
    if (total == 0) {
      throw BackendException('后端暂无可拉取的数据，请先在 App 中“上传同步到后端”');
    }
    final counts = await DatabaseHelper.instance.importSnapshot(data);
    final theme = data['theme_config'];
    if (theme is Map && '${theme['theme_id'] ?? ''}'.isNotEmpty) {
      final themeId = '${theme['theme_id']}';
      await DatabaseHelper.instance.saveUserPreferences(<String, dynamic>{
        'theme_id': themeId,
        if (themeId == 'custom' && theme['primary_color'] != null)
          'custom_primary_color': '${theme['primary_color']}',
        if (themeId == 'custom' && theme['background_color'] != null)
          'custom_bg_color': '${theme['background_color']}',
      });
    }
    await ThemeController.instance.load();
    bumpDataVersion();
    return counts;
  }

  /// 记录一条智能体操作日志（失败抛出中文异常）。
  Future<void> sendAgentLog({
    required String instruction,
    required List<dynamic> tools,
    required String result,
  }) async {
    await _ensure();
    await _postJson('/api/agent/log', <String, dynamic>{
      'device_id': _deviceId,
      'instruction': instruction,
      'tools': tools,
      'result': result,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  // ---------------- 主题 ----------------

  Future<Map<String, dynamic>> fetchRemoteTheme() async {
    await _ensure();
    return _getJson('/api/theme');
  }

  Future<void> updateRemoteTheme({
    String? themeId,
    String? primaryColor,
    String? backgroundColor,
  }) async {
    await _ensure();
    final controller = ThemeController.instance;
    await _postJson('/api/theme', <String, dynamic>{
      'theme_id': themeId ?? controller.themeId,
      'primary_color': primaryColor ?? controller.customPrimary,
      'background_color': backgroundColor ?? controller.customBackground,
    });
  }

  // ---------------- 静默同步（不打断本地操作） ----------------

  Future<bool> syncSilently() async {
    try {
      await uploadSnapshot();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> pushThemeSilently() async {
    try {
      await updateRemoteTheme();
      return true;
    } catch (_) {
      return false;
    }
  }

  // ---------------- 内部工具 ----------------

  Map<String, dynamic> _localThemeConfig() {
    final controller = ThemeController.instance;
    return <String, dynamic>{
      'theme_id': controller.themeId,
      'primary_color': controller.customPrimary,
      'background_color': controller.customBackground,
      'background_image': controller.backgroundImage,
      'sticker_enabled': controller.stickerEnabled,
      'particle_enabled': controller.particleEnabled,
    };
  }

  List<dynamic> _decodeList(Object? raw) {
    if (raw is List) {
      return raw;
    }
    final text = '${raw ?? ''}'.trim();
    if (text.isEmpty) {
      return <dynamic>[];
    }
    try {
      final decoded = jsonDecode(text);
      return decoded is List ? decoded : <dynamic>[];
    } catch (_) {
      return <dynamic>[];
    }
  }

  Future<Map<String, dynamic>> _getJson(String path) async {
    final uri = Uri.parse('$_baseUrl$path');
    http.Response response;
    try {
      response = await http.get(uri).timeout(_timeout);
    } on TimeoutException {
      throw BackendException(offlineMessage);
    } on BackendException {
      rethrow;
    } catch (_) {
      throw BackendException(offlineMessage);
    }
    return _decode(response);
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> body,
  ) async {
    final uri = Uri.parse('$_baseUrl$path');
    http.Response response;
    try {
      response = await http
          .post(
            uri,
            headers: <String, String>{'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw BackendException(offlineMessage);
    } on BackendException {
      rethrow;
    } catch (_) {
      throw BackendException(offlineMessage);
    }
    return _decode(response);
  }

  Map<String, dynamic> _decode(http.Response response) {
    Map<String, dynamic>? data;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic>) {
        data = decoded;
      }
    } catch (_) {
      data = null;
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return data ?? <String, dynamic>{};
    }
    if (response.statusCode >= 500) {
      throw BackendException(offlineMessage);
    }
    final detail = data?['detail'];
    throw BackendException(
      detail is String && detail.isNotEmpty
          ? detail
          : '后端返回错误：${response.statusCode}',
    );
  }
}
