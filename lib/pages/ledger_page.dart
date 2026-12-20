import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../database_helper.dart';
import '../theme/sen_theme.dart';
import '../widgets/sen_art.dart';
import '../widgets/screen_background.dart';
import '../widgets/sen_widgets.dart';

/// 记账页：列表、按分类汇总、手动添加与删除。
class LedgerPage extends StatefulWidget {
  const LedgerPage({super.key});

  @override
  State<LedgerPage> createState() => _LedgerPageState();
}

class _LedgerPageState extends State<LedgerPage> {
  static const List<String> _categories = <String>[
    '学习用品',
    '餐饮',
    '交通',
    '娱乐',
    '生活',
    '其他',
  ];

  List<Map<String, dynamic>> _records = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _summary = <Map<String, dynamic>>[];
  bool _loading = true;
  bool _saving = false;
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
      final records = await DatabaseHelper.instance.queryLedgers();
      final summary = await DatabaseHelper.instance.queryLedgerSummary();
      if (!mounted) {
        return;
      }
      setState(() {
        _records = records;
        _summary = summary;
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

  double get _total {
    var total = 0.0;
    for (final item in _summary) {
      total += (item['total'] as num?)?.toDouble() ?? 0;
    }
    return total;
  }

  Future<void> _addRecord() async {
    final amountController = TextEditingController();
    final noteController = TextEditingController();
    var category = _categories.first;
    String? error;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: SenColors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SenMetrics.radius),
          ),
          title: const Text('记一笔'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: '金额（元）'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(labelText: '分类'),
                items: _categories
                    .map(
                      (item) => DropdownMenuItem<String>(
                        value: item,
                        child: Text(item),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setDialogState(() => category = value);
                  }
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteController,
                decoration: const InputDecoration(labelText: '备注'),
              ),
              if (error != null) ...[
                const SizedBox(height: 10),
                Text(
                  error!,
                  style: const TextStyle(fontSize: 12, color: Color(0xFFD98A8A)),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final amount =
                    double.tryParse(amountController.text.trim()) ?? 0;
                if (amount <= 0) {
                  setDialogState(() => error = '请输入大于 0 的金额');
                  return;
                }
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() => _saving = true);
    try {
      final now = DateTime.now();
      await DatabaseHelper.instance.insertLedger(<String, dynamic>{
        'amount': double.parse(amountController.text.trim()),
        'category': category,
        'note': noteController.text.trim(),
        'record_date': DatabaseHelper.formatDateOnly(now),
        'created_at': now.toIso8601String(),
      });
      bumpDataVersion();
      if (!mounted) {
        return;
      }
      setState(() => _saving = false);
      senToast(context, '已记入一笔');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() => _saving = false);
      senToast(context, '记账失败：${senErrorText(e)}');
    }
  }

  Future<void> _deleteRecord(Map<String, dynamic> record) async {
    final amount = (record['amount'] as num?)?.toDouble() ?? 0;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: SenColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SenMetrics.radius),
        ),
        title: const Text('删除这笔记录'),
        content: Text('确定删除 ${amount.toStringAsFixed(2)} 元记录吗？'),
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
      await DatabaseHelper.instance
          .deleteLedger((record['id'] as num).toInt());
      bumpDataVersion();
      if (!mounted) {
        return;
      }
      senToast(context, '已删除');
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
      asset: AppImages.ledger,
      appBar: AppBar(title: const Text('记账')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _saving ? null : _addRecord,
        backgroundColor: SenColors.green,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add, size: 20),
        label: const Text('记一笔'),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(SenMetrics.page),
        child: SenPulseLoading(text: '正在翻开小账本…'),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(SenMetrics.page),
        child: SenErrorCard(title: '账本加载失败', message: _error!, onRetry: _load),
      );
    }
    if (_records.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(SenMetrics.page),
        child: SenEmptyState(
          message: '还没有记账记录\n点右下角“记一笔”，或让智能体帮你记',
          actionLabel: '记一笔',
          onAction: _addRecord,
        ),
      );
    }
    return RefreshIndicator(
      color: SenColors.green,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
        children: [
          StaggeredEntry(index: 0, child: _buildTotalCard()),
          const SizedBox(height: SenMetrics.gap),
          StaggeredEntry(index: 1, child: _buildSummaryCard()),
          const SizedBox(height: SenMetrics.gap),
          const SenSectionTitle(title: '明细', icon: Icons.receipt_long_outlined),
          for (var i = 0; i < _records.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: StaggeredEntry(
                index: i,
                child: _buildRecord(record: _records[i]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTotalCard() {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFFF3F8EF), Color(0xFFFFFDF9)],
        ),
        borderRadius: BorderRadius.circular(SenMetrics.radius),
        border: Border.all(color: SenColors.line),
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          const SenCat(size: 62, showBowl: false),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '总计支出',
                  style: TextStyle(fontSize: 12, color: SenColors.textMuted),
                ),
                const SizedBox(height: 4),
                TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: _total),
                  duration: const Duration(milliseconds: 800),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) => Text(
                    '¥ ${value.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: SenColors.textDark,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '共 ${_records.length} 笔记录',
                  style: const TextStyle(fontSize: 11.5, color: SenColors.textBody),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard() {
    final maxTotal = _summary.isEmpty
        ? 1.0
        : _summary
            .map((item) => (item['total'] as num?)?.toDouble() ?? 0)
            .reduce((a, b) => a > b ? a : b);
    return SenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '分类汇总',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: SenColors.textDark,
            ),
          ),
          const SizedBox(height: 12),
          for (final item in _summary)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 64,
                    child: Text(
                      '${item['category'] ?? '其他'}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: SenColors.textBody,
                      ),
                    ),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(
                          begin: 0,
                          end: maxTotal == 0
                              ? 0
                              : ((item['total'] as num?)?.toDouble() ?? 0) /
                                  maxTotal,
                        ),
                        duration: const Duration(milliseconds: 700),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) => LinearProgressIndicator(
                          value: value,
                          minHeight: 6,
                          backgroundColor: SenColors.line,
                          color: SenColors.greenLight,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 64,
                    child: Text(
                      '¥${((item['total'] as num?)?.toDouble() ?? 0).toStringAsFixed(1)}',
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: SenColors.textDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildRecord({required Map<String, dynamic> record}) {
    final amount = (record['amount'] as num?)?.toDouble() ?? 0;
    return SenCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: SenColors.warm.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.account_balance_wallet_outlined,
              size: 17,
              color: SenColors.textDark,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${record['note'] ?? ''}'.isEmpty
                      ? '${record['category'] ?? '其他'}'
                      : '${record['note']}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: SenColors.textDark,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${record['category'] ?? ''} · ${record['record_date'] ?? ''}',
                  style: const TextStyle(fontSize: 11, color: SenColors.textMuted),
                ),
              ],
            ),
          ),
          Text(
            '-¥${amount.toStringAsFixed(2)}',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xFFC97B7B),
            ),
          ),
          IconButton(
            onPressed: () => _deleteRecord(record),
            icon: const Icon(Icons.delete_outline, size: 19),
            color: SenColors.textMuted,
            tooltip: '删除',
          ),
        ],
      ),
    );
  }
}
