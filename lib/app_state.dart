import 'package:material_ui/material_ui.dart';

/// 全局数据版本号：任意页面写库后调用 [bumpDataVersion]，
/// 其他常驻页面（IndexedStack 中的 Tab）监听到变化后自动刷新。
final ValueNotifier<int> appDataVersion = ValueNotifier<int>(0);

/// 通知所有页面数据已变更。
void bumpDataVersion() {
  appDataVersion.value++;
}
