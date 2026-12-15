import 'package:flutter_test/flutter_test.dart';

import 'package:health_tracker/main.dart';

void main() {
  testWidgets('应用启动后展示底部导航的三个 Tab', (WidgetTester tester) async {
    await tester.pumpWidget(const HomeworkAgentApp());
    await tester.pump();

    expect(find.text('作业看板'), findsWidgets);
    expect(find.text('文件管家'), findsWidgets);
    expect(find.text('进度提醒'), findsWidgets);
  });

  testWidgets('底部导航可以在三个页面间切换且不崩溃', (WidgetTester tester) async {
    await tester.pumpWidget(const HomeworkAgentApp());
    await tester.pump();

    await tester.tap(find.text('文件管家').last);
    await tester.pump();
    // 测试环境没有 SQLite 插件，验证页面走错误卡片而不是崩溃。
    expect(find.text('已归档文件加载失败'), findsOneWidget);

    await tester.tap(find.text('进度提醒').last);
    await tester.pump();
    expect(find.text('进度提醒'), findsWidgets);

    await tester.tap(find.text('作业看板').last);
    await tester.pump();
    expect(find.text('作业看板'), findsWidgets);
  });
}
