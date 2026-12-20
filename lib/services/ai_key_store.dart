import '../secrets.dart';

/// AI 密钥的运行时来源：App 内填写的密钥优先，其次回退到 secrets.dart。
class AiKeyStore {
  AiKeyStore._();

  static const String placeholderKey = '在这里填你的千问Key';
  static String _saved = '';

  /// 从本地 SQLite 读取后调用。
  static void load(String value) {
    _saved = value.trim();
  }

  static String get stored => _saved;

  static String get effective {
    if (_saved.isNotEmpty) {
      return _saved;
    }
    final fallback = kQwenApiKey.trim();
    return fallback == placeholderKey ? '' : fallback;
  }

  static bool get configured => effective.isNotEmpty;
}
