import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../database_helper.dart';
import '../theme/sen_theme.dart';
import '../theme/theme_controller.dart';
import '../widgets/screen_background.dart';
import '../widgets/sen_widgets.dart';

/// 设置页：打卡样式、视图颜色、作息与专注目标。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final TextEditingController _wakeController = TextEditingController();
  final TextEditingController _sleepController = TextEditingController();
  final TextEditingController _maxController = TextEditingController();
  final TextEditingController _bufferController = TextEditingController();
  final TextEditingController _focusController = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _error;
  String _doneStyle = DatabaseHelper.defaultDoneStyle;
  String _colorMode = DatabaseHelper.defaultColorMode;

  static const List<_Option> _doneStyles = <_Option>[
    _Option('gray', '打卡后变灰', '完成后文字变浅灰，安静退到背景'),
    _Option('strikethrough', '打卡后划横线', '完成后加删除线，一眼看清进度'),
    _Option('checkmark', '显示打卡标识', '完成后显示对勾徽标，保持清晰'),
  ];

  static const List<_Option> _colorModes = <_Option>[
    _Option('fixed', '固定颜色', '所有清单使用同一奶油绿'),
    _Option('detail', '按详情页设置', '与详情页分类色保持一致'),
    _Option('category', '按清单分类', '作业浅蓝 / 会议暖黄 / 生活浅紫'),
    _Option('priority', '按优先级', '高红粉 / 中暖黄 / 低浅绿'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _wakeController.dispose();
    _sleepController.dispose();
    _maxController.dispose();
    _bufferController.dispose();
    _focusController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final prefs = await DatabaseHelper.instance.getUserPreferences();
      if (!mounted) {
        return;
      }
      setState(() {
        _wakeController.text = '${prefs['wake_time'] ?? '07:30'}';
        _sleepController.text = '${prefs['sleep_time'] ?? '23:30'}';
        _maxController.text = '${prefs['max_tasks_per_day'] ?? 3}';
        _bufferController.text = '${prefs['buffer_minutes'] ?? 60}';
        _focusController.text = '${prefs['daily_focus_goal'] ?? 60}';
        _doneStyle = '${prefs['done_style'] ?? DatabaseHelper.defaultDoneStyle}';
        _colorMode = '${prefs['color_mode'] ?? DatabaseHelper.defaultColorMode}';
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

  bool _validClock(String value) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value.trim());
    if (match == null) {
      return false;
    }
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    return hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59;
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    if (!_validClock(_wakeController.text) ||
        !_validClock(_sleepController.text)) {
      senToast(context, '起床/睡觉时间格式应为 HH:mm，例如 07:30');
      return;
    }
    final maxTasks = int.tryParse(_maxController.text.trim()) ?? 0;
    final buffer = int.tryParse(_bufferController.text.trim()) ?? -1;
    final focusGoal = int.tryParse(_focusController.text.trim()) ?? 0;
    if (maxTasks <= 0 || buffer < 0 || focusGoal <= 0) {
      senToast(context, '每天事务数、缓冲分钟、专注目标需为有效数字');
      return;
    }
    setState(() => _saving = true);
    try {
      await ThemeController.instance.update(<String, dynamic>{
        'wake_time': _wakeController.text.trim(),
        'sleep_time': _sleepController.text.trim(),
        'max_tasks_per_day': maxTasks,
        'buffer_minutes': buffer,
        'daily_focus_goal': focusGoal,
        'done_style': _doneStyle,
        'color_mode': _colorMode,
      });
      bumpDataVersion();
      if (!mounted) {
        return;
      }
      setState(() => _saving = false);
      senToast(context, '设置已保存');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() => _saving = false);
      senToast(context, '保存失败：${senErrorText(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return NatureScaffold(
      asset: AppImages.settings,
      appBar: AppBar(title: const Text('设置')),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(SenMetrics.page),
        child: SenPulseLoading(text: '正在读取你的偏好…'),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(SenMetrics.page),
        child: SenErrorCard(title: '设置加载失败', message: _error!, onRetry: _load),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(SenMetrics.page),
      children: [
        StaggeredEntry(index: 0, child: _buildPreviewCard()),
        const SizedBox(height: SenMetrics.gap),
        StaggeredEntry(index: 1, child: _buildDoneStyleCard()),
        const SizedBox(height: SenMetrics.gap),
        StaggeredEntry(index: 2, child: _buildColorModeCard()),
        const SizedBox(height: SenMetrics.gap),
        StaggeredEntry(index: 3, child: _buildRhythmCard()),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          icon: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.check, size: 18),
          label: Text(_saving ? '正在保存…' : '保存设置'),
        ),
        const SizedBox(height: 28),
      ],
    );
  }

  /// 预览卡片：实时反映打卡样式与颜色模式。
  Widget _buildPreviewCard() {
    return SenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '效果预览',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: SenColors.textDark,
            ),
          ),
          const SizedBox(height: 12),
          AnimatedContainer(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: senTaskColor(
                mode: _colorMode,
                type: '作业',
                priority: '高',
              ).withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: SenColors.green,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(Icons.check, size: 12, color: Colors.white),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '高数 · 第三章作业',
                    style: _previewTextStyle(),
                  ),
                ),
                if (_doneStyle == 'checkmark')
                  const Icon(
                    Icons.verified_outlined,
                    size: 15,
                    color: SenColors.green,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            '左侧为已完成状态的效果，颜色随下方选择变化',
            style: TextStyle(fontSize: 11, color: SenColors.textMuted),
          ),
        ],
      ),
    );
  }

  TextStyle _previewTextStyle() {
    switch (_doneStyle) {
      case 'gray':
        return const TextStyle(
          fontSize: 12.5,
          color: SenColors.textMuted,
          fontWeight: FontWeight.w500,
        );
      case 'checkmark':
        return const TextStyle(
          fontSize: 12.5,
          color: SenColors.textBody,
          fontWeight: FontWeight.w500,
        );
      default:
        return const TextStyle(
          fontSize: 12.5,
          color: SenColors.textMuted,
          fontWeight: FontWeight.w500,
          decoration: TextDecoration.lineThrough,
        );
    }
  }

  Widget _buildDoneStyleCard() {
    return SenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '已打卡任务样式',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: SenColors.textDark,
            ),
          ),
          const SizedBox(height: 10),
          for (final option in _doneStyles)
            _buildOptionTile(
              option: option,
              selected: _doneStyle == option.value,
              onTap: () => setState(() => _doneStyle = option.value),
            ),
        ],
      ),
    );
  }

  Widget _buildColorModeCard() {
    return SenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '视图颜色选择',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: SenColors.textDark,
            ),
          ),
          const SizedBox(height: 10),
          for (final option in _colorModes)
            _buildOptionTile(
              option: option,
              selected: _colorMode == option.value,
              onTap: () => setState(() => _colorMode = option.value),
            ),
        ],
      ),
    );
  }

  Widget _buildOptionTile({
    required _Option option,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? SenColors.done.withValues(alpha: 0.7) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? SenColors.green : SenColors.line,
          ),
        ),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 19,
              height: 19,
              decoration: BoxDecoration(
                color: selected ? SenColors.green : Colors.transparent,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? SenColors.green : SenColors.textMuted,
                  width: 1.6,
                ),
              ),
              child: AnimatedScale(
                scale: selected ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: const Icon(Icons.check, size: 12, color: Colors.white),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    option.label,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: SenColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    option.description,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: SenColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRhythmCard() {
    return SenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '作息与目标',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: SenColors.textDark,
            ),
          ),
          const SizedBox(height: 12),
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
                  decoration: const InputDecoration(labelText: '间隔缓冲(分钟)'),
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
        ],
      ),
    );
  }
}

class _Option {
  const _Option(this.value, this.label, this.description);

  final String value;
  final String label;
  final String description;
}
