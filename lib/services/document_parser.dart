import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:xml/xml.dart';

/// 文档文本提取器：支持 PDF / DOCX / PPTX / TXT。
///
/// 不支持的格式（旧版 .doc/.ppt、未知扩展名）抛出友好异常，
/// 由调用方展示错误卡片并保留用户输入。
class DocumentParser {
  const DocumentParser._();

  static const String _pdfNoTextMessage = '没有从PDF中识别出文字，请手动填写或粘贴文字';
  static const String _legacyMessage = '暂不支持旧版.doc/.ppt，请另存为.docx/.pptx或直接粘贴文字';
  static const String _unsupportedMessage = '暂不支持该格式，请使用PDF/DOCX/PPTX/TXT或直接粘贴文字';

  /// 根据文件扩展名提取文本内容。
  static Future<String> extractTextFromBytes(
    String fileName,
    List<int> bytes,
  ) async {
    final extension = fileName.contains('.')
        ? fileName.substring(fileName.lastIndexOf('.') + 1).toLowerCase().trim()
        : '';
    switch (extension) {
      case 'pdf':
        return _extractPdf(bytes);
      case 'docx':
        return _extractDocx(bytes);
      case 'pptx':
        return _extractPptx(bytes);
      case 'txt':
        return utf8.decode(bytes, allowMalformed: true);
      case 'doc':
      case 'ppt':
        throw Exception(_legacyMessage);
      default:
        throw Exception(_unsupportedMessage);
    }
  }

  // ---------------- PDF ----------------

  static String _extractPdf(List<int> bytes) {
    PdfDocument? document;
    String text = '';
    try {
      document = PdfDocument(inputBytes: bytes);
      final extractor = PdfTextExtractor(document);
      final buffer = StringBuffer();
      final pageCount = document.pages.count;
      for (var i = 0; i < pageCount; i++) {
        final pageText = extractor.extractText(
          startPageIndex: i,
          endPageIndex: i,
        );
        if (pageText.isNotEmpty) {
          buffer.writeln(pageText);
        }
      }
      text = buffer.toString().trim();
    } catch (_) {
      throw Exception('PDF解析失败，请确认文件未损坏或换一个文件重试');
    } finally {
      document?.dispose();
    }
    if (text.isEmpty) {
      throw Exception(_pdfNoTextMessage);
    }
    return text;
  }

  // ---------------- DOCX ----------------

  static String _extractDocx(List<int> bytes) {
    final buffer = StringBuffer();
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final entry = _findEntry(archive, 'word/document.xml');
      if (entry == null) {
        throw Exception('DOCX中未找到正文内容，请确认文件完整');
      }
      final xmlText = utf8.decode(entry.content, allowMalformed: true);
      final document = XmlDocument.parse(xmlText);
      for (final node in document.findAllElements('w:t')) {
        buffer.write(node.innerText);
      }
    } on Exception catch (error) {
      if (_isFriendlyError(error)) {
        rethrow;
      }
      throw Exception('DOCX解析失败，请确认文件未损坏或直接粘贴文字');
    }
    final text = buffer.toString().trim();
    if (text.isEmpty) {
      throw Exception('没有从DOCX中识别出文字，请手动填写或粘贴文字');
    }
    return text;
  }

  // ---------------- PPTX ----------------

  static String _extractPptx(List<int> bytes) {
    final buffer = StringBuffer();
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final slides = <_SlideEntry>[];
      for (final file in archive.files) {
        final match =
            RegExp(r'^ppt/slides/slide(\d+)\.xml$').firstMatch(file.name);
        if (match != null) {
          slides.add(
            _SlideEntry(number: int.parse(match.group(1)!), file: file),
          );
        }
      }
      slides.sort((a, b) => a.number.compareTo(b.number));
      if (slides.isEmpty) {
        throw Exception('PPTX中未找到幻灯片内容，请确认文件完整');
      }
      for (final slide in slides) {
        final document = XmlDocument.parse(
          utf8.decode(slide.file.content, allowMalformed: true),
        );
        for (final node in document.findAllElements('a:t')) {
          buffer.write(node.innerText);
        }
        buffer.writeln();
      }
    } on Exception catch (error) {
      if (_isFriendlyError(error)) {
        rethrow;
      }
      throw Exception('PPTX解析失败，请确认文件未损坏或直接粘贴文字');
    }
    final text = buffer.toString().trim();
    if (text.isEmpty) {
      throw Exception('没有从PPTX中识别出文字，请手动填写或粘贴文字');
    }
    return text;
  }

  static ArchiveFile? _findEntry(Archive archive, String path) {
    for (final file in archive.files) {
      if (file.name == path) {
        return file;
      }
    }
    return null;
  }

  /// 自己抛出的友好提示原样向上传递，其余包装成统一文案。
  static bool _isFriendlyError(Object error) {
    final message = error.toString();
    return message.startsWith('Exception: 暂不支持') ||
        message.startsWith('Exception: 没有') ||
        message.startsWith('Exception: DOCX中未找到') ||
        message.startsWith('Exception: PPTX中未找到');
  }
}

/// PPTX 中按序号排序的幻灯片条目。
class _SlideEntry {
  _SlideEntry({required this.number, required this.file});

  final int number;
  final ArchiveFile file;
}
