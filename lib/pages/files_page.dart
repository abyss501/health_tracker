import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../database_helper.dart';
import '../services/ai_service.dart';

/// 文件管家：扫描本地作业文件 → AI 分类重命名 → 归档到应用目录。
class FilesPage extends StatefulWidget {
  const FilesPage({super.key});

  @override
  State<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<FilesPage> {
  final AIService _aiService = AIService();

  late Future<List<Map<String, dynamic>>> _recordsFuture;

  List<_PickedFile> _picked = <_PickedFile>[];
  List<Map<String, dynamic>> _suggestions = <Map<String, dynamic>>[];
  String? _scanError;
  String? _aiError;
  String? _archiveError;
  bool _isScanning = false;
  bool _isClassifying = false;
  bool _isArchiving = false;

  bool get _isBusy => _isScanning || _isClassifying || _isArchiving;

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  void _loadRecords() {
    _recordsFuture = DatabaseHelper.instance.queryAllFileRecords();
  }

  void _reloadRecords() {
    setState(_loadRecords);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _errorMessage(Object error) {
    final message = error.toString();
    if (message.startsWith('Exception: ')) {
      return message.substring('Exception: '.length);
    }
    return message;
  }

  String _todayText() {
    final now = DateTime.now();
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    return '${now.year}-$month-$day';
  }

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

  /// 去掉文件名中的非法字符，避免创建目录或文件失败。
  String _safeName(String value) {
    final cleaned = value.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    return cleaned.isEmpty ? '未命名' : cleaned;
  }

  // ---------------- 扫描 ----------------

  Future<void> _scanFiles() async {
    if (_isBusy) {
      return;
    }
    setState(() {
      _isScanning = true;
      _scanError = null;
      _aiError = null;
      _archiveError = null;
      _suggestions = <Map<String, dynamic>>[];
    });
    try {
      final files = await FilePicker.pickFiles();
      if (files.isEmpty) {
        if (!mounted) {
          return;
        }
        setState(() {
          _isScanning = false;
        });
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
      if (!mounted) {
        return;
      }
      setState(() {
        _isScanning = false;
        _picked = picked;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isScanning = false;
        _scanError = '选择文件失败：${_errorMessage(e)}';
      });
    }
  }

  Future<void> _scanDirectory() async {
    if (_isBusy) {
      return;
    }
    setState(() {
      _isScanning = true;
      _scanError = null;
      _aiError = null;
      _archiveError = null;
      _suggestions = <Map<String, dynamic>>[];
    });
    try {
      final directoryUri = await FilePicker.pickDirectory();
      if (directoryUri == null) {
        if (!mounted) {
          return;
        }
        setState(() {
          _isScanning = false;
        });
        return;
      }
      if (directoryUri.scheme != 'file') {
        throw Exception('该目录无法直接读取，请改用「扫描本地作业文件」选择文件');
      }
      final directory = Directory(directoryUri.toFilePath());
      if (!await directory.exists()) {
        throw Exception('目录不存在或无法访问');
      }
      final entities = await directory.list(followLinks: false).toList();
      final picked = <_PickedFile>[];
      for (final entity in entities) {
        if (entity is! File) {
          continue;
        }
        final name = p.basename(entity.path);
        if (name.startsWith('.')) {
          continue;
        }
        var size = 0;
        try {
          size = await entity.length();
        } catch (_) {
          size = 0;
        }
        picked.add(
          _PickedFile(
            name: name,
            extension: p.extension(name).replaceFirst('.', '').toLowerCase(),
            size: size,
            readBytes: entity.readAsBytes,
          ),
        );
      }
      if (!mounted) {
        return;
      }
      if (picked.isEmpty) {
        setState(() {
          _isScanning = false;
          _scanError = '该文件夹中没有可归档的文件';
        });
        return;
      }
      setState(() {
        _isScanning = false;
        _picked = picked;
      });
      _showMessage('已扫描到 ${picked.length} 个文件');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isScanning = false;
        _scanError = '无法访问该文件夹：${_errorMessage(e)}';
      });
    }
  }

  // ---------------- AI 分类 ----------------

  Future<void> _classify() async {
    if (_picked.isEmpty || _isClassifying) {
      return;
    }
    setState(() {
      _isClassifying = true;
      _aiError = null;
      _archiveError = null;
    });
    try {
      final names = _picked.map((file) => file.name).toList();
      final result = await _aiService.classifyFiles(names, _todayText());
      if (!mounted) {
        return;
      }
      setState(() {
        _isClassifying = false;
        _suggestions = result;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isClassifying = false;
        _aiError = _errorMessage(e);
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
    if (_suggestions.isEmpty || _isArchiving) {
      return;
    }
    setState(() {
      _isArchiving = true;
      _archiveError = null;
    });
    try {
      final documentsDirectory = await getApplicationDocumentsDirectory();
      final rootDirectory = Directory(
        p.join(documentsDirectory.path, '作业归档'),
      );
      if (!await rootDirectory.exists()) {
        await rootDirectory.create(recursive: true);
      }

      final createdAt = DateTime.now().toIso8601String();
      var archivedCount = 0;
      for (var i = 0; i < _suggestions.length; i++) {
        final suggestion = _suggestions[i];
        final originalName =
            (suggestion['original_name'] as String?)?.trim() ?? '';
        final picked = _matchPicked(originalName, i);
        if (picked == null) {
          continue;
        }
        final course = (suggestion['course'] as String?)?.trim() ?? '';
        final courseName = course.isEmpty ? '未分类' : course;
        final newName = _resolveNewName(
          (suggestion['new_name'] as String?)?.trim() ?? '',
          picked,
        );

        final courseDirectory = Directory(
          p.join(rootDirectory.path, _safeName(courseName)),
        );
        if (!await courseDirectory.exists()) {
          await courseDirectory.create(recursive: true);
        }
        final targetPath = await _resolveTargetPath(
          courseDirectory.path,
          newName,
        );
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
        archivedCount++;
      }

      if (!mounted) {
        return;
      }
      if (archivedCount == 0) {
        setState(() {
          _isArchiving = false;
          _archiveError = '没有可归档的文件，请重新扫描';
        });
        return;
      }
      setState(() {
        _isArchiving = false;
        _picked = <_PickedFile>[];
        _suggestions = <Map<String, dynamic>>[];
      });
      _loadRecords();
      _showMessage('已归档$archivedCount个文件');
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isArchiving = false;
        _archiveError = '归档失败：${_errorMessage(e)}';
      });
    }
  }

  /// 保证新文件名合法且保留原扩展名。
  String _resolveNewName(String aiName, _PickedFile picked) {
    final originalExtension = picked.extension.isEmpty
        ? ''
        : '.${picked.extension}';
    final candidate = _safeName(
      aiName.isEmpty ? picked.name : aiName,
    );
    final candidateExtension = p.extension(candidate).toLowerCase();
    final expectedExtension = picked.extension.toLowerCase();
    final hasSameExtension =
        originalExtension.isNotEmpty &&
        candidateExtension == '.$expectedExtension';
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

  // ---------------- 删除归档 ----------------

  Future<void> _deleteRecord(Map<String, dynamic> record) async {
    final name = (record['new_name'] as String?)?.trim() ?? '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除归档记录'),
        content: Text('确定删除“$name”吗？归档文件也会一并删除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    try {
      final id = (record['id'] as num).toInt();
      await DatabaseHelper.instance.deleteFileRecord(id);
      final archivedPath = (record['archived_path'] as String?) ?? '';
      if (archivedPath.isNotEmpty) {
        try {
          final file = File(archivedPath);
          if (await file.exists()) {
            await file.delete();
          }
        } catch (_) {
          // 记录已删除，归档文件清理失败不影响结果。
        }
      }
      if (!mounted) {
        return;
      }
      _reloadRecords();
      _showMessage('已删除归档记录');
    } catch (e) {
      if (!mounted) {
        return;
      }
      _showMessage('删除失败：$e');
    }
  }

  // ---------------- 界面 ----------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('文件管家')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildIntroCard(),
            const SizedBox(height: 16),
            _buildScanButtons(),
            if (_isScanning) ...[
              const SizedBox(height: 16),
              _buildLoadingCard('正在读取所选文件…'),
            ],
            if (_scanError != null) ...[
              const SizedBox(height: 16),
              _buildErrorCard(
                title: '扫描失败',
                message: _scanError!,
                onRetry: _scanFiles,
              ),
            ],
            if (_picked.isNotEmpty) ...[
              const SizedBox(height: 16),
              _buildPickedCard(),
            ],
            if (_isClassifying) ...[
              const SizedBox(height: 16),
              _buildLoadingCard('正在调用AI分类与重命名…'),
            ],
            if (_aiError != null) ...[
              const SizedBox(height: 16),
              _buildErrorCard(
                title: 'AI分类失败',
                message: _aiError!,
                onRetry: _classify,
              ),
            ],
            if (_archiveError != null) ...[
              const SizedBox(height: 16),
              _buildErrorCard(
                title: '归档失败',
                message: _archiveError!,
                onRetry: _archive,
              ),
            ],
            if (_suggestions.isNotEmpty) ...[
              const SizedBox(height: 16),
              _buildSuggestionCard(),
            ],
            const SizedBox(height: 24),
            const Text(
              '已归档文件',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            _buildArchivedSection(),
          ],
        ),
      ),
    );
  }

  Widget _buildCard({required Widget child}) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey[200]!),
      ),
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );
  }

  Widget _buildIntroCard() {
    return _buildCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.folder_open_outlined, size: 20, color: Colors.teal),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '选择本地作业文件或文件夹，AI识别课程与作业并生成规范文件名，归档到应用本地目录',
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: Colors.grey[700],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScanButtons() {
    return Column(
      children: [
        FilledButton.icon(
          onPressed: _isBusy ? null : _scanFiles,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.teal,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(48),
          ),
          icon: const Icon(Icons.document_scanner_outlined),
          label: const Text('扫描本地作业文件'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _isBusy ? null : _scanDirectory,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(44),
          ),
          icon: const Icon(Icons.folder_open, size: 18),
          label: const Text('选择文件夹扫描'),
        ),
      ],
    );
  }

  Widget _buildLoadingCard(String text) {
    return _buildCard(
      child: Row(
        children: [
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }

  Widget _buildErrorCard({
    required String title,
    required String message,
    required VoidCallback onRetry,
  }) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.red.withValues(alpha: 0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.error_outline, size: 20, color: Colors.red[400]),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              message,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: Colors.grey[700],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: _isBusy ? null : onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPickedCard() {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '待处理文件',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 8),
              Text(
                '${_picked.length} 个',
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Column(
            children: [
              for (var i = 0; i < _picked.length; i++) ...[
                _buildPickedItem(_picked[i]),
                if (i < _picked.length - 1) const SizedBox(height: 10),
              ],
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _isBusy ? null : _classify,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.teal,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(48),
            ),
            icon: const Icon(Icons.auto_awesome, size: 18),
            label: const Text('AI智能分类并重命名'),
          ),
        ],
      ),
    );
  }

  Widget _buildPickedItem(_PickedFile file) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.insert_drive_file_outlined, size: 18, color: Colors.grey[500]),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            file.name,
            style: const TextStyle(fontSize: 13),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '${file.extension.isEmpty ? '无扩展名' : '.${file.extension}'} · ${_formatSize(file.size)}',
          style: TextStyle(fontSize: 12, color: Colors.grey[600]),
        ),
      ],
    );
  }

  Widget _buildSuggestionCard() {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'AI归档建议',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          Column(
            children: [
              for (var i = 0; i < _suggestions.length; i++) ...[
                _buildSuggestionItem(_suggestions[i]),
                if (i < _suggestions.length - 1) const SizedBox(height: 12),
              ],
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _isBusy ? null : _archive,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.teal,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(48),
            ),
            icon: _isArchiving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.save_alt, size: 18),
            label: Text(_isArchiving ? '正在归档…' : '确认归档'),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestionItem(Map<String, dynamic> suggestion) {
    final originalName = (suggestion['original_name'] as String?) ?? '';
    final newName = (suggestion['new_name'] as String?) ?? '';
    final course = (suggestion['course'] as String?) ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          originalName,
          style: TextStyle(fontSize: 13, color: Colors.grey[600]),
        ),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.arrow_forward, size: 16, color: Colors.teal),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                newName,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.teal.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            course.isEmpty ? '未分类' : course,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.teal,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildArchivedSection() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _recordsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _buildCard(
            child: const SizedBox(
              height: 80,
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        if (snapshot.hasError) {
          return _buildErrorCard(
            title: '已归档文件加载失败',
            message: '${snapshot.error}',
            onRetry: _reloadRecords,
          );
        }
        final records = snapshot.data ?? const <Map<String, dynamic>>[];
        if (records.isEmpty) {
          return _buildCard(
            child: Column(
              children: [
                Icon(
                  Icons.folder_open_outlined,
                  size: 48,
                  color: Colors.grey[400],
                ),
                const SizedBox(height: 12),
                Text(
                  '还没有归档文件，点击上方按钮选择作业文件',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Colors.grey[700]),
                ),
              ],
            ),
          );
        }
        return Column(
          children: [
            for (var i = 0; i < records.length; i++) ...[
              _buildArchivedItem(records[i]),
              if (i < records.length - 1) const SizedBox(height: 16),
            ],
          ],
        );
      },
    );
  }

  Widget _buildArchivedItem(Map<String, dynamic> record) {
    final newName = (record['new_name'] as String?)?.trim() ?? '';
    final course = (record['course_category'] as String?)?.trim() ?? '';
    final archivedPath = (record['archived_path'] as String?)?.trim() ?? '';
    final createdAt = (record['created_at'] as String?)?.trim() ?? '';
    final displayName = newName.isEmpty
        ? ((record['original_name'] as String?) ?? '')
        : newName;
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey[200]!),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    displayName,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => _deleteRecord(record),
                  icon: Icon(Icons.delete_outline, color: Colors.red[400]),
                  tooltip: '删除',
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.teal.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    course.isEmpty ? '未分类' : course,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.teal,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    createdAt,
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '归档路径：$archivedPath',
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ],
        ),
      ),
    );
  }
}

/// 待归档文件：名称、扩展名、大小与读取字节的回调。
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
