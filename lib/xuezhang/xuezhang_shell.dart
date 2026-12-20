import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'xuezhang_controller.dart';
import 'xuezhang_home_page.dart';
import 'xuezhang_login_page.dart';
import 'xuezhang_theme.dart';

/// 学长云顶层外壳：
/// - 未登录：显示极简登录页（不登录无法使用）
/// - 已登录（默认）：显示暖阳珊瑚磨砂极简主页
/// - 专家模式（连点底部小字 5 次）：显示 100% 原版 FlClash 完整界面 + 顶部返回条
class XuezhangShell extends ConsumerWidget {
  const XuezhangShell({
    super.key,
    required this.expertChild,
  });

  final Widget expertChild;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final xz = ref.watch(xuezhangProvider);

    if (!xz.initialized) {
      return const WarmSunlitBackground(
        child: Center(
          child: Text(
            '正在启动学长云...',
            style: TextStyle(
              color: XuezhangPalette.inkMuted,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );
    }

    if (!xz.isLoggedIn) {
      return const XuezhangLoginPage();
    }

    if (xz.expertMode) {
      return Column(
        children: [
          DefaultTextStyle(
            style: XuezhangPalette.baseTextStyle,
            child: Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: const BoxDecoration(
                color: XuezhangPalette.warmCream,
                border: Border(
                  bottom: BorderSide(color: XuezhangPalette.warmOutline),
                ),
              ),
              child: Row(
                children: [
                  const Text(
                    '当前为 FlClash 原版专业界面（售后排障模式）',
                    style: TextStyle(
                      color: XuezhangPalette.inkSoft,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const Spacer(),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => ref
                          .read(xuezhangProvider.notifier)
                          .setExpertMode(false),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: XuezhangPalette.coral1,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          '返回学长云极简模式',
                          style: TextStyle(
                            color: Color(0xFFFFFFFF),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(child: expertChild),
        ],
      );
    }

    return const XuezhangHomePage();
  }
}
