import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';
import 'fx_effects.dart';
import 'sen_art.dart';
import 'sticker_decor.dart';

/// 当前配色（跟随 ThemeController，切换主题后立即生效）。
AppPalette get fxPalette => ThemeController.instance.palette;

/// 可点击的小花粒子层。
class _Particle {
  _Particle({
    required this.origin,
    required this.dx,
    required this.dy,
    required this.size,
    required this.color,
    required this.shape,
    required this.spin,
  });

  final Offset origin;
  final double dx;
  final double dy;
  final double size;
  final Color color;
  final int shape;
  final double spin;
}

class _ParticlePainter extends CustomPainter {
  _ParticlePainter({required this.particles, required this.progress});

  final List<_Particle> particles;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (particles.isEmpty || progress >= 1) {
      return;
    }
    final eased = Curves.easeOutCubic.transform(progress);
    final opacity = (1 - progress).clamp(0.0, 1.0);
    for (final particle in particles) {
      final dy = particle.dy * eased;
      final dx = particle.dx * eased;
      final center = particle.origin + Offset(dx, dy);
      final scale = 0.6 + 0.6 * eased;
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(particle.spin * eased);
      final paint = Paint()..color = particle.color.withValues(alpha: opacity);
      final radius = particle.size * scale;
      switch (particle.shape % 3) {
        case 0:
          // 四叶草：四个小圆
          for (var i = 0; i < 4; i++) {
            final angle = i * math.pi / 2;
            canvas.drawCircle(
              Offset(math.cos(angle) * radius, math.sin(angle) * radius),
              radius * 0.72,
              paint,
            );
          }
          break;
        case 1:
          // 小花：五瓣
          for (var i = 0; i < 5; i++) {
            final angle = i * math.pi * 2 / 5;
            canvas.drawCircle(
              Offset(math.cos(angle) * radius, math.sin(angle) * radius),
              radius * 0.52,
              paint,
            );
          }
          break;
        default:
          // 小蝴蝶：两个椭圆
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset(-radius * 0.55, 0),
              width: radius * 1.5,
              height: radius * 1.9,
            ),
            paint,
          );
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset(radius * 0.55, 0),
              width: radius * 1.5,
              height: radius * 1.9,
            ),
            paint,
          );
          break;
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ParticlePainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// 粒子绘制层：由父级通过 GlobalKey 触发 [ParticleLayerState.burst]。
class ParticleLayer extends StatefulWidget {
  const ParticleLayer({super.key});

  @override
  State<ParticleLayer> createState() => ParticleLayerState();
}

class ParticleLayerState extends State<ParticleLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  final List<_Particle> _particles = <_Particle>[];
  final math.Random _random = math.Random();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 在局部坐标 [local] 处迸发 3~6 朵小花。
  void burst(Offset local) {
    if (!ThemeController.instance.particleEnabled) {
      return;
    }
    final palette = fxPalette;
    final colors = <Color>[
      palette.primary,
      palette.warm,
      palette.sky,
      palette.urgent,
      palette.lilac,
    ];
    _particles
      ..clear()
      ..addAll(
        List<_Particle>.generate(3 + _random.nextInt(4), (index) {
          final angle = -math.pi / 2 + (_random.nextDouble() - 0.5) * 1.6;
          final distance = 34 + _random.nextDouble() * 46;
          return _Particle(
            origin: local,
            dx: math.cos(angle) * distance,
            dy: math.sin(angle) * distance,
            size: 4 + _random.nextDouble() * 3.5,
            color: colors[_random.nextInt(colors.length)],
            shape: _random.nextInt(3),
            spin: (_random.nextDouble() - 0.5) * 3,
          );
        }),
      );
    _controller.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          painter: _ParticlePainter(
            particles: _particles,
            progress: _controller.value,
          ),
        ),
      ),
    );
  }
}

/// 点击即迸发小花/四叶草/蝴蝶的点击区域。
class ParticleTap extends StatefulWidget {
  const ParticleTap({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool enabled;

  @override
  State<ParticleTap> createState() => _ParticleTapState();
}

class _ParticleTapState extends State<ParticleTap> {
  @override
  Widget build(BuildContext context) {
    return FxTapBurst(
      enabled: widget.enabled,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: widget.child,
    );
  }
}

/// 3D 立体按压按钮：底部阴影层 + 按压下压 + 颜色变化 + 抖动 + 弹性回弹。
class Bouncy3DButton extends StatefulWidget {
  const Bouncy3DButton({
    super.key,
    required this.child,
    this.onTap,
    this.color,
    this.radius = 14,
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
    this.expand = false,
    this.enabled = true,
    this.particles = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final Color? color;
  final double radius;
  final EdgeInsets padding;
  final bool expand;
  final bool enabled;
  final bool particles;

  @override
  State<Bouncy3DButton> createState() => _Bouncy3DButtonState();
}

class _Bouncy3DButtonState extends State<Bouncy3DButton> {
  @override
  Widget build(BuildContext context) {
    return Tactile3DStickerButton(
      onTap: widget.onTap,
      color: widget.color,
      radius: widget.radius,
      padding: widget.padding,
      expand: widget.expand,
      enabled: widget.enabled,
      particles: widget.particles,
      child: widget.child,
    );
  }
}

/// 贴纸感卡片：主题描边 + 柔和阴影，可带角标贴纸与 3D 按压。
class StickerCard extends StatelessWidget {
  const StickerCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.color,
    this.padding = const EdgeInsets.all(16),
    this.radius = 18,
    this.stickerAsset,
    this.showSticker = true,
    this.has3d = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? color;
  final EdgeInsets padding;
  final double radius;
  final String? stickerAsset;
  final bool showSticker;
  final bool has3d;

  @override
  Widget build(BuildContext context) {
    final palette = fxPalette;
    final content = Container(
      decoration: BoxDecoration(
        color: (color ?? palette.card).withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: palette.line.withValues(alpha: 0.7)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: palette.shadow.withValues(alpha: 0.55),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: palette.shadow.withValues(alpha: 0.28),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: padding,
      child: child,
    );

    Widget decorated = content;
    if (showSticker && ThemeController.instance.stickerEnabled) {
      decorated = Stack(
        clipBehavior: Clip.none,
        children: [
          content,
          Positioned(
            right: -6,
            top: -10,
            child: IgnorePointer(
              child: FxSticker(
                asset: stickerAsset ?? 'assets/images/sticker_flower_white.png',
                size: 40,
                fallbackIcon: Icons.eco,
              ),
            ),
          ),
        ],
      );
    }

    if (!has3d) {
      return ParticleTap(
        enabled: onTap != null || onLongPress != null,
        onTap: onTap,
        onLongPress: onLongPress,
        child: decorated,
      );
    }
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      behavior: HitTestBehavior.opaque,
      child: decorated,
    );
  }
}

/// 带 errorBuilder 兜底的贴纸图片：素材缺失时退回手绘图标。
class FxSticker extends StatelessWidget {
  const FxSticker({
    super.key,
    required this.asset,
    this.size = 56,
    this.fallbackIcon = Icons.spa,
    this.opacity = 1,
  });

  final String asset;
  final double size;
  final IconData fallbackIcon;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final palette = fxPalette;
    return Opacity(
      opacity: opacity,
      child: Image.asset(
        asset,
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: palette.done,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Icon(
            fallbackIcon,
            size: size * 0.5,
            color: palette.primaryDark,
          ),
        ),
      ),
    );
  }
}

/// 程序绘制的森系贴纸（猫/叶片），保证无素材也不空白。
class FxPaintedSticker extends StatelessWidget {
  const FxPaintedSticker({
    super.key,
    this.size = 64,
    this.kind = 0,
    this.opacity = 1,
  });

  /// 0=小猫，1=叶片。
  final int kind;
  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: opacity,
      child: SizedBox(
        width: size,
        height: size,
        child: kind == 0
            ? CustomPaint(painter: const CatPainter(showBowl: false))
            : CustomPaint(painter: const LeafPainter(leafCount: 3)),
      ),
    );
  }
}

/// 全应用背景：主题渐变 + 可选背景图（带奶白遮罩保证文字可读）。
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final controller = ThemeController.instance;
    final palette = controller.palette;
    final asset = controller.backgroundAsset;

    Widget background;
    if (asset.isNotEmpty) {
      background = Image.asset(
        asset,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => _gradient(palette),
      );
    } else {
      background = _gradient(palette);
    }

    return Stack(
      children: [
        Positioned.fill(child: background),
        if (asset.isNotEmpty)
          Positioned.fill(
            child: Container(
              color: palette.background.withValues(alpha: 0.74),
            ),
          ),
        if (controller.stickerEnabled)
          Positioned(
            right: 14,
            bottom: 90,
            child: IgnorePointer(
              child: FxPaintedSticker(size: 58, kind: 1, opacity: 0.35),
            ),
          ),
        Positioned.fill(
          child: IgnorePointer(
            child: FloatingNatureBackground(
              count: controller.stickerEnabled ? 7 : 4,
            ),
          ),
        ),
        Positioned.fill(child: child),
      ],
    );
  }

  Widget _gradient(AppPalette palette) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[palette.gradientStart, palette.background, palette.gradientEnd],
        ),
      ),
    );
  }
}

/// 统一分区盒子：标题行可折叠，主题框色。
class SectionBox extends StatefulWidget {
  const SectionBox({
    super.key,
    required this.title,
    required this.child,
    this.icon,
    this.trailing,
    this.collapsible = false,
    this.initiallyExpanded = true,
    this.stickerAsset,
    this.decor = true,
  });

  final String title;
  final Widget child;
  final IconData? icon;
  final Widget? trailing;
  final bool collapsible;
  final bool initiallyExpanded;
  final String? stickerAsset;

  /// 是否在卡片右上角放一个抠图小元素。
  final bool decor;

  @override
  State<SectionBox> createState() => _SectionBoxState();
}

class _SectionBoxState extends State<SectionBox>
    with SingleTickerProviderStateMixin {
  late bool _expanded = widget.initiallyExpanded;
  late final AnimationController _rotate = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
    value: _expanded ? 1 : 0,
  );

  @override
  void dispose() {
    _rotate.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _expanded = !_expanded);
    if (_expanded) {
      _rotate.forward();
    } else {
      _rotate.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = fxPalette;
    return StickerCard(
      showSticker: false,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (widget.icon != null) ...[
                SectionLeadingIcon(
                  icon: widget.icon!,
                  name: widget.title,
                  enabled: widget.decor,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                widget.title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: palette.textDark,
                  letterSpacing: 0.2,
                ),
              ),
              const Spacer(),
              if (widget.trailing != null) widget.trailing!,
              if (widget.collapsible)
                GestureDetector(
                  onTap: _toggle,
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: AnimatedBuilder(
                      animation: _rotate,
                      builder: (context, child) => Transform.rotate(
                        angle: _rotate.value * math.pi,
                        child: child,
                      ),
                      child: Icon(
                        Icons.keyboard_arrow_down,
                        size: 20,
                        color: palette.textMuted,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _expanded
                ? Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: widget.child,
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
          ),
          if (widget.decor && widget.stickerAsset == null)
            CornerSticker(
              name: widget.title,
              size: 28,
              alignRight: stickerAlignRight(widget.title),
            ),
        ],
      ),
    );
  }
}

/// 会旋转弹出的悬浮按钮。
class SpinningFab extends StatefulWidget {
  const SpinningFab({
    super.key,
    required this.onPressed,
    required this.icon,
    this.label,
  });

  final VoidCallback onPressed;
  final IconData icon;
  final String? label;

  @override
  State<SpinningFab> createState() => _SpinningFabState();
}

class _SpinningFabState extends State<SpinningFab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = fxPalette;
    return FloatingActionButton.extended(
      onPressed: () {
        _controller.forward(from: 0);
        widget.onPressed();
      },
      backgroundColor: palette.primary,
      foregroundColor: Colors.white,
      icon: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) => Transform.rotate(
          angle: _controller.value * math.pi / 2,
          child: child,
        ),
        child: Icon(widget.icon),
      ),
      label: Text(widget.label ?? ''),
    );
  }
}


/// 分区标题左侧图标：开启贴纸时只显示抠图小元素，否则显示 Material 图标（只留一个）。
class SectionLeadingIcon extends StatelessWidget {
  const SectionLeadingIcon({
    super.key,
    required this.icon,
    required this.name,
    this.enabled = true,
  });

  final IconData icon;
  final String name;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final palette = fxPalette;
    if (!enabled || !ThemeController.instance.stickerEnabled) {
      return Icon(icon, size: 17, color: palette.primaryDark);
    }
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: palette.primary.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(
        child: DecorSticker(
          asset: elementStickerFor(name),
          size: 18,
          angle: -0.12,
        ),
      ),
    );
  }
}
