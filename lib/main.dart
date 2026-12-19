import 'package:material_ui/material_ui.dart';

import 'database_helper.dart';
import 'pages/agent_chat_page.dart';
import 'pages/agent_page.dart';
import 'pages/files_page.dart';
import 'pages/home_page.dart';
import 'theme/sen_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DatabaseHelper.instance.database;
  runApp(const PersonalAgentApp());
}

/// 《个人事务与作业管家》：森系奶油绿治愈风。
class PersonalAgentApp extends StatelessWidget {
  const PersonalAgentApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '个人事务与作业管家',
      debugShowCheckedModeBanner: false,
      theme: SenTheme.build(),
      home: const MainPage(),
    );
  }
}

/// 主框架：四个 Tab，IndexedStack 保留各页状态。
class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  int _currentIndex = 0;

  static const List<_NavItem> _items = <_NavItem>[
    _NavItem('看板', Icons.spa_outlined, Icons.spa),
    _NavItem('文件', Icons.folder_open_outlined, Icons.folder_open),
    _NavItem('日程', Icons.calendar_month_outlined, Icons.calendar_month),
    _NavItem('智能体', Icons.auto_awesome_outlined, Icons.auto_awesome),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: const <Widget>[
          HomePage(),
          FilesPage(),
          AgentPage(),
          AgentChatPage(),
        ],
      ),
      bottomNavigationBar: _buildNavBar(),
    );
  }

  Widget _buildNavBar() {
    return Container(
      decoration: const BoxDecoration(
        color: SenColors.cream,
        border: Border(top: BorderSide(color: SenColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              for (var i = 0; i < _items.length; i++)
                Expanded(
                  child: _NavButton(
                    item: _items[i],
                    selected: i == _currentIndex,
                    onTap: () => setState(() => _currentIndex = i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  const _NavItem(this.label, this.icon, this.activeIcon);

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

/// 底部导航按钮：选中项弹性放大 + 草木绿药丸底。
class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutBack,
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedScale(
              scale: selected ? 1.16 : 1,
              duration: const Duration(milliseconds: 320),
              curve: Curves.elasticOut,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
                width: 44,
                height: 30,
                decoration: BoxDecoration(
                  color: selected ? SenColors.done : Colors.transparent,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  selected ? item.activeIcon : item.icon,
                  size: 20,
                  color: selected ? SenColors.textDark : SenColors.textMuted,
                ),
              ),
            ),
            const SizedBox(height: 2),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 260),
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? SenColors.textDark : SenColors.textMuted,
              ),
              child: Text(item.label),
            ),
          ],
        ),
      ),
    );
  }
}
