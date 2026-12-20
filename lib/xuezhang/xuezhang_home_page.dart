import 'dart:ui';

import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'config.dart';
import 'xboard_api.dart';
import 'xuezhang_controller.dart';
import 'xuezhang_renewal_dialog.dart';
import 'xuezhang_theme.dart';

class XuezhangHomePage extends ConsumerStatefulWidget {
  const XuezhangHomePage({super.key});

  @override
  ConsumerState<XuezhangHomePage> createState() => _XuezhangHomePageState();
}

class _XuezhangHomePageState extends ConsumerState<XuezhangHomePage> {
  bool _drawerOpen = false;
  bool _renewalOpen = false;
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

    final mainGroup = controller.resolveMainGroup(groups);
    final rawSelectedName = mainGroup != null
        ? (selectedMap[mainGroup.name] ?? mainGroup.now ?? '自动选择')
        : '自动选择';
    final displaySelectedName =
        controller.formatProxyDisplayName(groups, rawSelectedName);
    final currentMode =
        tunEnabled ? XuezhangProxyMode.tun : XuezhangProxyMode.normal;

    return WarmSunlitBackground(
      child: Stack(
        children: [
          // 主内容区域（始终可见，线路侧栏从右侧滑出不遮挡主视角）
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(26, 22, 26, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 顶部栏：品牌徽章 + 邮箱 + 退出登录
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: <Color>[
                                XuezhangPalette.coral1,
                                XuezhangPalette.coral2,
                              ],
                            ),
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: XuezhangPalette.coral1.withValues(
                                  alpha: 0.28,
                                ),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: const Text(
                            '学',
                            style: TextStyle(
                              color: Color(0xFFFFFFFF),
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                XuezhangConfig.brandName,
                                style: TextStyle(
                                  color: XuezhangPalette.espresso,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                xz.session?.email ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: XuezhangPalette.inkMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: () => controller.logout(),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: XuezhangPalette.glassStrong,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: XuezhangPalette.glassBorder,
                                ),
                              ),
                              child: const Text(
                                '退出登录',
                                style: TextStyle(
                                  color: XuezhangPalette.inkSoft,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 18),

                    // 套餐磨砂卡片（含到期时间旁「续费」按钮 + >=1000G 显示不限流量）
                    if (xz.subscribeInfo != null)
                      _PlanGlassCard(
                        info: xz.subscribeInfo!,
                        onRenewTap: () => setState(() => _renewalOpen = true),
                      ),

                    // 中央呼吸发光连接大开关
                    Expanded(
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _WarmConnectOrb(
                              isRunning: isRunning,
                              isBusy: xz.isTogglingConnection,
                              onTap: () => controller.toggleConnection(),
                            ),
                            const SizedBox(height: 22),
                            // 状态胶囊
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: XuezhangPalette.glassLight,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: isRunning
                                      ? XuezhangPalette.teal.withValues(
                                          alpha: 0.35,
                                        )
                                      : XuezhangPalette.glassBorder,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: isRunning
                                          ? XuezhangPalette.teal
                                          : XuezhangPalette.inkMuted
                                              .withValues(alpha: 0.45),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      isRunning
                                          ? '已连接 · $displaySelectedName'
                                          : '未连接 · 默认线路：$displaySelectedName',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: XuezhangPalette.inkSoft,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // 底部仅两个高级磨砂按钮：1. 模式选择（带 i 悬停说明）  2. 线路选择（触发右侧滑出栏）
                    Row(
                      children: [
                        Expanded(
                          child: _ModeActionCard(
                            mode: currentMode,
                            isSwitching: xz.isSwitchingMode,
                            onTap: () {
                              final next =
                                  currentMode == XuezhangProxyMode.normal
                                      ? XuezhangProxyMode.tun
                                      : XuezhangProxyMode.normal;
                              controller.setProxyMode(next);
                            },
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _LineActionCard(
                            selectedLabel: displaySelectedName,
                            isOpen: _drawerOpen,
                            onTap: () {
                              if (mainGroup != null) {
                                setState(() => _drawerOpen = !_drawerOpen);
                              } else {
                                controller.showToast(
                                  '正在加载线路列表，请稍候片刻...',
                                  level: XuezhangToastLevel.warning,
                                );
                              }
                            },
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // 底部小字（FlClash - 学长云定制版，连点 5 次进入原版排障界面）
                    Center(
                      child: GestureDetector(
                        onTap: _handleBrandSubtitleTap,
                        child: const Text(
                          XuezhangConfig.brandSubtitle,
                          style: TextStyle(
                            color: XuezhangPalette.inkMuted,
                            fontSize: 11,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 右侧滑出式线路选择侧栏（半透明轻遮罩 + 平滑动画，不遮挡左侧主界面）
          if (mainGroup != null) ...[
            if (_drawerOpen)
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => setState(() => _drawerOpen = false),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 220),
                    opacity: _drawerOpen ? 1.0 : 0.0,
                    child: Container(
                      color: const Color(0x2A1A1311),
                    ),
                  ),
                ),
              ),
            AnimatedPositioned(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              top: 0,
              bottom: 0,
              right: _drawerOpen ? 0 : -380,
              width: 360,
              child: _NodeSideDrawer(
                group: mainGroup,
                allGroups: groups,
                selectedName: rawSelectedName,
                isTesting: xz.isTestingDelay,
                onClose: () => setState(() => _drawerOpen = false),
                onTestAll: () => controller.testGroupDelay(mainGroup),
                onSelect: (proxyName) async {
                  await controller.selectProxy(mainGroup, proxyName);
                  if (mounted) {
                    setState(() => _drawerOpen = false);
                  }
                },
              ),
            ),
          ],

          // 顶部浮动状态反馈 Toast（操作成功 / 警告 / 异常报错清晰可见）
          if (xz.toast != null)
            Positioned(
              top: 16,
              left: 24,
              right: 24,
              child: Center(
                child: _WarmToastBanner(
                  toast: xz.toast!,
                  onDismiss: () => controller.dismissToast(),
                ),
              ),
            ),

          // 智能续费弹窗
          if (_renewalOpen)
            Positioned.fill(
              child: XuezhangRenewalModal(
                onClose: () => setState(() => _renewalOpen = false),
              ),
            ),
        ],
      ),
    );
  }
}

/// 中央暖阳呼吸大开关按钮
class _WarmConnectOrb extends StatefulWidget {
  const _WarmConnectOrb({
    required this.isRunning,
    required this.isBusy,
    required this.onTap,
  });

  final bool isRunning;
  final bool isBusy;
  final VoidCallback onTap;

  @override
  State<_WarmConnectOrb> createState() => _WarmConnectOrbState();
}

class _WarmConnectOrbState extends State<_WarmConnectOrb> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final activeColors = widget.isRunning
        ? const <Color>[XuezhangPalette.teal, XuezhangPalette.tealDeep]
        : const <Color>[XuezhangPalette.coral1, XuezhangPalette.coral2];
    final glowColor =
        widget.isRunning ? XuezhangPalette.teal : XuezhangPalette.coral1;

    return MouseRegion(
      cursor: widget.isBusy
          ? SystemMouseCursors.wait
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.isBusy ? null : widget.onTap,
        child: AnimatedScale(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          scale: _hovered && !widget.isBusy ? 1.04 : 1.0,
          child: Container(
            width: 208,
            height: 208,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: glowColor.withValues(alpha: widget.isRunning ? 0.14 : 0.1),
              border: Border.all(
                color: glowColor.withValues(alpha: 0.22),
                width: 1.5,
              ),
            ),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              width: 174,
              height: 174,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: activeColors,
                ),
                border: Border.all(
                  color: const Color(0x66FFFFFF),
                  width: 2,
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: glowColor.withValues(alpha: 0.38),
                    blurRadius: 34,
                    spreadRadius: 2,
                    offset: const Offset(0, 14),
                  ),
                ],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    widget.isBusy
                        ? (widget.isRunning ? '正在断开...' : '正在连接...')
                        : (widget.isRunning ? '已连接' : '点击连接'),
                    style: const TextStyle(
                      color: Color(0xFFFFFFFF),
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.isBusy
                        ? '请稍候'
                        : (widget.isRunning ? '点击断开网络' : '一键畅游全球'),
                    style: const TextStyle(
                      color: Color(0xE0FFFFFF),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 顶部套餐卡片（到期时间旁带「续费」按钮）
class _PlanGlassCard extends StatelessWidget {
  const _PlanGlassCard({
    required this.info,
    required this.onRenewTap,
  });

  final XboardSubscribeInfo info;
  final VoidCallback onRenewTap;

  @override
  Widget build(BuildContext context) {
    final expireText = _formatExpire(info.expireDate);

    return WarmGlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
      borderRadius: 20,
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
                  style: const TextStyle(
                    color: XuezhangPalette.espresso,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: info.isExpired
                      ? XuezhangPalette.coral2.withValues(alpha: 0.14)
                      : XuezhangPalette.tealSoftBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  info.isUnlimitedPlan ? '不限流量' : '限时限量',
                  style: TextStyle(
                    color: info.isExpired
                        ? XuezhangPalette.coral3
                        : XuezhangPalette.tealDeep,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  expireText,
                  style: TextStyle(
                    color: info.isExpired
                        ? XuezhangPalette.coral3
                        : XuezhangPalette.inkMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: onRenewTap,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: <Color>[
                          XuezhangPalette.coral1,
                          XuezhangPalette.coral2,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: XuezhangPalette.coral1.withValues(alpha: 0.25),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Text(
                      '续费',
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
          // 仅在非不限流量套餐（< 1000G）时展示已用/总流量与进度条
          if (!info.isUnlimitedPlan && info.transferEnableBytes > 0) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '已用 ${_formatBytes(info.usedBytes)} / ${_formatBytes(info.transferEnableBytes)}',
                  style: const TextStyle(
                    color: XuezhangPalette.inkSoft,
                    fontSize: 12,
                  ),
                ),
                Text(
                  '${(info.usageRatio * 100).toStringAsFixed(0)}%',
                  style: const TextStyle(
                    color: XuezhangPalette.inkSoft,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Container(
                height: 6,
                color: XuezhangPalette.warmSand,
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: info.usageRatio,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: info.usageRatio > 0.85
                            ? const <Color>[
                                XuezhangPalette.coral2,
                                XuezhangPalette.coral3,
                              ]
                            : const <Color>[
                                XuezhangPalette.coral1,
                                XuezhangPalette.gold,
                              ],
                      ),
                    ),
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

/// 底部模式选择卡片（含 `i` 悬停提示 + TUN 大白话说明）
class _ModeActionCard extends StatelessWidget {
  const _ModeActionCard({
    required this.mode,
    required this.isSwitching,
    required this.onTap,
  });

  final XuezhangProxyMode mode;
  final bool isSwitching;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isTun = mode == XuezhangProxyMode.tun;
    return MouseRegion(
      cursor: isSwitching ? SystemMouseCursors.wait : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: isSwitching ? null : onTap,
        child: WarmGlassCard(
          highlighted: isTun,
          highlightColor: XuezhangPalette.coral1,
          borderRadius: 18,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    '模式选择',
                    style: TextStyle(
                      color: XuezhangPalette.espresso,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const WarmInfoBadge(
                    title: '普通模式 vs 虚拟网卡（TUN）',
                    tooltipWidth: 300,
                    content:
                        '• 普通模式（推荐）：仅代理浏览器与常用软件，国内网站和微信直连不卡顿，日常上网首选。\n'
                        '• 虚拟网卡模式（TUN）：强制接管全电脑所有软件、游戏与终端流量；注意开启后可能导致部分国内网站变慢或无法访问，仅在普通模式无法代理某些软件时再开启。',
                  ),
                  const Spacer(),
                  Text(
                    isSwitching ? '切换中' : '点此切换',
                    style: const TextStyle(
                      color: XuezhangPalette.inkMuted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                isTun ? '虚拟网卡（接管全电脑软件）' : '普通模式（日常推荐）',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color:
                      isTun ? XuezhangPalette.coral2 : XuezhangPalette.tealDeep,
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
}

/// 底部线路选择卡片（点击滑出右侧边栏）
class _LineActionCard extends StatelessWidget {
  const _LineActionCard({
    required this.selectedLabel,
    required this.isOpen,
    required this.onTap,
  });

  final String selectedLabel;
  final bool isOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: WarmGlassCard(
          highlighted: isOpen,
          highlightColor: XuezhangPalette.teal,
          borderRadius: 18,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    '线路选择',
                    style: TextStyle(
                      color: XuezhangPalette.espresso,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    isOpen ? '收起' : '展开 ›',
                    style: const TextStyle(
                      color: XuezhangPalette.inkMuted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                selectedLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: XuezhangPalette.inkSoft,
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
}

/// 右侧滑出式线路选择侧边栏
class _NodeSideDrawer extends ConsumerWidget {
  const _NodeSideDrawer({
    required this.group,
    required this.allGroups,
    required this.selectedName,
    required this.isTesting,
    required this.onClose,
    required this.onTestAll,
    required this.onSelect,
  });

  final Group group;
  final List<Group> allGroups;
  final String selectedName;
  final bool isTesting;
  final VoidCallback onClose;
  final VoidCallback onTestAll;
  final Future<void> Function(String proxyName) onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(xuezhangProvider.notifier);

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          decoration: const BoxDecoration(
            color: Color(0xF0FFFBF8),
            border: Border(
              left: BorderSide(color: XuezhangPalette.glassBorder, width: 1.2),
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Color(0x261A1311),
                blurRadius: 30,
                offset: Offset(-8, 0),
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 侧栏标题 + 延迟说明 `i` 提示 + 「测试线路」按钮 + 关闭
              Row(
                children: [
                  const Text(
                    '选择线路',
                    style: TextStyle(
                      color: XuezhangPalette.espresso,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const WarmInfoBadge(
                    title: '延迟数值与选线说明',
                    tooltipWidth: 280,
                    content:
                        '延迟数字仅供参考，不直接代表实际网速快慢，请以实际打开网页与看视频的流畅度为准。\n'
                        '日常建议保持默认的「自动选择」；如需手动切换，优先从上往下选择即可。',
                  ),
                  const Spacer(),
                  MouseRegion(
                    cursor: isTesting
                        ? SystemMouseCursors.wait
                        : SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: isTesting ? null : onTestAll,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: isTesting
                                ? <Color>[
                                    XuezhangPalette.coral1.withValues(
                                      alpha: 0.55,
                                    ),
                                    XuezhangPalette.coral2.withValues(
                                      alpha: 0.55,
                                    ),
                                  ]
                                : const <Color>[
                                    XuezhangPalette.coral1,
                                    XuezhangPalette.coral2,
                                  ],
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          isTesting ? '测速中...' : '测试线路',
                          style: const TextStyle(
                            color: Color(0xFFFFFFFF),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: onClose,
                      child: Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color:
                              XuezhangPalette.inkMuted.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          '×',
                          style: TextStyle(
                            color: XuezhangPalette.inkSoft,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            height: 1.0,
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
                    final displayName = controller.formatProxyDisplayName(
                      allGroups,
                      proxy.name,
                    );
                    return _NodeDrawerTile(
                      proxyName: proxy.name,
                      displayName: displayName,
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
    );
  }
}

class _NodeDrawerTile extends ConsumerWidget {
  const _NodeDrawerTile({
    required this.proxyName,
    required this.displayName,
    required this.testUrl,
    required this.isSelected,
    required this.onTap,
  });

  final String proxyName;
  final String displayName;
  final String? testUrl;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final delayMs = ref.watch(
      delayProvider(proxyName: proxyName, testUrl: testUrl),
    );
    final (delayText, delayColor) = _delayDisplay(delayMs);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: isSelected
                ? XuezhangPalette.coralSoftBg
                : const Color(0xD9FFFFFF),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? XuezhangPalette.coral1
                  : XuezhangPalette.warmOutline,
              width: isSelected ? 1.4 : 1.0,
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
                      ? XuezhangPalette.coral1
                      : XuezhangPalette.inkMuted.withValues(alpha: 0.35),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isSelected
                        ? XuezhangPalette.coral3
                        : XuezhangPalette.espresso,
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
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

  (String, Color) _delayDisplay(int? ms) {
    if (ms == null || ms == 0) {
      return ('未测速', XuezhangPalette.inkMuted);
    }
    if (ms < 0) {
      return ('超时', XuezhangPalette.coral3);
    }
    if (ms < 200) {
      return ('$ms ms', XuezhangPalette.teal);
    }
    if (ms < 500) {
      return ('$ms ms', XuezhangPalette.gold);
    }
    return ('$ms ms', XuezhangPalette.coral2);
  }
}

/// 顶部暖阳磨砂 Toast 提示胶囊
class _WarmToastBanner extends StatelessWidget {
  const _WarmToastBanner({
    required this.toast,
    required this.onDismiss,
  });

  final XuezhangToast toast;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = switch (toast.level) {
      XuezhangToastLevel.success => (
          const Color(0xF5F0FAF9),
          XuezhangPalette.tealDeep,
          XuezhangPalette.teal.withValues(alpha: 0.4),
        ),
      XuezhangToastLevel.warning => (
          const Color(0xF5FFF8ED),
          const Color(0xFF9A5B13),
          XuezhangPalette.gold.withValues(alpha: 0.45),
        ),
      XuezhangToastLevel.error => (
          const Color(0xF5FFF1EE),
          XuezhangPalette.coral3,
          XuezhangPalette.coral2.withValues(alpha: 0.45),
        ),
      XuezhangToastLevel.info => (
          const Color(0xF5FFFBF8),
          XuezhangPalette.inkSoft,
          XuezhangPalette.warmOutline,
        ),
    };

    return GestureDetector(
      onTap: onDismiss,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x221A1311),
                blurRadius: 18,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Text(
            toast.message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: fg,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
