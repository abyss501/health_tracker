import 'package:material_ui/material_ui.dart';

/// 主题标识。
class AppThemeId {
  const AppThemeId._();

  static const String sage = 'sage';
  static const String blueScrapbook = 'blue_scrapbook';
  static const String glowForest = 'glow_forest';
  static const String warmCream = 'warm_cream';
  static const String custom = 'custom';
}

/// 一套完整配色。
class AppPalette {
  const AppPalette({
    required this.id,
    required this.label,
    required this.description,
    required this.background,
    required this.backgroundAlt,
    required this.card,
    required this.primary,
    required this.primaryDark,
    required this.textDark,
    required this.textBody,
    required this.textMuted,
    required this.urgent,
    required this.warm,
    required this.sky,
    required this.lilac,
    required this.done,
    required this.line,
    required this.shadow,
    required this.gradientStart,
    required this.gradientEnd,
    required this.shadow3d,
    this.isGradient = false,
    this.defaultSticker = true,
    this.defaultParticle = true,
    this.previewAccent,
  });

  final String id;
  final String label;
  final String description;
  final Color background;
  final Color backgroundAlt;
  final Color card;
  final Color primary;
  final Color primaryDark;
  final Color textDark;
  final Color textBody;
  final Color textMuted;
  final Color urgent;
  final Color warm;
  final Color sky;
  final Color lilac;
  final Color done;
  final Color line;
  final Color shadow;
  final Color gradientStart;
  final Color gradientEnd;
  final Color shadow3d;
  final bool isGradient;
  final bool defaultSticker;
  final bool defaultParticle;
  final Color? previewAccent;

  /// 四象限 / 类型 / 优先级取色，跟随主题。
  Color typeColor(String type) {
    switch (type) {
      case '会议':
        return warm;
      case '生活':
      case '提醒':
        return lilac;
      default:
        return sky;
    }
  }

  Color priorityColor(String priority) {
    switch (priority) {
      case '高':
        return urgent;
      case '低':
        return done;
      default:
        return warm;
    }
  }

  /// 按着色模式给任务取色。
  Color taskColor({
    required String mode,
    required String type,
    required String priority,
  }) {
    switch (mode) {
      case 'fixed':
        return done;
      case 'priority':
        return priorityColor(priority);
      case 'category':
      case 'detail':
      default:
        return typeColor(type);
    }
  }

  AppPalette copyWith({
    String? id,
    String? label,
    String? description,
    Color? background,
    Color? backgroundAlt,
    Color? card,
    Color? primary,
    Color? primaryDark,
    Color? textDark,
    Color? textBody,
    Color? textMuted,
    Color? gradientStart,
    Color? gradientEnd,
    Color? shadow3d,
    Color? previewAccent,
    bool? isGradient,
  }) {
    return AppPalette(
      id: id ?? this.id,
      label: label ?? this.label,
      description: description ?? this.description,
      background: background ?? this.background,
      backgroundAlt: backgroundAlt ?? this.backgroundAlt,
      card: card ?? this.card,
      primary: primary ?? this.primary,
      primaryDark: primaryDark ?? this.primaryDark,
      textDark: textDark ?? this.textDark,
      textBody: textBody ?? this.textBody,
      textMuted: textMuted ?? this.textMuted,
      urgent: urgent,
      warm: warm,
      sky: sky,
      lilac: lilac,
      done: done,
      line: line,
      shadow: shadow,
      gradientStart: gradientStart ?? this.gradientStart,
      gradientEnd: gradientEnd ?? this.gradientEnd,
      shadow3d: shadow3d ?? this.shadow3d,
      isGradient: isGradient ?? this.isGradient,
      defaultSticker: defaultSticker,
      defaultParticle: defaultParticle,
      previewAccent: previewAccent ?? this.previewAccent,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'background': background.toARGB32(),
      'card': card.toARGB32(),
      'primary': primary.toARGB32(),
      'textDark': textDark.toARGB32(),
      'urgent': urgent.toARGB32(),
      'warm': warm.toARGB32(),
      'sky': sky.toARGB32(),
      'done': done.toARGB32(),
    };
  }
}

/// 内置主题目录。
class AppThemeCatalog {
  const AppThemeCatalog._();

  /// 森系奶油绿（默认）。
  static const AppPalette sage = AppPalette(
    id: AppThemeId.sage,
    label: '森系奶油绿',
    description: '奶白底 + 草木绿，安静治愈',
    background: Color(0xFFFAF7F2),
    backgroundAlt: Color(0xFFF2F7EE),
    card: Color(0xFFFFFDF9),
    primary: Color(0xFF8FB996),
    primaryDark: Color(0xFF6E9C77),
    textDark: Color(0xFF2F4F3E),
    textBody: Color(0xFF5F6F63),
    textMuted: Color(0xFF9AA79E),
    urgent: Color(0xFFF7C8C8),
    warm: Color(0xFFF9E2B0),
    sky: Color(0xFFBFD8F2),
    lilac: Color(0xFFD8C8F0),
    done: Color(0xFFDCE8D5),
    line: Color(0xFFEFE9DF),
    shadow: Color(0x142F4F3E),
    gradientStart: Color(0xFFF3F7F0),
    gradientEnd: Color(0xFFFFFDF9),
    shadow3d: Color(0xFF6E9C77),
    previewAccent: Color(0xFFDCE8D5),
  );

  /// 蓝绿手账。
  static const AppPalette blueScrapbook = AppPalette(
    id: AppThemeId.blueScrapbook,
    label: '蓝绿手账',
    description: '奶白格纹 + 格纹蓝，手账贴纸感',
    background: Color(0xFFF6F9FC),
    backgroundAlt: Color(0xFFEBF2F9),
    card: Color(0xFFFFFFFF),
    primary: Color(0xFF4F6D9A),
    primaryDark: Color(0xFF3C5478),
    textDark: Color(0xFF2B3A52),
    textBody: Color(0xFF5A6A82),
    textMuted: Color(0xFF93A2B8),
    urgent: Color(0xFFF6C9CE),
    warm: Color(0xFFF8E3B8),
    sky: Color(0xFFC7DBEF),
    lilac: Color(0xFFD9D2F0),
    done: Color(0xFFDCE9DC),
    line: Color(0xFFE3E9F1),
    shadow: Color(0x1A2B3A52),
    gradientStart: Color(0xFFEEF4FA),
    gradientEnd: Color(0xFFFFFFFF),
    shadow3d: Color(0xFF4F6D9A),
    previewAccent: Color(0xFFC7DBEF),
  );

  /// 荧光蝴蝶森林。
  static const AppPalette glowForest = AppPalette(
    id: AppThemeId.glowForest,
    label: '发光蝴蝶森林',
    description: '浅雾绿到森林绿渐变，蝴蝶与光点',
    background: Color(0xFFEDF6EA),
    backgroundAlt: Color(0xFFDCEFD6),
    card: Color(0xFFFBFFF9),
    primary: Color(0xFF5E9E6B),
    primaryDark: Color(0xFF3F7A4E),
    textDark: Color(0xFF1F3A28),
    textBody: Color(0xFF44604E),
    textMuted: Color(0xFF8AA394),
    urgent: Color(0xFFF6C6C6),
    warm: Color(0xFFF7E6B4),
    sky: Color(0xFFBFE3DA),
    lilac: Color(0xFFD5CDEE),
    done: Color(0xFFD8EBD2),
    line: Color(0xFFDCEBDA),
    shadow: Color(0x1A1F3A28),
    gradientStart: Color(0xFFEAF6E6),
    gradientEnd: Color(0xFFCFE7C9),
    shadow3d: Color(0xFF4C8A5A),
    isGradient: true,
    previewAccent: Color(0xFFCFE7C9),
  );

  /// 暖米治愈。
  static const AppPalette warmCream = AppPalette(
    id: AppThemeId.warmCream,
    label: '暖米治愈',
    description: '奶油米黄 + 柔和草绿 + 暖橘标签',
    background: Color(0xFFFBF5EA),
    backgroundAlt: Color(0xFFF7EEDC),
    card: Color(0xFFFFFDF7),
    primary: Color(0xFF9DB77F),
    primaryDark: Color(0xFF7D9A62),
    textDark: Color(0xFF4A3F2F),
    textBody: Color(0xFF6E6151),
    textMuted: Color(0xFFA99D8C),
    urgent: Color(0xFFF7C9B6),
    warm: Color(0xFFF9E3B7),
    sky: Color(0xFFCFE0EA),
    lilac: Color(0xFFE3D6EC),
    done: Color(0xFFE4EBD3),
    line: Color(0xFFEFE6D6),
    shadow: Color(0x1A4A3F2F),
    gradientStart: Color(0xFFFDF7EC),
    gradientEnd: Color(0xFFFFFDF7),
    shadow3d: Color(0xFF7D9A62),
    previewAccent: Color(0xFFF9E3B7),
  );

  static const List<AppPalette> presets = <AppPalette>[
    sage,
    blueScrapbook,
    glowForest,
    warmCream,
  ];

  /// 自定义主色/背景色：在森系基础上替换，并把主色压暗作为 3D 阴影色。
  static AppPalette custom({
    required Color primary,
    required Color background,
  }) {
    final hsl = HSLColor.fromColor(primary);
    final dark = hsl
        .withLightness((hsl.lightness - 0.12).clamp(0.0, 1.0))
        .toColor();
    final lighter = hsl
        .withLightness((hsl.lightness + 0.18).clamp(0.0, 1.0))
        .toColor();
    return sage.copyWith(
      id: AppThemeId.custom,
      label: '自定义配色',
      description: '主色与背景由你在后台选择',
      primary: primary,
      primaryDark: dark,
      background: background,
      card: Color.lerp(background, Colors.white, 0.72) ?? background,
      gradientStart: Color.lerp(background, Colors.white, 0.35) ?? background,
      gradientEnd: Color.lerp(background, Colors.white, 0.82) ?? Colors.white,
      shadow3d: dark,
      previewAccent: lighter,
    );
  }

  static AppPalette byId(String id) {
    switch (id) {
      case AppThemeId.blueScrapbook:
        return blueScrapbook;
      case AppThemeId.glowForest:
        return glowForest;
      case AppThemeId.warmCream:
        return warmCream;
      default:
        return sage;
    }
  }
}

/// 背景图可选项（对应 assets/images 下的素材）。
class AppBackgroundOption {
  const AppBackgroundOption(this.value, this.label, this.asset);

  final String value;
  final String label;
  final String asset;

  static const List<AppBackgroundOption> all = <AppBackgroundOption>[
    AppBackgroundOption('none', '无背景', ''),
    AppBackgroundOption('green_camp', '森系绿野营', 'assets/images/bg_green_camp.png'),
    AppBackgroundOption('clover', '四叶草天空', 'assets/images/bg_clover.png'),
    AppBackgroundOption(
      'butterfly_glow',
      '发光蝴蝶森林',
      'assets/images/bg_butterfly_glow.png',
    ),
    AppBackgroundOption(
      'watercolor_green',
      '水彩绿边框',
      'assets/images/bg_watercolor_green.png',
    ),
  ];

  static String assetOf(String value) {
    for (final option in all) {
      if (option.value == value) {
        return option.asset;
      }
    }
    return '';
  }
}

/// 由配色生成 ThemeData。
class AppThemeBuilder {
  const AppThemeBuilder._();

  static ThemeData build(AppPalette palette) {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: palette.primary,
        primary: palette.primary,
        secondary: palette.primaryDark,
        surface: palette.background,
      ),
      scaffoldBackgroundColor: palette.background,
    );
    return base.copyWith(
      appBarTheme: AppBarTheme(
        backgroundColor: palette.background.withValues(alpha: 0.86),
        foregroundColor: palette.textDark,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: palette.textDark,
          letterSpacing: 0.4,
        ),
      ),
      textTheme: base.textTheme.apply(
        bodyColor: palette.textDark,
        displayColor: palette.textDark,
      ),
      dividerColor: palette.line,
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: palette.textDark,
        contentTextStyle: const TextStyle(fontSize: 13, color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.primary,
          foregroundColor: Colors.white,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: palette.textDark),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.textDark,
          side: BorderSide(color: palette.primary.withValues(alpha: 0.45)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.card,
        hintStyle: TextStyle(fontSize: 13, color: palette.textMuted),
        labelStyle: TextStyle(fontSize: 13, color: palette.textBody),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: palette.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: palette.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: palette.primary, width: 1.4),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: palette.primary,
        foregroundColor: Colors.white,
      ),
    );
  }
}
