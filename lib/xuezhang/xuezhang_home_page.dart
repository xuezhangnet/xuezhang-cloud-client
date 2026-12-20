import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'config.dart';
import 'xboard_api.dart';
import 'xuezhang_controller.dart';

class XuezhangHomePage extends ConsumerStatefulWidget {
  const XuezhangHomePage({super.key});

  @override
  ConsumerState<XuezhangHomePage> createState() => _XuezhangHomePageState();
}

class _XuezhangHomePageState extends ConsumerState<XuezhangHomePage> {
  bool _showNodePicker = false;
  int _expertTapCount = 0;
  DateTime? _lastExpertTap;

  void _handleBrandSubtitleTap() {
    final now = DateTime.now();
    if (_lastExpertTap == null ||
        now.difference(_lastExpertTap!) > const Duration(seconds: 2)) {
      _expertTapCount = 1;
    } else {
      _expertTapCount++;
    }
    _lastExpertTap = now;
    if (_expertTapCount >= XuezhangConfig.expertModeTapCount) {
      _expertTapCount = 0;
      ref.read(xuezhangProvider.notifier).setExpertMode(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final xz = ref.watch(xuezhangProvider);
    final controller = ref.read(xuezhangProvider.notifier);
    final isRunning =
        ref.watch(runTimeProvider.select((value) => value != null));
    final tunEnabled = ref.watch(
      patchClashConfigProvider.select((state) => state.tun.enable),
    );
    final groups = ref.watch(groupsProvider);
    final selectedMap = ref.watch(selectedMapProvider);
    final colors = context.colorScheme;
    final pageBg = SurfaceLevel.page.colorOf(colors);
    final cardBg = SurfaceLevel.card.colorOf(colors);

    final mainGroup = controller.resolveMainGroup(groups);
    final selectedName = mainGroup != null
        ? (selectedMap[mainGroup.name] ?? mainGroup.now ?? '自动选择')
        : '自动选择';
    final currentMode =
        tunEnabled ? XuezhangProxyMode.tun : XuezhangProxyMode.normal;

    if (_showNodePicker && mainGroup != null) {
      return _NodePickerView(
        group: mainGroup,
        selectedName: selectedName,
        isTesting: xz.isTestingDelay,
        onBack: () => setState(() => _showNodePicker = false),
        onTestAll: () => controller.testGroupDelay(mainGroup),
        onSelect: (proxyName) async {
          await controller.selectProxy(mainGroup, proxyName);
          if (mounted) {
            setState(() => _showNodePicker = false);
          }
        },
      );
    }

    return ColoredBox(
      color: pageBg,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 顶部栏：品牌 + 退出登录
                Row(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          XuezhangConfig.brandName,
                          style: TextStyle(
                            color: colors.onSurface,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          xz.session?.email ?? '',
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () => controller.logout(),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: colors.outlineVariant.withValues(
                                alpha: 0.5,
                              ),
                            ),
                          ),
                          child: Text(
                            '退出登录',
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // 套餐卡片（>= 1000G 显示「不限流量」且隐藏流量进度，< 1000G 显示已用/总流量）
                if (xz.subscribeInfo != null)
                  _PlanInfoCard(info: xz.subscribeInfo!),

                if (xz.errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: colors.errorContainer.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      xz.errorMessage!,
                      style: TextStyle(
                        color: colors.onErrorContainer,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],

                // 中央大开关按钮
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: () => controller.toggleConnection(),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 260),
                              width: 172,
                              height: 172,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: isRunning
                                      ? [
                                          const Color(0xFF16A34A),
                                          const Color(0xFF22C55E),
                                        ]
                                      : [
                                          colors.primary,
                                          colors.primary.withValues(
                                            alpha: 0.78,
                                          ),
                                        ],
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: (isRunning
                                            ? const Color(0xFF16A34A)
                                            : colors.primary)
                                        .withValues(alpha: 0.34),
                                    blurRadius: 32,
                                    spreadRadius: 2,
                                    offset: const Offset(0, 12),
                                  ),
                                ],
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    isRunning ? '已连接' : '点击连接',
                                    style: TextStyle(
                                      color: colors.onPrimary,
                                      fontSize: 24,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    isRunning ? '点击断开网络' : '一键畅游全球',
                                    style: TextStyle(
                                      color: colors.onPrimary.withValues(
                                        alpha: 0.88,
                                      ),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          isRunning
                              ? '当前线路：$selectedName'
                              : '未连接 · 将默认使用：$selectedName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // 底部仅两个大按钮：1. 模式选择  2. 线路选择
                Row(
                  children: [
                    Expanded(
                      child: _BottomActionButton(
                        title: '模式选择',
                        subtitle: currentMode == XuezhangProxyMode.tun
                            ? '虚拟网卡模式（全应用）'
                            : '普通模式（日常推荐）',
                        highlighted: currentMode == XuezhangProxyMode.tun,
                        onTap: () {
                          final next = currentMode == XuezhangProxyMode.normal
                              ? XuezhangProxyMode.tun
                              : XuezhangProxyMode.normal;
                          controller.setProxyMode(next);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _BottomActionButton(
                        title: '线路选择',
                        subtitle: selectedName,
                        highlighted: false,
                        onTap: () {
                          if (mainGroup != null) {
                            setState(() => _showNodePicker = true);
                          }
                        },
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // 底部小字（连点 5 次切入原版 FlClash 专家界面，方便售后排障）
                Center(
                  child: GestureDetector(
                    onTap: _handleBrandSubtitleTap,
                    child: Text(
                      XuezhangConfig.brandSubtitle,
                      style: TextStyle(
                        color: colors.onSurfaceVariant.withValues(alpha: 0.7),
                        fontSize: 11,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlanInfoCard extends StatelessWidget {
  const _PlanInfoCard({required this.info});

  final XboardSubscribeInfo info;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final cardBg = SurfaceLevel.card.colorOf(colors);
    final expireText = _formatExpire(info.expireDate);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  info.planName.isNotEmpty ? info.planName : '学长云专属套餐',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: info.isExpired
                      ? colors.errorContainer
                      : colors.primaryContainer.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  info.isUnlimitedPlan ? '不限流量' : '限时限量',
                  style: TextStyle(
                    color: info.isExpired
                        ? colors.onErrorContainer
                        : colors.onPrimaryContainer,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            expireText,
            style: TextStyle(
              color: info.isExpired ? colors.error : colors.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
          // 仅在非不限流量套餐（< 1000G）时展示已用/总流量和进度条
          if (!info.isUnlimitedPlan && info.transferEnableBytes > 0) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '已用 ${_formatBytes(info.usedBytes)} / ${_formatBytes(info.transferEnableBytes)}',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
                Text(
                  '${(info.usageRatio * 100).toStringAsFixed(0)}%',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Container(
                height: 6,
                color: colors.surfaceContainerHighest,
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: info.usageRatio,
                  child: Container(
                    color: info.usageRatio > 0.85
                        ? colors.error
                        : colors.primary,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _formatExpire(DateTime? date) {
    if (date == null) return '有效期：长期有效';
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    final remain = date.difference(DateTime.now()).inDays;
    if (remain < 0) return '已到期（$y-$m-$d）';
    return '到期时间：$y-$m-$d（剩余 $remain 天）';
  }

  String _formatBytes(int bytes) {
    const kb = 1024;
    const mb = kb * 1024;
    const gb = mb * 1024;
    if (bytes >= gb) {
      return '${(bytes / gb).toStringAsFixed(1)} GB';
    }
    if (bytes >= mb) {
      return '${(bytes / mb).toStringAsFixed(0)} MB';
    }
    return '${(bytes / kb).toStringAsFixed(0)} KB';
  }
}

class _BottomActionButton extends StatelessWidget {
  const _BottomActionButton({
    required this.title,
    required this.subtitle,
    required this.highlighted,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final cardBg = SurfaceLevel.card.colorOf(colors);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: highlighted
                ? colors.primaryContainer.withValues(alpha: 0.55)
                : cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: highlighted
                  ? colors.primary.withValues(alpha: 0.7)
                  : colors.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: colors.onSurface,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: highlighted
                      ? colors.primary
                      : colors.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NodePickerView extends ConsumerWidget {
  const _NodePickerView({
    required this.group,
    required this.selectedName,
    required this.isTesting,
    required this.onBack,
    required this.onTestAll,
    required this.onSelect,
  });

  final Group group;
  final String selectedName;
  final bool isTesting;
  final VoidCallback onBack;
  final VoidCallback onTestAll;
  final Future<void> Function(String proxyName) onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colorScheme;
    final pageBg = SurfaceLevel.page.colorOf(colors);
    final cardBg = SurfaceLevel.card.colorOf(colors);

    return ColoredBox(
      color: pageBg,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(
              children: [
                // 顶栏：返回 + 标题 + 「测试线路」清晰文字按钮（替换小闪电图标）
                Row(
                  children: [
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: onBack,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: colors.outlineVariant.withValues(
                                alpha: 0.5,
                              ),
                            ),
                          ),
                          child: Text(
                            '返回',
                            style: TextStyle(
                              color: colors.onSurface,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '选择线路',
                        style: TextStyle(
                          color: colors.onSurface,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    MouseRegion(
                      cursor: isTesting
                          ? SystemMouseCursors.basic
                          : SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: isTesting ? null : onTestAll,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: isTesting
                                ? colors.primary.withValues(alpha: 0.55)
                                : colors.primary,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            isTesting ? '测速中...' : '测试线路',
                            style: TextStyle(
                              color: colors.onPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: ListView.separated(
                    itemCount: group.all.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final proxy = group.all[index];
                      final isSelected = proxy.name == selectedName;
                      return _NodeItemTile(
                        proxy: proxy,
                        testUrl: group.testUrl,
                        isSelected: isSelected,
                        onTap: () => onSelect(proxy.name),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NodeItemTile extends ConsumerWidget {
  const _NodeItemTile({
    required this.proxy,
    required this.testUrl,
    required this.isSelected,
    required this.onTap,
  });

  final Proxy proxy;
  final String? testUrl;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colorScheme;
    final cardBg = SurfaceLevel.card.colorOf(colors);
    final delayMs = ref.watch(
      delayProvider(proxyName: proxy.name, testUrl: testUrl),
    );

    final (delayText, delayColor) = _delayDisplay(delayMs, colors);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(
            color: isSelected
                ? colors.primaryContainer.withValues(alpha: 0.55)
                : cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? colors.primary
                  : colors.outlineVariant.withValues(alpha: 0.45),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSelected
                      ? colors.primary
                      : colors.outlineVariant.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  proxy.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 14,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                delayText,
                style: TextStyle(
                  color: delayColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  (String, Color) _delayDisplay(int? ms, ColorScheme colors) {
    if (ms == null || ms == 0) {
      return ('未测速', colors.onSurfaceVariant);
    }
    if (ms < 0) {
      return ('超时', colors.error);
    }
    if (ms < 200) {
      return ('$ms ms', const Color(0xFF16A34A));
    }
    if (ms < 500) {
      return ('$ms ms', const Color(0xFFD97706));
    }
    return ('$ms ms', colors.error);
  }
}
