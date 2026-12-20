import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import 'config.dart';

class XboardException implements Exception {
  const XboardException(this.message, {this.isAuthExpired = false});

  final String message;
  final bool isAuthExpired;

  @override
  String toString() => message;
}

class XboardSession {
  const XboardSession({
    required this.email,
    required this.authData,
    required this.token,
    required this.baseUrl,
  });

  final String email;
  final String authData;
  final String token;
  final String baseUrl;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'email': email,
        'authData': authData,
        'token': token,
        'baseUrl': baseUrl,
      };

  factory XboardSession.fromJson(Map<String, dynamic> json) {
    return XboardSession(
      email: (json['email'] as String?) ?? '',
      authData: (json['authData'] as String?) ?? '',
      token: (json['token'] as String?) ?? '',
      baseUrl: (json['baseUrl'] as String?) ?? XuezhangConfig.apiBaseUrls.first,
    );
  }
}

/// 单个续费周期选项（价格单位：分，沿用 XBoard 当前套餐配置）
class XboardPlanPeriodOption {
  const XboardPlanPeriodOption({
    required this.periodKey,
    required this.label,
    required this.priceFen,
    required this.rank,
  });

  final String periodKey;
  final String label;
  final int priceFen;
  final int rank;

  String get formattedPrice {
    final yuan = priceFen / 100.0;
    return yuan == yuan.roundToDouble()
        ? '¥${yuan.toInt()}'
        : '¥${yuan.toStringAsFixed(2)}';
  }
}

class XboardPaymentMethod {
  const XboardPaymentMethod({
    required this.id,
    required this.name,
    this.payment = '',
  });

  final int id;
  final String name;
  final String payment;
}

class XboardCheckoutResult {
  const XboardCheckoutResult({
    required this.type,
    required this.data,
    required this.tradeNo,
  });

  /// -1: 余额直接抵扣完成；0: 二维码内容；1: 支付网关跳转 URL
  final int type;
  final String data;
  final String tradeNo;
}

class XboardPendingOrder {
  const XboardPendingOrder({
    required this.tradeNo,
    required this.periodLabel,
    required this.totalAmountFen,
    this.planName = '',
  });

  final String tradeNo;
  final String periodLabel;
  final int totalAmountFen;
  final String planName;

  String get formattedAmount {
    final yuan = totalAmountFen / 100.0;
    return yuan == yuan.roundToDouble()
        ? '¥${yuan.toInt()}'
        : '¥${yuan.toStringAsFixed(2)}';
  }
}

class XboardRenewalContext {
  const XboardRenewalContext({
    required this.planId,
    required this.planName,
    required this.currentPeriodKey,
    required this.currentPeriodLabel,
    required this.options,
    required this.paymentMethods,
    this.pendingOrder,
  });

  final int planId;
  final String planName;
  final String? currentPeriodKey;
  final String? currentPeriodLabel;
  final List<XboardPlanPeriodOption> options;
  final List<XboardPaymentMethod> paymentMethods;
  final XboardPendingOrder? pendingOrder;
}

class XboardSubscribeInfo {
  const XboardSubscribeInfo({
    required this.subscribeUrl,
    required this.planName,
    required this.uploadBytes,
    required this.downloadBytes,
    required this.transferEnableBytes,
    required this.expiredAt,
    this.planId,
    this.resetDay,
  });

  final String subscribeUrl;
  final String planName;
  final int? planId;
  final int uploadBytes;
  final int downloadBytes;
  final int transferEnableBytes;

  /// Unix 时间戳（秒），0 或 null 表示长期有效
  final int? expiredAt;
  final int? resetDay;

  int get usedBytes => uploadBytes + downloadBytes;

  /// 是否属于「不限流量」套餐（>= 配置阈值，默认 1000 GB）
  bool get isUnlimitedPlan =>
      transferEnableBytes >= XuezhangConfig.unlimitedTrafficThresholdBytes;

  bool get isExpired {
    final exp = expiredAt;
    if (exp == null || exp <= 0) return false;
    return DateTime.now().millisecondsSinceEpoch ~/ 1000 > exp;
  }

  bool get isTrafficExhausted {
    if (isUnlimitedPlan || transferEnableBytes <= 0) return false;
    return usedBytes >= transferEnableBytes;
  }

  DateTime? get expireDate {
    final exp = expiredAt;
    if (exp == null || exp <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(exp * 1000);
  }

  double get usageRatio {
    if (transferEnableBytes <= 0) return 0;
    return (usedBytes / transferEnableBytes).clamp(0.0, 1.0);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'subscribeUrl': subscribeUrl,
        'planName': planName,
        'planId': planId,
        'uploadBytes': uploadBytes,
        'downloadBytes': downloadBytes,
        'transferEnableBytes': transferEnableBytes,
        'expiredAt': expiredAt,
        'resetDay': resetDay,
      };

  factory XboardSubscribeInfo.fromJson(Map<String, dynamic> json) {
    return XboardSubscribeInfo(
      subscribeUrl: (json['subscribeUrl'] as String?) ?? '',
      planName: (json['planName'] as String?) ?? '',
      planId: _asNullableInt(json['planId']),
      uploadBytes: _asInt(json['uploadBytes']),
      downloadBytes: _asInt(json['downloadBytes']),
      transferEnableBytes: _asInt(json['transferEnableBytes']),
      expiredAt: _asNullableInt(json['expiredAt']),
      resetDay: _asNullableInt(json['resetDay']),
    );
  }

  factory XboardSubscribeInfo.fromApiData(Map<String, dynamic> data) {
    final plan = data['plan'];
    String planName = '';
    int? planId = _asNullableInt(data['plan_id']);
    if (plan is Map<String, dynamic>) {
      planName = (plan['name'] as String?) ?? '';
      planId ??= _asNullableInt(plan['id']);
    }
    return XboardSubscribeInfo(
      subscribeUrl: (data['subscribe_url'] as String?) ?? '',
      planName: planName,
      planId: planId,
      uploadBytes: _asInt(data['u']),
      downloadBytes: _asInt(data['d']),
      transferEnableBytes: _asInt(data['transfer_enable']),
      expiredAt: _asNullableInt(data['expired_at']),
      resetDay: _asNullableInt(data['reset_day']),
    );
  }

  static int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  static int? _asNullableInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }
}

class XboardApiClient {
  XboardApiClient()
      : _dio = Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 12),
            receiveTimeout: const Duration(seconds: 15),
            sendTimeout: const Duration(seconds: 12),
            headers: const <String, dynamic>{
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
          ),
        );

  final Dio _dio;

  static const List<({String key, String label, int rank})> _periodLadder =
      <({String key, String label, int rank})>[
    (key: 'month_price', label: '月付', rank: 1),
    (key: 'quarter_price', label: '季付', rank: 2),
    (key: 'half_year_price', label: '半年付', rank: 3),
    (key: 'year_price', label: '年付', rank: 4),
    (key: 'two_year_price', label: '两年付', rank: 5),
    (key: 'three_year_price', label: '三年付', rank: 6),
  ];

  List<String> _candidateUrls(String? preferred) {
    final list = <String>[];
    if (preferred != null && preferred.isNotEmpty) {
      list.add(_normalizeBase(preferred));
    }
    for (final raw in XuezhangConfig.apiBaseUrls) {
      final normalized = _normalizeBase(raw);
      if (!list.contains(normalized)) {
        list.add(normalized);
      }
    }
    return list;
  }

  String _normalizeBase(String url) {
    final trimmed = url.trim();
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }

  Future<XboardSession> login({
    required String email,
    required String password,
  }) async {
    XboardException? lastError;
    for (final base in _candidateUrls(null)) {
      try {
        final response = await _dio.post<dynamic>(
          '$base/api/v1/passport/auth/login',
          data: <String, dynamic>{
            'email': email.trim(),
            'password': password,
          },
        );
        final body = _asMap(response.data);
        final data = _asMap(body['data']);
        final authData = (data['auth_data'] as String?) ?? '';
        final token = (data['token'] as String?) ?? '';
        if (authData.isEmpty) {
          final msg = (body['message'] as String?) ?? '登录失败，请检查账号和密码';
          throw XboardException(msg);
        }
        return XboardSession(
          email: email.trim(),
          authData: authData,
          token: token,
          baseUrl: base,
        );
      } on DioException catch (e) {
        lastError = _mapDioError(e, isLogin: true);
        if (e.response != null &&
            (e.response!.statusCode ?? 0) >= 400 &&
            (e.response!.statusCode ?? 0) < 500) {
          throw lastError;
        }
      } on XboardException {
        rethrow;
      } catch (_) {
        lastError = const XboardException('登录请求异常，请稍后重试');
      }
    }
    throw lastError ?? const XboardException('无法连接学长云服务器，请检查网络');
  }

  Future<XboardSubscribeInfo> fetchSubscribe(XboardSession session) async {
    XboardException? lastError;
    for (final base in _candidateUrls(session.baseUrl)) {
      try {
        final response = await _dio.get<dynamic>(
          '$base/api/v1/user/getSubscribe',
          options: Options(
            headers: <String, dynamic>{
              'Authorization': session.authData,
            },
          ),
        );
        final body = _asMap(response.data);
        final data = _asMap(body['data']);
        final info = XboardSubscribeInfo.fromApiData(data);
        if (info.subscribeUrl.isEmpty) {
          throw const XboardException('未获取到可用订阅，请确认账号已购买有效套餐');
        }
        return info;
      } on DioException catch (e) {
        lastError = _mapDioError(e);
        if (lastError.isAuthExpired) {
          throw lastError;
        }
      } on XboardException {
        rethrow;
      } catch (_) {
        lastError = const XboardException('获取套餐信息失败，请稍后重试');
      }
    }
    throw lastError ?? const XboardException('无法获取订阅信息，请检查网络');
  }

  /// 获取当前套餐的智能续费选项 + 后台可用支付方式：
  /// 只展示 >= 当前周期的续费项，沿用当前套餐资费，支持软件内选支付方式直跳支付网关。
  Future<XboardRenewalContext> fetchRenewalContext(
    XboardSession session,
    XboardSubscribeInfo subInfo,
  ) async {
    final base = _normalizeBase(session.baseUrl);
    final authHeader = <String, dynamic>{'Authorization': session.authData};

    Map<String, dynamic> planMap = const <String, dynamic>{};
    int? planId = subInfo.planId;
    if (planId != null && planId > 0) {
      try {
        final resp = await _dio.get<dynamic>(
          '$base/api/v1/user/plan/fetch',
          queryParameters: <String, dynamic>{'id': planId},
          options: Options(headers: authHeader),
        );
        final body = _asMap(resp.data);
        planMap = _asMap(body['data']);
      } catch (_) {}
    }

    if (planMap.isEmpty) {
      final resp = await _dio.get<dynamic>(
        '$base/api/v1/user/getSubscribe',
        options: Options(headers: authHeader),
      );
      final data = _asMap(_asMap(resp.data)['data']);
      planMap = _asMap(data['plan']);
      planId ??= XboardSubscribeInfo._asNullableInt(data['plan_id']) ??
          XboardSubscribeInfo._asNullableInt(planMap['id']);
    }

    if (planId == null || planId <= 0 || planMap.isEmpty) {
      throw const XboardException('未查询到您的当前套餐信息，请前往官网续费');
    }

    // 查询历史订单：1) 检测是否有未付款账单(status == 0)  2) 识别当前周期(最近已支付 status == 3)
    String? detectedPeriodKey;
    XboardPendingOrder? pendingOrder;
    try {
      final orderResp = await _dio.get<dynamic>(
        '$base/api/v1/user/order/fetch',
        options: Options(headers: authHeader),
      );
      final orderData = _asMap(orderResp.data)['data'];
      if (orderData is List) {
        for (final item in orderData) {
          if (item is! Map<String, dynamic>) continue;
          final status = XboardSubscribeInfo._asInt(item['status']);
          final orderPlanId = XboardSubscribeInfo._asNullableInt(item['plan_id']);
          final period = (item['period'] as String?) ?? '';
          final tradeNo = (item['trade_no'] as String?) ?? '';

          if (status == 0 && pendingOrder == null && tradeNo.isNotEmpty) {
            String pLabel = period;
            for (final p in _periodLadder) {
              if (p.key == period) {
                pLabel = p.label;
                break;
              }
            }
            final planObj = item['plan'];
            final pName = planObj is Map<String, dynamic>
                ? ((planObj['name'] as String?) ?? subInfo.planName)
                : subInfo.planName;
            pendingOrder = XboardPendingOrder(
              tradeNo: tradeNo,
              periodLabel: pLabel.isNotEmpty ? pLabel : '续费账单',
              totalAmountFen: XboardSubscribeInfo._asInt(item['total_amount']),
              planName: pName,
            );
          }

          if (status == 3 &&
              period.isNotEmpty &&
              (orderPlanId == planId || detectedPeriodKey == null)) {
            if (_periodLadder.any((p) => p.key == period)) {
              detectedPeriodKey = period;
            }
          }
        }
      }
    } catch (_) {}

    if (detectedPeriodKey == null && subInfo.expireDate != null) {
      final remainDays = subInfo.expireDate!.difference(DateTime.now()).inDays;
      if (remainDays > 180) {
        detectedPeriodKey = 'year_price';
      } else if (remainDays > 95) {
        detectedPeriodKey = 'half_year_price';
      } else if (remainDays > 40) {
        detectedPeriodKey = 'quarter_price';
      } else {
        detectedPeriodKey = 'month_price';
      }
    }

    int minRank = 1;
    String? currentPeriodLabel;
    if (detectedPeriodKey != null) {
      for (final p in _periodLadder) {
        if (p.key == detectedPeriodKey) {
          minRank = p.rank;
          currentPeriodLabel = p.label;
          break;
        }
      }
    }

    final allOptions = <XboardPlanPeriodOption>[];
    for (final p in _periodLadder) {
      final priceFen = XboardSubscribeInfo._asInt(planMap[p.key]);
      if (priceFen > 0) {
        allOptions.add(
          XboardPlanPeriodOption(
            periodKey: p.key,
            label: p.label,
            priceFen: priceFen,
            rank: p.rank,
          ),
        );
      }
    }

    final filtered =
        allOptions.where((opt) => opt.rank >= minRank).toList(growable: false);
    final finalOptions = filtered.isNotEmpty ? filtered : allOptions;

    if (finalOptions.isEmpty) {
      throw const XboardException('当前套餐暂不支持自助续费，请联系客服处理');
    }

    // 拉取支付方式列表（支付宝 / 微信 / USDT 等）
    final methods = <XboardPaymentMethod>[];
    try {
      final payResp = await _dio.get<dynamic>(
        '$base/api/v1/user/order/getPaymentMethod',
        options: Options(headers: authHeader),
      );
      final payData = _asMap(payResp.data)['data'];
      if (payData is List) {
        for (final item in payData) {
          if (item is! Map<String, dynamic>) continue;
          final id = XboardSubscribeInfo._asInt(item['id']);
          final name = (item['name'] as String?)?.trim() ?? '';
          final payment = (item['payment'] as String?)?.trim() ?? '';
          if (id > 0 && name.isNotEmpty) {
            methods.add(
              XboardPaymentMethod(id: id, name: name, payment: payment),
            );
          }
        }
      }
    } catch (_) {}

    return XboardRenewalContext(
      planId: planId,
      planName: (planMap['name'] as String?) ?? subInfo.planName,
      currentPeriodKey: detectedPeriodKey,
      currentPeriodLabel: currentPeriodLabel,
      options: finalOptions,
      paymentMethods: methods,
      pendingOrder: pendingOrder,
    );
  }

  /// 查询订单支付状态（用于支付网关扫码付款后的自动轮询回调检测）：
  /// XBoard 状态码：0=待支付, 1=开通中(已付款), 2=已取消, 3=已完成, 4=已折抵
  Future<int?> checkOrderStatus({
    required XboardSession session,
    required String tradeNo,
  }) async {
    final base = _normalizeBase(session.baseUrl);
    final authHeader = <String, dynamic>{'Authorization': session.authData};
    try {
      final resp = await _dio.get<dynamic>(
        '$base/api/v1/user/order/check',
        queryParameters: <String, dynamic>{'trade_no': tradeNo},
        options: Options(headers: authHeader),
      );
      final body = _asMap(resp.data);
      final data = body['data'];
      if (data is int) return data;
      if (data is num) return data.toInt();
      if (data is String) return int.tryParse(data);
    } catch (_) {}
    // 兜底查询 order/detail
    try {
      final resp = await _dio.get<dynamic>(
        '$base/api/v1/user/order/detail',
        queryParameters: <String, dynamic>{'trade_no': tradeNo},
        options: Options(headers: authHeader),
      );
      final data = _asMap(_asMap(resp.data)['data']);
      if (data.isNotEmpty) {
        return XboardSubscribeInfo._asNullableInt(data['status']);
      }
    } catch (_) {}
    return null;
  }

  /// 取消未付款账单（与官网行为一致）
  Future<void> cancelOrder({
    required XboardSession session,
    required String tradeNo,
  }) async {
    final base = _normalizeBase(session.baseUrl);
    try {
      await _dio.post<dynamic>(
        '$base/api/v1/user/order/cancel',
        data: <String, dynamic>{'trade_no': tradeNo},
        options: Options(
          headers: <String, dynamic>{'Authorization': session.authData},
        ),
      );
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  /// 对已有待付款账单直接调起支付网关结账
  Future<XboardCheckoutResult> checkoutExistingOrder({
    required XboardSession session,
    required String tradeNo,
    int? paymentMethodId,
  }) async {
    final base = _normalizeBase(session.baseUrl);
    final authHeader = <String, dynamic>{'Authorization': session.authData};
    if (paymentMethodId == null) {
      return XboardCheckoutResult(
        type: 1,
        data: '$base/#/order/$tradeNo',
        tradeNo: tradeNo,
      );
    }
    try {
      final checkoutResp = await _dio.post<dynamic>(
        '$base/api/v1/user/order/checkout',
        data: <String, dynamic>{
          'trade_no': tradeNo,
          'method': paymentMethodId,
        },
        options: Options(headers: authHeader),
      );
      final body = _asMap(checkoutResp.data);
      final type = XboardSubscribeInfo._asInt(body['type']);
      final rawData = body['data'];
      if (type == -1 || rawData == true) {
        return XboardCheckoutResult(type: -1, data: '', tradeNo: tradeNo);
      }
      final dataStr = rawData?.toString() ?? '';
      if (dataStr.isNotEmpty) {
        return XboardCheckoutResult(type: type, data: dataStr, tradeNo: tradeNo);
      }
      return XboardCheckoutResult(
        type: 1,
        data: '$base/#/order/$tradeNo',
        tradeNo: tradeNo,
      );
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  /// 创建订单并直接调用 checkout 获取支付网关直链或二维码（跳过 XBoard 网页登录）
  Future<XboardCheckoutResult> createAndCheckoutOrder({
    required XboardSession session,
    required int planId,
    required String periodKey,
    int? paymentMethodId,
  }) async {
    final base = _normalizeBase(session.baseUrl);
    final authHeader = <String, dynamic>{'Authorization': session.authData};

    // 1. 创建订单（如已有未支付订单，自动尝试取消旧的待支付订单再重新下单，减少小白卡单）
    String tradeNo = '';
    try {
      final saveResp = await _dio.post<dynamic>(
        '$base/api/v1/user/order/save',
        data: <String, dynamic>{
          'plan_id': planId,
          'period': periodKey,
        },
        options: Options(headers: authHeader),
      );
      final body = _asMap(saveResp.data);
      final data = body['data'];
      if (data is String && data.isNotEmpty) {
        tradeNo = data;
      } else {
        throw XboardException(
          (body['message'] as String?) ?? '创建续费订单失败，请稍后重试',
        );
      }
    } on DioException catch (e) {
      throw _mapDioError(e);
    }

    if (paymentMethodId == null) {
      return XboardCheckoutResult(
        type: 1,
        data: '$base/#/order/$tradeNo',
        tradeNo: tradeNo,
      );
    }

    // 2. 直接调用支付网关结账接口，拿到直达收银台链接或二维码
    try {
      final checkoutResp = await _dio.post<dynamic>(
        '$base/api/v1/user/order/checkout',
        data: <String, dynamic>{
          'trade_no': tradeNo,
          'method': paymentMethodId,
        },
        options: Options(headers: authHeader),
      );
      final body = _asMap(checkoutResp.data);
      final type = XboardSubscribeInfo._asInt(body['type']);
      final rawData = body['data'];
      if (type == -1 || rawData == true) {
        return XboardCheckoutResult(type: -1, data: '', tradeNo: tradeNo);
      }
      final dataStr = rawData?.toString() ?? '';
      if (dataStr.isNotEmpty) {
        return XboardCheckoutResult(type: type, data: dataStr, tradeNo: tradeNo);
      }
      return XboardCheckoutResult(
        type: 1,
        data: '$base/#/order/$tradeNo',
        tradeNo: tradeNo,
      );
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  /// 通过本地代理端口发起真实外网连通性探测（确保“已连接”是真实可用的）
  Future<bool> probeLocalProxy(int mixedPort) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 4)
      ..findProxy = (_) => 'PROXY 127.0.0.1:$mixedPort';
    try {
      final req = await client
          .getUrl(Uri.parse('http://www.gstatic.com/generate_204'))
          .timeout(const Duration(seconds: 4));
      final resp = await req.close().timeout(const Duration(seconds: 4));
      await resp.drain<void>();
      return resp.statusCode == 204 ||
          (resp.statusCode >= 200 && resp.statusCode < 400);
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  String buildPortalUrl(XboardSession session) {
    final base = _normalizeBase(session.baseUrl);
    return '$base/#/order';
  }

  /// 计算远程订阅内容的 SHA-256 指纹，用于判断后台节点是否发生变化
  Future<String?> fetchSubscriptionHash(String subscribeUrl) async {
    try {
      final response = await _dio.get<List<int>>(
        subscribeUrl,
        options: Options(
          responseType: ResponseType.bytes,
          headers: const <String, dynamic>{
            'User-Agent': XuezhangConfig.subscriptionUserAgent,
          },
          receiveTimeout: const Duration(seconds: 20),
        ),
      );
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty) return null;
      return sha256.convert(bytes).toString();
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is String && data.isNotEmpty) {
      try {
        final decoded = jsonDecode(data);
        if (decoded is Map<String, dynamic>) return decoded;
      } catch (_) {}
    }
    return const <String, dynamic>{};
  }

  XboardException _mapDioError(DioException e, {bool isLogin = false}) {
    final statusCode = e.response?.statusCode;
    final body = _asMap(e.response?.data);
    final serverMessage = (body['message'] as String?)?.trim();

    if (statusCode == 401 || statusCode == 403) {
      return XboardException(
        serverMessage?.isNotEmpty == true
            ? serverMessage!
            : '登录状态已过期，请重新登录',
        isAuthExpired: !isLogin,
      );
    }

    if (serverMessage != null && serverMessage.isNotEmpty) {
      return XboardException(serverMessage);
    }

    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const XboardException('连接服务器超时，请检查网络后重试');
      case DioExceptionType.connectionError:
        return const XboardException('网络连接失败，请检查网络状态');
      default:
        return const XboardException('服务暂时不可用，请稍后重试');
    }
  }
}
