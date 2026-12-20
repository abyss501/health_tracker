import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/sen_theme.dart';
import 'fx_effects.dart';
import 'sen_art.dart';
import 'sticker_decor.dart';

/// 带按压缩放（0.96 松开回弹）的包裹层。
class SenPress extends StatefulWidget {
  const SenPress({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.96,
    this.borderRadius = SenMetrics.radius,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final double borderRadius;

  @override
  State<SenPress> createState() => _SenPressState();
}

class _SenPressState extends State<SenPress> {
  bool _pressed = false;
  final GlobalKey<BurstLayerState> _layerKey = GlobalKey<BurstLayerState>();

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled
          ? (details) {
              setState(() => _pressed = true);
              _layerKey.currentState?.burst(details.localPosition);
            }
          : null,
      onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
      onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedScale(
            scale: _pressed ? widget.scale : 1,
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutBack,
            child: widget.child,
          ),
          Positioned.fill(child: BurstLayer(key: _layerKey)),
        ],
      ),
    );
  }
}

/// 森系卡片：奶白底、圆角 18、柔和阴影，可选按压缩放与点击。
class SenCard extends StatelessWidget {
  const SenCard({
    super.key,
    required this.child,
    this.color,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.onLongPress,
    this.radius = SenMetrics.radius,
  });

  final Widget child;
  final Color? color;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return SenPress(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: radius,
      child: Container(
        decoration: senCardDecoration(color: color, radius: radius),
        padding: padding,
        child: child,
      ),
    );
  }
}

/// 错峰入场：按 [index] 延迟后淡入 + 上移。
class StaggeredEntry extends StatefulWidget {
  const StaggeredEntry({
    super.key,
    required this.child,
    this.index = 0,
    this.step = const Duration(milliseconds: 70),
    this.offsetY = 16,
  });

  final Widget child;
  final int index;
  final Duration step;
  final double offsetY;

  @override
  State<StaggeredEntry> createState() => _StaggeredEntryState();
}

class _StaggeredEntryState extends State<StaggeredEntry> {
  bool _visible = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final delay = widget.step * widget.index;
    if (delay == Duration.zero) {
      _visible = true;
    } else {
      _timer = Timer(delay, () {
        if (mounted) {
          setState(() => _visible = true);
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _visible ? 1 : 0,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOut,
      child: AnimatedSlide(
        offset: _visible ? Offset.zero : Offset(0, widget.offsetY / 100),
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// 森系小节标题。
class SenSectionTitle extends StatelessWidget {
  const SenSectionTitle({
    super.key,
    required this.title,
    this.trailing,
    this.icon,
  });

  final String title;
  final Widget? trailing;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: SenColors.green),
            const SizedBox(width: 6),
          ],
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: SenColors.textDark,
              letterSpacing: 0.3,
            ),
          ),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

/// 小圆角标签。
class SenTag extends StatelessWidget {
  const SenTag({
    super.key,
    required this.text,
    this.color = SenColors.done,
    this.textColor = SenColors.textDark,
    this.icon,
  });

  final String text;
  final Color color;
  final Color textColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: textColor),
            const SizedBox(width: 3),
          ],
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// 呼吸脉冲的加载卡片（AI 思考中）。
class SenPulseLoading extends StatefulWidget {
  const SenPulseLoading({super.key, this.text = '智能体思考中…'});

  final String text;

  @override
  State<SenPulseLoading> createState() => _SenPulseLoadingState();
}

class _SenPulseLoadingState extends State<SenPulseLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: senCardDecoration(),
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final t = Curves.easeInOut.transform(_controller.value);
              return Transform.scale(
                scale: 0.9 + 0.18 * t,
                child: Opacity(opacity: 0.55 + 0.45 * t, child: child),
              );
            },
            child: const CatSticker(size: 44),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      widget.text,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: SenColors.textDark,
                      ),
                    ),
                    const SizedBox(width: 4),
                    _BouncingDots(controller: _controller),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    minHeight: 5,
                    backgroundColor: SenColors.done,
                    color: SenColors.green,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 统一错误卡片：中文提示 + 重试。
class SenErrorCard extends StatelessWidget {
  const SenErrorCard({
    super.key,
    required this.title,
    required this.message,
    this.onRetry,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6F6),
        borderRadius: BorderRadius.circular(SenMetrics.radius),
        border: Border.all(color: SenColors.urgent),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.error_outline, size: 19, color: Color(0xFFD98A8A)),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: SenColors.textDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            message,
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.55,
              color: SenColors.textBody,
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 17),
              label: const Text('重试'),
            ),
          ],
        ],
      ),
    );
  }
}

/// 森系空状态：浮动小猫 + 引导文案 + 可选按钮。
class SenEmptyState extends StatelessWidget {
  const SenEmptyState({
    super.key,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.showBowl = true,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool showBowl;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: senCardDecoration(),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
      child: Column(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                top: 6,
                child: Opacity(
                  opacity: 0.5,
                  child: CustomPaint(
                    size: const Size(120, 26),
                    painter: const LeafPainter(leafCount: 3),
                  ),
                ),
              ),
              const CatSticker(size: 72),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.7,
              color: SenColors.textBody,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onAction,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 42),
                padding: const EdgeInsets.symmetric(horizontal: 20),
              ),
              icon: const Icon(Icons.spa_outlined, size: 17),
              label: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

/// 页面切换：Fade + Slide + Scale。
Route<T> senRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 360),
    reverseTransitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (_, _, _) => page,
    transitionsBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.05),
            end: Offset.zero,
          ).animate(curved),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.97, end: 1).animate(curved),
            child: child,
          ),
        ),
      );
    },
  );
}

/// 轻提示。
void senToast(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      duration: const Duration(milliseconds: 1900),
    ),
  );
}

/// 去掉 Exception: 前缀，得到可直接展示的中文错误。
String senErrorText(Object error) {
  final message = error.toString();
  if (message.startsWith('Exception: ')) {
    return message.substring('Exception: '.length);
  }
  return message;
}

/// 圆环进度（带扫角动画与文字）。
class SenProgressRing extends StatelessWidget {
  const SenProgressRing({
    super.key,
    required this.value,
    this.size = 64,
    this.stroke = 7,
    this.color = SenColors.green,
    this.trackColor = SenColors.done,
    this.center,
  });

  final double value;
  final double size;
  final double stroke;
  final Color color;
  final Color trackColor;
  final Widget? center;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value.clamp(0.0, 1.0)),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, animatedValue, child) {
        return SizedBox(
          width: size,
          height: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: animatedValue),
                duration: const Duration(milliseconds: 120),
                builder: (context, v, _) => CustomPaint(
                  size: Size(size, size),
                  painter: _RingPainter(
                    value: v,
                    stroke: stroke,
                    color: color,
                    trackColor: trackColor,
                  ),
                ),
              ),
              center ??
                  Text(
                    '${(animatedValue * 100).round()}%',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: SenColors.textDark,
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.value,
    required this.stroke,
    required this.color,
    required this.trackColor,
  });

  final double value;
  final double stroke;
  final Color color;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = trackColor;
    canvas.drawArc(rect, 0, math.pi * 2, false, track);
    if (value <= 0) {
      return;
    }
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * value, false, arc);
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.color != color ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.stroke != stroke;
}

/// 自定义分段切换（列表 / 周历等）。
class SenSegmented extends StatelessWidget {
  const SenSegmented({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.icons,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final List<IconData>? icons;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: SenColors.done.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: i == index ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: i == index
                        ? const <BoxShadow>[
                            BoxShadow(
                              color: SenColors.shadow,
                              blurRadius: 8,
                              offset: Offset(0, 3),
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (icons != null) ...[
                        Icon(
                          icons![i],
                          size: 15,
                          color: i == index
                              ? SenColors.textDark
                              : SenColors.textMuted,
                        ),
                        const SizedBox(width: 5),
                      ],
                      Text(
                        labels[i],
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              i == index ? FontWeight.w700 : FontWeight.w500,
                          color: i == index
                              ? SenColors.textDark
                              : SenColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}


/// 循环跳动的三个小圆点（AI 思考中…）。
class _BouncingDots extends StatelessWidget {
  const _BouncingDots({required this.controller});

  final AnimationController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List<Widget>.generate(3, (index) {
            final phase = (controller.value + index * 0.22) % 1.0;
            final lift = (math.sin(phase * math.pi * 2) + 1) / 2;
            return Padding(
              padding: const EdgeInsets.only(left: 3),
              child: Transform.translate(
                offset: Offset(0, -4 * lift),
                child: Opacity(
                  opacity: 0.35 + 0.65 * lift,
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: const BoxDecoration(
                      color: SenColors.green,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}
