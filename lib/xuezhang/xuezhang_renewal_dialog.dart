import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'xboard_api.dart';
import 'xuezhang_controller.dart';
import 'xuezhang_theme.dart';

/// 智能续费弹窗：
/// - 沿用用户当前套餐后台价格
/// - 仅提供 >= 当前套餐周期的续费选项（年付不显示月付/季付）
/// - 软件内直接选择支付方式（支付宝/微信/USDT 等）并一步直跳支付网关，免去重新登录官网
class XuezhangRenewalModal extends ConsumerStatefulWidget {
  const XuezhangRenewalModal({
    super.key,
    required this.onClose,
  });

  final VoidCallback onClose;

  @override
  ConsumerState<XuezhangRenewalModal> createState() =>
      _XuezhangRenewalModalState();
}

class _XuezhangRenewalModalState extends ConsumerState<XuezhangRenewalModal> {
  bool _loading = true;
  bool _submitting = false;
  bool _gatewayOpened = false;
  String? _error;
  XboardRenewalContext? _context;
  String? _selectedPeriodKey;
  int? _selectedMethodId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ctx = await ref.read(xuezhangProvider.notifier).loadRenewalContext();
      if (!mounted) return;
      setState(() {
        _context = ctx;
        _selectedPeriodKey = ctx.options.first.periodKey;
        _selectedMethodId = ctx.paymentMethods.isNotEmpty
            ? ctx.paymentMethods.first.id
            : null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _submitCheckout() async {
    final ctx = _context;
    final period = _selectedPeriodKey;
    if (ctx == null || period == null || _submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final res =
          await ref.read(xuezhangProvider.notifier).checkoutRenewalOrder(
                planId: ctx.planId,
                periodKey: period,
                paymentMethodId: _selectedMethodId,
              );
      if (!mounted) return;
      if (res.type == -1) {
        // 余额抵扣直接完成
        await ref
            .read(xuezhangProvider.notifier)
            .syncIfNeeded(forceProfileUpdate: true, silent: true);
        if (!mounted) return;
        ref
            .read(xuezhangProvider.notifier)
            .showToast('续费成功！有效期已更新', level: XuezhangToastLevel.success);
        widget.onClose();
        return;
      }
      setState(() {
        _submitting = false;
        _gatewayOpened = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _refreshAfterPaid() async {
    await ref
        .read(xuezhangProvider.notifier)
        .syncIfNeeded(forceProfileUpdate: true, silent: false);
    if (mounted) {
      widget.onClose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: widget.onClose,
            child: Container(color: const Color(0x551A1311)),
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
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Text(
                          '续费当前套餐',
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
                            onTap: widget.onClose,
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
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Text(
                          '正在获取您的套餐续费方案与支付通道...',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: XuezhangPalette.inkMuted,
                            fontSize: 13,
                          ),
                        ),
                      )
                    else if (_context != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: XuezhangPalette.coralSoftBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _context!.planName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: XuezhangPalette.espresso,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (_context!.currentPeriodLabel != null)
                              Text(
                                '当前：${_context!.currentPeriodLabel}',
                                style: const TextStyle(
                                  color: XuezhangPalette.coral2,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        '1. 选择续费周期（沿用当前套餐资费）：',
                        style: TextStyle(
                          color: XuezhangPalette.inkSoft,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final opt in _context!.options)
                            _PeriodOptionChip(
                              option: opt,
                              selected: _selectedPeriodKey == opt.periodKey,
                              onTap: () => setState(
                                () => _selectedPeriodKey = opt.periodKey,
                              ),
                            ),
                        ],
                      ),
                      if (_context!.paymentMethods.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        const Text(
                          '2. 选择支付方式（直跳支付网关，无需重新登录）：',
                          style: TextStyle(
                            color: XuezhangPalette.inkSoft,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final method in _context!.paymentMethods)
                              _PaymentMethodChip(
                                method: method,
                                selected: _selectedMethodId == method.id,
                                onTap: () => setState(
                                  () => _selectedMethodId = method.id,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: XuezhangPalette.coral2.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            color: XuezhangPalette.coral3,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                    if (_gatewayOpened) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: XuezhangPalette.tealSoftBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          '已为您直达支付网关收银台，完成付款后点击下方按钮即可自动刷新到期时间。',
                          style: TextStyle(
                            color: XuezhangPalette.tealDeep,
                            fontSize: 12,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    if (_gatewayOpened)
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: _refreshAfterPaid,
                          child: Container(
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: XuezhangPalette.teal,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text(
                              '我已完成支付，立即刷新到期时间',
                              style: TextStyle(
                                color: Color(0xFFFFFFFF),
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      )
                    else if (_context != null)
                      MouseRegion(
                        cursor: _submitting
                            ? SystemMouseCursors.wait
                            : SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: _submitting ? null : _submitCheckout,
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
                            ),
                            child: Text(
                              _submitting ? '正在拉起支付网关...' : '立即前往支付网关付款',
                              style: const TextStyle(
                                color: Color(0xFFFFFFFF),
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      )
                    else if (!_loading)
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () => ref
                              .read(xuezhangProvider.notifier)
                              .openOrderPortal(),
                          child: Container(
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: XuezhangPalette.coral1,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text(
                              '打开学长云官网续费',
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

class _PeriodOptionChip extends StatelessWidget {
  const _PeriodOptionChip({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final XboardPlanPeriodOption option;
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
          width: 112,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: selected
                ? XuezhangPalette.coralSoftBg
                : const Color(0xF5FFFFFF),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? XuezhangPalette.coral1
                  : XuezhangPalette.warmOutline,
              width: selected ? 1.6 : 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                option.label,
                style: TextStyle(
                  color: selected
                      ? XuezhangPalette.coral2
                      : XuezhangPalette.inkSoft,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                option.formattedPrice,
                style: TextStyle(
                  color: selected
                      ? XuezhangPalette.coral3
                      : XuezhangPalette.espresso,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PaymentMethodChip extends StatelessWidget {
  const _PaymentMethodChip({
    required this.method,
    required this.selected,
    required this.onTap,
  });

  final XboardPaymentMethod method;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: selected
                ? XuezhangPalette.tealSoftBg
                : const Color(0xF5FFFFFF),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? XuezhangPalette.teal
                  : XuezhangPalette.warmOutline,
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Text(
            method.name,
            style: TextStyle(
              color: selected
                  ? XuezhangPalette.tealDeep
                  : XuezhangPalette.inkSoft,
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
