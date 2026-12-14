import 'package:material_ui/material_ui.dart';

import '../database_helper.dart';

/// 新增饮食记录页面。
class AddDietPage extends StatefulWidget {
  const AddDietPage({super.key});

  @override
  State<AddDietPage> createState() => _AddDietPageState();
}

class _AddDietPageState extends State<AddDietPage> {
  final TextEditingController _foodNameController = TextEditingController();
  final TextEditingController _caloriesController = TextEditingController();

  String _mealType = '早餐';
  bool _isSaving = false;

  @override
  void dispose() {
    _foodNameController.dispose();
    _caloriesController.dispose();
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

    final foodName = _foodNameController.text.trim();
    if (foodName.isEmpty) {
      _showMessage('请输入食物名称');
      return;
    }

    final caloriesText = _caloriesController.text.trim();
    final calories = caloriesText.isEmpty ? 0 : int.tryParse(caloriesText);
    if (calories == null || calories < 0) {
      _showMessage('热量请输入大于或等于 0 的整数');
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final now = DateTime.now();
      final helper = DatabaseHelper.instance;
      await helper.insertDietRecord(<String, dynamic>{
        'food_name': foodName,
        'meal_type': _mealType,
        'calories': calories,
        'record_date': helper.formatDate(now),
        'created_at': now.toIso8601String(),
      });
      if (!mounted) {
        return;
      }
      _showMessage('饮食记录保存成功');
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
      appBar: AppBar(title: const Text('添加饮食')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _foodNameController,
                enabled: !_isSaving,
                decoration: const InputDecoration(
                  labelText: '食物名称',
                  hintText: '请输入食物名称',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _mealType,
                decoration: const InputDecoration(
                  labelText: '餐次',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: '早餐', child: Text('早餐')),
                  DropdownMenuItem(value: '午餐', child: Text('午餐')),
                  DropdownMenuItem(value: '晚餐', child: Text('晚餐')),
                  DropdownMenuItem(value: '加餐', child: Text('加餐')),
                ],
                onChanged: _isSaving
                    ? null
                    : (value) {
                        if (value != null) {
                          setState(() {
                            _mealType = value;
                          });
                        }
                      },
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _caloriesController,
                enabled: !_isSaving,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: '热量',
                  hintText: '选填，默认 0',
                  suffixText: '千卡',
                  border: OutlineInputBorder(),
                ),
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
