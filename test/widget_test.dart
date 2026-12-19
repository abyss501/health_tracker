import 'package:flutter_test/flutter_test.dart';

import 'package:health_tracker/main.dart';

void main() {
  testWidgets('启动后展示四个底部导航 Tab', (WidgetTester tester) async {
    await tester.pumpWidget(const PersonalAgentApp());
    await tester.pump();

    expect(find.text('看板'), findsWidgets);
    expect(find.text('文件'), findsWidgets);
    expect(find.text('日程'), findsWidgets);
    expect(find.text('智能体'), findsWidgets);
  });

  testWidgets('在四个 Tab 间切换不崩溃（无数据库时展示错误卡片）', (WidgetTester tester) async {
    await tester.pumpWidget(const PersonalAgentApp());
    await tester.pump();

    await tester.tap(find.text('文件').last);
    await tester.pump();
    expect(find.text('归档记录加载失败'), findsOneWidget);

    await tester.tap(find.text('日程').last);
    await tester.pump();
    expect(find.text('日程加载失败'), findsOneWidget);

    await tester.tap(find.text('智能体').last);
    await tester.pump();
    expect(find.text('让智能体解析'), findsOneWidget);
  });
}
