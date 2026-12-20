import 'dart:math' as math;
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
  bool _modeModalOpen = false;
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
    final runTimeMs = ref.watch(runTimeProvider);
    final isRunning = runTimeMs != null;
    final tunEnabled = ref.watch(
      patchClashConfigProvider.select((state) => state.tun.enable),
    );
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
          // 主内容区域
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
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

                    const SizedBox(height: 16),

                    // 套餐磨砂卡片（含到期时间旁「续费」按钮）
                    if (xz.subscribeInfo != null)
                      _PlanGlassCard(
                        info: xz.subscribeInfo!,
                        onRenewTap: () => setState(() => _renewalOpen = true),
                      ),

                    // 中央空白区：浮动提示（不遮挡顶部）+ 链条连接大开关 + 时长 + 实时网速
                    Expanded(
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // 提示气泡放在套餐卡下方空白处，绝不遮挡顶部标题和底部按钮
                          if (xz.toast != null)
                            Positioned(
                              top: 14,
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
                              const SizedBox(height: 18),
                              // 链条咬合/断开动效主开关
                              _ChainConnectOrb(
                                isRunning: isRunning,
                                isBusy: xz.isTogglingConnection,
                                isVerified: xz.isProxyVerified,
                                onTap: () => controller.toggleConnection(),
                              ),
                              const SizedBox(height: 18),

                              // 连接状态与线路胶囊
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: XuezhangPalette.glassLight,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: isRunning
                                        ? (xz.isProxyVerified
                                            ? XuezhangPalette.teal
                                                .withValues(alpha: 0.4)
                                            : XuezhangPalette.gold
                                                .withValues(alpha: 0.5))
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
                                            ? (xz.isProxyVerified
                                                ? XuezhangPalette.teal
                                                : XuezhangPalette.gold)
                                            : XuezhangPalette.inkMuted
                                                .withValues(alpha: 0.4),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        isRunning
                                            ? '${xz.isProxyVerified ? "已连接" : "已启动"} · $displaySelectedName'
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

                              const SizedBox(height: 12),

                              // 真实网速 + 本次连接时长 / 上次已使用时长
                              _LiveSpeedAndDurationBar(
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

                    // 底部 3 栏磨砂操作卡：1. 模式选择（弹窗）  2. 线路选择（侧栏）  3. 更新订阅（含更新时间）
                    Row(
                      children: [
                        Expanded(
                          flex: 10,
                          child: _ModeActionCard(
                            mode: currentMode,
                            isSwitching: xz.isSwitchingMode,
                            onTap: () => setState(() => _modeModalOpen = true),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 11,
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
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 9,
                          child: _SyncSubActionCard(
                            isSyncing: xz.isSyncing,
                            lastSyncAt: xz.lastSyncAt,
                            onTap: () => controller.manualSyncSubscription(),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 14),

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

          // 右侧滑出式线路选择侧栏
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

          // 模式选择弹窗（不再点完直接切换，清晰展示普通模式 vs 虚拟网卡区别）
          if (_modeModalOpen)
            Positioned.fill(
              child: _ModePickerModal(
                currentMode: currentMode,
                isSwitching: xz.isSwitchingMode,
                onClose: () => setState(() => _modeModalOpen = false),
                onSelect: (mode) async {
                  setState(() => _modeModalOpen = false);
                  if (mode != currentMode) {
                    await controller.setProxyMode(mode);
                  }
                },
              ),
            ),

          // 智能续费弹窗（含支付方式选择直跳支付网关）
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

/// 链条咬合/断开动效主开关：
/// - 断开时：色调沉稳柔暗，链环明显分离断开
/// - 已连接：青绿高亮能量感，链环紧密咬合锁死 + 呼吸光圈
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
          scale: _hovered && !widget.isBusy ? 1.04 : 1.0,
          child: AnimatedBuilder(
            animation: Listenable.merge(<Listenable>[_linkCtrl, _pulseCtrl]),
            builder: (context, _) {
              final pulse = _pulseCtrl.value;
              final linkProgress = Curves.easeOutBack
                  .transform(_linkCtrl.value)
                  .clamp(0.0, 1.0);
              return Container(
                width: 210,
                height: 210,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: glowColor.withValues(
                    alpha: isConnected ? (0.10 + pulse * 0.09) : 0.07,
                  ),
                  border: Border.all(
                    color: glowColor.withValues(
                      alpha: isConnected ? (0.25 + pulse * 0.2) : 0.16,
                    ),
                    width: 1.5,
                  ),
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  width: 172,
                  height: 172,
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
                        color: glowColor.withValues(
                          alpha: isConnected ? 0.38 : 0.22,
                        ),
                        blurRadius: isConnected ? 34 : 18,
                        spreadRadius: isConnected ? 2 : 0,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // 自定义链条咬合 / 断开图标动效
                      SizedBox(
                        width: 68,
                        height: 38,
                        child: CustomPaint(
                          painter: _ChainLinkPainter(progress: linkProgress),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.isBusy
                            ? (isConnected ? '正在断开...' : '正在连接...')
                            : (isConnected ? '已连接' : '点击连接'),
                        style: const TextStyle(
                          color: Color(0xFFFFFFFF),
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        widget.isBusy
                            ? '正在检测连通性'
                            : (isConnected ? '点击断开网络' : '链路已断开 · 点击连接'),
                        style: const TextStyle(
                          color: Color(0xDDFFFFFF),
                          fontSize: 11,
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

/// 绘制双环链条：progress=0 时左右分离断开，progress=1 时紧密咬合成完整链条
class _ChainLinkPainter extends CustomPainter {
  const _ChainLinkPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;

    final cx = size.width / 2;
    final cy = size.height / 2;
    // 分离距离：断开时各向外移 7px，咬合时重叠紧锁
    final gap = lerpDouble(7.5, -2.5, progress) ?? 0.0;
    final tilt = lerpDouble(0.22, 0.0, progress) ?? 0.0;

    // 左链环
    canvas.save();
    canvas.translate(cx - 12 - gap, cy);
    canvas.rotate(-tilt);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-12, -8, 24, 16),
        const Radius.circular(8),
      ),
      paint,
    );
    canvas.restore();

    // 右链环
    canvas.save();
    canvas.translate(cx + 12 + gap, cy);
    canvas.rotate(tilt);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-12, -8, 24, 16),
        const Radius.circular(8),
      ),
      paint,
    );
    canvas.restore();

    // 咬合时的中间锁扣线 / 断开时的断裂闪光点
    if (progress > 0.65) {
      final linkPaint = Paint()
        ..color = Color.fromRGBO(255, 255, 255, ((progress - 0.65) / 0.35).clamp(0.0, 1.0))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(cx - 6, cy), Offset(cx + 6, cy), linkPaint);
    } else {
      final breakAlpha = ((0.65 - progress) / 0.65).clamp(0.0, 1.0) * 0.7;
      final breakPaint = Paint()
        ..color = Color.fromRGBO(255, 255, 255, breakAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      // 两条小斜线表示断开感
      canvas.drawLine(
        Offset(cx - 2, cy - 11),
        Offset(cx + 2, cy - 15),
        breakPaint,
      );
      canvas.drawLine(
        Offset(cx - 2, cy + 11),
        Offset(cx + 2, cy + 15),
        breakPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_ChainLinkPainter oldDelegate) =>
      (oldDelegate.progress - progress).abs() > 0.001;
}

/// 真实网速 + 本次连接时长 / 断开后上次已使用时长
class _LiveSpeedAndDurationBar extends StatelessWidget {
  const _LiveSpeedAndDurationBar({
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
      return Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 14,
        runSpacing: 6,
        children: [
          _MiniMetricPill(
            label: '本次连接',
            value: _formatDuration(runTimeMs ?? 0),
            valueColor: XuezhangPalette.espresso,
          ),
          _MiniMetricPill(
            label: '↑ 上传',
            value: _formatSpeed(upBytesPerSec),
            valueColor: XuezhangPalette.inkSoft,
          ),
          _MiniMetricPill(
            label: '↓ 下载',
            value: _formatSpeed(downBytesPerSec),
            valueColor: XuezhangPalette.tealDeep,
          ),
        ],
      );
    }

    if (lastSessionDurationMs != null && lastSessionDurationMs! > 0) {
      return _MiniMetricPill(
        label: '上次已使用时长',
        value: _formatDuration(lastSessionDurationMs!),
        valueColor: XuezhangPalette.inkMuted,
      );
    }

    return const SizedBox(height: 24);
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

class _MiniMetricPill extends StatelessWidget {
  const _MiniMetricPill({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: XuezhangPalette.glassLight,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: XuezhangPalette.glassBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label ',
            style: const TextStyle(
              color: XuezhangPalette.inkMuted,
              fontSize: 11,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: valueColor,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// 模式选择弹窗（点击底部「模式选择」后弹出，清晰对比普通模式与虚拟网卡模式）
class _ModePickerModal extends StatelessWidget {
  const _ModePickerModal({
    required this.currentMode,
    required this.isSwitching,
    required this.onClose,
    required this.onSelect,
  });

  final XuezhangProxyMode currentMode;
  final bool isSwitching;
  final VoidCallback onClose;
  final Future<void> Function(XuezhangProxyMode mode) onSelect;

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
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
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
          if (!info.isUnlimitedPlan && info.transferEnableBytes > 0) ...[
            const SizedBox(height: 11),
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

/// 底部 1：模式选择卡片（点击弹出模式选择窗口）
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
          borderRadius: 16,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    '模式选择',
                    style: TextStyle(
                      color: XuezhangPalette.espresso,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 5),
                  const WarmInfoBadge(
                    title: '普通模式 vs 虚拟网卡（TUN）',
                    tooltipWidth: 290,
                    content:
                        '• 普通模式（推荐）：仅代理浏览器与常用软件，国内网站和微信直连不卡顿。\n'
                        '• 虚拟网卡模式（TUN）：接管全电脑所有软件与游戏，可能导致部分国内流量变慢，仅必要时开启。',
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                isTun ? '虚拟网卡（全应用）' : '普通模式（推荐）',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color:
                      isTun ? XuezhangPalette.coral2 : XuezhangPalette.tealDeep,
                  fontSize: 11,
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

/// 底部 2：线路选择卡片（点击滑出右侧边栏）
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
          borderRadius: 16,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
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
              const SizedBox(height: 5),
              Text(
                selectedLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: XuezhangPalette.inkSoft,
                  fontSize: 11,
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

/// 底部 3：更新订阅卡片（带最近一次更新时间显示，手动或自动更新都会刷新）
class _SyncSubActionCard extends StatelessWidget {
  const _SyncSubActionCard({
    required this.isSyncing,
    required this.lastSyncAt,
    required this.onTap,
  });

  final bool isSyncing;
  final DateTime? lastSyncAt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: isSyncing ? SystemMouseCursors.wait : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: isSyncing ? null : onTap,
        child: WarmGlassCard(
          highlighted: isSyncing,
          highlightColor: XuezhangPalette.coral1,
          borderRadius: 16,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isSyncing ? '更新中...' : '更新订阅',
                style: const TextStyle(
                  color: XuezhangPalette.espresso,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                _formatLastSync(lastSyncAt),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: XuezhangPalette.inkMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatLastSync(DateTime? time) {
    if (time == null) return '上次：尚未更新';
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return '上次：刚刚';
    if (diff.inMinutes < 60) return '上次：${diff.inMinutes}分钟前';
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    if (diff.inHours < 24 && time.day == DateTime.now().day) {
      return '上次：今天 $hh:$mm';
    }
    return '上次：${time.month}/${time.day} $hh:$mm';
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

/// 空白区暖阳磨砂 Toast 提示胶囊（绝不遮挡顶栏与按钮）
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
