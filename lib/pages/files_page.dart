import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../app_state.dart';
import '../database_helper.dart';
import '../services/ai_service.dart';
import '../services/backend_service.dart';
import '../widgets/fx_effects.dart';
import '../theme/sen_theme.dart';
import '../widgets/sen_art.dart';
import '../widgets/sen_widgets.dart';

/// 文件管家：选择本地作业文件 → AI 分类重命名 → 归档到应用目录。
class FilesPage extends StatefulWidget {
  const FilesPage({super.key, this.embedded = false});

  /// true 表示嵌入「智能体·文件」页签，不再自带 AppBar。
  final bool embedded;

  @override
  State<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<FilesPage> {
  final AIService _aiService = AIService();

  List<_PickedFile> _picked = <_PickedFile>[];
  List<Map<String, dynamic>> _suggestions = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _records = <Map<String, dynamic>>[];
  bool _recordsLoading = true;
  String? _recordsError;
  String? _scanError;
  String? _aiError;
  String? _archiveError;
  bool _scanning = false;
  bool _classifying = false;
  bool _archiving = false;

  bool get _busy => _scanning || _classifying || _archiving;

  @override
  void initState() {
    super.initState();
    _loadRecords();
    appDataVersion.addListener(_loadRecords);
  }

  @override
  void dispose() {
    appDataVersion.removeListener(_loadRecords);
    super.dispose();
  }

  Future<void> _loadRecords() async {
    if (mounted) {
      setState(() {
        _recordsLoading = true;
        _recordsError = null;
      });
    }
    try {
      final records = await DatabaseHelper.instance.queryAllFileRecords();
      if (!mounted) {
        return;
      }
      setState(() {
        _records = records;
        _recordsLoading = false;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _recordsLoading = false;
        _recordsError = senErrorText(e);
      });
    }
  }

  String _today() => DatabaseHelper.formatDateOnly(DateTime.now());

  String _timestamp() {
    final now = DateTime.now();
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    final hour = now.hour.toString().padLeft(2, '0');
    final minute = now.minute.toString().padLeft(2, '0');
    final second = now.second.toString().padLeft(2, '0');
    return '${now.year}$month$day$hour$minute$second';
  }

  String _formatSize(int bytes) {
    if (bytes <= 0) {
      return '大小未知';
    }
    if (bytes < 1024) {
      return '$bytes B';
    }
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String _safeName(String value) {
    final cleaned = value.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    return cleaned.isEmpty ? '未命名' : cleaned;
  }

  // ---------------- 扫描 ----------------

  Future<void> _scanFiles() async {
    if (_busy) {
      return;
    }
    setState(() {
      _scanning = true;
      _scanError = null;
      _aiError = null;
      _archiveError = null;
      _suggestions = <Map<String, dynamic>>[];
    });
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: <String>['pdf', 'docx', 'pptx', 'txt'],
      );
      if (!mounted) {
        return;
      }
      if (files.isEmpty) {
        setState(() => _scanning = false);
        return;
      }
      final picked = <_PickedFile>[];
      for (final file in files) {
        var size = 0;
        try {
          size = await file.xFile.length();
        } catch (_) {
          size = 0;
        }
        picked.add(
          _PickedFile(
            name: file.name,
            extension: (file.extension ?? '').toLowerCase(),
            size: size,
            readBytes: file.xFile.readAsBytes,
          ),
        );
      }
      setState(() {
        _scanning = false;
        _picked = picked;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _scanning = false;
        _scanError = '选择文件失败：${senErrorText(e)}';
      });
    }
  }

  // ---------------- AI 分类 ----------------

  Future<void> _classify() async {
    if (_picked.isEmpty || _classifying || _archiving) {
      return;
    }
    setState(() {
      _classifying = true;
      _aiError = null;
      _archiveError = null;
    });
    try {
      final names = _picked.map((file) => file.name).toList();
      final result = await _aiService.classifyFiles(names, _today());
      if (!mounted) {
        return;
      }
      setState(() {
        _classifying = false;
        _suggestions = result;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _classifying = false;
        _aiError = senErrorText(e);
      });
    }
  }

  _PickedFile? _matchPicked(String originalName, int index) {
    for (final file in _picked) {
      if (file.name == originalName) {
        return file;
      }
    }
    if (index >= 0 && index < _picked.length) {
      return _picked[index];
    }
    return null;
  }

  // ---------------- 归档 ----------------

  Future<void> _archive() async {
    if (_suggestions.isEmpty || _archiving) {
      return;
    }
    setState(() {
      _archiving = true;
      _archiveError = null;
    });
    try {
      final documents = await getApplicationDocumentsDirectory();
      final root = Directory(p.join(documents.path, '作业归档'));
      if (!await root.exists()) {
        await root.create(recursive: true);
      }
      final createdAt = DateTime.now().toIso8601String();
      var count = 0;
      for (var i = 0; i < _suggestions.length; i++) {
        final suggestion = _suggestions[i];
        final originalName = '${suggestion['original_name'] ?? ''}'.trim();
        final picked = _matchPicked(originalName, i);
        if (picked == null) {
          continue;
        }
        final course = '${suggestion['course'] ?? ''}'.trim();
        final courseName = course.isEmpty ? '未分类' : course;
        final newName = _resolveNewName(
          '${suggestion['new_name'] ?? ''}'.trim(),
          picked,
        );
        final courseDir = Directory(p.join(root.path, _safeName(courseName)));
        if (!await courseDir.exists()) {
          await courseDir.create(recursive: true);
        }
        final targetPath = await _resolveTargetPath(courseDir.path, newName);
        final bytes = await picked.readBytes();
        await File(targetPath).writeAsBytes(bytes, flush: true);
        await DatabaseHelper.instance.insertFileRecord(<String, dynamic>{
          'original_name': picked.name,
          'archived_path': targetPath,
          'new_name': p.basename(targetPath),
          'course_category': courseName,
          'file_type': picked.extension,
          'created_at': createdAt,
        });
        count++;
      }
      if (!mounted) {
        return;
      }
      if (count == 0) {
        setState(() {
          _archiving = false;
          _archiveError = '没有可归档的文件，请重新选择';
        });
        return;
      }
      setState(() {
        _archiving = false;
        _picked = <_PickedFile>[];
        _suggestions = <Map<String, dynamic>>[];
      });
      bumpDataVersion();
      if (!mounted) {
        return;
      }
      senToast(context, '已归档 $count 个文件');
      // 静默同步到后端；后端不可用时保留本地归档结果。
      unawaited(BackendService.instance.syncSilently());
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _archiving = false;
        _archiveError = '归档失败：${senErrorText(e)}';
      });
    }
  }

  String _resolveNewName(String aiName, _PickedFile picked) {
    final originalExtension =
        picked.extension.isEmpty ? '' : '.${picked.extension}';
    final candidate = _safeName(aiName.isEmpty ? picked.name : aiName);
    final candidateExtension = p.extension(candidate).toLowerCase();
    final hasSameExtension = originalExtension.isNotEmpty &&
        candidateExtension == '.${picked.extension}';
    if (!hasSameExtension && originalExtension.isNotEmpty) {
      final base = p.basenameWithoutExtension(candidate);
      return '${base.isEmpty ? p.basenameWithoutExtension(picked.name) : base}$originalExtension';
    }
    return candidate;
  }

  Future<String> _resolveTargetPath(String directoryPath, String fileName) async {
    var candidate = p.join(directoryPath, fileName);
    if (!await File(candidate).exists()) {
      return candidate;
    }
    final base = p.basenameWithoutExtension(fileName);
    final extension = p.extension(fileName);
    final stamp = _timestamp();
    candidate = p.join(directoryPath, '${base}_$stamp$extension');
    var index = 1;
    while (await File(candidate).exists()) {
      candidate = p.join(directoryPath, '${base}_${stamp}_$index$extension');
      index++;
    }
    return candidate;
  }

  Future<void> _deleteRecord(Map<String, dynamic> record) async {
    final name = '${record['new_name'] ?? ''}'.trim();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: SenColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SenMetrics.radius),
        ),
        title: const Text('删除归档'),
        content: Text('确定删除“$name”吗？归档文件也会一并删除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD98A8A)),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    try {
      await DatabaseHelper.instance.deleteFileRecord((record['id'] as num).toInt());
      final path = '${record['archived_path'] ?? ''}';
      if (path.isNotEmpty) {
        try {
          final file = File(path);
          if (await file.exists()) {
            await file.delete();
          }
        } catch (_) {
          // 记录已删除，本地文件清理失败不阻塞。
        }
      }
      bumpDataVersion();
      if (!mounted) {
        return;
      }
      senToast(context, '已删除归档记录');
    } catch (e) {
      if (!mounted) {
        return;
      }
      senToast(context, '删除失败：${senErrorText(e)}');
    }
  }

  // ---------------- 界面 ----------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: widget.embedded ? Colors.transparent : null,
      appBar: widget.embedded ? null : AppBar(title: const Text('文件管家')),
      body: RefreshIndicator(
        color: SenColors.green,
        onRefresh: _loadRecords,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, widget.embedded ? 4 : 16, 16, 24),
          children: [
            StaggeredEntry(index: 0, child: _buildHeader()),
            const SizedBox(height: SenMetrics.gap),
            StaggeredEntry(
              index: 1,
              child: Tactile3DStickerButton(
                onTap: _busy ? null : _scanFiles,
                enabled: !_busy,
                expand: true,
                radius: 14,
                depth: 5,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_scanning)
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    else
                      const Icon(Icons.document_scanner_outlined, size: 19),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _scanning ? '正在读取文件…' : '选择本地文件(PDF/DOCX/PPTX/TXT)',
                        style: const TextStyle(fontSize: 13),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_scanError != null) ...[
              const SizedBox(height: SenMetrics.gap),
              SenErrorCard(
                title: '选择文件失败',
                message: _scanError!,
                onRetry: _scanFiles,
              ),
            ],
            if (_picked.isNotEmpty) ...[
              const SizedBox(height: SenMetrics.gap),
              _buildPickedCard(),
            ],
            if (_classifying) ...[
              const SizedBox(height: SenMetrics.gap),
              const SenPulseLoading(text: '智能体思考中…正在分类文件'),
            ],
            if (_aiError != null) ...[
              const SizedBox(height: SenMetrics.gap),
              SenErrorCard(
                title: 'AI分类失败',
                message: '$_aiError\n已选文件仍保留，可直接重试',
                onRetry: _classify,
              ),
            ],
            if (_archiveError != null) ...[
              const SizedBox(height: SenMetrics.gap),
              SenErrorCard(
                title: '归档失败',
                message: _archiveError!,
                onRetry: _archive,
              ),
            ],
            if (_suggestions.isNotEmpty) ...[
              const SizedBox(height: SenMetrics.gap),
              _buildSuggestionCard(),
            ],
            const SizedBox(height: 24),
            const SenSectionTitle(title: '已归档文件', icon: Icons.folder_open_outlined),
            _buildRecords(),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final pending = _picked.length;
    final archived = _records.length;
    final total = pending + archived;
    final ratio = total == 0 ? 0.0 : archived / total;
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFFF3F7F0), Color(0xFFFFFDF9)],
        ),
        borderRadius: BorderRadius.circular(SenMetrics.radius),
        border: Border.all(color: SenColors.line),
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          const SenCat(size: 64, showBowl: false),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const <Widget>[
                Text(
                  '把作业文件收进小抽屉',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: SenColors.textDark,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'AI 识别课程与作业，生成规范文件名后归档到应用目录',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.5,
                    color: SenColors.textBody,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SenProgressRing(
            value: ratio,
            size: 66,
            stroke: 7,
            center: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$archived',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: SenColors.textDark,
                  ),
                ),
                const Text(
                  '已归档',
                  style: TextStyle(fontSize: 8.5, color: SenColors.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPickedCard() {
    return SenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '待处理文件',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: SenColors.textDark,
                ),
              ),
              const SizedBox(width: 6),
              SenTag(text: '${_picked.length} 个', color: SenColors.sky),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < _picked.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  const Icon(
                    Icons.insert_drive_file_outlined,
                    size: 16,
                    color: SenColors.textMuted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _picked[i].name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: SenColors.textDark),
                    ),
                  ),
                  Text(
                    '.${_picked[i].extension} · ${_formatSize(_picked[i].size)}',
                    style: const TextStyle(fontSize: 10.5, color: SenColors.textMuted),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          FilledButton.icon(
            onPressed: _busy ? null : _classify,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44)),
            icon: const Icon(Icons.auto_awesome, size: 17),
            label: const Text('AI智能分类并重命名'),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestionCard() {
    return SenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'AI 归档建议',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: SenColors.textDark,
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < _suggestions.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: StaggeredEntry(
                index: i,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_suggestions[i]['original_name'] ?? ''}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: SenColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.arrow_forward, size: 14, color: SenColors.green),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${_suggestions[i]['new_name'] ?? ''}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: SenColors.textDark,
                            ),
                          ),
                        ),
                        SenTag(
                          text: '${_suggestions[i]['course'] ?? '未分类'}',
                          color: SenColors.done,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          Tactile3DStickerButton(
            onTap: _busy ? null : _archive,
            enabled: !_busy,
            expand: true,
            radius: 13,
            depth: 4,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_archiving)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                else
                  const Icon(Icons.save_alt, size: 18),
                const SizedBox(width: 8),
                Text(_archiving ? '正在归档…' : '确认归档',
                    style: const TextStyle(fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecords() {
    if (_recordsLoading) {
      return const Padding(
        padding: EdgeInsets.only(top: 8),
        child: SenPulseLoading(text: '正在读取归档记录…'),
      );
    }
    if (_recordsError != null) {
      return SenErrorCard(
        title: '归档记录加载失败',
        message: _recordsError!,
        onRetry: _loadRecords,
      );
    }
    if (_records.isEmpty) {
      return SenEmptyState(
        message: '还没有归档文件\n点上方按钮选择作业文件，让 AI 帮你归类',
        actionLabel: '选择本地文件',
        onAction: _busy ? null : _scanFiles,
        showBowl: true,
      );
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 340),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SizeTransition(
          sizeFactor: animation,
          alignment: Alignment.topCenter,
          child: child,
        ),
      ),
      child: Column(
        key: ValueKey<int>(_records.length),
        children: [
          for (var i = 0; i < _records.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child:
                  StaggeredEntry(index: i, child: _buildRecordItem(_records[i])),
            ),
        ],
      ),
    );
  }

  Widget _buildRecordItem(Map<String, dynamic> record) {
    final newName = '${record['new_name'] ?? ''}'.trim();
    final course = '${record['course_category'] ?? ''}'.trim();
    final archivedPath = '${record['archived_path'] ?? ''}'.trim();
    final createdAt = '${record['created_at'] ?? ''}';
    final dateText = createdAt.contains('T')
        ? createdAt.split('T').first
        : createdAt;
    return SenCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: SenColors.lilac.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.description_outlined, size: 17, color: SenColors.textDark),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  newName.isEmpty ? '${record['original_name'] ?? ''}' : newName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: SenColors.textDark,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    SenTag(text: course.isEmpty ? '未分类' : course, color: SenColors.done),
                    const SizedBox(width: 6),
                    Text(
                      dateText,
                      style: const TextStyle(fontSize: 10, color: SenColors.textMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '归档路径：$archivedPath',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 9.5, color: SenColors.textMuted),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => _deleteRecord(record),
            icon: const Icon(Icons.delete_outline, size: 18),
            color: SenColors.textMuted,
            tooltip: '删除',
          ),
        ],
      ),
    );
  }
}

/// 待归档文件：名称、扩展名、大小与读取字节回调。
class _PickedFile {
  _PickedFile({
    required this.name,
    required this.extension,
    required this.size,
    required this.readBytes,
  });

  final String name;
  final String extension;
  final int size;
  final Future<Uint8List> Function() readBytes;
}
