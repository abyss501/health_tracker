import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';

/// 当前主题配色。
AppPalette get _fxPalette => ThemeController.instance.palette;

/// 按压时颜色变化方向。
enum PressColorMode {
  /// 按下变深（默认，贴纸按钮更立体）。
  darken,

  /// 按下变浅（浅色卡片更柔和）。
  lighten,
}

/// 小花/四叶草/蝴蝶粒子：位置、速度、形状与旋转。
class _BurstParticle {
  _BurstParticle({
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

class _BurstPainter extends CustomPainter {
  _BurstPainter({required this.particles, required this.progress});

  final List<_BurstParticle> particles;
  final double progress;

  double _scale(double t) {
    if (t < 0.35) {
      return 0.4 + (1.2 - 0.4) * (t / 0.35);
    }
    return 1.2 - (1.2 - 0.8) * ((t - 0.35) / 0.65);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (particles.isEmpty || progress >= 1) {
      return;
    }
    final t = progress;
    final eased = Curves.easeOutCubic.transform(t);
    final opacity = math.pow(1 - t, 1.4).toDouble().clamp(0.0, 1.0);
    final scale = _scale(t);
    for (final particle in particles) {
      final center = particle.origin + Offset(particle.dx * eased, particle.dy * eased);
      final paint = Paint()..color = particle.color.withValues(alpha: opacity);
      final radius = particle.size * scale;
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(particle.spin * math.sin(t * math.pi * 2) + particle.spin * 0.4);
      switch (particle.shape % 4) {
        case 0:
          // 四叶草
          for (var i = 0; i < 4; i++) {
            final angle = i * math.pi / 2;
            canvas.drawCircle(
              Offset(math.cos(angle) * radius, math.sin(angle) * radius),
              radius * 0.74,
              paint,
            );
          }
          break;
        case 1:
          // 五瓣花
          for (var i = 0; i < 5; i++) {
            final angle = i * math.pi * 2 / 5;
            canvas.drawCircle(
              Offset(math.cos(angle) * radius, math.sin(angle) * radius),
              radius * 0.54,
              paint,
            );
          }
          canvas.drawCircle(Offset.zero, radius * 0.36, paint);
          break;
        case 2:
          // 小蝴蝶
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset(-radius * 0.6, 0),
              width: radius * 1.5,
              height: radius * 1.9,
            ),
            paint,
          );
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset(radius * 0.6, 0),
              width: radius * 1.5,
              height: radius * 1.9,
            ),
            paint,
          );
          break;
        default:
          // 叶片
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset.zero,
              width: radius * 1.1,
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
  bool shouldRepaint(covariant _BurstPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// 粒子层：由父级通过 [BurstLayerState.burst] 在局部坐标触发。
class BurstLayer extends StatefulWidget {
  const BurstLayer({super.key});

  @override
  State<BurstLayer> createState() => BurstLayerState();
}

class BurstLayerState extends State<BurstLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 780),
  );
  final math.Random _random = math.Random();
  final List<_BurstParticle> _particles = <_BurstParticle>[];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 在 [local] 处迸发 5~8 个粒子；[color] 为主色倾向，其余随机取主题色。
  void burst(Offset local, {Color? color, int? count}) {
    if (!ThemeController.instance.particleEnabled) {
      return;
    }
    final palette = _fxPalette;
    final paletteColors = <Color>[
      ?color,
      palette.primary,
      palette.warm,
      palette.sky,
      palette.urgent,
      palette.lilac,
    ];
    final total = (count ?? (5 + _random.nextInt(4))).clamp(5, 8);
    _particles
      ..clear()
      ..addAll(
        List<_BurstParticle>.generate(total, (index) {
          final angle = -math.pi / 2 + (_random.nextDouble() - 0.5) * 2.6;
          final distance = 40 + _random.nextDouble() * 70;
          return _BurstParticle(
            origin: local,
            dx: math.cos(angle) * distance,
            dy: math.sin(angle) * distance - 18,
            size: 4.2 + _random.nextDouble() * 4.4,
            color: paletteColors[_random.nextInt(paletteColors.length)],
            shape: _random.nextInt(4),
            spin: (_random.nextDouble() - 0.5) * 1.2,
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
          painter: _BurstPainter(
            particles: _particles,
            progress: _controller.value,
          ),
        ),
      ),
    );
  }
}

/// 任意子树：点击时在触点位置迸发小花粒子。
class FxTapBurst extends StatefulWidget {
  const FxTapBurst({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.enabled = true,
    this.color,
    this.particles = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool enabled;
  final Color? color;
  final bool particles;

  @override
  State<FxTapBurst> createState() => _FxTapBurstState();
}

class _FxTapBurstState extends State<FxTapBurst> {
  final GlobalKey<BurstLayerState> _layerKey = GlobalKey<BurstLayerState>();

  @override
  Widget build(BuildContext context) {
    final interactive = widget.enabled && (widget.onTap != null || widget.onLongPress != null);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: interactive
          ? (details) {
              if (widget.particles) {
                _layerKey.currentState?.burst(
                  details.localPosition,
                  color: widget.color,
                );
              }
            }
          : null,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          widget.child,
          if (widget.particles)
            Positioned.fill(child: BurstLayer(key: _layerKey)),
        ],
      ),
    );
  }
}

/// 在屏幕全局坐标处迸发小花（Overlay 实现，不拦截点击）。
void showFlowerBurst(
  BuildContext context,
  Offset globalPosition, {
  Color? color,
  int? count,
}) {
  if (!ThemeController.instance.particleEnabled) {
    return;
  }
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) {
    return;
  }
  final layerKey = GlobalKey<BurstLayerState>();
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (overlayContext) => Positioned(
      left: globalPosition.dx - 90,
      top: globalPosition.dy - 90,
      width: 180,
      height: 180,
      child: IgnorePointer(child: BurstLayer(key: layerKey)),
    ),
  );
  overlay.insert(entry);
  WidgetsBinding.instance.addPostFrameCallback((_) {
    layerKey.currentState?.burst(const Offset(90, 90), color: color, count: count);
  });
  Timer(const Duration(milliseconds: 950), () {
    if (entry.mounted) {
      entry.remove();
    }
  });
}

/// 立体贴纸按钮：深色底座 + 下压 + 颜色深浅 + 抖动 + 粒子 + 弹性回弹。
class Tactile3DStickerButton extends StatefulWidget {
  const Tactile3DStickerButton({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.color,
    this.foregroundColor,
    this.pressedColorMode = PressColorMode.darken,
    this.radius = 16,
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
    this.expand = false,
    this.enabled = true,
    this.particles = true,
    this.stickerAsset,
    this.depth = 5,
    this.border = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? color;
  final Color? foregroundColor;
  final PressColorMode pressedColorMode;
  final double radius;
  final EdgeInsets padding;
  final bool expand;
  final bool enabled;
  final bool particles;
  final String? stickerAsset;
  final double depth;
  final bool border;

  @override
  State<Tactile3DStickerButton> createState() => Tactile3DStickerButtonState();
}

class Tactile3DStickerButtonState extends State<Tactile3DStickerButton>
    with TickerProviderStateMixin {
  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  late final AnimationController _errorShake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );
  final GlobalKey<BurstLayerState> _layerKey = GlobalKey<BurstLayerState>();
  bool _pressed = false;

  bool get _active => widget.enabled && (widget.onTap != null || widget.onLongPress != null);

  @override
  void dispose() {
    _shake.dispose();
    _errorShake.dispose();
    super.dispose();
  }

  /// 失败提示：更明显的左右抖动 + 短暂变红（供外部按 Key 调用）。
  void errorShake() {
    if (!ThemeController.instance.shakeEnabled) {
      return;
    }
    _errorShake.forward(from: 0);
  }

  double get _shakeOffset {
    final tapT = _shake.value;
    final tap = tapT == 0
        ? 0.0
        : TweenSequence<double>(<TweenSequenceItem<double>>[
            TweenSequenceItem(tween: Tween(begin: 0, end: -6), weight: 1),
            TweenSequenceItem(tween: Tween(begin: -6, end: 6), weight: 2),
            TweenSequenceItem(tween: Tween(begin: 6, end: -5), weight: 2),
            TweenSequenceItem(tween: Tween(begin: -5, end: 5), weight: 2),
            TweenSequenceItem(tween: Tween(begin: 5, end: -3), weight: 1.5),
            TweenSequenceItem(tween: Tween(begin: -3, end: 0), weight: 1.5),
          ]).transform(tapT);
    final errT = _errorShake.value;
    final error = errT == 0
        ? 0.0
        : TweenSequence<double>(<TweenSequenceItem<double>>[
            TweenSequenceItem(tween: Tween(begin: 0, end: -10), weight: 1),
            TweenSequenceItem(tween: Tween(begin: -10, end: 10), weight: 2),
            TweenSequenceItem(tween: Tween(begin: 10, end: -10), weight: 2),
            TweenSequenceItem(tween: Tween(begin: -10, end: 10), weight: 2),
            TweenSequenceItem(tween: Tween(begin: 10, end: 0), weight: 1),
          ]).transform(errT);
    return tap + error;
  }

  void _handleTap() {
    if (!_active) {
      return;
    }
    if (ThemeController.instance.shakeEnabled) {
      _shake.forward(from: 0);
    }
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final palette = _fxPalette;
    final base = widget.color ?? palette.primary;
    final press3d = ThemeController.instance.press3dEnabled;
    final depth = press3d ? widget.depth : 0.0;
    final disabled = Color.lerp(base, palette.textMuted, 0.5) ?? base;
    final pressedSurface = widget.pressedColorMode == PressColorMode.lighten
        ? Color.lerp(base, Colors.white, 0.16) ?? base
        : Color.lerp(base, Colors.black, 0.18) ?? base;
    final errorTint = Color.lerp(base, const Color(0xFFC97B7B), 0.55) ?? base;

    final surface = !_active
        ? disabled
        : (_pressed ? pressedSurface : base);
    final resolvedForeground = widget.foregroundColor ??
        ((surface.computeLuminance() > 0.62)
            ? palette.textDark
            : Colors.white);

    Widget content = AnimatedContainer(
      duration: Duration(milliseconds: _pressed ? 90 : 320),
      curve: _pressed ? Curves.easeOut : Curves.elasticOut,
      width: widget.expand ? double.infinity : null,
      padding: widget.padding,
      transform: Matrix4.translationValues(0, _pressed && press3d ? depth : 0, 0),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(widget.radius),
        border: widget.border
            ? Border.all(color: Colors.white.withValues(alpha: 0.5), width: 1.2)
            : null,
      ),
      alignment: Alignment.center,
      child: DefaultTextStyle(
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: resolvedForeground,
        ),
        child: IconTheme(
          data: IconThemeData(color: resolvedForeground, size: 18),
          child: widget.child,
        ),
      ),
    );

    if (press3d) {
      content = Stack(
        clipBehavior: Clip.none,
        children: [
          // 深色底座：按下时从 6px 缩到 1.5px。
          AnimatedPositioned(
            duration: Duration(milliseconds: _pressed ? 90 : 320),
            curve: _pressed ? Curves.easeOut : Curves.elasticOut,
            left: 0,
            right: 0,
            top: _pressed ? 1.5 : 6,
            bottom: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: palette.shadow3d,
                borderRadius: BorderRadius.circular(widget.radius),
              ),
            ),
          ),
          AnimatedBuilder(
            animation: _errorShake,
            builder: (context, child) => AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              decoration: BoxDecoration(
                color: _errorShake.value > 0
                    ? errorTint.withValues(alpha: 0.28 * (1 - _errorShake.value))
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(widget.radius + 4),
              ),
              child: child,
            ),
            child: content,
          ),
        ],
      );
    }

    content = AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[_shake, _errorShake]),
      builder: (context, child) => Transform.translate(
        offset: Offset(_shakeOffset, 0),
        child: child,
      ),
      child: content,
    );

    content = AnimatedScale(
      scale: _pressed ? 0.97 : 1,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOutBack,
      child: content,
    );

    if (widget.stickerAsset != null && ThemeController.instance.stickerEnabled) {
      content = Stack(
        clipBehavior: Clip.none,
        children: [
          content,
          Positioned(
            right: -7,
            top: -9,
            child: IgnorePointer(
              child: _StickerBadge(asset: widget.stickerAsset!, size: 30),
            ),
          ),
        ],
      );
    }

    content = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: _active
          ? (details) {
              setState(() => _pressed = true);
              if (widget.particles) {
                _layerKey.currentState?.burst(
                  details.localPosition,
                  color: widget.color,
                );
              }
            }
          : null,
      onTapUp: _active ? (_) => setState(() => _pressed = false) : null,
      onTapCancel: _active ? () => setState(() => _pressed = false) : null,
      onTap: _handleTap,
      onLongPress: _active ? widget.onLongPress : null,
      child: content,
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        content,
        if (widget.particles)
          Positioned.fill(child: BurstLayer(key: _layerKey)),
      ],
    );
  }
}

/// 森系漂浮背景：半透明四叶草/小花/蝴蝶/光点缓慢漂浮、旋转与呼吸。
class FloatingNatureBackground extends StatefulWidget {
  const FloatingNatureBackground({super.key, this.count = 7});

  final int count;

  @override
  State<FloatingNatureBackground> createState() =>
      _FloatingNatureBackgroundState();
}

class _FloatingNatureBackgroundState extends State<FloatingNatureBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  )..repeat();

  late final List<_FloatSprite> _sprites = _buildSprites();

  List<_FloatSprite> _buildSprites() {
    final random = math.Random(20261220);
    return List<_FloatSprite>.generate(widget.count, (index) {
      return _FloatSprite(
        left: 0.04 + random.nextDouble() * 0.88,
        top: 0.06 + random.nextDouble() * 0.86,
        size: 14 + random.nextDouble() * 22,
        phase: random.nextDouble(),
        speed: 0.5 + random.nextDouble() * 0.8,
        shape: index % 4,
        sway: 6 + random.nextDouble() * 10,
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!ThemeController.instance.particleEnabled) {
      return const SizedBox.shrink();
    }
    final palette = _fxPalette;
    final colors = <Color>[
      palette.primary,
      palette.warm,
      palette.sky,
      palette.lilac,
    ];
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Stack(
            children: [
              for (var i = 0; i < _sprites.length; i++)
                Positioned(
                  left: MediaQuery.sizeOf(context).width * _sprites[i].left,
                  top: MediaQuery.sizeOf(context).height * _sprites[i].top +
                      math.sin(
                            (_controller.value * 2 * math.pi * _sprites[i].speed) +
                                _sprites[i].phase * math.pi * 2,
                          ) *
                          14,
                  child: Transform.translate(
                    offset: Offset(
                      math.sin(
                            _controller.value * 2 * math.pi * _sprites[i].speed +
                                _sprites[i].phase * 5,
                          ) *
                          _sprites[i].sway,
                      0,
                    ),
                    child: Transform.rotate(
                      angle: math.sin(
                            _controller.value * 2 * math.pi * 0.5 +
                                _sprites[i].phase * 3,
                          ) *
                          0.3,
                      child: Opacity(
                        opacity: 0.16 +
                            0.14 *
                                (0.5 +
                                    0.5 *
                                        math.sin(
                                          _controller.value * 2 * math.pi +
                                              _sprites[i].phase * 6,
                                        )),
                        child: CustomPaint(
                          size: Size.square(_sprites[i].size),
                          painter: _FloatPainter(
                            shape: _sprites[i].shape,
                            color: colors[i % colors.length],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _FloatSprite {
  _FloatSprite({
    required this.left,
    required this.top,
    required this.size,
    required this.phase,
    required this.speed,
    required this.shape,
    required this.sway,
  });

  final double left;
  final double top;
  final double size;
  final double phase;
  final double speed;
  final int shape;
  final double sway;
}

class _FloatPainter extends CustomPainter {
  _FloatPainter({required this.shape, required this.color});

  final int shape;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final r = size.width / 3;
    final center = size.center(Offset.zero);
    switch (shape % 4) {
      case 0:
        // 四叶草
        for (var i = 0; i < 4; i++) {
          final angle = i * math.pi / 2;
          canvas.drawCircle(
            center + Offset(math.cos(angle) * r * 0.7, math.sin(angle) * r * 0.7),
            r * 0.6,
            paint,
          );
        }
        break;
      case 1:
        // 五瓣花
        for (var i = 0; i < 5; i++) {
          final angle = i * math.pi * 2 / 5;
          canvas.drawCircle(
            center + Offset(math.cos(angle) * r * 0.75, math.sin(angle) * r * 0.75),
            r * 0.46,
            paint,
          );
        }
        break;
      case 2:
        // 蝴蝶
        canvas.drawOval(
          Rect.fromCenter(
            center: center + Offset(-r * 0.5, 0),
            width: r * 1.4,
            height: r * 1.8,
          ),
          paint,
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: center + Offset(r * 0.5, 0),
            width: r * 1.4,
            height: r * 1.8,
          ),
          paint,
        );
        break;
      default:
        // 光点
        canvas.drawCircle(center, r * 0.5, paint);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _FloatPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.shape != shape;
}

/// 呼吸脉冲包装：专注计时圆环、AI 加载按钮等。
class BreathingPulse extends StatefulWidget {
  const BreathingPulse({
    super.key,
    required this.child,
    this.active = true,
    this.minScale = 1,
    this.maxScale = 1.05,
  });

  final Widget child;
  final bool active;
  final double minScale;
  final double maxScale;

  @override
  State<BreathingPulse> createState() => _BreathingPulseState();
}

class _BreathingPulseState extends State<BreathingPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active && ThemeController.instance.particleEnabled) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant BreathingPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    final shouldRun = widget.active && ThemeController.instance.particleEnabled;
    if (shouldRun && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!shouldRun && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_controller.value);
        return Transform.scale(
          scale: widget.minScale + (widget.maxScale - widget.minScale) * t,
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

/// 数值变化时弹跳切换（倒计时天数、专注百分比等）。
class PopSwitcher extends StatelessWidget {
  const PopSwitcher({
    super.key,
    required this.value,
    required this.child,
    this.duration = const Duration(milliseconds: 320),
  });

  final Object value;
  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => ScaleTransition(
        scale: Tween<double>(begin: 0.7, end: 1).animate(animation),
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: KeyedSubtree(key: ValueKey<Object>(value), child: child),
    );
  }
}

/// 主题色快捷渐变（供外部需要 AppPalette 时使用）。
AppPalette get effectsPalette => ThemeController.instance.palette;


/// 角标贴纸：素材缺失时降级为四叶草图标。
class _StickerBadge extends StatelessWidget {
  const _StickerBadge({required this.asset, this.size = 28});

  final String asset;
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = _fxPalette;
    return Image.asset(
      asset,
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: palette.done, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: Icon(Icons.eco, size: size * 0.5, color: palette.primaryDark),
      ),
    );
  }
}
