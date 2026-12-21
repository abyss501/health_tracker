import 'package:material_ui/material_ui.dart';

import '../database_helper.dart';
import 'app_theme.dart';

/// 把 `#RRGGBB` 解析成 Color，失败时回退。
Color hexToColor(String? value, Color fallback) {
  final text = (value ?? '').trim().replaceFirst('#', '');
  if (text.length != 6) {
    return fallback;
  }
  final parsed = int.tryParse(text, radix: 16);
  if (parsed == null) {
    return fallback;
  }
  return Color(0xFF000000 | parsed);
}

/// 把 Color 转成 `#RRGGBB`。
String colorToHex(Color color) {
  final value = color.toARGB32() & 0x00FFFFFF;
  return '#${value.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

/// 全局主题与外观设置控制器：切换主题后全应用即时生效。
class ThemeController extends ChangeNotifier {
  ThemeController._();

  static final ThemeController instance = ThemeController._();

  AppPalette palette = AppThemeCatalog.sage;

  String themeId = AppThemeId.sage;
  String customPrimary = '#8FB996';
  String customBackground = '#FAF7F2';
  String backgroundImage = 'none';
  bool stickerEnabled = true;
  bool particleEnabled = true;
  bool shakeEnabled = true;
  bool press3dEnabled = true;
  String doneStyle = 'strikethrough';
  String colorMode = 'category';
  int dailyFocusGoal = 60;
  String aiModel = 'qwen-turbo';

  bool loaded = false;
  Map<String, dynamic> prefs = <String, dynamic>{};

  /// 背景图素材路径，空字符串表示无背景。
  String get backgroundAsset => AppBackgroundOption.assetOf(backgroundImage);

  /// 读取偏好并应用主题（应用启动时调用一次）。
  Future<void> load() async {
    try {
      final data = await DatabaseHelper.instance.getUserPreferences();
      _apply(data);
    } catch (_) {
      // 首次启动或数据库不可用时保持默认主题。
      palette = AppThemeCatalog.sage;
    }
    loaded = true;
    notifyListeners();
  }

  void _apply(Map<String, dynamic> data) {
    prefs = data;
    themeId = '${data['theme_id'] ?? AppThemeId.sage}';
    customPrimary = '${data['custom_primary_color'] ?? '#8FB996'}';
    customBackground = '${data['custom_bg_color'] ?? '#FAF7F2'}';
    backgroundImage = '${data['background_image'] ?? 'none'}';
    stickerEnabled = ((data['sticker_enabled'] as num?)?.toInt() ?? 1) == 1;
    particleEnabled = ((data['particle_enabled'] as num?)?.toInt() ?? 1) == 1;
    shakeEnabled = ((data['shake_enabled'] as num?)?.toInt() ?? 1) == 1;
    press3dEnabled = ((data['press_3d_enabled'] as num?)?.toInt() ?? 1) == 1;
    doneStyle = '${data['done_style'] ?? 'strikethrough'}';
    colorMode = '${data['color_mode'] ?? 'category'}';
    dailyFocusGoal = (data['daily_focus_goal'] as num?)?.toInt() ?? 60;
    aiModel = _normalizeModel(data['ai_model']);
    palette = _resolvePalette();
  }

  /// 模型名必须干净，否则拼进请求体会被百炼判为 404 模型不存在。
  static String _normalizeModel(Object? raw) {
    final text = '${raw ?? ''}'.trim();
    if (text.isEmpty) {
      return 'qwen-turbo';
    }
    return text;
  }

  AppPalette _resolvePalette() {
    if (themeId == AppThemeId.custom) {
      return AppThemeCatalog.custom(
        primary: hexToColor(customPrimary, AppThemeCatalog.sage.primary),
        background:
            hexToColor(customBackground, AppThemeCatalog.sage.background),
      );
    }
    return AppThemeCatalog.byId(themeId);
  }

  /// 保存一层设置到 SQLite 并立即刷新全局主题。
  Future<void> update(Map<String, dynamic> patch) async {
    await DatabaseHelper.instance.saveUserPreferences(patch);
    final data = await DatabaseHelper.instance.getUserPreferences();
    _apply(data);
    notifyListeners();
  }

  /// 恢复默认森系主题与外观开关。
  Future<void> resetTheme() {
    return update(<String, dynamic>{
      'theme_id': AppThemeId.sage,
      'custom_primary_color': '#8FB996',
      'custom_bg_color': '#FAF7F2',
      'background_image': 'none',
      'sticker_enabled': 1,
      'particle_enabled': 1,
      'shake_enabled': 1,
      'press_3d_enabled': 1,
    });
  }

  /// 预览用：根据设置算出配色，不写库。
  AppPalette paletteOf({
    required String id,
    required String primaryHex,
    required String bgHex,
  }) {
    if (id == AppThemeId.custom) {
      return AppThemeCatalog.custom(
        primary: hexToColor(primaryHex, AppThemeCatalog.sage.primary),
        background: hexToColor(bgHex, AppThemeCatalog.sage.background),
      );
    }
    return AppThemeCatalog.byId(id);
  }
}
