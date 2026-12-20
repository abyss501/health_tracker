import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../database_helper.dart';
import '../services/ai_service.dart';
import '../theme/sen_theme.dart';
import '../theme/theme_controller.dart';
import '../widgets/fx.dart';
import '../widgets/fx_effects.dart';
import '../widgets/sen_art.dart';
import '../widgets/screen_background.dart';
import '../widgets/sen_widgets.dart';
import 'add_homework_page.dart';

/// 事务详情：信息、材料核对、进度步骤、AI 拆解与 Agent 提醒。
class HomeworkDetailPage extends StatefulWidget {
  const HomeworkDetailPage({super.key, required this.taskId});

  final int taskId;

  @override
  State<HomeworkDetailPage> createState() => _HomeworkDetailPageState();
}

class _DetailData {
  _DetailData({
    required this.task,
    required this.materials,
    required this.steps,
    required this.prefs,
  });

  final Map<String, dynamic> task;
  final List<Map<String, dynamic>> materials;
  final List<Map<String, dynamic>> steps;
  final Map<String, dynamic> prefs;

  String get doneStyle => '${prefs['done_style'] ?? 'strikethrough'}';
}

class _HomeworkDetailPageState extends State<HomeworkDetailPage> {
  final AIService _aiService = AIService();
  final TextEditingController _materialController = TextEditingController();

  _DetailData? _data;
  bool _loading = true;
  bool _splitting = false;
  bool _hideAgentTip = false;
  String? _loadError;
  String? _splitError;
  String? _materialError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _materialController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    try {
      final task = await DatabaseHelper.instance.queryTaskById(widget.taskId);
      if (task == null) {
        throw Exception('任务不存在或已被删除');
      }
      final materials =
          await DatabaseHelper.instance.queryMaterialsByTask(widget.taskId);
      final steps =
          await DatabaseHelper.instance.queryStepsByTask(widget.taskId);
      final prefs = await DatabaseHelper.instance.getUserPreferences();
      if (!mounted) {
        return;
      }
      setState(() {
        _data = _DetailData(
          task: task,
          materials: materials,
          steps: steps,
          prefs: prefs,
        );
        _loading = false;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _loadError = senErrorText(e);
      });
    }
  }

  Future<void> _aiSplit() async {
    if (_splitting || _data == null) {
      return;
    }
    setState(() {
      _splitting = true;
      _splitError = null;
    });
    try {
      final newSteps = await _aiService.splitSteps(_data!.task);
      final doneCount =
          _data!.steps.where((s) => (s['is_done'] as num? ?? 0) == 1).length;
      await DatabaseHelper.instance.deleteUnfinishedStepsByTask(widget.taskId);
      final createdAt = DateTime.now().toIso8601String();
      for (var i = 0; i < newSteps.length; i++) {
        await DatabaseHelper.instance.insertStep(<String, dynamic>{
          'task_id': widget.taskId,
          'step_title': newSteps[i],
          'is_done': 0,
          'sort_order': doneCount + i + 1,
          'created_at': createdAt,
        });
      }
      bumpDataVersion();
      if (!mounted) {
        return;
      }
      setState(() {
        _splitting = false;
        _hideAgentTip = true;
      });
      await _load();
      if (!mounted) {
        return;
      }
      senToast(context, 'AI 已生成 ${newSteps.length} 个新步骤');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _splitting = false;
        _splitError = senErrorText(e);
      });
    }
  }

  Future<void> _toggleMaterial(Map<String, dynamic> material) async {
    final ready = (material['is_ready'] as num? ?? 0) == 1;
    try {
      await DatabaseHelper.instance
          .updateMaterialReady((material['id'] as num).toInt(), !ready);
      bumpDataVersion();
      await _load();
    } catch (e) {
      if (!mounted) {
        return;
      }
      senToast(context, '更新材料状态失败：${senErrorText(e)}');
    }
  }

  Future<void> _addMaterial() async {
    final text = _materialController.text.trim();
    if (text.isEmpty) {
      senToast(context, '请输入材料名称');
      return;
    }
    try {
      await DatabaseHelper.instance.insertMaterial(<String, dynamic>{
        'task_id': widget.taskId,
        'material_name': text,
        'is_ready': 0,
        'created_at': DateTime.now().toIso8601String(),
      });
      _materialController.clear();
      bumpDataVersion();
      await _load();
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() => _materialError = '添加材料失败：${senErrorText(e)}');
    }
  }

  Future<void> _toggleStep(Map<String, dynamic> step) async {
    final done = (step['is_done'] as num? ?? 0) == 1;
    try {
      await DatabaseHelper.instance
          .updateStepDone((step['id'] as num).toInt(), !done);
      bumpDataVersion();
      await _load();
    } catch (e) {
      if (!mounted) {
        return;
      }
      senToast(context, '更新步骤失败：${senErrorText(e)}');
    }
  }

  Future<void> _toggleStatus() async {
    final task = _data?.task;
    if (task == null) {
      return;
    }
    final done = task['status'] == DatabaseHelper.statusDone;
    try {
      await DatabaseHelper.instance.updateTask(
        (task['id'] as num).toInt(),
        <String, dynamic>{
          'status': done
              ? DatabaseHelper.statusInProgress
              : DatabaseHelper.statusDone,
        },
      );
      bumpDataVersion();
      await _load();
    } catch (e) {
      if (!mounted) {
        return;
      }
      senToast(context, '更新状态失败：${senErrorText(e)}');
    }
  }

  Future<void> _deleteTask() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: SenColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SenMetrics.radius),
        ),
        title: const Text('删除事务'),
        content: const Text('确定删除吗？其步骤与材料清单会一并删除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD98A8A)),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    try {
      await DatabaseHelper.instance.deleteTask(widget.taskId);
      bumpDataVersion();
      if (!mounted) {
        return;
      }
      senToast(context, '已删除事务');
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) {
        return;
      }
      senToast(context, '删除失败：${senErrorText(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return NatureScaffold(
      asset: AppImages.detail,
      appBar: AppBar(
        title: const Text('事务详情'),
        actions: [
          if (_data != null)
            IconButton(
              tooltip: '编辑',
              onPressed: () async {
                await Navigator.of(context).push(
                  senRoute<void>(
                    AddHomeworkPage(task: _data!.task),
                  ),
                );
                if (mounted) {
                  await _load();
                }
              },
              icon: const Icon(Icons.edit_outlined, size: 20),
            ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(SenMetrics.page),
        child: SenPulseLoading(text: '正在打开事务详情…'),
      );
    }
    if (_loadError != null) {
      return Padding(
        padding: const EdgeInsets.all(SenMetrics.page),
        child: SenErrorCard(title: '详情加载失败', message: _loadError!, onRetry: _load),
      );
    }
    final data = _data!;
    return ListView(
      padding: const EdgeInsets.all(SenMetrics.page),
      children: [
        StaggeredEntry(index: 0, child: _buildInfoCard(data)),
        const SizedBox(height: SenMetrics.gap),
        if (_shouldShowAgentTip(data.task) && !_hideAgentTip) ...[
          StaggeredEntry(index: 1, child: _buildAgentTip(data.task)),
          const SizedBox(height: SenMetrics.gap),
        ],
        if (_splitting) ...[
          const SenPulseLoading(text: '智能体思考中…正在拆解步骤'),
          const SizedBox(height: SenMetrics.gap),
        ],
        if (_splitError != null) ...[
          SenErrorCard(
            title: 'AI拆解失败',
            message: _splitError!,
            onRetry: _aiSplit,
          ),
          const SizedBox(height: SenMetrics.gap),
        ],
        StaggeredEntry(index: 2, child: _buildMaterialsCard(data)),
        const SizedBox(height: SenMetrics.gap),
        StaggeredEntry(index: 3, child: _buildStepsCard(data)),
        const SizedBox(height: SenMetrics.gap),
        StaggeredEntry(index: 4, child: _buildActions(data)),
        const SizedBox(height: 28),
      ],
    );
  }

  bool _shouldShowAgentTip(Map<String, dynamic> task) {
    if (task['status'] == DatabaseHelper.statusDone) {
      return false;
    }
    final deadline = DatabaseHelper.parseDateTime(task['deadline']);
    if (deadline == null) {
      return false;
    }
    return deadline.difference(DateTime.now()) <= DatabaseHelper.urgentWindow;
  }

  String _label(Map<String, dynamic> task) {
    final course = '${task['course'] ?? ''}'.trim();
    final title = '${task['title'] ?? ''}'.trim();
    return course.isEmpty ? title : '$course-$title';
  }

  Widget _buildInfoCard(_DetailData data) {
    final task = data.task;
    final done = task['status'] == DatabaseHelper.statusDone;
    final type = '${task['type'] ?? '作业'}';
    final priority = '${task['priority'] ?? '中'}';
    return SenCard(
      color: senTaskColor(mode: 'category', type: type, priority: priority)
          .withValues(alpha: 0.22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SenTag(text: type, color: senTypeColor(type)),
              const SizedBox(width: 6),
              SenTag(text: '$priority优先', color: senPriorityColor(priority)),
              const SizedBox(width: 6),
              SenTag(
                text: done ? '已完成' : '进行中',
                color: done ? SenColors.done : Colors.white.withValues(alpha: 0.8),
              ),
              const Spacer(),
              Text(
                DatabaseHelper.countdownLabel(task['deadline']),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: done ? SenColors.textMuted : const Color(0xFFC97B7B),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _label(task),
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: done ? SenColors.textMuted : SenColors.textDark,
              decoration: done ? TextDecoration.lineThrough : null,
            ),
          ),
          const SizedBox(height: 12),
          _buildInfoLine(Icons.schedule, '截止时间', '${task['deadline'] ?? '未设置'}'),
          if ('${task['location'] ?? ''}'.trim().isNotEmpty)
            _buildInfoLine(Icons.place_outlined, '地点', '${task['location']}'),
          if ('${task['submit_format'] ?? ''}'.trim().isNotEmpty)
            _buildInfoLine(Icons.description_outlined, '提交格式', '${task['submit_format']}'),
          if ('${task['submit_platform'] ?? ''}'.trim().isNotEmpty)
            _buildInfoLine(Icons.cloud_upload_outlined, '提交平台', '${task['submit_platform']}'),
          if ('${task['note'] ?? ''}'.trim().isNotEmpty)
            _buildInfoLine(Icons.sticky_note_2_outlined, '备注', '${task['note']}'),
        ],
      ),
    );
  }

  Widget _buildInfoLine(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 14, color: SenColors.textMuted),
          const SizedBox(width: 6),
          SizedBox(
            width: 62,
            child: Text(
              label,
              style: const TextStyle(fontSize: 11.5, color: SenColors.textMuted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12,
                height: 1.5,
                color: SenColors.textDark,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAgentTip(Map<String, dynamic> task) {
    final days = DatabaseHelper.daysLeft(task['deadline']);
    final remainText =
        days != null && days >= 1 ? '截止还剩 $days 天' : '已临近截止或逾期';
    return Container(
      decoration: BoxDecoration(
        color: SenColors.done.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(SenMetrics.radius),
        border: Border.all(color: SenColors.greenLight),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SenCat(size: 40, showBowl: false),
              const SizedBox(width: 8),
              const Text(
                'Agent 主动提醒',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: SenColors.textDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '距离【${_label(task)}】$remainText，还有未完成的步骤。需要我帮你拆解剩余进度吗？',
            style: const TextStyle(
              fontSize: 12,
              height: 1.6,
              color: SenColors.textBody,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              BreathingPulse(
                active: _splitting,
                maxScale: 1.04,
                child: Tactile3DStickerButton(
                  onTap: _splitting ? null : _aiSplit,
                  enabled: !_splitting,
                  radius: 11,
                  depth: 3,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.auto_awesome, size: 15),
                      SizedBox(width: 5),
                      Text('帮我拆解', style: TextStyle(fontSize: 12.5)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => setState(() => _hideAgentTip = true),
                child: const Text('暂不需要'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMaterialsCard(_DetailData data) {
    final materials = data.materials;
    final readyCount =
        materials.where((m) => (m['is_ready'] as num? ?? 0) == 1).length;
    return SenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.inventory_2_outlined, size: 17, color: SenColors.green),
              const SizedBox(width: 6),
              const Text(
                '材料清单',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: SenColors.textDark,
                ),
              ),
              const Spacer(),
              if (materials.isNotEmpty)
                SenTag(
                  text: '$readyCount/${materials.length} 已备齐',
                  color: readyCount == materials.length
                      ? SenColors.done
                      : SenColors.warm,
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (materials.isEmpty)
            const Text(
              '暂无材料清单，可手动添加或通过导入文档自动生成',
              style: TextStyle(fontSize: 12, color: SenColors.textMuted),
            )
          else
            for (final material in materials) _buildCheckRow(
              title: '${material['material_name'] ?? ''}',
              done: (material['is_ready'] as num? ?? 0) == 1,
              doneStyle: data.doneStyle,
              onTap: () => _toggleMaterial(material),
            ),
          if (_materialError != null) ...[
            const SizedBox(height: 6),
            Text(
              _materialError!,
              style: const TextStyle(fontSize: 11, color: Color(0xFFD98A8A)),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _materialController,
                  decoration: const InputDecoration(
                    hintText: '添加材料，如：实验报告',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                onPressed: _addMaterial,
                icon: const Icon(Icons.add_circle_outline, size: 20),
                color: SenColors.green,
                tooltip: '添加材料',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStepsCard(_DetailData data) {
    final steps = data.steps;
    final doneCount = steps.where((s) => (s['is_done'] as num? ?? 0) == 1).length;
    return SenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.checklist_outlined, size: 17, color: SenColors.green),
              const SizedBox(width: 6),
              const Text(
                '进度步骤',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: SenColors.textDark,
                ),
              ),
              const Spacer(),
              if (steps.isNotEmpty) Text(
                '$doneCount/${steps.length}',
                style: const TextStyle(fontSize: 11.5, color: SenColors.textMuted),
              ),
            ],
          ),
          if (steps.isNotEmpty) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(
                  begin: 0,
                  end: steps.isEmpty ? 0 : doneCount / steps.length,
                ),
                duration: const Duration(milliseconds: 600),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) => LinearProgressIndicator(
                  value: value,
                  minHeight: 6,
                  backgroundColor: SenColors.line,
                  color: SenColors.green,
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          if (steps.isEmpty)
            const Text(
              '还没有进度步骤，点下方按钮让 AI 拆解',
              style: TextStyle(fontSize: 12, color: SenColors.textMuted),
            )
          else
            for (final step in steps)
              _buildCheckRow(
                title: '${step['step_title'] ?? ''}',
                done: (step['is_done'] as num? ?? 0) == 1,
                doneStyle: data.doneStyle,
                onTap: () => _toggleStep(step),
              ),
          const SizedBox(height: 10),
          Tactile3DStickerButton(
            onTap: _splitting ? null : _aiSplit,
            enabled: !_splitting,
            expand: true,
            color: SenColors.done,
            foregroundColor: SenColors.textDark,
            radius: 13,
            depth: 4,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _splitting ? Icons.hourglass_top : Icons.auto_awesome,
                  size: 16,
                ),
                const SizedBox(width: 6),
                Text(
                  _splitting ? '智能体正在拆解…' : 'AI拆解进度（覆盖未完成步骤）',
                  style: const TextStyle(fontSize: 12.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCheckRow({
    required String title,
    required bool done,
    required String doneStyle,
    required VoidCallback onTap,
  }) {
    final palette = ThemeController.instance.palette;
    TextStyle style;
    if (!done) {
      style = TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: palette.textDark,
      );
    } else if (doneStyle == 'gray') {
      style = TextStyle(fontSize: 12.5, color: palette.textMuted);
    } else if (doneStyle == 'checkmark') {
      style = TextStyle(fontSize: 12.5, color: palette.textBody);
    } else {
      style = TextStyle(
        fontSize: 12.5,
        color: palette.textMuted,
        decoration: TextDecoration.lineThrough,
        decorationColor: palette.textMuted,
      );
    }
    return ParticleTap(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutBack,
              width: 19,
              height: 19,
              decoration: BoxDecoration(
                color: done ? palette.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: done ? palette.primary : palette.textMuted,
                  width: 1.6,
                ),
              ),
              child: AnimatedScale(
                scale: done ? 1 : 0,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                child: const Icon(Icons.check, size: 13, color: Colors.white),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(child: Text(title, style: style)),
            if (done && doneStyle == 'checkmark')
              Icon(
                Icons.verified_outlined,
                size: 14,
                color: palette.primary,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildActions(_DetailData data) {
    final done = data.task['status'] == DatabaseHelper.statusDone;
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: _toggleStatus,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              backgroundColor: done ? SenColors.warm : SenColors.green,
              foregroundColor: done ? SenColors.textDark : Colors.white,
            ),
            icon: Icon(done ? Icons.undo : Icons.check_circle_outline, size: 18),
            label: Text(done ? '恢复为进行中' : '标记完成'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _deleteTask,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              foregroundColor: const Color(0xFFC97B7B),
              side: const BorderSide(color: Color(0xFFE8B9B9)),
            ),
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('删除事务'),
          ),
        ),
      ],
    );
  }
}
