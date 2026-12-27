import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../database_helper.dart';
import '../services/ai_key_store.dart';
import '../services/ai_service.dart';
import '../services/backend_service.dart';
import '../services/sample_data_service.dart';
import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';
import '../widgets/fx.dart';
import '../widgets/screen_background.dart';
import '../widgets/sen_widgets.dart';
import 'agent_log_page.dart';

/// 后台管理：外观主题、打卡样式、偏好、数据与 AI 状态。
class AdminPage extends StatefulWidget {
  const AdminPage({super.key});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  static const List<String> _colorPresets = <String>[
    '#8FB996',
    '#4F6D9A',
    '#5E9E6B',
    '#9DB77F',
    '#C97B7B',
    '#B48EAD',
  ];

  static const List<String> _bgPresets = <String>[
    '#FAF7F2',
    '#F6F9FC',
    '#EDF6EA',
    '#FBF5EA',
    '#F3EDF9',
  ];

  /// 可选模型下拉项；数据库里存的历史值不在列表内时回退到第一项，避免下拉崩溃。
  static const List<String> _modelOptions = <String>[
    'qwen-turbo',
    'qwen-plus',
    'qwen-flash',
  ];

  final TextEditingController _wakeController = TextEditingController();
  final TextEditingController _sleepController = TextEditingController();
  final TextEditingController _maxController = TextEditingController();
  final TextEditingController _bufferController = TextEditingController();
  final TextEditingController _focusController = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _busy = false;
  String? _error;
  Map<String, int> _counts = <String, int>{};
  String _model = 'qwen-turbo';

  final TextEditingController _backendController = TextEditingController();
  final TextEditingController _deviceNameController = TextEditingController();
  final TextEditingController _apiKeyController = TextEditingController();
  bool? _backendOnline;
  bool _checkingBackend = false;
  bool _syncingBackend = false;
  String _backendMessage = '正在自动探测后端（云端首次唤醒约需 10~20 秒）…';
  String _lastSync = '';

  final AIService _aiService = AIService();
  bool _aiTesting = false;
  bool? _aiTestOk;
  String _aiTestMessage = '';

  @override
  void initState() {
    super.initState();
    _backendController.text = BackendService.instance.baseUrl;
    _deviceNameController.text = BackendService.instance.deviceName;
    _load();
    // 后台自动探测后端地址，成功后自动填入，用户无需手动填。
    unawaited(_autoDiscoverBackend());
  }

  Future<void> _autoDiscoverBackend() async {
    // 先尝试已存地址的健康检查 —— 如果存的就是可用的，无需再扫候选。
    try {
      final health = await BackendService.instance.checkHealth();
      if (health.online && mounted) {
        setState(() {
          _backendOnline = true;
          _backendMessage = health.message;
          _backendController.text = BackendService.instance.baseUrl;
        });
        return;
      }
    } catch (_) {
      // 存的地址也不通，继续自动探测。
    }
    final discovered = await BackendService.instance.autoDiscover();
    if (!mounted) {
      return;
    }
    if (discovered != null) {
      setState(() {
        _backendOnline = true;
        _backendMessage = '已自动发现后端 · $discovered';
        _backendController.text = discovered;
      });
    } else {
      setState(() {
        _backendOnline = false;
        _backendMessage = '未发现后端 · 已使用本地离线模式（可手动填写）';
      });
    }
  }

  @override
  void dispose() {
    _wakeController.dispose();
    _sleepController.dispose();
    _maxController.dispose();
    _bufferController.dispose();
    _focusController.dispose();
    _backendController.dispose();
    _deviceNameController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  bool get _keyConfigured => AiKeyStore.configured;

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final prefs = await DatabaseHelper.instance.getUserPreferences();
      final counts = await DatabaseHelper.instance.tableCounts();
      _apiKeyController.text = AiKeyStore.stored;
      if (!mounted) {
        return;
      }
      setState(() {
        _wakeController.text = '${prefs['wake_time'] ?? '07:30'}';
        _sleepController.text = '${prefs['sleep_time'] ?? '23:30'}';
        _maxController.text = '${prefs['max_tasks_per_day'] ?? 3}';
        _bufferController.text = '${prefs['buffer_minutes'] ?? 60}';
        _focusController.text = '${prefs['daily_focus_goal'] ?? 60}';
        final savedModel = '${prefs['ai_model'] ?? 'qwen-turbo'}'.trim();
        _model = _modelOptions.contains(savedModel)
            ? savedModel
            : _modelOptions.first;
        _backendController.text = '${prefs['backend_url'] ?? BackendService.defaultBaseUrl}';
        _deviceNameController.text = '${prefs['device_name'] ?? '我的手机'}';
        _lastSync = '${prefs['last_sync_time'] ?? ''}';
        _counts = counts;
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

  Future<void> _update(Map<String, dynamic> patch, String message) async {
    setState(() => _saving = true);
    try {
      await ThemeController.instance.update(patch);
      const themeKeys = <String>{
        'theme_id',
        'custom_primary_color',
        'custom_bg_color',
        'background_image',
        'sticker_enabled',
        'particle_enabled',
        'shake_enabled',
        'press_3d_enabled',
      };
      if (patch.keys.any(themeKeys.contains)) {
        unawaited(BackendService.instance.pushThemeSilently());
      }
      bumpDataVersion();
      if (!mounted) {
        return;
      }
      setState(() => _saving = false);
      senToast(context, message);
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() => _saving = false);
      senToast(context, '保存失败：${senErrorText(e)}');
    }
  }

  Future<void> _savePreferences() async {
    if (!_validClock(_wakeController.text) || !_validClock(_sleepController.text)) {
      senToast(context, '起床/睡觉时间格式应为 HH:mm，例如 07:30');
      return;
    }
    final maxTasks = int.tryParse(_maxController.text.trim()) ?? 0;
    final buffer = int.tryParse(_bufferController.text.trim()) ?? -1;
    final focusGoal = int.tryParse(_focusController.text.trim()) ?? 0;
    if (maxTasks <= 0 || buffer < 0 || focusGoal <= 0) {
      senToast(context, '事务数、缓冲、专注目标需为有效数字');
      return;
    }
    await _update(<String, dynamic>{
      'wake_time': _wakeController.text.trim(),
      'sleep_time': _sleepController.text.trim(),
      'max_tasks_per_day': maxTasks,
      'buffer_minutes': buffer,
      'daily_focus_goal': focusGoal,
      'ai_model': _model,
    }, '偏好已保存');
  }

  bool _validClock(String value) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value.trim());
    if (match == null) {
      return false;
    }
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    return hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59;
  }

  Future<void> _clearLogs() async {
    final confirmed = await _confirm('清空智能体日志', '将删除全部 agent_logs 记录，已创建事务不受影响。');
    if (!confirmed) {
      return;
    }
    setState(() => _busy = true);
    try {
      await DatabaseHelper.instance.clearAgentLogs();
      bumpDataVersion();
      await _load();
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      senToast(context, '日志已清空');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      senToast(context, '清空失败：${senErrorText(e)}');
    }
  }

  Future<void> _loadSample() async {
    setState(() => _busy = true);
    try {
      await SampleDataService.load();
      bumpDataVersion();
      await _load();
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      senToast(context, '示例数据已加载');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      senToast(context, '加载示例失败：${senErrorText(e)}');
    }
  }

  Future<void> _clearData() async {
    final confirmed = await _confirm(
      '清空全部数据',
      '将删除事务、步骤、材料、记账、倒计时、专注、归档与日志记录（偏好与主题保留），此操作不可恢复。',
    );
    if (!confirmed) {
      return;
    }
    setState(() => _busy = true);
    try {
      await DatabaseHelper.instance.clearAllData();
      bumpDataVersion();
      await _load();
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      senToast(context, '数据已清空');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      senToast(context, '清空失败：${senErrorText(e)}');
    }
  }

  Future<bool> _confirm(String title, String message) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: ThemeController.instance.palette.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    return result == true && mounted;
  }

  Future<void> _saveApiKey() async {
    final key = _apiKeyController.text.trim();
    if (key.isNotEmpty && key.length < 12) {
      senToast(context, '密钥格式看起来不对，请检查后重试');
      return;
    }
    try {
      await DatabaseHelper.instance.saveUserPreferences(<String, dynamic>{
        'ai_api_key': key,
      });
      AiKeyStore.load(key);
      if (!mounted) {
        return;
      }
      setState(() => _apiKeyController.text = key);
      senToast(context, key.isEmpty ? '已清除，回退到 secrets.dart 中的密钥' : '密钥已保存，立即生效');
    } catch (e) {
      if (!mounted) {
        return;
      }
      senToast(context, '保存密钥失败：${senErrorText(e)}');
    }
  }

  void _showKeyHelp() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: ThemeController.instance.palette.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('AI 密钥怎么用'),
        content: const Text(
          '优先级：App 内填写的密钥 > lib/secrets.dart 中的密钥。\n\n'
          '在上方输入框粘贴 sk- 开头的千问 Key，点“保存密钥”即可立即生效，无需重新打包。\n'
          '点“清除密钥”会删除本地保存的 Key 并回退到 secrets.dart。\n\n'
          '密钥仅保存在本机 SQLite 的 user_preferences.ai_api_key，界面不显示明文，也不会写入日志。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  /// 真实请求一次百炼，把密钥/模型/额度问题一次性暴露出来。
  Future<void> _testAi() async {
    if (_aiTesting) {
      return;
    }
    setState(() {
      _aiTesting = true;
      _aiTestOk = null;
      _aiTestMessage = '正在请求阿里云百炼，请稍候…';
    });
    try {
      final reply = await _aiService.testConnection();
      if (!mounted) {
        return;
      }
      setState(() {
        _aiTesting = false;
        _aiTestOk = true;
        _aiTestMessage =
            '连接正常 · 模型 ${ThemeController.instance.aiModel} 回复：$reply';
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _aiTesting = false;
        _aiTestOk = false;
        _aiTestMessage = senErrorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return NatureScaffold(
      asset: AppImages.admin,
      appBar: AppBar(title: const Text('后台管理')),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: SenPulseLoading(text: '正在读取后台设置…'),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: SenErrorCard(title: '后台加载失败', message: _error!, onRetry: _load),
      );
    }
    final controller = ThemeController.instance;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        StaggeredEntry(index: 0, child: _buildAiStatus()),
        const SizedBox(height: 16),
        StaggeredEntry(index: 1, child: _buildThemeSection(controller)),
        const SizedBox(height: 16),
        StaggeredEntry(index: 2, child: _buildCustomColors(controller)),
        const SizedBox(height: 16),
        StaggeredEntry(index: 3, child: _buildBackgroundSection(controller)),
        const SizedBox(height: 16),
        StaggeredEntry(index: 4, child: _buildFxSwitches(controller)),
        const SizedBox(height: 16),
        StaggeredEntry(index: 5, child: _buildDoneStyleSection(controller)),
        const SizedBox(height: 16),
        StaggeredEntry(index: 6, child: _buildColorModeSection(controller)),
        const SizedBox(height: 16),
        StaggeredEntry(index: 7, child: _buildPreferenceSection()),
        const SizedBox(height: 16),
        StaggeredEntry(index: 8, child: _buildBackendSection()),
        const SizedBox(height: 16),
        StaggeredEntry(index: 9, child: _buildDataSection()),
        const SizedBox(height: 28),
      ],
    );
  }

  // ---------------- 后端服务与同步 ----------------

  Future<void> _saveBackendSettings({bool quiet = false}) async {
    try {
      await BackendService.instance.saveSettings(
        baseUrl: _backendController.text,
        deviceName: _deviceNameController.text,
      );
      _backendController.text = BackendService.instance.baseUrl;
      if (!mounted) {
        return;
      }
      setState(() {});
      if (!quiet) {
        senToast(context, '后端地址已保存：${BackendService.instance.baseUrl}');
      }
    } catch (e) {
      if (!mounted) {
        return;
      }
      senToast(context, '保存后端地址失败：${senErrorText(e)}');
    }
  }

  Future<void> _testBackend() async {
    if (_checkingBackend) {
      return;
    }
    setState(() {
      _checkingBackend = true;
      _backendMessage = '正在连接后端…';
    });
    try {
      await BackendService.instance.saveSettings(
        baseUrl: _backendController.text,
        deviceName: _deviceNameController.text,
      );
      final health = await BackendService.instance.checkHealth();
      if (!mounted) {
        return;
      }
      setState(() {
        _checkingBackend = false;
        _backendOnline = health.online;
        _backendMessage = health.message;
      });
      senToast(context, health.message);
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _checkingBackend = false;
        _backendOnline = false;
        _backendMessage = BackendService.offlineMessage;
      });
      senToast(context, senErrorText(e));
    }
  }

  Future<void> _uploadToBackend() async {
    if (_syncingBackend) {
      return;
    }
    setState(() {
      _syncingBackend = true;
      _backendMessage = '正在上传本地数据…';
    });
    try {
      await _saveBackendSettings(quiet: true);
      final result = await BackendService.instance.uploadSnapshot();
      final counts = result['counts'];
      final summary = counts is Map
          ? '任务 ${counts['tasks'] ?? 0} · 步骤 ${counts['steps'] ?? 0} · 记账 ${counts['ledgers'] ?? 0}'
          : '已完成';
      if (!mounted) {
        return;
      }
      setState(() {
        _syncingBackend = false;
        _backendOnline = true;
        _lastSync = BackendService.instance.lastSyncTime;
        _backendMessage = '已同步到后端';
      });
      senToast(context, '已同步到后端：$summary');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _syncingBackend = false;
        _backendOnline = false;
        _backendMessage = BackendService.offlineMessage;
      });
      senToast(context, e is BackendException ? e.message : '上传失败：${senErrorText(e)}');
    }
  }

  Future<void> _pullFromBackend() async {
    if (_syncingBackend) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: ThemeController.instance.palette.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('从后端拉取数据'),
        content: const Text('将用后端快照覆盖本地事务、步骤、材料、记账、归档与日志，本地偏好与主题设置保留。确定继续吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('拉取'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() {
      _syncingBackend = true;
      _backendMessage = '正在拉取后端数据…';
    });
    try {
      await _saveBackendSettings(quiet: true);
      final counts = await BackendService.instance.pullAndImport();
      if (!mounted) {
        return;
      }
      setState(() {
        _syncingBackend = false;
        _backendOnline = true;
        _backendMessage = '已从后端恢复本地数据';
      });
      await _load();
      if (!mounted) {
        return;
      }
      senToast(
        context,
        '已拉取：任务 ${counts['tasks'] ?? 0} · 步骤 ${counts['steps'] ?? 0} · 记账 ${counts['ledgers'] ?? 0}',
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _syncingBackend = false;
        _backendOnline = false;
        _backendMessage = BackendService.offlineMessage;
      });
      senToast(
        context,
        e is BackendException ? e.message : '拉取失败：${senErrorText(e)}',
      );
    }
  }

  Widget _buildBackendSection() {
    final palette = ThemeController.instance.palette;
    return SectionBox(
      title: '后端服务与同步管理',
      icon: Icons.cloud_sync_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _BreathingDot(
                online: _backendOnline,
                color: _backendOnline == true
                    ? palette.primary
                    : (_backendOnline == false
                        ? const Color(0xFFC97B7B)
                        : palette.textMuted),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _backendOnline == null
                      ? '后端状态未检测'
                      : (_backendOnline!
                          ? (_backendMessage.isEmpty ? '后端在线' : _backendMessage)
                          : BackendService.offlineMessage),
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: palette.textBody,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _backendController,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: '后端地址',
              hintText: 'http://10.0.2.2:8000 或 http://192.168.x.x:8000',
              prefixIcon: Icon(Icons.link, size: 18),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _deviceNameController,
            decoration: const InputDecoration(
              labelText: '设备名称',
              hintText: '我的手机',
              prefixIcon: Icon(Icons.phone_android, size: 18),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Bouncy3DButton(
                onTap: _checkingBackend ? null : _testBackend,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                radius: 12,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_checkingBackend)
                      const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      const Icon(Icons.wifi_tethering, size: 15),
                    const SizedBox(width: 5),
                    const Text('测试连接', style: TextStyle(fontSize: 12.5)),
                  ],
                ),
              ),
              Bouncy3DButton(
                onTap: _syncingBackend ? null : _uploadToBackend,
                color: palette.warm,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                radius: 12,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_upload_outlined, size: 15),
                    const SizedBox(width: 5),
                    Text(
                      _syncingBackend ? '同步中…' : '上传同步到后端',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              Bouncy3DButton(
                onTap: _syncingBackend ? null : _pullFromBackend,
                color: palette.sky,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                radius: 12,
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.cloud_download_outlined, size: 15),
                    SizedBox(width: 5),
                    Text('从后端拉取数据', style: TextStyle(fontSize: 12.5)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _lastSync.isEmpty ? '上次同步：暂无记录' : '上次同步：$_lastSync',
            style: TextStyle(fontSize: 11.5, color: palette.textMuted),
          ),
          const SizedBox(height: 4),
          Text(
            '设备标识：${BackendService.instance.deviceId.isEmpty ? '生成中…' : BackendService.instance.deviceId}',
            style: TextStyle(fontSize: 11, color: palette.textMuted),
          ),
          const SizedBox(height: 4),
          Text(
            '连接方式：\n'
            '① 模拟器 → http://10.0.2.2:8000\n'
            '② 真机 USB（推荐）→ 电脑执行 adb reverse tcp:8000 tcp:8000 后填 http://127.0.0.1:8000\n'
            '③ 同一 Wi-Fi/热点 → http://电脑局域网IP:8000\n'
            '后端不可用时全部功能仍走本地 SQLite。',
            style: TextStyle(fontSize: 11, height: 1.5, color: palette.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildAiStatus() {
    final palette = ThemeController.instance.palette;
    return SectionBox(
      title: 'AI 状态',
      icon: Icons.smart_toy_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: _keyConfigured ? palette.primary : palette.urgent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _keyConfigured ? 'AI密钥已配置' : 'AI密钥未配置',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: palette.textDark,
                ),
              ),
              const Spacer(),
              SenTag(text: _model, color: palette.done),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _keyConfigured
                ? '当前模型 $_model。密钥来源：App 内填写优先，其次 secrets.dart；界面不显示明文。'
                : '未配置时 AI 功能会提示“未配置AI密钥，请在后台管理「AI 状态」里填写”。',
            style: TextStyle(fontSize: 11.5, height: 1.6, color: palette.textBody),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _apiKeyController,
            obscureText: true,
            decoration: InputDecoration(
              labelText: '千问 API Key（sk- 开头）',
              hintText: '粘贴后点右侧保存即可生效',
              prefixIcon: const Icon(Icons.key_outlined, size: 18),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _saveApiKey,
                  icon: const Icon(Icons.check, size: 17),
                  label: const Text('保存密钥'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: () {
                  _apiKeyController.clear();
                  _saveApiKey();
                },
                child: const Text('清除密钥'),
              ),
              IconButton(
                onPressed: _showKeyHelp,
                icon: const Icon(Icons.help_outline, size: 18),
                tooltip: '密钥说明',
              ),
            ],
          ),
          const SizedBox(height: 10),
          Bouncy3DButton(
            expand: true,
            particles: false,
            onTap: _aiTesting ? null : _testAi,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_aiTesting)
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  const Icon(Icons.network_check, size: 17),
                const SizedBox(width: 8),
                Text(_aiTesting ? '正在测试…' : '测试 AI 连接'),
              ],
            ),
          ),
          if (_aiTestMessage.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: (_aiTestOk == false ? palette.urgent : palette.primary)
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _aiTestMessage,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.55,
                  color: _aiTestOk == false ? palette.urgent : palette.textDark,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildThemeSection(ThemeController controller) {
    final palette = controller.palette;
    final options = <AppPalette>[
      ...AppThemeCatalog.presets,
      controller.paletteOf(
        id: AppThemeId.custom,
        primaryHex: controller.customPrimary,
        bgHex: controller.customBackground,
      ),
    ];
    return SectionBox(
      title: '外观主题',
      icon: Icons.palette_outlined,
      child: Column(
        children: [
          for (final option in options)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildThemeTile(option, controller),
            ),
          Text(
            '切换后全应用立即生效，无需重启',
            style: TextStyle(fontSize: 10.5, color: palette.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildThemeTile(AppPalette option, ThemeController controller) {
    final selected = controller.themeId == option.id;
    return Bouncy3DButton(
      color: selected ? option.primary : controller.palette.card,
      onTap: () => _update(
        <String, dynamic>{'theme_id': option.id},
        '已切换到${option.label}',
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      expand: true,
      particles: false,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: <Color>[option.gradientStart, option.gradientEnd],
              ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withValues(alpha: 0.6)),
            ),
            child: Center(
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: option.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  option.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : controller.palette.textDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  option.description,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: selected
                        ? Colors.white.withValues(alpha: 0.85)
                        : controller.palette.textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (selected)
            const Icon(Icons.check_circle, size: 20, color: Colors.white)
          else
            Icon(
              Icons.circle_outlined,
              size: 20,
              color: controller.palette.textMuted,
            ),
        ],
      ),
    );
  }

  Widget _buildCustomColors(ThemeController controller) {
    final palette = controller.palette;
    return SectionBox(
      title: '自定义配色',
      icon: Icons.colorize_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '主色（点击后自动切到自定义主题）',
            style: TextStyle(fontSize: 11.5, color: palette.textBody),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final hex in _colorPresets)
                _buildColorDot(
                  hex: hex,
                  selected: controller.customPrimary.toUpperCase() == hex,
                  onTap: () => _update(<String, dynamic>{
                    'theme_id': AppThemeId.custom,
                    'custom_primary_color': hex,
                  }, '主色已更新'),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '背景色',
            style: TextStyle(fontSize: 11.5, color: palette.textBody),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final hex in _bgPresets)
                _buildColorDot(
                  hex: hex,
                  selected: controller.customBackground.toUpperCase() == hex,
                  onTap: () => _update(<String, dynamic>{
                    'theme_id': AppThemeId.custom,
                    'custom_bg_color': hex,
                  }, '背景色已更新'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '当前：主色 ${controller.customPrimary} · 背景 ${controller.customBackground}',
            style: TextStyle(fontSize: 10.5, color: palette.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildColorDot({
    required String hex,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final palette = ThemeController.instance.palette;
    final color = hexToColor(hex, palette.primary);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? palette.textDark : Colors.white,
            width: selected ? 3 : 2,
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: palette.shadow,
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: selected
            ? Icon(Icons.check, size: 18, color: palette.textDark)
            : null,
      ),
    );
  }

  Widget _buildBackgroundSection(ThemeController controller) {
    final palette = controller.palette;
    return SectionBox(
      title: '背景图',
      icon: Icons.image_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final option in AppBackgroundOption.all)
                _buildBackgroundTile(option, controller),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '素材缺失时会自动降级为主题渐变 + 手绘小猫/叶片，不会报错。',
            style: TextStyle(fontSize: 10.5, height: 1.5, color: palette.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildBackgroundTile(
    AppBackgroundOption option,
    ThemeController controller,
  ) {
    final palette = controller.palette;
    final selected = controller.backgroundImage == option.value;
    return GestureDetector(
      onTap: () => _update(<String, dynamic>{
        'background_image': option.value,
      }, '背景已切换为${option.label}'),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        width: 96,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: selected ? palette.done : palette.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? palette.primary : palette.line,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                height: 54,
                width: double.infinity,
                child: option.asset.isEmpty
                    ? Container(
                        color: palette.background,
                        child: Icon(
                          Icons.block,
                          size: 20,
                          color: palette.textMuted,
                        ),
                      )
                    : Image.asset(
                        option.asset,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => Container(
                          color: palette.gradientEnd,
                          child: Icon(
                            Icons.image_not_supported_outlined,
                            size: 20,
                            color: palette.textMuted,
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              option.label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: palette.textDark,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFxSwitches(ThemeController controller) {
    return SectionBox(
      title: '动效开关',
      icon: Icons.auto_awesome_outlined,
      child: Column(
        children: [
          _buildSwitch(
            label: '贴纸装饰',
            value: controller.stickerEnabled,
            onChanged: (value) => _update(
              <String, dynamic>{'sticker_enabled': value ? 1 : 0},
              value ? '已开启贴纸' : '已关闭贴纸',
            ),
          ),
          _buildSwitch(
            label: '点击小花粒子',
            value: controller.particleEnabled,
            onChanged: (value) => _update(
              <String, dynamic>{'particle_enabled': value ? 1 : 0},
              value ? '已开启粒子' : '已关闭粒子',
            ),
          ),
          _buildSwitch(
            label: '按钮抖动反馈',
            value: controller.shakeEnabled,
            onChanged: (value) => _update(
              <String, dynamic>{'shake_enabled': value ? 1 : 0},
              value ? '已开启抖动' : '已关闭抖动',
            ),
          ),
          _buildSwitch(
            label: '3D 按压',
            value: controller.press3dEnabled,
            onChanged: (value) => _update(
              <String, dynamic>{'press_3d_enabled': value ? 1 : 0},
              value ? '已开启3D按压' : '已关闭3D按压',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSwitch({
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final palette = ThemeController.instance.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 12.5, color: palette.textBody),
            ),
          ),
          GestureDetector(
            onTap: () => onChanged(!value),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              width: 44,
              height: 25,
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                color: value
                    ? palette.primary
                    : palette.line,
                borderRadius: BorderRadius.circular(13),
              ),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                alignment:
                    value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDoneStyleSection(ThemeController controller) {
    const options = <List<String>>[
      <String>['gray', '打卡后变灰'],
      <String>['strikethrough', '打卡后划横线'],
      <String>['checkmark', '显示打卡标识'],
    ];
    final palette = controller.palette;
    return SectionBox(
      title: '打卡样式',
      icon: Icons.check_circle_outline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final option in options)
            _buildOptionRow(
              label: option[1],
              selected: controller.doneStyle == option[0],
              onTap: () => _update(
                <String, dynamic>{'done_style': option[0]},
                '打卡样式已更新',
              ),
            ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.done.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.check_circle, size: 17, color: palette.primaryDark),
                const SizedBox(width: 8),
                Text(
                  '高数 · 第三章作业',
                  style: _previewStyle(controller.doneStyle, palette),
                ),
                const Spacer(),
                if (controller.doneStyle == 'checkmark')
                  Icon(
                    Icons.verified_outlined,
                    size: 15,
                    color: palette.primaryDark,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  TextStyle _previewStyle(String doneStyle, AppPalette palette) {
    switch (doneStyle) {
      case 'gray':
        return TextStyle(fontSize: 12, color: palette.textMuted);
      case 'checkmark':
        return TextStyle(fontSize: 12, color: palette.textBody);
      default:
        return TextStyle(
          fontSize: 12,
          color: palette.textMuted,
          decoration: TextDecoration.lineThrough,
        );
    }
  }

  Widget _buildColorModeSection(ThemeController controller) {
    const options = <List<String>>[
      <String>['fixed', '固定颜色'],
      <String>['category', '按清单分类'],
      <String>['priority', '按优先级'],
      <String>['detail', '按详情页设置'],
    ];
    return SectionBox(
      title: '视图颜色',
      icon: Icons.gradient_outlined,
      child: Column(
        children: [
          for (final option in options)
            _buildOptionRow(
              label: option[1],
              selected: controller.colorMode == option[0],
              onTap: () => _update(
                <String, dynamic>{'color_mode': option[0]},
                '视图颜色已更新',
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildOptionRow({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final palette = ThemeController.instance.palette;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? palette.done.withValues(alpha: 0.65) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? palette.primary : palette.line),
        ),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: selected ? palette.primary : Colors.transparent,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? palette.primary : palette.textMuted,
                  width: 1.5,
                ),
              ),
              child: AnimatedScale(
                scale: selected ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: const Icon(Icons.check, size: 12, color: Colors.white),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: palette.textDark,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreferenceSection() {
    final palette = ThemeController.instance.palette;
    return SectionBox(
      title: '偏好设置',
      icon: Icons.tune,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _wakeController,
                  decoration: const InputDecoration(labelText: '起床 HH:mm'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _sleepController,
                  decoration: const InputDecoration(labelText: '睡觉 HH:mm'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _maxController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: '每天最多事务'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _bufferController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: '缓冲(分钟)'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _focusController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: '每日专注目标(分钟)'),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _model,
            decoration: const InputDecoration(labelText: 'AI 模型'),
            items: _modelOptions
                .map(
                  (model) => DropdownMenuItem<String>(
                    value: model,
                    child: Text(model),
                  ),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) {
                setState(() => _model = value);
              }
            },
          ),
          const SizedBox(height: 12),
          Bouncy3DButton(
            expand: true,
            onTap: _saving ? null : _savePreferences,
            child: Text(_saving ? '正在保存…' : '保存偏好设置'),
          ),
          const SizedBox(height: 6),
          Text(
            '偏好会立即影响冲突检测、专注目标与智能体提示',
            style: TextStyle(fontSize: 10.5, color: palette.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildDataSection() {
    final palette = ThemeController.instance.palette;
    const labels = <String, String>{
      'homework_tasks': '事务',
      'task_steps': '步骤',
      'task_materials': '材料',
      'file_records': '归档',
      'ledger_records': '记账',
      'countdown_events': '倒计时',
      'focus_records': '专注',
      'agent_logs': '日志',
      'undo_records': '撤销',
    };
    return SectionBox(
      title: '数据与智能体',
      icon: Icons.storage_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in labels.entries)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: palette.done.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${entry.value} ${_counts[entry.key] ?? 0}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: palette.textDark,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AgentLogPage(),
                          ),
                        );
                        if (mounted) {
                          await _load();
                        }
                      },
                icon: const Icon(Icons.receipt_long_outlined, size: 16),
                label: const Text('查看日志'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _clearLogs,
                icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                label: const Text('清空日志'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _loadSample,
                icon: const Icon(Icons.lightbulb_outline, size: 16),
                label: const Text('加载示例数据'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _clearData,
                icon: const Icon(Icons.cleaning_services_outlined, size: 16),
                label: const Text('清空全部数据'),
              ),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () async {
                        await ThemeController.instance.resetTheme();
                        await _load();
                        if (!mounted) {
                          return;
                        }
                        senToast(context, '主题已恢复默认');
                      },
                icon: const Icon(Icons.settings_backup_restore, size: 16),
                label: const Text('重置主题'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '清空操作只影响业务数据，保留偏好与主题；数据库版本 v4，旧数据自动迁移。',
            style: TextStyle(fontSize: 10.5, height: 1.5, color: palette.textMuted),
          ),
        ],
      ),
    );
  }
}

/// 呼吸状态圆点：在线时缓慢放大缩小，离线时保持静止。
class _BreathingDot extends StatefulWidget {
  const _BreathingDot({required this.online, required this.color});

  final bool? online;
  final Color color;

  @override
  State<_BreathingDot> createState() => _BreathingDotState();
}

class _BreathingDotState extends State<_BreathingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final breathe = widget.online == true;
    return SizedBox(
      width: 14,
      height: 14,
      child: Center(
        child: FadeTransition(
          opacity: breathe
              ? Tween<double>(begin: 0.45, end: 1).animate(
                  CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
                )
              : const AlwaysStoppedAnimation<double>(1),
          child: Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: widget.color,
              shape: BoxShape.circle,
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: widget.color.withValues(alpha: 0.45),
                  blurRadius: breathe ? 8 : 0,
                  spreadRadius: breathe ? 2 : 0,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
