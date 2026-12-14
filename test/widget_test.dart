import 'package:flutter_test/flutter_test.dart';

import 'package:health_tracker/main.dart';

void main() {
  testWidgets('应用启动后展示底部导航的三个 Tab', (WidgetTester tester) async {
    await tester.pumpWidget(const HealthTrackerApp());
    await tester.pump();

    expect(find.text('首页'), findsOneWidget);
    expect(find.text('记录'), findsOneWidget);
    expect(find.text('统计'), findsOneWidget);
  });
}
