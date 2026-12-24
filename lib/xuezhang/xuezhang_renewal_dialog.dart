import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'config.dart';
import 'xboard_api.dart';
import 'xuezhang_controller.dart';
import 'xuezhang_qr_view.dart';
import 'xuezhang_theme.dart';

/// 智能续费弹窗（与网页端续费/账单逻辑保持一致 + 支付成功自动轮询回调）：
/// - 如有未付款账单：优先展示账单卡片，支持「继续支付」或「取消账单」后重新下单
/// - 沿用用户当前套餐后台价格，仅提供 >= 当前套餐周期的续费选项（年付不显示月付/季付）
/// - 软件内直接选择支付方式一步直跳支付网关，并每 3 秒自动轮询支付状态，付款后自动提示成功并刷新到期时间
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
  bool _cancelling = false;
  bool _gatewayOpened = false;
  bool _paidSuccess = false;
  String? _activeTradeNo;
  XboardCheckoutResult? _checkoutResult;
  String? _error;
  XboardRenewalContext? _context;
  String? _selectedPeriodKey;
  int? _selectedMethodId;
  Timer? _pollTimer;
  int _pollTicks = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _stopPolling();
    super.dispose();
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  /// 开启支付结果自动轮询（每 3 秒查一次 XBoard 订单状态，最长 10 分钟）
  void _startOrderPolling(String tradeNo) {
    _stopPolling();
    _activeTradeNo = tradeNo;
    _pollTicks = 0;
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      _pollTicks++;
      if (_pollTicks > 200 || !mounted) {
        _stopPolling();
        return;
      }
      final status = await ref
          .read(xuezhangProvider.notifier)
          .checkOrderStatus(tradeNo);
      if (!mounted || status == null) return;
      // 1 = 已付款开通中, 3 = 已完成, 4 = 已折抵
      if (status == 1 || status == 3 || status == 4) {
        _stopPolling();
        await ref
            .read(xuezhangProvider.notifier)
            .syncIfNeeded(forceProfileUpdate: true, silent: true);
        if (!mounted) return;
        setState(() {
          _paidSuccess = true;
          _gatewayOpened = false;
          _checkoutResult = null;
          _error = null;
        });
        ref.read(xuezhangProvider.notifier).showToast(
              '续费支付成功！套餐有效期已自动更新',
              level: XuezhangToastLevel.success,
              duration: const Duration(seconds: 4),
            );
      } else if (status == 2) {
        // 订单已取消/超时关闭
        _stopPolling();
        if (!mounted) return;
        setState(() {
          _gatewayOpened = false;
          _checkoutResult = null;
          _error = '该笔订单已取消或超时，请重新下单';
        });
        await _load();
      }
    });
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

  Future<void> _payExistingOrder() async {
    final pending = _context?.pendingOrder;
    if (pending == null || _submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final res =
          await ref.read(xuezhangProvider.notifier).checkoutExistingOrder(
                tradeNo: pending.tradeNo,
                paymentMethodId: _selectedMethodId,
              );
      if (!mounted) return;
      if (res.type == -1) {
        await _handleInstantPaid();
        return;
      }
      await _applyCheckoutResult(res);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = '拉起原账单支付失败：$e（可点击下方「取消该账单」后重新下单）';
      });
    }
  }

  Future<void> _cancelExistingOrder() async {
    final pending = _context?.pendingOrder;
    if (pending == null || _cancelling) return;
    _stopPolling();
    setState(() {
      _cancelling = true;
      _error = null;
    });
    try {
      await ref
          .read(xuezhangProvider.notifier)
          .cancelPendingOrder(pending.tradeNo);
      if (!mounted) return;
      setState(() {
        _cancelling = false;
        _gatewayOpened = false;
        _checkoutResult = null;
      });
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cancelling = false;
        _error = '取消账单失败：$e';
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
        await _handleInstantPaid();
        return;
      }
      await _applyCheckoutResult(res);
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString();
      setState(() {
        _submitting = false;
        _error = msg;
      });
      if (msg.contains('未付款') || msg.contains('取消')) {
        await _load();
      }
    }
  }

  /// 处理结账返回结果：
  /// - 桌面端：优先在软件内展示二维码（免跳浏览器），仅当无法提取时兜底打开浏览器
  /// - 安卓端：手机无法自己扫自己屏幕，优先直接拉起支付网关/支付宝 App 付款，同时保持 3 秒轮询自动回调
  Future<void> _applyCheckoutResult(XboardCheckoutResult res) async {
    if (!mounted) return;
    if (Platform.isAndroid) {
      final url = res.gatewayUrl ??
          (res.qrContent != null && res.qrContent!.startsWith('http')
              ? res.qrContent!
              : (res.data.startsWith('http') ? res.data : ''));
      if (url.isNotEmpty) {
        await ref.read(xuezhangProvider.notifier).openExternalUrl(url);
        if (!mounted) return;
        setState(() {
          _submitting = false;
          _checkoutResult = res;
          _gatewayOpened = true;
          _error = null;
        });
        _startOrderPolling(res.tradeNo);
        return;
      }
    }

    if (res.hasInAppQr) {
      setState(() {
        _submitting = false;
        _checkoutResult = res;
        _gatewayOpened = true;
        _error = null;
      });
      _startOrderPolling(res.tradeNo);
      return;
    }

    if (res.gatewayNotice != null && res.gatewayNotice!.isNotEmpty) {
      setState(() {
        _submitting = false;
        _checkoutResult = res;
        _gatewayOpened = false;
        _error = res.gatewayNotice;
      });
      return;
    }

    // 兜底：未能直接提取二维码时打开外部浏览器收银台，并保持软件内 3 秒轮询回调
    final url = res.gatewayUrl ?? (res.data.startsWith('http') ? res.data : '');
    if (url.isNotEmpty) {
      await ref.read(xuezhangProvider.notifier).openExternalUrl(url);
    }
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _checkoutResult = res;
      _gatewayOpened = true;
      _error = null;
    });
    _startOrderPolling(res.tradeNo);
  }

  String _selectedMethodLabel() {
    final methods = _context?.paymentMethods ?? const <XboardPaymentMethod>[];
    for (final m in methods) {
      if (m.id == _selectedMethodId) return m.name;
    }
    return '扫码';
  }

  String _activeAmountLabel() {
    final pending = _context?.pendingOrder;
    if (pending != null) return pending.formattedAmount;
    final options = _context?.options ?? const <XboardPlanPeriodOption>[];
    for (final opt in options) {
      if (opt.periodKey == _selectedPeriodKey) return opt.formattedPrice;
    }
    return '';
  }

  Future<void> _handleInstantPaid() async {
    _stopPolling();
    await ref
        .read(xuezhangProvider.notifier)
        .syncIfNeeded(forceProfileUpdate: true, silent: true);
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _paidSuccess = true;
      _gatewayOpened = false;
      _checkoutResult = null;
    });
    ref
        .read(xuezhangProvider.notifier)
        .showToast('续费成功！有效期已自动更新', level: XuezhangToastLevel.success);
  }

  Future<void> _manualRefreshPaid() async {
    if (_activeTradeNo != null) {
      final status = await ref
          .read(xuezhangProvider.notifier)
          .checkOrderStatus(_activeTradeNo!);
      if (status == 1 || status == 3 || status == 4) {
        await _handleInstantPaid();
        return;
      }
    }
    await ref
        .read(xuezhangProvider.notifier)
        .syncIfNeeded(forceProfileUpdate: true, silent: false);
    if (mounted) {
      widget.onClose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = _context?.pendingOrder;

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
            constraints: const BoxConstraints(maxWidth: 450, maxHeight: 680),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: WarmGlassCard(
                strong: true,
                borderRadius: 24,
                padding: const EdgeInsets.all(24),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(
                            _paidSuccess
                                ? '续费成功'
                                : (_checkoutResult?.hasInAppQr == true
                                    ? '扫码完成支付'
                                    : (pending != null
                                        ? '待付款账单处理'
                                        : '续费当前套餐')),
                            style: const TextStyle(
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
                    if (_paidSuccess) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 22,
                        ),
                        decoration: BoxDecoration(
                          color: XuezhangPalette.tealSoftBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: XuezhangPalette.teal.withValues(alpha: 0.35),
                          ),
                        ),
                        child: const Column(
                          children: [
                            Text(
                              '付款已到账！',
                              style: TextStyle(
                                color: XuezhangPalette.tealDeep,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(height: 6),
                            Text(
                              '您的套餐有效期与线路已自动同步更新，感谢支持学长云。',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: XuezhangPalette.inkSoft,
                                fontSize: 13,
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: widget.onClose,
                          child: Container(
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: XuezhangPalette.teal,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text(
                              '完成并返回',
                              style: TextStyle(
                                color: Color(0xFFFFFFFF),
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ] else if (_checkoutResult?.hasInAppQr == true) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 18,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xF5FFFFFF),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: XuezhangPalette.warmOutline,
                          ),
                        ),
                        child: Column(
                          children: [
                            if (_activeAmountLabel().isNotEmpty) ...[
                              Text(
                                _activeAmountLabel(),
                                style: const TextStyle(
                                  color: XuezhangPalette.coral3,
                                  fontSize: 26,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                            ],
                            Text(
                              '请使用${_selectedMethodLabel()}扫一扫下方二维码完成支付',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: XuezhangPalette.espresso,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 14),
                            XuezhangQrView(
                              data: _checkoutResult!.qrContent,
                              imageBytes: _checkoutResult!.qrImageBytes,
                              size: 192,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              '订单号：${_checkoutResult!.tradeNo}',
                              style: const TextStyle(
                                color: XuezhangPalette.inkMuted,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: XuezhangPalette.tealSoftBg,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Text(
                                '正在每 3 秒自动检测付款状态，支付完成后将直接在软件内回调并刷新有效期。',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: XuezhangPalette.tealDeep,
                                  fontSize: 11.5,
                                  height: 1.45,
                                ),
                              ),
                            ),
                            if (_checkoutResult!.gatewayUrl != null &&
                                _checkoutResult!.gatewayUrl!.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: GestureDetector(
                                  onTap: () => ref
                                      .read(xuezhangProvider.notifier)
                                      .openExternalUrl(
                                        _checkoutResult!.gatewayUrl!,
                                      ),
                                  child: const Text(
                                    '二维码无法扫描？点此在浏览器中打开',
                                    style: TextStyle(
                                      color: XuezhangPalette.coral2,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: _manualRefreshPaid,
                          child: Container(
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: XuezhangPalette.teal,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text(
                              '自动检测中…（我已付款，立即检查）',
                              style: TextStyle(
                                color: Color(0xFFFFFFFF),
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const _PaymentSupportFooter(),
                    ] else if (_loading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Text(
                          '正在获取您的套餐续费方案与账单状态...',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: XuezhangPalette.inkMuted,
                            fontSize: 13,
                          ),
                        ),
                      )
                    else ...[
                      if (_context != null && pending != null) ...[
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: XuezhangPalette.goldSoftBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color:
                                  XuezhangPalette.gold.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Text(
                                    '您有一笔未付款账单',
                                    style: TextStyle(
                                      color: Color(0xFF9A5B13),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    pending.formattedAmount,
                                    style: const TextStyle(
                                      color: XuezhangPalette.coral3,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${pending.planName} · ${pending.periodLabel}',
                                style: const TextStyle(
                                  color: XuezhangPalette.espresso,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '订单号：${pending.tradeNo}',
                                style: const TextStyle(
                                  color: XuezhangPalette.inkMuted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_context!.paymentMethods.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          const Text(
                            '选择支付方式继续付款：',
                            style: TextStyle(
                              color: XuezhangPalette.inkSoft,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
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
                      ] else if (_context != null) ...[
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
                            '2. 选择支付方式（软件内直接扫码，付款后自动回调到账）：',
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
                            color:
                                XuezhangPalette.coral2.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              color: XuezhangPalette.coral3,
                              fontSize: 12,
                              height: 1.4,
                            ),
                          ),
                        ),
                        if (_checkoutResult?.gatewayUrl != null &&
                            _checkoutResult!.gatewayUrl!.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                onTap: () {
                                  final url = _checkoutResult!.gatewayUrl!;
                                  ref
                                      .read(xuezhangProvider.notifier)
                                      .openExternalUrl(url);
                                  _startOrderPolling(_checkoutResult!.tradeNo);
                                },
                                child: const Text(
                                  '在浏览器中打开支付网关 >',
                                  style: TextStyle(
                                    color: XuezhangPalette.coral2,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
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
                            '已为您打开支付页面，正在每 3 秒自动检测付款状态——扫码支付完成后软件将自动提示成功并刷新到期时间，无需手动操作。',
                            style: TextStyle(
                              color: XuezhangPalette.tealDeep,
                              fontSize: 12,
                              height: 1.45,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      if (_gatewayOpened)
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: _manualRefreshPaid,
                            child: Container(
                              height: 44,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: XuezhangPalette.teal,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text(
                                '自动检测中…（也可点此立即检查）',
                                style: TextStyle(
                                  color: Color(0xFFFFFFFF),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        )
                      else if (_context != null && pending != null)
                        Row(
                          children: [
                            Expanded(
                              child: MouseRegion(
                                cursor: _cancelling
                                    ? SystemMouseCursors.wait
                                    : SystemMouseCursors.click,
                                child: GestureDetector(
                                  onTap:
                                      _cancelling ? null : _cancelExistingOrder,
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
                                    child: Text(
                                      _cancelling ? '取消中...' : '取消该账单',
                                      style: const TextStyle(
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
                                cursor: _submitting
                                    ? SystemMouseCursors.wait
                                    : SystemMouseCursors.click,
                                child: GestureDetector(
                                  onTap: _submitting ? null : _payExistingOrder,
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
                                      _submitting ? '正在拉起支付...' : '继续支付该账单',
                                      style: const TextStyle(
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
                                _submitting ? '正在获取支付二维码...' : '立即获取二维码付款',
                                style: const TextStyle(
                                  color: Color(0xFFFFFFFF),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        )
                      else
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
                      const SizedBox(height: 12),
                      const _PaymentSupportFooter(),
                    ],
                  ],
                ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PaymentSupportFooter extends StatelessWidget {
  const _PaymentSupportFooter();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: XuezhangPalette.goldSoftBg.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: XuezhangPalette.gold.withValues(alpha: 0.35),
        ),
      ),
      child: const Text(
        XuezhangConfig.paymentSupportNotice,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Color(0xFF9A5B13),
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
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
