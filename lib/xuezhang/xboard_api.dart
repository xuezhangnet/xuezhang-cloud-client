import 'dart:convert';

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

class XboardSubscribeInfo {
  const XboardSubscribeInfo({
    required this.subscribeUrl,
    required this.planName,
    required this.uploadBytes,
    required this.downloadBytes,
    required this.transferEnableBytes,
    required this.expiredAt,
    this.resetDay,
  });

  final String subscribeUrl;
  final String planName;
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
    if (plan is Map<String, dynamic>) {
      planName = (plan['name'] as String?) ?? '';
    }
    return XboardSubscribeInfo(
      subscribeUrl: (data['subscribe_url'] as String?) ?? '',
      planName: planName,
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
        // 业务错误（如密码错误 400/422）直接抛出，不继续轮询备用域名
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
