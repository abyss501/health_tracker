import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../database_helper.dart';
import '../theme/sen_theme.dart';
import '../widgets/screen_background.dart';
import '../widgets/sen_widgets.dart';

/// 智能体调用日志：历史指令、工具链与执行结果，可清空。
class AgentLogPage extends StatefulWidget {
  const AgentLogPage({super.key});

  @override
  State<AgentLogPage> createState() => _AgentLogPageState();
}

class _AgentLogPageState extends State<AgentLogPage> {
  List<Map<String, dynamic>> _logs = <Map<String, dynamic>>[];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    appDataVersion.addListener(_load);
  }

  @override
  void dispose() {
    appDataVersion.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final logs = await DatabaseHelper.instance.queryAgentLogs();
      if (!mounted) {
        return;
      }
      setState(() {
        _logs = logs;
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

  Future<void> _clear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: SenColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SenMetrics.radius),
        ),
        title: const Text('清空日志'),
        content: const Text('将删除全部智能体调用日志，已创建的事务不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD98A8A)),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    try {
      await DatabaseHelper.instance.clearAgentLogs();
      bumpDataVersion();
      if (!mounted) {
        return;
      }
      senToast(context, '日志已清空');
    } catch (e) {
      if (!mounted) {
        return;
      }
      senToast(context, '清空失败：${senErrorText(e)}');
    }
  }

  List<String> _decodeList(Object? value) {
    if (value == null) {
      return <String>[];
    }
    try {
      final decoded = jsonDecode('$value');
      if (decoded is List) {
        return decoded.map((item) => '$item').toList();
      }
      return <String>[];
    } catch (_) {
      return <String>[];
    }
  }

  @override
  Widget build(BuildContext context) {
    return NatureScaffold(
      asset: AppImages.log,
      appBar: AppBar(
        title: const Text('智能体日志'),
        actions: [
          if (_logs.isNotEmpty)
            IconButton(
              tooltip: '清空',
              onPressed: _clear,
              icon: const Icon(Icons.delete_sweep_outlined, size: 21),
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
        child: SenPulseLoading(text: '正在翻看调用日志…'),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(SenMetrics.page),
        child: SenErrorCard(title: '日志加载失败', message: _error!, onRetry: _load),
      );
    }
    if (_logs.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(SenMetrics.page),
        child: SenEmptyState(
          message: '还没有调用记录\n去智能体页说一句话试试',
          actionLabel: '刷新',
          onAction: _load,
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(SenMetrics.page),
      itemCount: _logs.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final log = _logs[index];
        final steps = _decodeList(log['steps_json']);
        return StaggeredEntry(
          index: index,
          child: SenCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.auto_awesome, size: 16, color: SenColors.green),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${log['instruction'] ?? ''}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.5,
                          fontWeight: FontWeight.w600,
                          color: SenColors.textDark,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (steps.isNotEmpty)
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: [
                      for (final step in steps)
                        SenTag(text: step, color: SenColors.done),
                    ],
                  ),
                const SizedBox(height: 8),
                Text(
                  '${log['result_summary'] ?? ''}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    height: 1.5,
                    color: SenColors.textBody,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${log['created_at'] ?? ''}'.replaceFirst('T', ' ').split('.').first,
                  style: const TextStyle(fontSize: 10, color: SenColors.textMuted),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
