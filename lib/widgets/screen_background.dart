import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme/theme_controller.dart';
import 'fx_effects.dart';

/// 各界面固定的背景图（素材缺失时自动降级为同色系渐变）。
class AppImages {
  const AppImages._();

  static const String home = 'assets/images/bg_page_home.jpg';
  static const String schedule = 'assets/images/bg_page_schedule.jpg';
  static const String hub = 'assets/images/bg_page_hub.jpg';
  static const String detail = 'assets/images/bg_page_detail.jpg';
  static const String ledger = 'assets/images/bg_page_ledger.jpg';
  static const String week = 'assets/images/bg_page_week.jpg';
  static const String settings = 'assets/images/bg_page_settings.jpg';
  static const String admin = 'assets/images/bg_page_admin.jpg';
  static const String log = 'assets/images/bg_page_log.jpg';
}

/// 页面背景：背景图在最底层 + 柔和奶白遮罩 + 漂浮粒子 + 内容层。
class ScreenBackground extends StatelessWidget {
  const ScreenBackground({
    super.key,
    required this.asset,
    required this.child,
    this.overlayOpacity = 0.4,
  });

  final String asset;
  final Widget child;

  /// 奶白遮罩浓度：越高文字越清晰，越低背景越明显。
  final double overlayOpacity;

  @override
  Widget build(BuildContext context) {
    final palette = ThemeController.instance.palette;
    return Stack(
      children: [
        Positioned.fill(
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 1.2, sigmaY: 1.2),
            child: Image.asset(
            asset,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[
                    palette.gradientStart,
                    palette.background,
                    palette.gradientEnd,
                  ],
                ),
              ),
            ),
          ),
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  palette.background.withValues(alpha: overlayOpacity + 0.18),
                  palette.background.withValues(alpha: overlayOpacity),
                  palette.background.withValues(alpha: overlayOpacity + 0.1),
                ],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(child: FloatingNatureBackground()),
        ),
        Positioned.fill(child: child),
      ],
    );
  }
}

/// 带固定背景图的 Scaffold：透明底 + 半透明 AppBar，页面内容浮在背景图之上。
class NatureScaffold extends StatelessWidget {
  const NatureScaffold({
    super.key,
    required this.asset,
    required this.body,
    this.appBar,
    this.floatingActionButton,
    this.bottomNavigationBar,
    this.resizeToAvoidBottomInset,
    this.overlayOpacity = 0.4,
  });

  final String asset;
  final Widget body;
  final PreferredSizeWidget? appBar;
  final Widget? floatingActionButton;
  final Widget? bottomNavigationBar;
  final bool? resizeToAvoidBottomInset;
  final double overlayOpacity;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: appBar,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      floatingActionButton: floatingActionButton,
      bottomNavigationBar: bottomNavigationBar,
      body: ScreenBackground(
        asset: asset,
        overlayOpacity: overlayOpacity,
        child: body,
      ),
    );
  }
}
