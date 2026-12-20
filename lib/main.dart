import 'package:material_ui/material_ui.dart';

import 'database_helper.dart';
import 'pages/agent_hub_page.dart';
import 'pages/home_page.dart';
import 'pages/schedule_page.dart';
import 'services/backend_service.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';
import 'widgets/fx.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DatabaseHelper.instance.database;
  await ThemeController.instance.load();
  await BackendService.instance.load();
  runApp(const PersonalAgentApp());
}

/// 《个人事务与作业管家》：多主题治愈风。
class PersonalAgentApp extends StatelessWidget {
  const PersonalAgentApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ThemeController.instance,
      builder: (context, _) {
        final palette = ThemeController.instance.palette;
        return MaterialApp(
          title: '个人事务与作业管家',
          debugShowCheckedModeBanner: false,
          theme: AppThemeBuilder.build(palette),
          home: const MainPage(),
        );
      },
    );
  }
}

/// 主框架：看板 / 日程 / 智能体·文件 三个 Tab。
class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  int _currentIndex = 0;

  static const List<_NavItem> _items = <_NavItem>[
    _NavItem('看板', Icons.spa_outlined, Icons.spa),
    _NavItem('日程', Icons.calendar_month_outlined, Icons.calendar_month),
    _NavItem('智能体·文件', Icons.auto_awesome_outlined, Icons.auto_awesome),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: IndexedStack(
          index: _currentIndex,
          children: const <Widget>[
            HomePage(),
            SchedulePage(),
            AgentHubPage(),
          ],
        ),
      ),
      bottomNavigationBar: _buildNavBar(),
    );
  }

  Widget _buildNavBar() {
    final palette = ThemeController.instance.palette;
    return Container(
      decoration: BoxDecoration(
        color: palette.background,
        border: Border(top: BorderSide(color: palette.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              for (var i = 0; i < _items.length; i++)
                Expanded(
                  child: _NavButton(
                    item: _items[i],
                    selected: i == _currentIndex,
                    palette: palette,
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

/// 底部导航按钮：选中弹性放大 + 主题色药丸底。
class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final AppPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedScale(
            scale: selected ? 1.14 : 1,
            duration: const Duration(milliseconds: 320),
            curve: Curves.elasticOut,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              width: 54,
              height: 30,
              decoration: BoxDecoration(
                color: selected ? palette.done : Colors.transparent,
                borderRadius: BorderRadius.circular(15),
              ),
              child: Icon(
                selected ? item.activeIcon : item.icon,
                size: 20,
                color: selected ? palette.textDark : palette.textMuted,
              ),
            ),
          ),
          const SizedBox(height: 2),
          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 240),
            style: TextStyle(
              fontSize: 11,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? palette.textDark : palette.textMuted,
            ),
            child: Text(item.label),
          ),
        ],
      ),
    );
  }
}
