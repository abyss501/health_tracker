import 'package:flutter_test/flutter_test.dart';

import 'package:health_tracker/main.dart';

void main() {
  testWidgets('应用启动后展示底部导航的三个 Tab', (WidgetTester tester) async {
    await tester.pumpWidget(const HomeworkAgentApp());
    await tester.pump();

    expect(find.text('作业看板'), findsWidgets);
    expect(find.text('文件管家'), findsOneWidget);
    expect(find.text('进度提醒'), findsOneWidget);
  });
}
