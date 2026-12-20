import 'package:material_ui/material_ui.dart';

import '../theme/theme_controller.dart';
import '../widgets/fx_effects.dart';
import '../widgets/screen_background.dart';
import '../widgets/sen_widgets.dart';
import 'admin_page.dart';
import 'agent_chat_page.dart';
import 'agent_log_page.dart';
import 'files_page.dart';
import 'import_pdf_page.dart';

/// 智能体 · 文件：两个子页签合并原「智能体」与「文件管家 / 导入解析」。
class AgentHubPage extends StatefulWidget {
  const AgentHubPage({super.key});

  @override
  State<AgentHubPage> createState() => _AgentHubPageState();
}

class _AgentHubPageState extends State<AgentHubPage> {
  int _tab = 0;

  Future<void> _openPage(Widget page) async {
    await Navigator.of(context).push(senRoute<void>(page));
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThemeController.instance.palette;
    return NatureScaffold(
      asset: AppImages.hub,
      appBar: AppBar(
        title: const Text('智能体 · 文件'),
        actions: [
          if (_tab == 1)
            IconButton(
              tooltip: '粘贴通知/导入文档',
              onPressed: () => _openPage(const ImportPdfPage()),
              icon: const Icon(Icons.note_add_outlined, size: 21),
            ),
          IconButton(
            tooltip: '调用日志',
            onPressed: () => _openPage(const AgentLogPage()),
            icon: const Icon(Icons.receipt_long_outlined, size: 21),
          ),
          IconButton(
            tooltip: '后台管理',
            onPressed: () => _openPage(const AdminPage()),
            icon: const Icon(Icons.settings_outlined, size: 21),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: palette.done.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _buildTabButton(
                      index: 0,
                      label: '智能体指令',
                      icon: Icons.auto_awesome,
                    ),
                  ),
                  Expanded(
                    child: _buildTabButton(
                      index: 1,
                      label: '文件归档与解析',
                      icon: Icons.folder_open,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _tab,
              children: const <Widget>[
                AgentChatPage(embedded: true),
                FilesPage(embedded: true),
              ],
            ),
          ),
          if (_tab == 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _openPage(const ImportPdfPage()),
                  icon: const Icon(Icons.upload_file, size: 18),
                  label: const Text('粘贴口头通知 / 导入 PDF·Word·PPT·TXT'),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTabButton({
    required int index,
    required String label,
    required IconData icon,
  }) {
    final palette = ThemeController.instance.palette;
    final selected = _tab == index;
    return FxTapBurst(
      onTap: () => setState(() => _tab = index),
      color: palette.primary,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? palette.card : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
          boxShadow: selected
              ? <BoxShadow>[
                  BoxShadow(
                    color: palette.shadow,
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? palette.textDark : palette.textMuted,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? palette.textDark : palette.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
