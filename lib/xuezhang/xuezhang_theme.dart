import 'dart:ui';

import 'package:flutter/widgets.dart';

/// 学长云 · 暖阳珊瑚磨砂玻璃视觉体系（与官网 xuezhangvps.shop 保持一致）
class XuezhangPalette {
  XuezhangPalette._();

  // 珊瑚赤陶主色
  static const Color coral1 = Color(0xFFEE664F);
  static const Color coral2 = Color(0xFFDC4B37);
  static const Color coral3 = Color(0xFFBC3424);
  static const Color coralSoftBg = Color(0x1FEE664F);

  // 深焙暖棕文字
  static const Color espresso = Color(0xFF1A1311);
  static const Color ink = Color(0xFF221815);
  static const Color inkSoft = Color(0xFF4A3B36);
  static const Color inkMuted = Color(0xFF6C5A53);

  // 暖砂底色与辅助色
  static const Color warmCream = Color(0xFFFDF8F3);
  static const Color warmSand = Color(0xFFEADFD5);
  static const Color teal = Color(0xFF0F8B8D);
  static const Color tealDeep = Color(0xFF0B6E70);
  static const Color tealSoftBg = Color(0x1A0F8B8D);
  static const Color gold = Color(0xFFD48A3B);
  static const Color goldSoftBg = Color(0x1FD48A3B);

  // 磨砂玻璃表面
  static const Color glassLight = Color(0xCCFFFBF8);
  static const Color glassStrong = Color(0xE8FFFBF8);
  static const Color glassBorder = Color(0xE6FFFFFF);
  static const Color warmOutline = Color(0x266C5A53);
  static const Color warmShadow = Color(0x181A1311);

  static const TextStyle baseTextStyle = TextStyle(
    decoration: TextDecoration.none,
    color: ink,
    fontFamily: 'Microsoft YaHei UI',
    fontFamilyFallback: <String>[
      'PingFang SC',
      'Segoe UI',
      'sans-serif',
    ],
    height: 1.35,
  );
}

/// 暖阳背景容器（柔和暖米白 + 暖砂渐变 + 珊瑚暖光晕）
class WarmSunlitBackground extends StatelessWidget {
  const WarmSunlitBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DefaultTextStyle(
      style: XuezhangPalette.baseTextStyle,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  Color(0xFFFCF6F0),
                  Color(0xFFF4EAE0),
                  Color(0xFFEBE0D6),
                ],
              ),
            ),
          ),
          // 右上角暖阳珊瑚柔光晕
          Positioned(
            top: -120,
            right: -100,
            child: IgnorePointer(
              child: Container(
                width: 360,
                height: 360,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: <Color>[
                      XuezhangPalette.coral1.withValues(alpha: 0.16),
                      XuezhangPalette.coral1.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // 左下角青绿柔光晕
          Positioned(
            bottom: -140,
            left: -100,
            child: IgnorePointer(
              child: Container(
                width: 340,
                height: 340,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: <Color>[
                      XuezhangPalette.teal.withValues(alpha: 0.11),
                      XuezhangPalette.teal.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// 暖阳磨砂玻璃卡片
class WarmGlassCard extends StatelessWidget {
  const WarmGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.borderRadius = 20,
    this.highlighted = false,
    this.highlightColor,
    this.strong = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final bool highlighted;
  final Color? highlightColor;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final accent = highlightColor ?? XuezhangPalette.coral1;
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: padding,
          decoration: BoxDecoration(
            color: highlighted
                ? Color.alphaBlend(
                    accent.withValues(alpha: 0.08),
                    XuezhangPalette.glassStrong,
                  )
                : (strong
                    ? XuezhangPalette.glassStrong
                    : XuezhangPalette.glassLight),
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(
              color: highlighted
                  ? accent.withValues(alpha: 0.65)
                  : XuezhangPalette.glassBorder,
              width: highlighted ? 1.4 : 1.0,
            ),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: XuezhangPalette.warmShadow,
                blurRadius: 22,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

/// 精致的圆形 `i` 悬停/点击提示图标（自动弹出暖阳磨砂气泡）
class WarmInfoBadge extends StatefulWidget {
  const WarmInfoBadge({
    super.key,
    required this.title,
    required this.content,
    this.tooltipWidth = 280,
    this.alignRight = false,
  });

  final String title;
  final String content;
  final double tooltipWidth;
  final bool alignRight;

  @override
  State<WarmInfoBadge> createState() => _WarmInfoBadgeState();
}

class _WarmInfoBadgeState extends State<WarmInfoBadge> {
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _entry;
  bool _hovered = false;
  bool _pinned = false;

  @override
  void dispose() {
    _removeOverlay();
    super.dispose();
  }

  void _showOverlay() {
    if (_entry != null) return;
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;

    // 自动检测图标在窗口中的位置，智能决定向上/向下以及左右偏移，绝不跑出窗口外
    final renderBox = context.findRenderObject() as RenderBox?;
    final screenSize = MediaQuery.sizeOf(context);
    bool showBelow = false;
    double horizontalShift = 0;

    if (renderBox != null) {
      final pos = renderBox.localToGlobal(Offset.zero);
      // 图标位于窗口上半部分（尤其是顶部 220px 内）时向下弹出
      if (pos.dy < 220) {
        showBelow = true;
      }
      // 防止右侧或左侧超出窗口边缘
      final intendedLeft =
          widget.alignRight ? (pos.dx + 18 - widget.tooltipWidth) : pos.dx;
      final rightOverflow =
          (intendedLeft + widget.tooltipWidth) - (screenSize.width - 14);
      if (rightOverflow > 0) {
        horizontalShift = -rightOverflow;
      } else if (intendedLeft < 14) {
        horizontalShift = 14 - intendedLeft;
      }
    }

    _entry = OverlayEntry(
      builder: (_) => Positioned(
        width: widget.tooltipWidth,
        child: CompositedTransformFollower(
          link: _layerLink,
          showWhenUnlinked: false,
          targetAnchor: showBelow
              ? (widget.alignRight
                  ? Alignment.bottomRight
                  : Alignment.bottomLeft)
              : (widget.alignRight ? Alignment.topRight : Alignment.topLeft),
          followerAnchor: showBelow
              ? (widget.alignRight ? Alignment.topRight : Alignment.topLeft)
              : (widget.alignRight
                  ? Alignment.bottomRight
                  : Alignment.bottomLeft),
          offset: Offset(horizontalShift, showBelow ? 10 : -10),
          child: IgnorePointer(
            child: DefaultTextStyle(
              style: XuezhangPalette.baseTextStyle,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xF7FFFBF8),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: XuezhangPalette.coral1.withValues(alpha: 0.28),
                  ),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x241A1311),
                      blurRadius: 20,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      widget.title,
                      style: const TextStyle(
                        color: XuezhangPalette.espresso,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.content,
                      style: const TextStyle(
                        color: XuezhangPalette.inkSoft,
                        fontSize: 12,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(_entry!);
  }

  void _removeOverlay() {
    _entry?.remove();
    _entry = null;
  }

  void _syncOverlay() {
    if (_hovered || _pinned) {
      _showOverlay();
    } else {
      _removeOverlay();
    }
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _layerLink,
      child: MouseRegion(
        cursor: SystemMouseCursors.help,
        onEnter: (_) {
          _hovered = true;
          _syncOverlay();
        },
        onExit: (_) {
          _hovered = false;
          _pinned = false;
          _syncOverlay();
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            _pinned = !_pinned;
            _syncOverlay();
          },
          child: Container(
            width: 18,
            height: 18,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: (_hovered || _pinned)
                  ? XuezhangPalette.coral1
                  : XuezhangPalette.inkMuted.withValues(alpha: 0.14),
            ),
            child: Text(
              'i',
              style: TextStyle(
                color: (_hovered || _pinned)
                    ? const Color(0xFFFFFFFF)
                    : XuezhangPalette.inkMuted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                height: 1.0,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
