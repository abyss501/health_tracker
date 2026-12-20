import '../database_helper.dart';

/// 示例数据：作业 + 会议 + 论文 + 记账 + 倒计时 + 材料与步骤。
class SampleDataService {
  const SampleDataService._();

  static Future<void> load() async {
    final now = DateTime.now();
    final createdAt = now.toIso8601String();
    final hwDeadline = DateTime(now.year, now.month, now.day + 2, 23, 59);
    final taskId = await DatabaseHelper.instance.insertTask(<String, dynamic>{
      'course': '高数',
      'title': '第三章作业',
      'deadline': DatabaseHelper.formatDateTime(hwDeadline),
      'submit_format': 'PDF报告+源码',
      'submit_platform': '雨课堂',
      'note': '第三章课后习题全部',
      'status': DatabaseHelper.statusInProgress,
      'type': '作业',
      'priority': '高',
      'location': '',
      'created_at': createdAt,
    });
    for (final material in <String>['PDF报告', '源码', '实验报告']) {
      await DatabaseHelper.instance.insertMaterial(<String, dynamic>{
        'task_id': taskId,
        'material_name': material,
        'is_ready': 0,
        'created_at': createdAt,
      });
    }
    const steps = <String>['读课件', '做课后题', '写代码', '整理报告'];
    for (var i = 0; i < steps.length; i++) {
      await DatabaseHelper.instance.insertStep(<String, dynamic>{
        'task_id': taskId,
        'step_title': steps[i],
        'is_done': i == 0 ? 1 : 0,
        'sort_order': i + 1,
        'created_at': createdAt,
      });
    }

    var offset = (DateTime.friday - now.weekday) % 7;
    if (offset == 0 && now.hour >= 15) {
      offset = 7;
    }
    final meetingTime = DateTime(now.year, now.month, now.day + offset, 15, 0);
    await DatabaseHelper.instance.insertTask(<String, dynamic>{
      'course': '',
      'title': '班会',
      'deadline': DatabaseHelper.formatDateTime(meetingTime),
      'submit_format': '',
      'submit_platform': '',
      'note': 'A201 教室',
      'status': DatabaseHelper.statusInProgress,
      'type': '会议',
      'priority': '中',
      'location': '教学楼A201',
      'created_at': createdAt,
    });

    final paperDeadline = DateTime(now.year, now.month, now.day + 9, 23, 59);
    await DatabaseHelper.instance.insertTask(<String, dynamic>{
      'course': '大学语文',
      'title': '论文初稿',
      'deadline': DatabaseHelper.formatDateTime(paperDeadline),
      'submit_format': 'Word',
      'submit_platform': '邮箱',
      'note': '发给导师',
      'status': DatabaseHelper.statusInProgress,
      'type': '作业',
      'priority': '中',
      'location': '',
      'created_at': createdAt,
    });

    for (final ledger in <Map<String, dynamic>>[
      <String, dynamic>{'amount': 35.0, 'category': '学习用品', 'note': '打印纸'},
      <String, dynamic>{'amount': 12.5, 'category': '餐饮', 'note': '食堂午饭'},
      <String, dynamic>{'amount': 8.0, 'category': '交通', 'note': '公交'},
    ]) {
      await DatabaseHelper.instance.insertLedger(<String, dynamic>{
        ...ledger,
        'record_date': DatabaseHelper.formatDateOnly(now),
        'created_at': createdAt,
      });
    }

    await DatabaseHelper.instance.insertCountdown(<String, dynamic>{
      'title': '高数第三章作业',
      'target_date': DatabaseHelper.formatDateOnly(hwDeadline),
      'icon': '📚',
      'created_at': createdAt,
    });
    await DatabaseHelper.instance.insertCountdown(<String, dynamic>{
      'title': '期末周开始',
      'target_date': DatabaseHelper.formatDateOnly(
        DateTime(now.year, now.month, now.day + 21),
      ),
      'icon': '🎓',
      'created_at': createdAt,
    });
  }
}
