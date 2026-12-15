import 'package:material_ui/material_ui.dart';

import '../database_helper.dart';
import '../services/ai_service.dart';

/// 事务详情：信息展示、材料核对、进度步骤、AI拆解与状态操作。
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
  });

  final Map<String, dynamic> task;
  final List<Map<String, dynamic>> materials;
  final List<Map<String, dynamic>> steps;
}

class _HomeworkDetailPageState extends State<HomeworkDetailPage> {
  final AIService _aiService = AIService();
  final TextEditingController _materialController = TextEditingController();

  _DetailData? _data;
  bool _isLoading = true;
  bool _isSplitting = false;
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

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _errorMessage(Object error) {
    final message = error.toString();
    if (message.startsWith('Exception: ')) {
      return message.substring('Exception: '.length);
    }
    return message;
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final task = await DatabaseHelper.instance.queryTaskById(widget.taskId);
      if (task == null) {
        throw Exception('任务不存在或已被删除');
      }
      final materials = await DatabaseHelper.instance
          .queryMaterialsByTask(widget.taskId);
      final steps =
          await DatabaseHelper.instance.queryStepsByTask(widget.taskId);
      if (!mounted) {
        return;
      }
      setState(() {
        _data = _DetailData(task: task, materials: materials, steps: steps);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isLoading = false;
        _loadError = _errorMessage(e);
      });
    }
  }

  // ---------------- AI 拆解 ----------------

  Future<void> _aiSplit() async {
    if (_isSplitting || _data == null) {
      return;
    }
    setState(() {
      _isSplitting = true;
      _splitError = null;
    });
    try {
      final newSteps = await _aiService.splitSteps(_data!.task);
      final doneCount =
          _data!.steps.where((s) => (s['is_done'] as num? ?? 0) == 1).length;
      await DatabaseHelper.instance
          .deleteUnfinishedStepsByTask(widget.taskId);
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
      if (!mounted) {
        return;
      }
      setState(() {
        _isSplitting = false;
        _hideAgentTip = true;
      });
      await _load();
      _showMessage('AI已生成 ${newSteps.length} 个新步骤');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSplitting = false;
        _splitError = _errorMessage(e);
      });
    }
  }

  // ---------------- 材料 / 步骤 / 状态 ----------------

  Future<void> _toggleMaterial(Map<String, dynamic> material, bool value) async {
    try {
      await DatabaseHelper.instance
          .updateMaterialReady((material['id'] as num).toInt(), value);
      await _load();
    } catch (e) {
      if (!mounted) {
        return;
      }
      _showMessage('更新材料状态失败：${_errorMessage(e)}');
    }
  }

  Future<void> _addMaterial() async {
    final text = _materialController.text.trim();
    if (text.isEmpty) {
      _showMessage('请输入材料名称');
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
      await _load();
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _materialError = '添加材料失败：${_errorMessage(e)}';
      });
    }
  }

  Future<void> _toggleStep(Map<String, dynamic> step, bool value) async {
    try {
      await DatabaseHelper.instance
          .updateStepDone((step['id'] as num).toInt(), value);
      await _load();
    } catch (e) {
      if (!mounted) {
        return;
      }
      _showMessage('更新步骤状态失败：${_errorMessage(e)}');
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
      await _load();
    } catch (e) {
      if (!mounted) {
        return;
      }
      _showMessage('更新状态失败：${_errorMessage(e)}');
    }
  }

  Future<void> _deleteTask() async {
    final task = _data?.task;
    if (task == null) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除事务'),
        content: const Text('确定删除该事务吗？其步骤与材料清单会一并删除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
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
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已删除事务')),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) {
        return;
      }
      _showMessage('删除失败：${_errorMessage(e)}');
    }
  }

  // ---------------- 界面 ----------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('事务详情')),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 48, color: Colors.red[400]),
              const SizedBox(height: 12),
              Text(
                '加载失败：$_loadError',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.grey[700]),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('重试'),
              ),
            ],
          ),
        ),
      );
    }
    final data = _data!;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildInfoCard(data.task),
        const SizedBox(height: 16),
        _buildStatusButtons(data.task),
        if (_shouldShowAgentTip(data.task) && !_hideAgentTip) ...[
          const SizedBox(height: 16),
          _buildAgentTipCard(data.task),
        ],
        if (_isSplitting) ...[
          const SizedBox(height: 16),
          _buildLoadingCard('正在调用AI拆解进度…'),
        ],
        if (_splitError != null) ...[
          const SizedBox(height: 16),
          _buildErrorCard(_splitError!, _aiSplit),
        ],
        const SizedBox(height: 16),
        _buildMaterialsCard(data),
        const SizedBox(height: 16),
        _buildStepsCard(data),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildCard({required Widget child}) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey[200]!),
      ),
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );
  }

  Widget _buildLoadingCard(String text) {
    return _buildCard(
      child: Row(
        children: [
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }

  Widget _buildErrorCard(String message, VoidCallback onRetry) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.red.withValues(alpha: 0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.error_outline, size: 20, color: Colors.red[400]),
                const SizedBox(width: 8),
                const Text(
                  '操作失败',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              message,
              style: TextStyle(fontSize: 13, height: 1.5, color: Colors.grey[700]),
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('重试'),
            ),
          ],
        ),
      ),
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

  Widget _buildAgentTipCard(Map<String, dynamic> task) {
    final days = DatabaseHelper.daysLeft(task['deadline']);
    final label = _taskLabel(task);
    final remainText =
        days != null && days >= 1 ? '截止还剩 $days 天' : '已临近截止或逾期';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.teal.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.teal.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.smart_toy_outlined, size: 20, color: Colors.teal),
              const SizedBox(width: 8),
              const Text(
                'Agent主动提醒',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '距离【$label】$remainText，还有未完成的步骤。需要我帮你拆解剩余进度吗？',
            style: TextStyle(fontSize: 13, height: 1.5, color: Colors.grey[700]),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              FilledButton.icon(
                onPressed: _isSplitting ? null : _aiSplit,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.teal,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.auto_awesome, size: 16),
                label: const Text('帮我拆解'),
              ),
              const SizedBox(width: 12),
              TextButton(
                onPressed: () {
                  setState(() {
                    _hideAgentTip = true;
                  });
                },
                child: const Text('暂不需要'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _taskLabel(Map<String, dynamic> task) {
    final course = ((task['course'] as String?) ?? '').trim();
    final title = ((task['title'] as String?) ?? '').trim();
    return course.isEmpty ? title : '$course-$title';
  }

  Widget _buildInfoCard(Map<String, dynamic> task) {
    final done = task['status'] == DatabaseHelper.statusDone;
    final priority = ((task['priority'] as String?) ?? '中').trim();
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _buildBadge(
                '${task['type'] ?? '作业'}',
                Colors.teal.withValues(alpha: 0.12),
                Colors.teal,
              ),
              const SizedBox(width: 8),
              _buildBadge(
                '$priority优先级',
                priority == '高'
                    ? Colors.red.withValues(alpha: 0.12)
                    : priority == '低'
                        ? Colors.green.withValues(alpha: 0.12)
                        : Colors.orange.withValues(alpha: 0.12),
                priority == '高'
                    ? Colors.red
                    : priority == '低'
                        ? Colors.green
                        : Colors.orange,
              ),
              _buildBadge(
                done ? '已完成' : '进行中',
                done
                    ? Colors.green.withValues(alpha: 0.12)
                    : Colors.teal.withValues(alpha: 0.12),
                done ? Colors.green : Colors.teal,
              ),
              const Spacer(),
              Text(
                DatabaseHelper.countdownLabel(task['deadline']),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: done ? Colors.grey[500] : Colors.red[400],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            _taskLabel(task),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          _buildInfoLine('截止时间', '${task['deadline'] ?? '未设置'}'),
          if (_text(task['location']).isNotEmpty)
            _buildInfoLine('地点', _text(task['location'])),
          if (_text(task['submit_format']).isNotEmpty)
            _buildInfoLine('提交格式', _text(task['submit_format'])),
          if (_text(task['submit_platform']).isNotEmpty)
            _buildInfoLine('提交平台', _text(task['submit_platform'])),
          if (_text(task['note']).isNotEmpty)
            _buildInfoLine('备注', _text(task['note'])),
        ],
      ),
    );
  }

  String _text(Object? value) => (value?.toString() ?? '').trim();

  Widget _buildInfoLine(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: Colors.grey[500]),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBadge(String text, Color background, Color foreground) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }

  Widget _buildStatusButtons(Map<String, dynamic> task) {
    final done = task['status'] == DatabaseHelper.statusDone;
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: _toggleStatus,
            style: FilledButton.styleFrom(
              backgroundColor: done ? Colors.orange : Colors.teal,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(44),
            ),
            icon: Icon(
              done ? Icons.undo : Icons.check_circle_outline,
              size: 18,
            ),
            label: Text(done ? '恢复为进行中' : '标记完成'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _deleteTask,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red,
              minimumSize: const Size.fromHeight(44),
            ),
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('删除事务'),
          ),
        ),
      ],
    );
  }

  Widget _buildMaterialsCard(_DetailData data) {
    final materials = data.materials;
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.inventory_2_outlined,
                size: 18,
                color: Colors.teal,
              ),
              const SizedBox(width: 8),
              const Text(
                '材料清单',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              if (materials.isNotEmpty)
                Text(
                  '${materials.where((m) => (m['is_ready'] as num? ?? 0) == 1).length}/${materials.length} 已备齐',
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (materials.isEmpty)
            Text(
              '暂无材料清单，可手动添加或通过导入文档自动生成',
              style: TextStyle(fontSize: 13, color: Colors.grey[500]),
            )
          else
            for (var i = 0; i < materials.length; i++) ...[
              _buildMaterialRow(materials[i]),
              if (i < materials.length - 1) const SizedBox(height: 4),
            ],
          if (_materialError != null) ...[
            const SizedBox(height: 8),
            Text(
              _materialError!,
              style: TextStyle(fontSize: 12, color: Colors.red[400]),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _materialController,
                  decoration: InputDecoration(
                    hintText: '添加材料，如：实验报告',
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: _addMaterial,
                icon: const Icon(Icons.add_circle_outline),
                color: Colors.teal,
                tooltip: '添加材料',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMaterialRow(Map<String, dynamic> material) {
    final ready = (material['is_ready'] as num? ?? 0) == 1;
    return CheckboxListTile(
      value: ready,
      onChanged: (value) =>
          _toggleMaterial(material, value ?? false),
      contentPadding: EdgeInsets.zero,
      dense: true,
      controlAffinity: ListTileControlAffinity.leading,
      activeColor: Colors.teal,
      title: Text(
        '${material['material_name'] ?? ''}',
        style: TextStyle(
          fontSize: 13,
          decoration: ready ? TextDecoration.lineThrough : null,
          color: ready ? Colors.grey[500] : Colors.black,
        ),
      ),
    );
  }

  Widget _buildStepsCard(_DetailData data) {
    final steps = data.steps;
    final doneCount = steps.where((s) => (s['is_done'] as num? ?? 0) == 1).length;
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.checklist_outlined, size: 18, color: Colors.teal),
              const SizedBox(width: 8),
              const Text(
                '进度步骤',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              if (steps.isNotEmpty)
                Text(
                  '$doneCount/${steps.length}',
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
            ],
          ),
          if (steps.isNotEmpty) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: steps.isEmpty ? 0 : doneCount / steps.length,
              backgroundColor: Colors.grey[200],
              color: Colors.teal,
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
            ),
          ],
          const SizedBox(height: 12),
          if (steps.isEmpty)
            Text(
              '还没有进度步骤，点击下方按钮让AI拆解',
              style: TextStyle(fontSize: 13, color: Colors.grey[500]),
            )
          else
            for (var i = 0; i < steps.length; i++) ...[
              _buildStepRow(steps[i]),
              if (i < steps.length - 1) const SizedBox(height: 4),
            ],
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _isSplitting ? null : _aiSplit,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.teal,
              minimumSize: const Size.fromHeight(44),
            ),
            icon: const Icon(Icons.auto_awesome, size: 18),
            label: const Text('AI拆解进度（覆盖未完成步骤）'),
          ),
        ],
      ),
    );
  }

  Widget _buildStepRow(Map<String, dynamic> step) {
    final done = (step['is_done'] as num? ?? 0) == 1;
    return CheckboxListTile(
      value: done,
      onChanged: (value) => _toggleStep(step, value ?? false),
      contentPadding: EdgeInsets.zero,
      dense: true,
      controlAffinity: ListTileControlAffinity.leading,
      activeColor: Colors.teal,
      title: Text(
        '${step['step_title'] ?? ''}',
        style: TextStyle(
          fontSize: 13,
          decoration: done ? TextDecoration.lineThrough : null,
          color: done ? Colors.grey[500] : Colors.black,
        ),
      ),
    );
  }
}
