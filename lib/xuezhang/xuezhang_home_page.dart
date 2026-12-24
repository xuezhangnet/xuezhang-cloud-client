import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:fl_clash/enum/enum.dart';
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
  bool _modeModalOpen = false;
  bool _profileModalOpen = false;
  bool _renewalOpen = false;
  bool _supportModalOpen = false;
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
    final runTimeMs = ref.watch(runTimeProvider);
    final isRunning = runTimeMs != null;
    final tunEnabled = ref.watch(
      patchClashConfigProvider.select((state) => state.tun.enable),
    );
    final clashMode = ref.watch(
      patchClashConfigProvider.select((state) => state.mode),
    );
    final isAndroid = Platform.isAndroid;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isCompact = screenWidth < 460;
    final drawerWidth =
        isCompact ? (screenWidth * 0.88).clamp(288.0, 376.0) : 376.0;
    final groups = ref.watch(groupsProvider);
    final selectedMap = ref.watch(selectedMapProvider);
    final traffics = ref.watch(trafficsProvider);
    final latestTraffic =
        traffics.list.isNotEmpty ? traffics.list.last : const Traffic();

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
          // 极致干净的主界面（兼容桌面端与安卓手机安全区）
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 580),
                child: Padding(
                  padding: isCompact
                      ? const EdgeInsets.fromLTRB(16, 12, 16, 12)
                      : const EdgeInsets.fromLTRB(28, 22, 28, 18),
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 极简顶栏：左上角微信头像 Logo + 学长云，右上角「联系客服」小按钮
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(11),
                            boxShadow: const <BoxShadow>[
                              BoxShadow(
                                color: Color(0x2A1A1311),
                                blurRadius: 10,
                                offset: Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(11),
                            child: Image.asset(
                              XuezhangConfig.brandLogoAsset,
                              width: 38,
                              height: 38,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(width: 11),
                        const Text(
                          XuezhangConfig.brandName,
                          style: TextStyle(
                            color: XuezhangPalette.espresso,
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                          ),
                        ),
                        const Spacer(),
                        _SupportCornerButton(
                          onTap: () => setState(() => _supportModalOpen = true),
                        ),
                      ],
                    ),

                    // 中央宽敞主舞台：浮动空白区 Toast + 放大版链条大开关 + 一体化速率时长条
                    Expanded(
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (xz.toast != null)
                            Positioned(
                              top: 10,
                              left: 0,
                              right: 0,
                              child: Center(
                                child: _WarmToastBanner(
                                  toast: xz.toast!,
                                  onDismiss: () => controller.dismissToast(),
                                ),
                              ),
                            ),

                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // 放大版链条咬合/断开动效主开关（视觉绝对焦点）
                              _ChainConnectOrb(
                                isRunning: isRunning,
                                isBusy: xz.isTogglingConnection,
                                isVerified: xz.isProxyVerified,
                                onTap: () => controller.toggleConnection(),
                              ),
                              const SizedBox(height: 28),

                              // 一体化磨砂速率 + 时长条（合并为单个背景，简洁高级）
                              _UnifiedSpeedAndDurationBar(
                                isRunning: isRunning,
                                runTimeMs: runTimeMs,
                                lastSessionDurationMs: xz.lastSessionDurationMs,
                                upBytesPerSec: latestTraffic.up.toInt(),
                                downBytesPerSec: latestTraffic.down.toInt(),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // 底部 3 栏等宽对称磨砂卡片：1. 模式选择  2. 线路选择  3. 个人中心
                    Row(
                      children: [
                        Expanded(
                          child: _ModeActionCard(
                            isAndroid: isAndroid,
                            mode: currentMode,
                            androidMode: clashMode,
                            isSwitching: xz.isSwitchingMode,
                            onTap: () => setState(() => _modeModalOpen = true),
                          ),
                        ),
                        SizedBox(width: isCompact ? 8 : 12),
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
                        SizedBox(width: isCompact ? 8 : 12),
                        Expanded(
                          child: _ProfileActionCard(
                            subscribeInfo: xz.subscribeInfo,
                            onTap: () =>
                                setState(() => _profileModalOpen = true),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // 底部小字（FlClash - 学长云定制版，连点 5 次进入原版 FlClash 排障界面）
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
          ),

          // 右侧滑出式线路选择侧栏（内置「更新订阅」+「测试线路」+ 底部小字「获取最新线路 · 上次更新」）
          if (mainGroup != null) ...[
            if (_drawerOpen)
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => setState(() => _drawerOpen = false),
                  child: Container(color: const Color(0x2A1A1311)),
                ),
              ),
            AnimatedPositioned(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              top: 0,
              bottom: 0,
              right: _drawerOpen ? 0 : -(drawerWidth + 24),
              width: drawerWidth,
              child: _NodeSideDrawer(
                group: mainGroup,
                allGroups: groups,
                selectedName: rawSelectedName,
                isTesting: xz.isTestingDelay,
                isSyncing: xz.isSyncing,
                lastSyncAt: xz.lastSyncAt,
                onClose: () => setState(() => _drawerOpen = false),
                onSyncSub: () => controller.manualSyncSubscription(),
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

          // 模式选择弹窗
          if (_modeModalOpen)
            Positioned.fill(
              child: _ModePickerModal(
                isAndroid: isAndroid,
                currentMode: currentMode,
                androidMode: clashMode,
                isSwitching: xz.isSwitchingMode,
                onClose: () => setState(() => _modeModalOpen = false),
                onSelect: (mode) async {
                  setState(() => _modeModalOpen = false);
                  if (mode != currentMode) {
                    await controller.setProxyMode(mode);
                  }
                },
                onSelectAndroidMode: (mode) async {
                  setState(() => _modeModalOpen = false);
                  if (mode != clashMode) {
                    await controller.setAndroidRoutingMode(mode);
                  }
                },
              ),
            ),

          // 个人中心弹窗（展示账号、套餐、到期时间、流量进度、续费与退出登录）
          if (_profileModalOpen)
            Positioned.fill(
              child: _ProfileCenterModal(
                email: xz.session?.email ?? '',
                info: xz.subscribeInfo,
                onClose: () => setState(() => _profileModalOpen = false),
                onRenew: () {
                  setState(() {
                    _profileModalOpen = false;
                    _renewalOpen = true;
                  });
                },
                onLogout: () {
                  setState(() => _profileModalOpen = false);
                  controller.logout();
                },
              ),
            ),

          // 智能续费弹窗（含未付款账单处理 + 内嵌二维码 + 支付自动轮询）
          if (_renewalOpen)
            Positioned.fill(
              child: XuezhangRenewalModal(
                onClose: () => setState(() => _renewalOpen = false),
              ),
            ),

          // 联系客服弹窗
          if (_supportModalOpen)
            Positioned.fill(
              child: _SupportContactModal(
                onClose: () => setState(() => _supportModalOpen = false),
              ),
            ),
        ],
      ),
    );
  }
}

/// 放大版链条咬合/断开动效主开关（206px 主圆 / 248px 呼吸外环）
class _ChainConnectOrb extends StatefulWidget {
  const _ChainConnectOrb({
    required this.isRunning,
    required this.isBusy,
    required this.isVerified,
    required this.onTap,
  });

  final bool isRunning;
  final bool isBusy;
  final bool isVerified;
  final VoidCallback onTap;

  @override
  State<_ChainConnectOrb> createState() => _ChainConnectOrbState();
}

class _ChainConnectOrbState extends State<_ChainConnectOrb>
    with TickerProviderStateMixin {
  bool _hovered = false;
  late final AnimationController _linkCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: widget.isRunning ? 1.0 : 0.0,
  );
  late final AnimationController _pulseCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void initState() {
    super.initState();
    if (widget.isRunning || widget.isBusy) {
      _pulseCtrl.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(_ChainConnectOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isRunning != oldWidget.isRunning) {
      if (widget.isRunning) {
        _linkCtrl.forward();
      } else {
        _linkCtrl.reverse();
      }
    }
    if (widget.isRunning || widget.isBusy) {
      if (!_pulseCtrl.isAnimating) {
        _pulseCtrl.repeat(reverse: true);
      }
    } else {
      _pulseCtrl.stop();
      _pulseCtrl.value = 0.0;
    }
  }

  @override
  void dispose() {
    _linkCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isConnected = widget.isRunning;
    final activeColors = isConnected
        ? (widget.isVerified
            ? const <Color>[XuezhangPalette.teal, XuezhangPalette.tealDeep]
            : const <Color>[XuezhangPalette.gold, Color(0xFFB36E22)])
        : const <Color>[Color(0xFF8B776F), Color(0xFF6B5952)];
    final glowColor = isConnected
        ? (widget.isVerified ? XuezhangPalette.teal : XuezhangPalette.gold)
        : const Color(0xFF8B776F);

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
          scale: _hovered && !widget.isBusy ? 1.035 : 1.0,
          child: AnimatedBuilder(
            animation: Listenable.merge(<Listenable>[_linkCtrl, _pulseCtrl]),
            builder: (context, _) {
              final pulse = _pulseCtrl.value;
              final linkProgress = Curves.easeOutBack
                  .transform(_linkCtrl.value)
                  .clamp(0.0, 1.0);
              return Container(
                width: 248,
                height: 248,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: glowColor.withValues(
                    alpha: isConnected ? (0.10 + pulse * 0.09) : 0.07,
                  ),
                  border: Border.all(
                    color: glowColor.withValues(
                      alpha: isConnected ? (0.24 + pulse * 0.2) : 0.16,
                    ),
                    width: 1.6,
                  ),
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  width: 204,
                  height: 204,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: activeColors,
                    ),
                    border: Border.all(
                      color: const Color(0x66FFFFFF),
                      width: 2.2,
                    ),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: glowColor.withValues(
                          alpha: isConnected ? 0.38 : 0.22,
                        ),
                        blurRadius: isConnected ? 38 : 20,
                        spreadRadius: isConnected ? 3 : 0,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 78,
                        height: 44,
                        child: CustomPaint(
                          painter: _ChainLinkPainter(progress: linkProgress),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        widget.isBusy
                            ? (isConnected ? '正在断开...' : '正在连接...')
                            : (isConnected ? '已连接' : '点击连接'),
                        style: const TextStyle(
                          color: Color(0xFFFFFFFF),
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.isBusy
                            ? '正在检测真实连通性'
                            : (isConnected ? '点击断开网络' : '链路已断开 · 点击连接'),
                        style: const TextStyle(
                          color: Color(0xDDFFFFFF),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ChainLinkPainter extends CustomPainter {
  const _ChainLinkPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.6
      ..strokeCap = StrokeCap.round;

    final cx = size.width / 2;
    final cy = size.height / 2;
    final gap = lerpDouble(8.5, -3.0, progress) ?? 0.0;
    final tilt = lerpDouble(0.22, 0.0, progress) ?? 0.0;

    canvas.save();
    canvas.translate(cx - 14 - gap, cy);
    canvas.rotate(-tilt);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-14, -9, 28, 18),
        const Radius.circular(9),
      ),
      paint,
    );
    canvas.restore();

    canvas.save();
    canvas.translate(cx + 14 + gap, cy);
    canvas.rotate(tilt);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-14, -9, 28, 18),
        const Radius.circular(9),
      ),
      paint,
    );
    canvas.restore();

    if (progress > 0.65) {
      final linkPaint = Paint()
        ..color = Color.fromRGBO(
          255,
          255,
          255,
          ((progress - 0.65) / 0.35).clamp(0.0, 1.0),
        )
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.4
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(cx - 7, cy), Offset(cx + 7, cy), linkPaint);
    } else {
      final breakAlpha = ((0.65 - progress) / 0.65).clamp(0.0, 1.0) * 0.72;
      final breakPaint = Paint()
        ..color = Color.fromRGBO(255, 255, 255, breakAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(cx - 2, cy - 12),
        Offset(cx + 2, cy - 17),
        breakPaint,
      );
      canvas.drawLine(
        Offset(cx - 2, cy + 12),
        Offset(cx + 2, cy + 17),
        breakPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_ChainLinkPainter oldDelegate) =>
      (oldDelegate.progress - progress).abs() > 0.001;
}

/// 一体化磨砂速率与时长条（合并在同一个圆角胶囊背景中，不再分成三个碎块）
class _UnifiedSpeedAndDurationBar extends StatelessWidget {
  const _UnifiedSpeedAndDurationBar({
    required this.isRunning,
    required this.runTimeMs,
    required this.lastSessionDurationMs,
    required this.upBytesPerSec,
    required this.downBytesPerSec,
  });

  final bool isRunning;
  final int? runTimeMs;
  final int? lastSessionDurationMs;
  final int upBytesPerSec;
  final int downBytesPerSec;

  @override
  Widget build(BuildContext context) {
    if (isRunning) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: XuezhangPalette.glassStrong,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: XuezhangPalette.glassBorder),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: XuezhangPalette.warmShadow,
              blurRadius: 14,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _MetricSegment(
              label: '本次连接',
              value: _formatDuration(runTimeMs ?? 0),
              valueColor: XuezhangPalette.espresso,
            ),
            _divider(),
            _MetricSegment(
              label: '↑',
              value: _formatSpeed(upBytesPerSec),
              valueColor: XuezhangPalette.inkSoft,
            ),
            _divider(),
            _MetricSegment(
              label: '↓',
              value: _formatSpeed(downBytesPerSec),
              valueColor: XuezhangPalette.tealDeep,
            ),
          ],
        ),
      );
    }

    if (lastSessionDurationMs != null && lastSessionDurationMs! > 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: XuezhangPalette.glassLight,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: XuezhangPalette.glassBorder),
        ),
        child: _MetricSegment(
          label: '上次已使用时长',
          value: _formatDuration(lastSessionDurationMs!),
          valueColor: XuezhangPalette.inkMuted,
        ),
      );
    }

    return const SizedBox(height: 36);
  }

  Widget _divider() {
    return Container(
      width: 1,
      height: 14,
      margin: const EdgeInsets.symmetric(horizontal: 14),
      color: XuezhangPalette.warmOutline,
    );
  }

  String _formatDuration(int ms) {
    final totalSec = math.max(0, ms ~/ 1000);
    final h = (totalSec ~/ 3600).toString().padLeft(2, '0');
    final m = ((totalSec % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (totalSec % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  String _formatSpeed(int bytesPerSec) {
    if (bytesPerSec >= 1024 * 1024) {
      return '${(bytesPerSec / (1024 * 1024)).toStringAsFixed(1)} MB/s';
    }
    if (bytesPerSec >= 1024) {
      return '${(bytesPerSec / 1024).toStringAsFixed(1)} KB/s';
    }
    return '$bytesPerSec B/s';
  }
}

class _MetricSegment extends StatelessWidget {
  const _MetricSegment({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label ',
          style: const TextStyle(
            color: XuezhangPalette.inkMuted,
            fontSize: 12,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontSize: 13,
            fontWeight: FontWeight.w700,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

/// 个人中心弹窗（整合账号、套餐、不限流量/流量进度、到期时间、续费与退出登录）
class _ProfileCenterModal extends StatelessWidget {
  const _ProfileCenterModal({
    required this.email,
    required this.info,
    required this.onClose,
    required this.onRenew,
    required this.onLogout,
  });

  final String email;
  final XboardSubscribeInfo? info;
  final VoidCallback onClose;
  final VoidCallback onRenew;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final expireText = _formatExpire(info?.expireDate);

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: onClose,
            child: Container(color: const Color(0x521A1311)),
          ),
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: WarmGlassCard(
                strong: true,
                borderRadius: 24,
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Text(
                          '个人中心',
                          style: TextStyle(
                            color: XuezhangPalette.espresso,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: onClose,
                            child: Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: XuezhangPalette.inkMuted.withValues(
                                  alpha: 0.12,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text(
                                '×',
                                style: TextStyle(
                                  color: XuezhangPalette.inkSoft,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                  height: 1.0,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // 账号信息条
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xF5FFFFFF),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: XuezhangPalette.warmOutline),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              gradient: const LinearGradient(
                                colors: <Color>[
                                  XuezhangPalette.coral1,
                                  XuezhangPalette.coral2,
                                ],
                              ),
                            ),
                            alignment: Alignment.center,
                            child: const Text(
                              '学',
                              style: TextStyle(
                                color: Color(0xFFFFFFFF),
                                fontSize: 16,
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
                                  '当前登录账号',
                                  style: TextStyle(
                                    color: XuezhangPalette.inkMuted,
                                    fontSize: 11,
                                  ),
                                ),
                                Text(
                                  email.isNotEmpty ? email : '学长云用户',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: XuezhangPalette.espresso,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (info != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xF5FFFFFF),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: XuezhangPalette.warmOutline),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    info!.planName.isNotEmpty
                                        ? info!.planName
                                        : '学长云专属套餐',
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
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: info!.isExpired
                                        ? XuezhangPalette.coral2
                                            .withValues(alpha: 0.14)
                                        : XuezhangPalette.tealSoftBg,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    info!.isUnlimitedPlan ? '不限流量' : '限时限量',
                                    style: TextStyle(
                                      color: info!.isExpired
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
                            Text(
                              expireText,
                              style: TextStyle(
                                color: info!.isExpired
                                    ? XuezhangPalette.coral3
                                    : XuezhangPalette.inkSoft,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            // 仅在 < 1000G 限量套餐时展示流量用量与进度条
                            if (!info!.isUnlimitedPlan &&
                                info!.transferEnableBytes > 0) ...[
                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '已用 ${_formatBytes(info!.usedBytes)} / ${_formatBytes(info!.transferEnableBytes)}',
                                    style: const TextStyle(
                                      color: XuezhangPalette.inkSoft,
                                      fontSize: 12,
                                    ),
                                  ),
                                  Text(
                                    '${(info!.usageRatio * 100).toStringAsFixed(0)}%',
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
                                    widthFactor: info!.usageRatio,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: info!.usageRatio > 0.85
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
                      ),
                    ],

                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              onTap: onLogout,
                              child: Container(
                                height: 44,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: const Color(0xF5FFFFFF),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: XuezhangPalette.warmOutline,
                                  ),
                                ),
                                child: const Text(
                                  '退出登录',
                                  style: TextStyle(
                                    color: XuezhangPalette.inkSoft,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              onTap: onRenew,
                              child: Container(
                                height: 44,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: <Color>[
                                      XuezhangPalette.coral1,
                                      XuezhangPalette.coral2,
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: <BoxShadow>[
                                    BoxShadow(
                                      color: XuezhangPalette.coral1
                                          .withValues(alpha: 0.25),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: const Text(
                                  '续费当前套餐',
                                  style: TextStyle(
                                    color: Color(0xFFFFFFFF),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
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
    if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(1)} GB';
    if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(0)} MB';
    return '${(bytes / kb).toStringAsFixed(0)} KB';
  }
}

/// 模式选择弹窗
class _ModePickerModal extends StatelessWidget {
  const _ModePickerModal({
    required this.isAndroid,
    required this.currentMode,
    required this.androidMode,
    required this.isSwitching,
    required this.onClose,
    required this.onSelect,
    required this.onSelectAndroidMode,
  });

  final bool isAndroid;
  final XuezhangProxyMode currentMode;
  final Mode androidMode;
  final bool isSwitching;
  final VoidCallback onClose;
  final Future<void> Function(XuezhangProxyMode mode) onSelect;
  final Future<void> Function(Mode mode) onSelectAndroidMode;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: onClose,
            child: Container(color: const Color(0x501A1311)),
          ),
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: WarmGlassCard(
                strong: true,
                borderRadius: 24,
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Text(
                          '选择代理模式',
                          style: TextStyle(
                            color: XuezhangPalette.espresso,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: onClose,
                            child: Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: XuezhangPalette.inkMuted.withValues(
                                  alpha: 0.12,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text(
                                '×',
                                style: TextStyle(
                                  color: XuezhangPalette.inkSoft,
                                  fontSize: 18,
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
                    if (isAndroid) ...[
                      _ModeOptionTile(
                        title: '智能分流（日常推荐）',
                        badge: '推荐',
                        badgeColor: XuezhangPalette.teal,
                        description:
                            '自动识别国内外应用与网站，国内微信、抖音、淘宝直连不卡顿，海外网站与 App 自动加速，适合 95% 日常场景。',
                        selected: androidMode != Mode.global,
                        onTap: () => onSelectAndroidMode(Mode.rule),
                      ),
                      const SizedBox(height: 12),
                      _ModeOptionTile(
                        title: '全局代理模式',
                        badge: '全局',
                        badgeColor: XuezhangPalette.coral1,
                        description:
                            '手机所有网络流量全部走海外节点代理。注意：开启后可能导致部分国内 App 变慢或无法定位，仅在特殊需要时开启。',
                        selected: androidMode == Mode.global,
                        onTap: () => onSelectAndroidMode(Mode.global),
                      ),
                    ] else ...[
                      _ModeOptionTile(
                        title: '普通模式（日常推荐）',
                        badge: '推荐',
                        badgeColor: XuezhangPalette.teal,
                        description:
                            '仅代理浏览器与常用软件，国内网站、微信、淘宝直连不卡顿，免管理员权限，适合 95% 日常使用场景。',
                        selected: currentMode == XuezhangProxyMode.normal,
                        onTap: () => onSelect(XuezhangProxyMode.normal),
                      ),
                      const SizedBox(height: 12),
                      _ModeOptionTile(
                        title: '虚拟网卡模式（TUN 全局应用）',
                        badge: '进阶',
                        badgeColor: XuezhangPalette.coral1,
                        description:
                            '接管全电脑所有软件、游戏、客户端与命令行流量。注意：开启后可能导致部分国内软件变慢或无法联网，仅在普通模式无法代理某些软件时再开启。',
                        selected: currentMode == XuezhangProxyMode.tun,
                        onTap: () => onSelect(XuezhangProxyMode.tun),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ModeOptionTile extends StatelessWidget {
  const _ModeOptionTile({
    required this.title,
    required this.badge,
    required this.badgeColor,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String badge;
  final Color badgeColor;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: selected
                ? badgeColor.withValues(alpha: 0.09)
                : const Color(0xF5FFFFFF),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? badgeColor : XuezhangPalette.warmOutline,
              width: selected ? 1.6 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        color: selected
                            ? XuezhangPalette.espresso
                            : XuezhangPalette.ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      selected ? '当前使用' : badge,
                      style: TextStyle(
                        color: badgeColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                description,
                style: const TextStyle(
                  color: XuezhangPalette.inkSoft,
                  fontSize: 12,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 底部 1：模式选择卡片
class _ModeActionCard extends StatelessWidget {
  const _ModeActionCard({
    required this.isAndroid,
    required this.mode,
    required this.androidMode,
    required this.isSwitching,
    required this.onTap,
  });

  final bool isAndroid;
  final XuezhangProxyMode mode;
  final Mode androidMode;
  final bool isSwitching;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isHighlighted =
        isAndroid ? androidMode == Mode.global : mode == XuezhangProxyMode.tun;
    final labelText = isAndroid
        ? (androidMode == Mode.global ? '全局代理' : '智能分流（推荐）')
        : (mode == XuezhangProxyMode.tun ? '虚拟网卡（全应用）' : '普通模式（推荐）');
    return MouseRegion(
      cursor: isSwitching ? SystemMouseCursors.wait : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: isSwitching ? null : onTap,
        child: WarmGlassCard(
          highlighted: isHighlighted,
          highlightColor: XuezhangPalette.coral1,
          borderRadius: 18,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    '模式选择',
                    style: TextStyle(
                      color: XuezhangPalette.espresso,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 4),
                  WarmInfoBadge(
                    title: isAndroid ? '智能分流 vs 全局代理' : '普通模式 vs 虚拟网卡（TUN）',
                    tooltipWidth: 270,
                    content: isAndroid
                        ? '• 智能分流（推荐）：国内微信/抖音/淘宝直连不卡顿，海外网站与 App 自动走代理。\n'
                            '• 全局代理：全部流量走代理，仅在特殊需求时开启。'
                        : '• 普通模式（推荐）：仅代理浏览器与常用软件，国内网站和微信直连不卡顿。\n'
                            '• 虚拟网卡模式（TUN）：接管全电脑所有软件与游戏，可能导致部分国内流量变慢，仅必要时开启。',
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                labelText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isHighlighted
                      ? XuezhangPalette.coral2
                      : XuezhangPalette.tealDeep,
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

/// 底部 2：线路选择卡片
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    '线路选择',
                    style: TextStyle(
                      color: XuezhangPalette.espresso,
                      fontSize: 14,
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

/// 底部 3：个人中心卡片（点击查看套餐信息、到期时间、续费与退出）
class _ProfileActionCard extends StatelessWidget {
  const _ProfileActionCard({
    required this.subscribeInfo,
    required this.onTap,
  });

  final XboardSubscribeInfo? subscribeInfo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isExpired = subscribeInfo?.isExpired ?? false;
    final subtitle = _subtitleText(subscribeInfo);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: WarmGlassCard(
          highlighted: isExpired,
          highlightColor: XuezhangPalette.coral2,
          borderRadius: 18,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Text(
                    '个人中心',
                    style: TextStyle(
                      color: XuezhangPalette.espresso,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Spacer(),
                  Text(
                    '套餐 ›',
                    style: TextStyle(
                      color: XuezhangPalette.inkMuted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isExpired
                      ? XuezhangPalette.coral3
                      : XuezhangPalette.inkSoft,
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

  String _subtitleText(XboardSubscribeInfo? info) {
    if (info == null) return '查看套餐与续费';
    final date = info.expireDate;
    if (date == null) return '长期有效 · 续费';
    final remain = date.difference(DateTime.now()).inDays;
    if (remain < 0) return '套餐已到期 · 点击续费';
    return '剩余 $remain 天 · 续费';
  }
}

/// 右侧滑出式线路选择侧边栏（内置「更新订阅」+「测试线路」+ 底部小字「获取最新线路 · 上次更新」）
class _NodeSideDrawer extends ConsumerWidget {
  const _NodeSideDrawer({
    required this.group,
    required this.allGroups,
    required this.selectedName,
    required this.isTesting,
    required this.isSyncing,
    required this.lastSyncAt,
    required this.onClose,
    required this.onSyncSub,
    required this.onTestAll,
    required this.onSelect,
  });

  final Group group;
  final List<Group> allGroups;
  final String selectedName;
  final bool isTesting;
  final bool isSyncing;
  final DateTime? lastSyncAt;
  final VoidCallback onClose;
  final VoidCallback onSyncSub;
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
          child: SafeArea(
            left: false,
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 顶部操作栏：选择线路 + i 提示（自动向下弹出不出界） + 更新订阅 + 测试线路 + 关闭
              Row(
                children: [
                  const Text(
                    '选择线路',
                    style: TextStyle(
                      color: XuezhangPalette.espresso,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const WarmInfoBadge(
                    title: '延迟数值与选线说明',
                    tooltipWidth: 270,
                    content:
                        '延迟数字仅供参考，不直接代表实际网速快慢，请以实际打开网页与看视频的流畅度为准。\n'
                        '日常建议保持默认的「自动选择」；如需手动切换，优先从上往下选择即可。',
                  ),
                  const Spacer(),
                  // 更新订阅按钮
                  MouseRegion(
                    cursor: isSyncing
                        ? SystemMouseCursors.wait
                        : SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: isSyncing ? null : onSyncSub,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xF5FFFFFF),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isSyncing
                                ? XuezhangPalette.teal
                                : XuezhangPalette.warmOutline,
                          ),
                        ),
                        child: Text(
                          isSyncing ? '更新中...' : '更新订阅',
                          style: TextStyle(
                            color: isSyncing
                                ? XuezhangPalette.tealDeep
                                : XuezhangPalette.inkSoft,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  // 测试线路按钮
                  MouseRegion(
                    cursor: isTesting
                        ? SystemMouseCursors.wait
                        : SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: isTesting ? null : onTestAll,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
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
                  const SizedBox(width: 6),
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
              const SizedBox(height: 6),
              // 更新订阅引导小字 + 上次更新时间
              Text(
                '点击「更新订阅」获取最新线路 · ${_formatLastSync(lastSyncAt)}',
                style: const TextStyle(
                  color: XuezhangPalette.inkMuted,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 12),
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
      ),
    );
  }

  String _formatLastSync(DateTime? time) {
    if (time == null) return '上次更新：尚未更新';
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return '上次更新：刚刚';
    if (diff.inMinutes < 60) return '上次更新：${diff.inMinutes}分钟前';
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    if (diff.inHours < 24 && time.day == DateTime.now().day) {
      return '上次更新：今天 $hh:$mm';
    }
    return '上次更新：${time.month}/${time.day} $hh:$mm';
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

/// 空白区暖阳磨砂 Toast 提示胶囊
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
        constraints: const BoxConstraints(maxWidth: 460),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x1E1A1311),
                blurRadius: 16,
                offset: Offset(0, 5),
              ),
            ],
          ),
          child: Text(
            toast.message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

/// 主界面右上角「联系客服」小按钮
class _SupportCornerButton extends StatefulWidget {
  const _SupportCornerButton({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_SupportCornerButton> createState() => _SupportCornerButtonState();
}

class _SupportCornerButtonState extends State<_SupportCornerButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: _hovered
                ? const Color(0xF5FFFFFF)
                : const Color(0xCCFFFFFF),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: _hovered
                  ? XuezhangPalette.coral1.withValues(alpha: 0.65)
                  : XuezhangPalette.warmOutline,
            ),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x121A1311),
                blurRadius: 10,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: XuezhangPalette.teal,
                ),
              ),
              const SizedBox(width: 6),
              const Text(
                '联系客服',
                style: TextStyle(
                  color: XuezhangPalette.espresso,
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

/// 联系客服弹窗
class _SupportContactModal extends StatelessWidget {
  const _SupportContactModal({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: onClose,
            child: Container(color: const Color(0x551A1311)),
          ),
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: WarmGlassCard(
                strong: true,
                borderRadius: 24,
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Text(
                          '联系客服',
                          style: TextStyle(
                            color: XuezhangPalette.espresso,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: onClose,
                            child: Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: XuezhangPalette.inkMuted.withValues(
                                  alpha: 0.12,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text(
                                '×',
                                style: TextStyle(
                                  color: XuezhangPalette.inkSoft,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                  height: 1.0,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 20,
                      ),
                      decoration: BoxDecoration(
                        color: XuezhangPalette.coralSoftBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color:
                              XuezhangPalette.coral1.withValues(alpha: 0.25),
                        ),
                      ),
                      child: const Column(
                        children: [
                          Text(
                            XuezhangConfig.supportNotice,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: XuezhangPalette.espresso,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(height: 8),
                          Text(
                            '如遇到网络连接、线路选择或续费支付等问题，请直接通过微信联系学长客服为您一对一处理。',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: XuezhangPalette.inkSoft,
                              fontSize: 12.5,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: onClose,
                        child: Container(
                          height: 42,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: <Color>[
                                XuezhangPalette.coral1,
                                XuezhangPalette.coral2,
                              ],
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            '我知道了',
                            style: TextStyle(
                              color: Color(0xFFFFFFFF),
                              fontSize: 14,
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
          ),
        ),
      ],
    );
  }
}
