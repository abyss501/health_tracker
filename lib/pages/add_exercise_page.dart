import 'package:material_ui/material_ui.dart';

import '../database_helper.dart';

/// 新增运动记录页面。
class AddExercisePage extends StatefulWidget {
  const AddExercisePage({super.key});

  @override
  State<AddExercisePage> createState() => _AddExercisePageState();
}

class _AddExercisePageState extends State<AddExercisePage> {
  final TextEditingController _exerciseNameController = TextEditingController();
  final TextEditingController _durationController = TextEditingController();
  final TextEditingController _caloriesController = TextEditingController();

  bool _isSaving = false;

  @override
  void dispose() {
    _exerciseNameController.dispose();
    _durationController.dispose();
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

    final exerciseName = _exerciseNameController.text.trim();
    if (exerciseName.isEmpty) {
      _showMessage('请输入运动名称');
      return;
    }

    final duration = int.tryParse(_durationController.text.trim());
    if (duration == null || duration <= 0) {
      _showMessage('运动时长请输入大于 0 的整数');
      return;
    }

    final caloriesText = _caloriesController.text.trim();
    final caloriesBurned = caloriesText.isEmpty ? 0 : int.tryParse(caloriesText);
    if (caloriesBurned == null || caloriesBurned < 0) {
      _showMessage('消耗热量请输入大于或等于 0 的整数');
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final now = DateTime.now();
      final helper = DatabaseHelper.instance;
      await helper.insertExerciseRecord(<String, dynamic>{
        'exercise_name': exerciseName,
        'duration_minutes': duration,
        'calories_burned': caloriesBurned,
        'record_date': helper.formatDate(now),
        'created_at': now.toIso8601String(),
      });
      if (!mounted) {
        return;
      }
      _showMessage('运动记录保存成功');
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
      appBar: AppBar(title: const Text('添加运动')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _exerciseNameController,
                enabled: !_isSaving,
                decoration: const InputDecoration(
                  labelText: '运动名称',
                  hintText: '请输入运动名称',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _durationController,
                enabled: !_isSaving,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: '运动时长',
                  hintText: '请输入大于 0 的整数',
                  suffixText: '分钟',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _caloriesController,
                enabled: !_isSaving,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: '消耗热量',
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
