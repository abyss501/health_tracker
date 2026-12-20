import 'package:material_ui/material_ui.dart';

import '../theme/theme_controller.dart';

/// 从素材图中抠出的 36 个小元素（透明 PNG）。
const List<String> kElementStickers = <String>[
  'assets/images/sticker_el_01.png',
  'assets/images/sticker_el_02.png',
  'assets/images/sticker_el_03.png',
  'assets/images/sticker_el_04.png',
  'assets/images/sticker_el_05.png',
  'assets/images/sticker_el_06.png',
  'assets/images/sticker_el_07.png',
  'assets/images/sticker_el_08.png',
  'assets/images/sticker_el_09.png',
  'assets/images/sticker_el_10.png',
  'assets/images/sticker_el_11.png',
  'assets/images/sticker_el_12.png',
  'assets/images/sticker_el_13.png',
  'assets/images/sticker_el_14.png',
  'assets/images/sticker_el_15.png',
  'assets/images/sticker_el_16.png',
  'assets/images/sticker_el_17.png',
  'assets/images/sticker_el_18.png',
  'assets/images/sticker_el_19.png',
  'assets/images/sticker_el_20.png',
  'assets/images/sticker_el_21.png',
  'assets/images/sticker_el_22.png',
  'assets/images/sticker_el_23.png',
  'assets/images/sticker_el_24.png',
  'assets/images/sticker_el_25.png',
  'assets/images/sticker_el_26.png',
  'assets/images/sticker_el_27.png',
  'assets/images/sticker_el_28.png',
  'assets/images/sticker_el_29.png',
  'assets/images/sticker_el_30.png',
  'assets/images/sticker_el_31.png',
  'assets/images/sticker_el_32.png',
  'assets/images/sticker_el_33.png',
  'assets/images/sticker_el_34.png',
  'assets/images/sticker_el_35.png',
  'assets/images/sticker_el_36.png',
];

/// 关键位置固定使用不同素材，保证同一屏不出现重复图案。
const Map<String, String> kStickerOverrides = <String, String>{
  '智能体·文件': 'assets/images/sticker_el_07.png',
  '日程·周历': 'assets/images/sticker_el_31.png',
  '记账': 'assets/images/sticker_el_28.png',
  '打卡与样式': 'assets/images/sticker_el_21.png',
  '后台管理': 'assets/images/sticker_el_14.png',
  '粘贴通知': 'assets/images/sticker_el_19.png',
  '倒计时': 'assets/images/sticker_el_34.png',
  '四象限待办': 'assets/images/sticker_el_10.png',
  '事务时间轴': 'assets/images/sticker_el_23.png',
  '材料打卡': 'assets/images/sticker_el_25.png',
  '四叶草': 'assets/images/sticker_el_02.png',
  'AI 状态': 'assets/images/sticker_el_11.png',
  '外观主题': 'assets/images/sticker_el_01.png',
  '自定义配色': 'assets/images/sticker_el_36.png',
  '背景图': 'assets/images/sticker_el_05.png',
  '动效开关': 'assets/images/sticker_el_35.png',
  '打卡样式': 'assets/images/sticker_el_03.png',
  '视图颜色': 'assets/images/sticker_el_16.png',
  '偏好设置': 'assets/images/sticker_el_20.png',
  '数据与智能体': 'assets/images/sticker_el_26.png',
  '后端服务与同步': 'assets/images/sticker_el_09.png',
};

/// 同一名称稳定地决定贴纸放左还是放右（一半左一半右）。
bool stickerAlignRight(Object key) {
  final seed = key.toString().codeUnits.fold<int>(3, (sum, code) => sum + code);
  return seed.isOdd;
}

/// 按名称稳定地挑选一个小元素（同一标题每次相同，不闪烁）。
String elementStickerFor(Object key, {int offset = 0}) {
  final fixed = kStickerOverrides[key.toString()];
  if (fixed != null) {
    return fixed;
  }
  final seed = key.toString().codeUnits.fold<int>(7, (sum, code) => sum + code * 31);
  return kElementStickers[(seed + offset) % kElementStickers.length];
}

/// 小元素贴纸：带轻微旋转，素材缺失时静默隐藏，不占位不报错。
class DecorSticker extends StatelessWidget {
  const DecorSticker({
    super.key,
    required this.asset,
    this.size = 30,
    this.angle = 0.12,
    this.opacity = 1,
    this.alignment = Alignment.topRight,
  });

  final String asset;
  final double size;
  final double angle;
  final double opacity;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    if (!ThemeController.instance.stickerEnabled) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: Opacity(
        opacity: opacity,
        child: Transform.rotate(
          angle: angle,
          child: Image.asset(
            asset,
            width: size,
            height: size,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}

/// 卡片边角小元素（默认左下角，避开标题右侧的操作按钮）；用 [name] 稳定选图。
class CornerSticker extends StatelessWidget {
  const CornerSticker({
    super.key,
    required this.name,
    this.size = 30,
    this.offset = const Offset(-8, -10),
    this.opacity = 0.95,
    this.alignRight = false,
  });

  final String name;
  final double size;
  final Offset offset;
  final double opacity;
  final bool alignRight;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: alignRight ? null : offset.dx,
      right: alignRight ? offset.dx : null,
      bottom: offset.dy,
      child: DecorSticker(
        asset: elementStickerFor(name),
        size: size,
        angle: -0.18,
        opacity: opacity,
      ),
    );
  }
}


/// 猫咪贴纸（抠图小元素 11），素材缺失时降级为爪印图标。
class CatSticker extends StatelessWidget {
  const CatSticker({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = ThemeController.instance.palette;
    return Image.asset(
      'assets/images/sticker_el_11.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) => Icon(
        Icons.pets,
        size: size * 0.7,
        color: palette.primaryDark,
      ),
    );
  }
}
