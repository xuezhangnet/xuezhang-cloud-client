import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'config.dart';
import 'xboard_api.dart';

enum XuezhangProxyMode {
  normal,
  tun,
}

enum XuezhangToastLevel {
  info,
  success,
  warning,
  error,
}

class XuezhangToast {
  const XuezhangToast({
    required this.message,
    required this.level,
    required this.id,
  });

  final String message;
  final XuezhangToastLevel level;
  final int id;
}

class XuezhangState {
  const XuezhangState({
    this.initialized = false,
    this.isLoggingIn = false,
    this.isSyncing = false,
    this.isTestingDelay = false,
    this.isTogglingConnection = false,
    this.isSwitchingMode = false,
    this.isProxyVerified = false,
    this.expertMode = false,
    this.hasManualSelection = false,
    this.lastSessionDurationMs,
    this.session,
    this.subscribeInfo,
    this.profileId,
    this.lastSubHash,
    this.lastSyncAt,
    this.errorMessage,
    this.statusMessage,
    this.toast,
  });

  final bool initialized;
  final bool isLoggingIn;
  final bool isSyncing;
  final bool isTestingDelay;
  final bool isTogglingConnection;
  final bool isSwitchingMode;
  final bool isProxyVerified;
  final bool expertMode;
  final bool hasManualSelection;
  final int? lastSessionDurationMs;
  final XboardSession? session;
  final XboardSubscribeInfo? subscribeInfo;
  final int? profileId;
  final String? lastSubHash;
  final DateTime? lastSyncAt;
  final String? errorMessage;
  final String? statusMessage;
  final XuezhangToast? toast;

  bool get isLoggedIn => session != null && session!.authData.isNotEmpty;

  XuezhangState copyWith({
    bool? initialized,
    bool? isLoggingIn,
    bool? isSyncing,
    bool? isTestingDelay,
    bool? isTogglingConnection,
    bool? isSwitchingMode,
    bool? isProxyVerified,
    bool? expertMode,
    bool? hasManualSelection,
    int? lastSessionDurationMs,
    XboardSession? session,
    bool clearSession = false,
    XboardSubscribeInfo? subscribeInfo,
    bool clearSubscribeInfo = false,
    int? profileId,
    bool clearProfileId = false,
    String? lastSubHash,
    DateTime? lastSyncAt,
    String? errorMessage,
    bool clearError = false,
    String? statusMessage,
    bool clearStatus = false,
    XuezhangToast? toast,
    bool clearToast = false,
  }) {
    return XuezhangState(
      initialized: initialized ?? this.initialized,
      isLoggingIn: isLoggingIn ?? this.isLoggingIn,
      isSyncing: isSyncing ?? this.isSyncing,
      isTestingDelay: isTestingDelay ?? this.isTestingDelay,
      isTogglingConnection: isTogglingConnection ?? this.isTogglingConnection,
      isSwitchingMode: isSwitchingMode ?? this.isSwitchingMode,
      isProxyVerified: isProxyVerified ?? this.isProxyVerified,
      expertMode: expertMode ?? this.expertMode,
      hasManualSelection: hasManualSelection ?? this.hasManualSelection,
      lastSessionDurationMs:
          lastSessionDurationMs ?? this.lastSessionDurationMs,
      session: clearSession ? null : (session ?? this.session),
      subscribeInfo:
          clearSubscribeInfo ? null : (subscribeInfo ?? this.subscribeInfo),
      profileId: clearProfileId ? null : (profileId ?? this.profileId),
      lastSubHash: lastSubHash ?? this.lastSubHash,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
      toast: clearToast ? null : (toast ?? this.toast),
    );
  }
}

final xuezhangProvider =
    NotifierProvider<XuezhangController, XuezhangState>(XuezhangController.new);

class XuezhangController extends Notifier<XuezhangState> {
  static const _kSessionKey = 'xuezhang_session_v1';
  static const _kSubscribeKey = 'xuezhang_subscribe_v1';
  static const _kProfileIdKey = 'xuezhang_profile_id_v1';
  static const _kSubHashKey = 'xuezhang_sub_hash_v1';
  static const _kLastSyncKey = 'xuezhang_last_sync_v1';
  static const _kManualSelectionKey = 'xuezhang_manual_selection_v1';
  static const _kDefaultNormalAppliedKey = 'xuezhang_default_normal_v1';

  final XboardApiClient _api = XboardApiClient();
  Timer? _periodicSyncTimer;
  Timer? _periodicDelayTestTimer;
  Timer? _toastTimer;
  int _toastSeq = 0;
  DateTime? _lastNodeCheckAttempt;

  @override
  XuezhangState build() {
    ref.onDispose(() {
      _periodicSyncTimer?.cancel();
      _periodicSyncTimer = null;
      _periodicDelayTestTimer?.cancel();
      _periodicDelayTestTimer = null;
      _toastTimer?.cancel();
      _toastTimer = null;
    });
    unawaited(_restoreState());
    return const XuezhangState();
  }

  void showToast(
    String message, {
    XuezhangToastLevel level = XuezhangToastLevel.info,
    Duration duration = const Duration(seconds: 3),
  }) {
    _toastTimer?.cancel();
    final id = ++_toastSeq;
    state = state.copyWith(
      toast: XuezhangToast(message: message, level: level, id: id),
    );
    _toastTimer = Timer(duration, () {
      if (state.toast?.id == id) {
        state = state.copyWith(clearToast: true);
      }
    });
  }

  void dismissToast() {
    _toastTimer?.cancel();
    state = state.copyWith(clearToast: true);
  }

  Future<void> _restoreState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final sessionStr = prefs.getString(_kSessionKey);
      final subStr = prefs.getString(_kSubscribeKey);
      final profileId = prefs.getInt(_kProfileIdKey);
      final lastSubHash = prefs.getString(_kSubHashKey);
      final lastSyncMs = prefs.getInt(_kLastSyncKey);
      final hasManual = prefs.getBool(_kManualSelectionKey) ?? false;
      final defaultNormalApplied =
          prefs.getBool(_kDefaultNormalAppliedKey) ?? false;

      // 首次下载打开强制默认使用「普通模式」（桌面端关闭 TUN + 开启系统代理；安卓端默认智能分流 Rule）
      if (!defaultNormalApplied) {
        _forceNormalMode();
        await prefs.setBool(_kDefaultNormalAppliedKey, true);
      }

      XboardSession? session;
      if (sessionStr != null && sessionStr.isNotEmpty) {
        session = XboardSession.fromJson(
          jsonDecode(sessionStr) as Map<String, dynamic>,
        );
      }

      XboardSubscribeInfo? subscribeInfo;
      if (subStr != null && subStr.isNotEmpty) {
        subscribeInfo = XboardSubscribeInfo.fromJson(
          jsonDecode(subStr) as Map<String, dynamic>,
        );
      }

      state = state.copyWith(
        initialized: true,
        session: session,
        subscribeInfo: subscribeInfo,
        profileId: profileId,
        lastSubHash: lastSubHash,
        lastSyncAt: lastSyncMs != null
            ? DateTime.fromMillisecondsSinceEpoch(lastSyncMs)
            : null,
        hasManualSelection: hasManual,
      );

      if (session != null) {
        _startPeriodicSync();
        _startPeriodicDelayTest();
        unawaited(syncIfNeeded(forceNodeCheck: true, silent: true));
      }
    } catch (_) {
      state = state.copyWith(initialized: true);
    }
  }

  void _startPeriodicSync() {
    _periodicSyncTimer?.cancel();
    _periodicSyncTimer = Timer.periodic(XuezhangConfig.autoSyncInterval, (_) {
      unawaited(syncIfNeeded(forceProfileUpdate: true, silent: true));
    });
  }

  /// 软件运行期间每 60 分钟在后台静默测试一次全部线路延迟
  void _startPeriodicDelayTest() {
    _periodicDelayTestTimer?.cancel();
    _periodicDelayTestTimer = Timer.periodic(
      XuezhangConfig.autoDelayTestInterval,
      (_) => unawaited(_runSilentBackgroundDelayTest()),
    );
  }

  Future<void> _runSilentBackgroundDelayTest() async {
    if (state.session == null || state.isTestingDelay) return;
    final groups = ref.read(groupsProvider);
    final mainGroup = resolveMainGroup(groups);
    if (mainGroup == null || mainGroup.all.isEmpty) return;
    try {
      await ref
          .read(proxiesActionProvider.notifier)
          .delayTest(mainGroup.all, mainGroup.testUrl);
    } catch (_) {
      // 后台静默测速失败不打扰用户
    }
  }

  Future<bool> login({
    required String email,
    required String password,
  }) async {
    final trimmedEmail = email.trim();
    if (trimmedEmail.isEmpty || password.isEmpty) {
      state = state.copyWith(errorMessage: '请输入学长云账号和密码');
      return false;
    }

    state = state.copyWith(
      isLoggingIn: true,
      clearError: true,
      statusMessage: '正在登录学长云...',
    );

    try {
      final session = await _api.login(email: trimmedEmail, password: password);
      state = state.copyWith(statusMessage: '正在同步专属线路...');
      final subInfo = await _api.fetchSubscribe(session);

      if (subInfo.isExpired) {
        state = state.copyWith(
          isLoggingIn: false,
          clearStatus: true,
          errorMessage: '您的学长云套餐已到期，请续费后使用',
        );
        return false;
      }

      final profileId = await _installOrUpdateProfile(
        subscribeUrl: subInfo.subscribeUrl,
        existingProfileId: state.profileId,
      );
      final subHash = await _api.fetchSubscriptionHash(subInfo.subscribeUrl);
      final now = DateTime.now();

      await _persistAll(
        session: session,
        subscribeInfo: subInfo,
        profileId: profileId,
        lastSubHash: subHash,
        lastSyncAt: now,
        hasManualSelection: false,
      );

      _ensureDefaultMode();

      state = state.copyWith(
        isLoggingIn: false,
        session: session,
        subscribeInfo: subInfo,
        profileId: profileId,
        lastSubHash: subHash,
        lastSyncAt: now,
        hasManualSelection: false,
        clearError: true,
        clearStatus: true,
      );

      _startPeriodicSync();
      _startPeriodicDelayTest();
      unawaited(_ensureAutoSelectIfUnpicked());
      showToast('登录成功，已为您同步最新线路', level: XuezhangToastLevel.success);
      return true;
    } on XboardException catch (e) {
      state = state.copyWith(
        isLoggingIn: false,
        clearStatus: true,
        errorMessage: e.message,
      );
      return false;
    } catch (e) {
      final raw = e.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
      final brief = raw.length > 120 ? '${raw.substring(0, 120)}...' : raw;
      state = state.copyWith(
        isLoggingIn: false,
        clearStatus: true,
        errorMessage: brief.isNotEmpty
            ? '拉取线路失败：$brief'
            : '登录或拉取线路失败，请检查网络后重试',
      );
      return false;
    }
  }

  Future<void> logout() async {
    _periodicSyncTimer?.cancel();
    _periodicSyncTimer = null;
    _periodicDelayTestTimer?.cancel();
    _periodicDelayTestTimer = null;

    final isRunning = ref.read(runTimeProvider) != null;
    if (isRunning) {
      ref.read(commonActionProvider.notifier).toggleRunning();
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kSessionKey);
    await prefs.remove(_kSubscribeKey);
    await prefs.remove(_kSubHashKey);
    await prefs.remove(_kLastSyncKey);
    await prefs.remove(_kManualSelectionKey);

    state = state.copyWith(
      clearSession: true,
      clearSubscribeInfo: true,
      clearError: true,
      clearStatus: true,
      clearToast: true,
      isProxyVerified: false,
      expertMode: false,
      hasManualSelection: false,
    );
  }

  /// 手动点击「更新订阅」按钮
  Future<void> manualSyncSubscription() async {
    await syncIfNeeded(forceProfileUpdate: true, silent: false);
  }

  /// 同步套餐信息并在后台节点变化或到达 12 小时周期时自动静默更新订阅
  Future<void> syncIfNeeded({
    bool forceProfileUpdate = false,
    bool forceNodeCheck = false,
    bool silent = true,
  }) async {
    final session = state.session;
    if (session == null || state.isSyncing) return;

    final now = DateTime.now();
    final needPeriodic = state.lastSyncAt == null ||
        now.difference(state.lastSyncAt!) >= XuezhangConfig.autoSyncInterval;
    final inCooldown = _lastNodeCheckAttempt != null &&
        now.difference(_lastNodeCheckAttempt!) <
            XuezhangConfig.nodeChangeCheckCooldown;

    if (!forceProfileUpdate && !forceNodeCheck && !needPeriodic && inCooldown) {
      return;
    }
    _lastNodeCheckAttempt = now;

    if (!silent) {
      state = state.copyWith(isSyncing: true, clearError: true);
    }

    try {
      final subInfo = await _api.fetchSubscribe(session);
      final oldUrl = state.subscribeInfo?.subscribeUrl ?? '';
      final urlChanged = subInfo.subscribeUrl != oldUrl;

      bool nodeChanged = false;
      String? latestHash = state.lastSubHash;
      if (!forceProfileUpdate && !urlChanged && !needPeriodic) {
        final remoteHash =
            await _api.fetchSubscriptionHash(subInfo.subscribeUrl);
        if (remoteHash != null &&
            state.lastSubHash != null &&
            remoteHash != state.lastSubHash) {
          nodeChanged = true;
          latestHash = remoteHash;
        } else if (remoteHash != null && state.lastSubHash == null) {
          latestHash = remoteHash;
        }
      }

      int? profileId = state.profileId;
      final shouldUpdateProfile =
          forceProfileUpdate || needPeriodic || urlChanged || nodeChanged;

      if (shouldUpdateProfile) {
        profileId = await _installOrUpdateProfile(
          subscribeUrl: subInfo.subscribeUrl,
          existingProfileId: profileId,
        );
        latestHash ??= await _api.fetchSubscriptionHash(subInfo.subscribeUrl);
      }

      final updatedSyncAt = shouldUpdateProfile ? now : state.lastSyncAt;

      await _persistAll(
        session: session,
        subscribeInfo: subInfo,
        profileId: profileId,
        lastSubHash: latestHash,
        lastSyncAt: updatedSyncAt,
        hasManualSelection: state.hasManualSelection,
      );

      state = state.copyWith(
        isSyncing: false,
        subscribeInfo: subInfo,
        profileId: profileId,
        lastSubHash: latestHash,
        lastSyncAt: updatedSyncAt,
        clearError: true,
      );

      if (nodeChanged) {
        showToast('检测到后台线路变动，已自动更新为最新节点', level: XuezhangToastLevel.info);
      } else if (!silent) {
        showToast('订阅与线路已更新至最新', level: XuezhangToastLevel.success);
      }

      if (shouldUpdateProfile && !state.hasManualSelection) {
        unawaited(_ensureAutoSelectIfUnpicked());
      }
    } on XboardException catch (e) {
      if (e.isAuthExpired) {
        await logout();
        state = state.copyWith(errorMessage: e.message);
      } else if (!silent) {
        state = state.copyWith(isSyncing: false);
        showToast(e.message, level: XuezhangToastLevel.error);
      } else {
        state = state.copyWith(isSyncing: false);
      }
    } catch (_) {
      state = state.copyWith(isSyncing: false);
      if (!silent) {
        showToast('更新订阅失败，请检查网络后重试', level: XuezhangToastLevel.error);
      }
    }
  }

  /// 一键连接 / 断开（真实内核启动验证 + 本地代理真实外网连通性探测）
  Future<void> toggleConnection() async {
    if (state.isTogglingConnection) return;

    final currentRunMs = ref.read(runTimeProvider);
    final wasRunning = currentRunMs != null;

    if (!wasRunning) {
      final sub = state.subscribeInfo;
      if (sub != null && sub.isExpired) {
        showToast('您的套餐已到期，请点击「续费」后再连接', level: XuezhangToastLevel.error);
        return;
      }
      if (sub != null && sub.isTrafficExhausted) {
        showToast('您的套餐流量已用完，请续费或重置流量', level: XuezhangToastLevel.error);
        return;
      }
      if (ref.read(currentProfileProvider) == null) {
        showToast('正在拉取线路配置，请稍候...', level: XuezhangToastLevel.warning);
        await syncIfNeeded(forceProfileUpdate: true, silent: true);
        if (ref.read(currentProfileProvider) == null) {
          showToast('未获取到可用线路，请点击「更新订阅」或重新登录', level: XuezhangToastLevel.error);
          return;
        }
      }
      if (!Platform.isAndroid) {
        _ensureRuleMode();
      }
      await _ensureAutoSelectIfUnpicked();
      unawaited(syncIfNeeded(forceNodeCheck: true, silent: true));
    } else {
      // 断开前记录本次已使用时长，供断开后展示
      state = state.copyWith(
        lastSessionDurationMs: currentRunMs,
        isProxyVerified: false,
      );
    }

    state = state.copyWith(isTogglingConnection: true, clearError: true);
    try {
      ref.read(commonActionProvider.notifier).toggleRunning();

      // 1. 真实等待内核状态切换（桌面端最长 6 秒；安卓端预留 15 秒等待系统 VPN 授权确认弹窗）
      final maxChecks = Platform.isAndroid && !wasRunning ? 75 : 30;
      bool confirmed = false;
      for (var i = 0; i < maxChecks; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        final nowRunning = ref.read(runTimeProvider) != null;
        if (nowRunning != wasRunning) {
          confirmed = true;
          break;
        }
      }

      if (!confirmed) {
        showToast(
          wasRunning
              ? '断开超时，请稍后重试'
              : (Platform.isAndroid
                  ? '未获得系统 VPN 授权或启动超时，请在弹窗点「确定」后重试'
                  : '内核启动超时，请检查网络或点击「更新订阅」后重试'),
          level: XuezhangToastLevel.error,
          duration: const Duration(seconds: 4),
        );
        return;
      }

      if (!wasRunning) {
        // 2. 真实通过本地代理端口探测外网连通性（绝不做假连接！）
        final mixedPort = ref.read(patchClashConfigProvider).mixedPort;
        final reachable = await _api.probeLocalProxy(mixedPort);
        state = state.copyWith(isProxyVerified: reachable);

        if (reachable) {
          final modeText = Platform.isAndroid
              ? (ref.read(patchClashConfigProvider).mode == Mode.global
                  ? '全局代理'
                  : '智能分流')
              : (ref.read(patchClashConfigProvider).tun.enable
                  ? '虚拟网卡模式'
                  : '普通模式');
          showToast('已连接且网络畅通 · $modeText', level: XuezhangToastLevel.success);
        } else {
          showToast(
            '代理已启动，但当前线路暂未响应，建议点「线路选择」切换节点或「更新订阅」',
            level: XuezhangToastLevel.warning,
            duration: const Duration(seconds: 5),
          );
        }
      } else {
        state = state.copyWith(isProxyVerified: false);
        showToast('已断开代理，网络已恢复直连', level: XuezhangToastLevel.info);
      }
    } catch (e) {
      showToast('操作失败：$e', level: XuezhangToastLevel.error);
    } finally {
      state = state.copyWith(isTogglingConnection: false);
    }
  }

  /// 安卓端切换「智能分流（Rule）」/「全局代理（Global）」
  Future<void> setAndroidRoutingMode(Mode mode) async {
    if (state.isSwitchingMode) return;
    state = state.copyWith(isSwitchingMode: true);
    try {
      ref.read(setupActionProvider.notifier).changeMode(mode);
      await Future<void>.delayed(const Duration(milliseconds: 180));
      if (mode == Mode.global) {
        showToast(
          '已切换为全局代理（全部 App 走代理；若国内软件变慢可切回智能分流）',
          level: XuezhangToastLevel.warning,
          duration: const Duration(seconds: 4),
        );
      } else {
        showToast(
          '已切换为智能分流（推荐 · 国内 App 直连不卡顿）',
          level: XuezhangToastLevel.success,
        );
      }
    } catch (e) {
      showToast('切换模式失败：$e', level: XuezhangToastLevel.error);
    } finally {
      state = state.copyWith(isSwitchingMode: false);
    }
  }

  /// 切换「普通模式」/「虚拟网卡模式」（带真实权限与状态验证）
  Future<void> setProxyMode(XuezhangProxyMode mode) async {
    if (state.isSwitchingMode) return;
    state = state.copyWith(isSwitchingMode: true);
    try {
      _ensureRuleMode();
      switch (mode) {
        case XuezhangProxyMode.normal:
          ref
              .read(patchClashConfigProvider.notifier)
              .update((s) => s.copyWith.tun(enable: false));
          ref
              .read(networkSettingProvider.notifier)
              .update((s) => s.copyWith(systemProxy: true));
          await Future<void>.delayed(const Duration(milliseconds: 220));
          final tunStillOn = ref.read(patchClashConfigProvider).tun.enable;
          if (!tunStillOn) {
            showToast(
              '已切换为普通模式（推荐 · 国内直连不卡顿）',
              level: XuezhangToastLevel.success,
            );
          } else {
            showToast('切换普通模式失败，请重试', level: XuezhangToastLevel.error);
          }
        case XuezhangProxyMode.tun:
          ref
              .read(patchClashConfigProvider.notifier)
              .update((s) => s.copyWith.tun(enable: true));

          bool failedAuth = false;
          for (var i = 0; i < 10; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 200));
            final auth = ref.read(tunAuthorizationStateProvider);
            if (auth is TunDisabled) {
              failedAuth = true;
              break;
            }
          }

          if (failedAuth) {
            ref
                .read(patchClashConfigProvider.notifier)
                .update((s) => s.copyWith.tun(enable: false));
            ref
                .read(networkSettingProvider.notifier)
                .update((s) => s.copyWith(systemProxy: true));
            showToast(
              '虚拟网卡开启失败：未获得管理员权限（请在系统弹窗点“是”），已自动回退普通模式',
              level: XuezhangToastLevel.error,
              duration: const Duration(seconds: 5),
            );
          } else {
            showToast(
              '已开启虚拟网卡模式（全电脑软件/游戏走代理；若国内网页变慢可切回普通模式）',
              level: XuezhangToastLevel.warning,
              duration: const Duration(seconds: 4),
            );
          }
      }
    } catch (e) {
      showToast('切换模式失败：$e', level: XuezhangToastLevel.error);
    } finally {
      state = state.copyWith(isSwitchingMode: false);
    }
  }

  Group? resolveMainGroup(List<Group> groups) {
    if (groups.isEmpty) return null;
    final selectable = groups
        .where((g) => g.type == GroupType.Selector && g.hidden != true)
        .toList();
    final pool = selectable.isNotEmpty ? selectable : groups;

    for (final keyword in XuezhangConfig.mainGroupKeywords) {
      for (final group in pool) {
        if (group.name.contains(keyword)) {
          return group;
        }
      }
    }
    return pool.first;
  }

  String? findAutoSelectProxyName(Group group) {
    for (final keyword in XuezhangConfig.autoSelectKeywords) {
      for (final proxy in group.all) {
        if (proxy.name.contains(keyword)) {
          return proxy.name;
        }
      }
    }
    return null;
  }

  bool isAutoSelectName(String name) {
    for (final keyword in XuezhangConfig.autoSelectKeywords) {
      if (name.contains(keyword)) return true;
    }
    return false;
  }

  String? resolveAutoActualNode(List<Group> groups, String autoGroupName) {
    for (final g in groups) {
      if (g.name == autoGroupName) {
        final now = g.now?.trim();
        if (now != null && now.isNotEmpty && now != autoGroupName) {
          return now;
        }
      }
    }
    return null;
  }

  String formatProxyDisplayName(List<Group> groups, String proxyName) {
    if (isAutoSelectName(proxyName)) {
      final actual = resolveAutoActualNode(groups, proxyName);
      if (actual != null && actual.isNotEmpty) {
        return '$proxyName（$actual）';
      }
    }
    return proxyName;
  }

  Future<void> selectProxy(Group group, String proxyName) async {
    final autoName = findAutoSelectProxyName(group);
    final isAuto = autoName != null && proxyName == autoName;

    await ref.read(proxiesActionProvider.notifier).changeProxy(
          groupName: group.name,
          proxyName: proxyName,
        );

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kManualSelectionKey, !isAuto);
    state = state.copyWith(hasManualSelection: !isAuto);

    final groups = ref.read(groupsProvider);
    final display = formatProxyDisplayName(groups, proxyName);
    showToast('已切换线路：$display', level: XuezhangToastLevel.success);

    // 若已连接，顺手后台复测一次真实连通性
    if (ref.read(runTimeProvider) != null) {
      final mixedPort = ref.read(patchClashConfigProvider).mixedPort;
      unawaited(
        _api.probeLocalProxy(mixedPort).then((ok) {
          state = state.copyWith(isProxyVerified: ok);
        }),
      );
    }
  }

  Future<void> testGroupDelay(Group group) async {
    if (state.isTestingDelay) return;
    state = state.copyWith(isTestingDelay: true);
    try {
      await ref
          .read(proxiesActionProvider.notifier)
          .delayTest(group.all, group.testUrl);
      showToast('线路测速完成', level: XuezhangToastLevel.success);
    } catch (_) {
      showToast('测速遇到波动，请稍后重试', level: XuezhangToastLevel.warning);
    } finally {
      state = state.copyWith(isTestingDelay: false);
    }
  }

  Future<XboardRenewalContext> loadRenewalContext() async {
    final session = state.session;
    final subInfo = state.subscribeInfo;
    if (session == null || subInfo == null) {
      throw const XboardException('请先登录学长云账号');
    }
    return _api.fetchRenewalContext(session, subInfo);
  }

  /// 软件内选定周期与支付方式后，调用支付网关结账并优先提取二维码在软件内展示（无法提取时兜底跳转浏览器）
  Future<XboardCheckoutResult> checkoutRenewalOrder({
    required int planId,
    required String periodKey,
    int? paymentMethodId,
  }) async {
    final session = state.session;
    if (session == null) {
      throw const XboardException('请先登录学长云账号');
    }
    return _api.createAndCheckoutOrder(
      session: session,
      planId: planId,
      periodKey: periodKey,
      paymentMethodId: paymentMethodId,
    );
  }

  /// 对已有未付款账单调起支付网关并优先提取二维码在软件内展示
  Future<XboardCheckoutResult> checkoutExistingOrder({
    required String tradeNo,
    int? paymentMethodId,
  }) async {
    final session = state.session;
    if (session == null) {
      throw const XboardException('请先登录学长云账号');
    }
    return _api.checkoutExistingOrder(
      session: session,
      tradeNo: tradeNo,
      paymentMethodId: paymentMethodId,
    );
  }

  /// 兜底：在外部浏览器中打开支付网关链接
  Future<void> openExternalUrl(String url) async {
    if (url.isEmpty) return;
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  /// 查询指定订单当前支付状态（0=待付款, 1=已付款开通中, 3=已完成, 2=已取消）
  Future<int?> checkOrderStatus(String tradeNo) async {
    final session = state.session;
    if (session == null) return null;
    return _api.checkOrderStatus(session: session, tradeNo: tradeNo);
  }

  /// 取消未付款账单
  Future<void> cancelPendingOrder(String tradeNo) async {
    final session = state.session;
    if (session == null) {
      throw const XboardException('请先登录学长云账号');
    }
    await _api.cancelOrder(session: session, tradeNo: tradeNo);
  }

  Future<void> openOrderPortal() async {
    final session = state.session;
    if (session == null) return;
    final url = _api.buildPortalUrl(session);
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  void setExpertMode(bool value) {
    state = state.copyWith(expertMode: value);
  }

  void clearError() {
    state = state.copyWith(clearError: true);
  }

  void _ensureRuleMode() {
    if (ref.read(patchClashConfigProvider).mode != Mode.rule) {
      ref.read(setupActionProvider.notifier).changeMode(Mode.rule);
    }
  }

  void _forceNormalMode() {
    _ensureRuleMode();
    if (Platform.isAndroid) return;
    ref
        .read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith.tun(enable: false));
    ref
        .read(networkSettingProvider.notifier)
        .update((s) => s.copyWith(systemProxy: true));
  }

  void _ensureDefaultMode() {
    _ensureRuleMode();
    if (Platform.isAndroid) return;
    final tunEnabled = ref.read(patchClashConfigProvider).tun.enable;
    if (!tunEnabled) {
      ref
          .read(networkSettingProvider.notifier)
          .update((s) => s.copyWith(systemProxy: true));
    }
  }

  Future<void> _ensureAutoSelectIfUnpicked() async {
    if (state.hasManualSelection) return;
    for (var i = 0; i < 6; i++) {
      final groups = ref.read(groupsProvider);
      final mainGroup = resolveMainGroup(groups);
      if (mainGroup != null) {
        final autoName = findAutoSelectProxyName(mainGroup);
        if (autoName != null) {
          final current = ref.read(selectedMapProvider)[mainGroup.name];
          if (current != autoName) {
            await ref.read(proxiesActionProvider.notifier).changeProxy(
                  groupName: mainGroup.name,
                  proxyName: autoName,
                );
          }
        }
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 350));
    }
  }

  Future<int> _installOrUpdateProfile({
    required String subscribeUrl,
    int? existingProfileId,
  }) async {
    final profiles = ref.read(profilesProvider);
    final profilesAction = ref.read(profilesActionProvider.notifier);
    Profile? existing;

    if (existingProfileId != null) {
      existing = profiles.getProfile(existingProfileId);
    }
    existing ??= profiles
        .where((p) => p.label == XuezhangConfig.defaultProfileLabel)
        .firstOrNull;

    if (existing != null) {
      final updatedMeta = existing.copyWith(
        label: XuezhangConfig.defaultProfileLabel,
        url: subscribeUrl,
        autoUpdate: true,
        autoUpdateDuration: XuezhangConfig.autoSyncInterval,
      );
      ref.read(profilesProvider.notifier).put(updatedMeta);
      ref.read(currentProfileIdProvider.notifier).value = updatedMeta.id;
      await profilesAction.updateProfile(updatedMeta);
      return updatedMeta.id;
    }

    // 等待底层 FlClash 内核初始化完成（安卓首次启动解压 Geo 与初始化原生内核可能需要数秒）
    for (var i = 0; i < 50; i++) {
      if (ref.read(initProvider)) break;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }

    final core = ref.read(coreHandlerProvider);
    final fresh = Profile.normal(
      label: XuezhangConfig.defaultProfileLabel,
      url: subscribeUrl,
    ).copyWith(
      autoUpdate: true,
      autoUpdateDuration: XuezhangConfig.autoSyncInterval,
    );
    Profile downloaded;
    try {
      downloaded = await fresh.update(
        validate: (path, key) => core.validateProfile(path, key),
      );
    } catch (_) {
      // 兜底：使用独立 Dio（不经本地代理重写）直接下载订阅并交给内核校验保存
      final bytes = await _api.downloadSubscriptionBytes(subscribeUrl);
      downloaded = await fresh.saveFile(
        bytes,
        validate: (path, key) => core.validateProfile(path, key),
      );
    }
    profilesAction.putProfile(downloaded);
    ref.read(currentProfileIdProvider.notifier).value = downloaded.id;
    ref
        .read(setupActionProvider.notifier)
        .applyProfileDebounce(silence: true);
    return downloaded.id;
  }

  Future<void> _persistAll({
    required XboardSession session,
    required XboardSubscribeInfo subscribeInfo,
    int? profileId,
    String? lastSubHash,
    DateTime? lastSyncAt,
    required bool hasManualSelection,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSessionKey, jsonEncode(session.toJson()));
    await prefs.setString(_kSubscribeKey, jsonEncode(subscribeInfo.toJson()));
    if (profileId != null) {
      await prefs.setInt(_kProfileIdKey, profileId);
    }
    if (lastSubHash != null) {
      await prefs.setString(_kSubHashKey, lastSubHash);
    }
    if (lastSyncAt != null) {
      await prefs.setInt(_kLastSyncKey, lastSyncAt.millisecondsSinceEpoch);
    }
    await prefs.setBool(_kManualSelectionKey, hasManualSelection);
  }
}
