import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'xuezhang_controller.dart';
import 'xuezhang_home_page.dart';
import 'xuezhang_login_page.dart';

/// 学长云顶层外壳：
/// - 未登录：显示极简登录页
/// - 已登录（默认）：显示极简傻瓜主页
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
    final colors = context.colorScheme;

    if (!xz.initialized) {
      return ColoredBox(
        color: SurfaceLevel.page.colorOf(colors),
        child: Center(
          child: Text(
            '正在启动学长云...',
            style: TextStyle(
              color: colors.onSurfaceVariant,
              fontSize: 14,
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
          Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            color: colors.primaryContainer,
            child: Row(
              children: [
                Text(
                  '当前为 FlClash 原版专业界面（售后排障模式）',
                  style: TextStyle(
                    color: colors.onPrimaryContainer,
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
                    child: Text(
                      '返回学长云极简模式',
                      style: TextStyle(
                        color: colors.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: expertChild),
        ],
      );
    }

    return const XuezhangHomePage();
  }
}
