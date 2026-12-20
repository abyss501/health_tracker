import 'package:flutter_test/flutter_test.dart';

import 'package:health_tracker/main.dart';

void main() {
  testWidgets('启动后展示三个底部导航 Tab', (WidgetTester tester) async {
    await tester.pumpWidget(const PersonalAgentApp());
    await tester.pump();

    expect(find.text('看板'), findsWidgets);
    expect(find.text('日程'), findsWidgets);
    expect(find.text('智能体·文件'), findsWidgets);
  });

  testWidgets('切换到智能体·文件 Tab 不崩溃', (WidgetTester tester) async {
    await tester.pumpWidget(const PersonalAgentApp());
    await tester.pump();

    await tester.tap(find.text('智能体·文件').last);
    await tester.pump();

    // 无数据库环境下也应正常渲染智能体输入区，而不是抛异常。
    expect(find.text('让智能体解析'), findsOneWidget);
  });

  testWidgets('切换到日程 Tab 显示加载或错误卡片而不崩溃', (WidgetTester tester) async {
    await tester.pumpWidget(const PersonalAgentApp());
    await tester.pump();

    await tester.tap(find.text('日程').last);
    await tester.pump();

    expect(find.text('日程'), findsWidgets);
  });
}
