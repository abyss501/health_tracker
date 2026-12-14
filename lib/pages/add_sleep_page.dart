import 'package:material_ui/material_ui.dart';

import '../database_helper.dart';

/// 新增睡眠记录页面。
class AddSleepPage extends StatefulWidget {
  const AddSleepPage({super.key});

  @override
  State<AddSleepPage> createState() => _AddSleepPageState();
}

class _AddSleepPageState extends State<AddSleepPage> {
  final TextEditingController _sleepHoursController = TextEditingController();

  String _quality = '好';
  bool _isSaving = false;

  @override
  void dispose() {
    _sleepHoursController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save() async {
    if (_isSaving) {
      return;
    }

    final sleepHours = double.tryParse(_sleepHoursController.text.trim());
    if (sleepHours == null || sleepHours <= 0) {
      _showMessage('睡眠小时请输入大于 0 的数字');
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final now = DateTime.now();
      final helper = DatabaseHelper.instance;
      await helper.insertSleepRecord(<String, dynamic>{
        'sleep_hours': sleepHours,
        'quality': _quality,
        'record_date': helper.formatDate(now),
        'created_at': now.toIso8601String(),
      });
      if (!mounted) {
        return;
      }
      _showMessage('睡眠记录保存成功');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSaving = false;
      });
      _showMessage('保存失败：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('添加睡眠')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _sleepHoursController,
                enabled: !_isSaving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: '睡眠小时',
                  hintText: '例如：7.5',
                  suffixText: '小时',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _quality,
                decoration: const InputDecoration(
                  labelText: '睡眠质量',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: '好', child: Text('好')),
                  DropdownMenuItem(value: '一般', child: Text('一般')),
                  DropdownMenuItem(value: '差', child: Text('差')),
                ],
                onChanged: _isSaving
                    ? null
                    : (value) {
                        if (value != null) {
                          setState(() {
                            _quality = value;
                          });
                        }
                      },
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _isSaving ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.teal,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('保存'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
