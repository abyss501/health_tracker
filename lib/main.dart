import 'package:material_ui/material_ui.dart';

import 'database_helper.dart';
import 'pages/agent_hub_page.dart';
import 'pages/home_page.dart';
import 'pages/schedule_page.dart';
import 'services/backend_service.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';
import 'widgets/fx_effects.dart';
import 'widgets/screen_background.dart';
import 'widgets/sticker_decor.dart';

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
          themeAnimationDuration: const Duration(milliseconds: 600),
          themeAnimationCurve: Curves.easeInOut,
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
      body: IndexedStack(
        index: _currentIndex,
        children: const <Widget>[
          ScreenBackground(asset: AppImages.home, child: HomePage()),
          SchedulePage(),
          AgentHubPage(),
        ],
      ),
      bottomNavigationBar: _buildNavBar(),
    );
  }

  Widget _buildNavBar() {
    final palette = ThemeController.instance.palette;
    return Container(
      decoration: BoxDecoration(
        color: palette.background.withValues(alpha: 0.84),
        border: Border(top: BorderSide(color: palette.line.withValues(alpha: 0.8))),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: palette.shadow.withValues(alpha: 0.5),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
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
class _NavButton extends StatefulWidget {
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
  State<_NavButton> createState() => _NavButtonState();
}

class _NavButtonState extends State<_NavButton> {
  bool _pressed = false;
  final GlobalKey<BurstLayerState> _layerKey = GlobalKey<BurstLayerState>();

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final palette = widget.palette;
    final selected = widget.selected;
    return GestureDetector(
      onTapDown: (details) {
        setState(() => _pressed = true);
        _layerKey.currentState?.burst(details.localPosition, color: palette.primary);
      },
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedScale(
            scale: _pressed ? 0.9 : 1,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOutBack,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedScale(
                  scale: selected ? 1.14 : 1,
                  duration: const Duration(milliseconds: 380),
                  curve: Curves.elasticOut,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 320),
                    curve: Curves.easeOutCubic,
                    width: selected ? 58 : 46,
                    height: 30,
                    decoration: BoxDecoration(
                      color: selected ? palette.done : Colors.transparent,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        Icon(
                          selected ? item.activeIcon : item.icon,
                          size: 20,
                          color: selected ? palette.textDark : palette.textMuted,
                        ),
                        if (selected)
                          Positioned(
                            right: -10,
                            top: -8,
                            child: DecorSticker(
                              asset: elementStickerFor(item.label),
                              size: 14,
                              angle: 0.25,
                            ),
                          ),
                      ],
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
          ),
          Positioned.fill(child: BurstLayer(key: _layerKey)),
        ],
      ),
    );
  }
}
