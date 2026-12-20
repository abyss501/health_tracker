import 'package:material_ui/material_ui.dart';

import 'agent_page.dart';

/// 日程页：复用原有列表/周历、冲突检测与可撤销顺延能力。
///
/// 保留 [AgentPage] 的完整实现，这里只作为三 Tab 导航中的稳定入口，
/// 便于后续把日程与智能体彻底解耦。
class SchedulePage extends StatelessWidget {
  const SchedulePage({super.key});

  @override
  Widget build(BuildContext context) {
    return const AgentPage();
  }
}
