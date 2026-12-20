import 'package:material_ui/material_ui.dart';

import 'theme_controller.dart';

/// 森系奶油绿治愈风配色。
class SenColors {
  const SenColors._();

  /// 奶白背景。
  static const Color cream = Color(0xFFFAF7F2);

  /// 卡片底色（略带暖度的白）。
  static const Color card = Color(0xFFFFFDF9);

  /// 主色：低饱和草木绿。
  static const Color green = Color(0xFF8FB996);

  /// 辅助草木绿。
  static const Color greenLight = Color(0xFFA8C69F);

  /// 深绿文字。
  static const Color textDark = Color(0xFF2F4F3E);

  /// 正文文字。
  static const Color textBody = Color(0xFF5F6F63);

  /// 次要说明文字。
  static const Color textMuted = Color(0xFF9AA79E);

  /// 紧急 / 重要且紧急。
  static const Color urgent = Color(0xFFF7C8C8);

  /// 重要不紧急 / 倒计时。
  static const Color warm = Color(0xFFF9E2B0);

  /// 日程 / 学习。
  static const Color sky = Color(0xFFBFD8F2);

  /// 生活 / 文件。
  static const Color lilac = Color(0xFFD8C8F0);

  /// 完成 / 打卡。
  static const Color done = Color(0xFFDCE8D5);

  /// 分割线。
  static const Color line = Color(0xFFEFE9DF);

  /// 柔和阴影。
  static const Color shadow = Color(0x142F4F3E);

  /// 猫脸奶油色。
  static const Color catFace = Color(0xFFFFFBF3);

  /// 猫耳/猫碗暖黄。
  static const Color catWarm = Color(0xFFF6DDA8);

  /// 猫腮红。
  static const Color catBlush = Color(0x33F2A6A6);
}

/// 统一间距与圆角。
class SenMetrics {
  const SenMetrics._();

  /// 页面内边距。
  static const double page = 16;

  /// 卡片圆角。
  static const double radius = 18;

  /// 小圆角。
  static const double radiusSmall = 12;

  /// 卡片间距。
  static const double gap = 16;
}

/// 森系主题。
class SenTheme {
  const SenTheme._();

  static ThemeData build() {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: SenColors.green,
        primary: SenColors.green,
        secondary: SenColors.greenLight,
        surface: SenColors.cream,
      ),
      scaffoldBackgroundColor: SenColors.cream,
    );
    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: SenColors.cream,
        foregroundColor: SenColors.textDark,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: SenColors.textDark,
          letterSpacing: 0.4,
        ),
      ),
      textTheme: base.textTheme.apply(
        bodyColor: SenColors.textDark,
        displayColor: SenColors.textDark,
      ),
      dividerColor: SenColors.line,
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: SenColors.textDark,
        contentTextStyle: const TextStyle(fontSize: 13, color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SenMetrics.radiusSmall),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: SenColors.green,
          foregroundColor: Colors.white,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SenMetrics.radiusSmall),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: SenColors.textDark),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: SenColors.textDark,
          side: const BorderSide(color: SenColors.greenLight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SenMetrics.radiusSmall),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: SenColors.card,
        hintStyle: const TextStyle(fontSize: 13, color: SenColors.textMuted),
        labelStyle: const TextStyle(fontSize: 13, color: SenColors.textBody),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SenMetrics.radiusSmall),
          borderSide: const BorderSide(color: SenColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SenMetrics.radiusSmall),
          borderSide: const BorderSide(color: SenColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SenMetrics.radiusSmall),
          borderSide: const BorderSide(color: SenColors.green, width: 1.4),
        ),
      ),
    );
  }
}

/// 通用卡片装饰：奶白底、圆角 18、柔和阴影；颜色跟随当前主题。
BoxDecoration senCardDecoration({Color? color, double radius = SenMetrics.radius}) {
  final palette = ThemeController.instance.palette;
  return BoxDecoration(
    color: (color ?? palette.card).withValues(alpha: 0.8),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: palette.line.withValues(alpha: 0.75)),
    boxShadow: <BoxShadow>[
      BoxShadow(
        color: palette.shadow.withValues(alpha: 0.55),
        blurRadius: 24,
        offset: const Offset(0, 8),
      ),
      BoxShadow(
        color: palette.shadow.withValues(alpha: 0.3),
        blurRadius: 6,
        offset: const Offset(0, 2),
      ),
    ],
  );
}

/// 类型对应色：作业→浅蓝、会议→暖黄、生活→浅紫。
Color senTypeColor(String type) {
  switch (type) {
    case '会议':
      return SenColors.warm;
    case '生活':
      return SenColors.lilac;
    case '提醒':
      return SenColors.lilac;
    default:
      return SenColors.sky;
  }
}

/// 优先级对应色：高→红粉、中→暖黄、低→浅绿。
Color senPriorityColor(String priority) {
  switch (priority) {
    case '高':
      return SenColors.urgent;
    case '低':
      return SenColors.done;
    default:
      return SenColors.warm;
  }
}

/// 四象限配色。
class SenQuadrant {
  const SenQuadrant(this.title, this.color, this.tip);

  final String title;
  final Color color;
  final String tip;

  static const SenQuadrant urgentImportant =
      SenQuadrant('重要且紧急', SenColors.urgent, '3天内截止或高优先级');

  static const SenQuadrant important =
      SenQuadrant('重要不紧急', SenColors.warm, '中高优先级，时间还从容');

  static const SenQuadrant urgentOnly =
      SenQuadrant('不重要但紧急', SenColors.sky, '会议/生活且3天内');

  static const SenQuadrant normal =
      SenQuadrant('不重要不紧急', SenColors.lilac, '低优先级，可以延后');
}

/// 按用户设置的着色模式取任务卡片主色。
Color senTaskColor({
  required String mode,
  required String type,
  required String priority,
}) {
  switch (mode) {
    case 'fixed':
      return SenColors.done;
    case 'priority':
      return senPriorityColor(priority);
    case 'detail':
      return senTypeColor(type);
    case 'category':
    default:
      return senTypeColor(type);
  }
}
