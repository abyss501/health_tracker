import 'package:material_ui/material_ui.dart';

/// 导入 PDF 要求页面：第 1 轮仅作说明，PDF 解析在下一轮接入。
class ImportPdfPage extends StatelessWidget {
  const ImportPdfPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('导入PDF要求')),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.picture_as_pdf_outlined,
                  size: 56,
                  color: Colors.grey[400],
                ),
                const SizedBox(height: 16),
                const Text(
                  'PDF解析将在下一轮接入',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Text(
                  '届时可以选择 PDF 文件，自动提取课程、标题与截止时间',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                ),
                const SizedBox(height: 24),
                FilledButton.tonalIcon(
                  onPressed: () => Navigator.of(context).pop(),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                  ),
                  icon: const Icon(Icons.arrow_back, size: 18),
                  label: const Text('返回'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
