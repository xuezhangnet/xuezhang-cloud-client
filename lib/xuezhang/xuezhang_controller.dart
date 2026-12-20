import 'dart:async';
import 'dart:convert';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';
import 'xboard_api.dart';

/// 小白模式枚举：
/// - normal: 普通模式（规则分流 + 系统代理，日常推荐，免管理员权限）
/// - tun: 虚拟网卡模式（规则分流 + TUN 虚拟网卡，接管全电脑软件/游戏，国内依然直连）
enum XuezhangProxyMode {
  normal,
  tun,
}

class XuezhangState {
  const XuezhangState({
    this.initialized = false,
    this.isLoggingIn = false,
    this.isSyncing = false,
    this.isTestingDelay = false,
    this.expertMode = false,
    this.hasManualSelection = false,
    this.session,
    this.subscribeInfo,
    this.profileId,
    this.lastSubHash,
    this.lastSyncAt,
    this.errorMessage,
    this.statusMessage,
  });

  final bool initialized;
  final bool isLoggingIn;
  final bool isSyncing;
  final bool isTestingDelay;
  final bool expertMode;
  final bool hasManualSelection;
  final XboardSession? session;
  final XboardSubscribeInfo? subscribeInfo;
  final int? profileId;
  final String? lastSubHash;
  final DateTime? lastSyncAt;
  final String? errorMessage;
  final String? statusMessage;

  bool get isLoggedIn => session != null && session!.authData.isNotEmpty;

  XuezhangState copyWith({
    bool? initialized,
    bool? isLoggingIn,
    bool? isSyncing,
    bool? isTestingDelay,
    bool? expertMode,
    bool? hasManualSelection,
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
  }) {
    return XuezhangState(
      initialized: initialized ?? this.initialized,
      isLoggingIn: isLoggingIn ?? this.isLoggingIn,
      isSyncing: isSyncing ?? this.isSyncing,
      isTestingDelay: isTestingDelay ?? this.isTestingDelay,
      expertMode: expertMode ?? this.expertMode,
      hasManualSelection: hasManualSelection ?? this.hasManualSelection,
      session: clearSession ? null : (session ?? this.session),
      subscribeInfo:
          clearSubscribeInfo ? null : (subscribeInfo ?? this.subscribeInfo),
      profileId: clearProfileId ? null : (profileId ?? this.profileId),
      lastSubHash: lastSubHash ?? this.lastSubHash,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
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

  final XboardApiClient _api = XboardApiClient();
  Timer? _periodicSyncTimer;
  DateTime? _lastNodeCheckAttempt;

  @override
  XuezhangState build() {
    ref.onDispose(() {
      _periodicSyncTimer?.cancel();
      _periodicSyncTimer = null;
    });
    unawaited(_restoreState());
    return const XuezhangState();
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

      // 默认规则分流 + 普通模式（系统代理）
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
      // 等待策略组加载完成后默认选中「自动选择」
      unawaited(_ensureAutoSelectIfUnpicked());
      return true;
    } on XboardException catch (e) {
      state = state.copyWith(
        isLoggingIn: false,
        clearStatus: true,
        errorMessage: e.message,
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isLoggingIn: false,
        clearStatus: true,
        errorMessage: '登录或拉取线路失败，请检查网络后重试',
      );
      return false;
    }
  }

  Future<void> logout() async {
    _periodicSyncTimer?.cancel();
    _periodicSyncTimer = null;

    // 退出前如果正在运行则先断开，确保清理系统代理
    final isRunning = ref.read(runTimeProvider) != null;
    if (isRunning) {
      await ref.read(commonActionProvider.notifier).toggleRunning();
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
      expertMode: false,
      hasManualSelection: false,
    );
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

      await _persistAll(
        session: session,
        subscribeInfo: subInfo,
        profileId: profileId,
        lastSubHash: latestHash,
        lastSyncAt: shouldUpdateProfile ? now : state.lastSyncAt,
        hasManualSelection: state.hasManualSelection,
      );

      state = state.copyWith(
        isSyncing: false,
        subscribeInfo: subInfo,
        profileId: profileId,
        lastSubHash: latestHash,
        lastSyncAt: shouldUpdateProfile ? now : state.lastSyncAt,
        clearError: true,
      );

      if (shouldUpdateProfile && !state.hasManualSelection) {
        unawaited(_ensureAutoSelectIfUnpicked());
      }
    } on XboardException catch (e) {
      if (e.isAuthExpired) {
        await logout();
        state = state.copyWith(errorMessage: e.message);
      } else if (!silent) {
        state = state.copyWith(isSyncing: false, errorMessage: e.message);
      } else {
        state = state.copyWith(isSyncing: false);
      }
    } catch (_) {
      state = state.copyWith(isSyncing: false);
    }
  }

  /// 一键连接 / 断开
  Future<void> toggleConnection() async {
    final isRunning = ref.read(runTimeProvider) != null;
    if (!isRunning) {
      final sub = state.subscribeInfo;
      if (sub != null && sub.isExpired) {
        state = state.copyWith(errorMessage: '您的套餐已到期，请续费后再连接');
        return;
      }
      if (sub != null && sub.isTrafficExhausted) {
        state = state.copyWith(errorMessage: '您的套餐流量已用完，请续费或重置流量');
        return;
      }

      // 确保规则分流 + 如果用户没手动选节点，自动切到「自动选择」
      _ensureRuleMode();
      await _ensureAutoSelectIfUnpicked();

      // 后台静默检测一次节点是否有变化
      unawaited(syncIfNeeded(forceNodeCheck: true, silent: true));
    }

    state = state.copyWith(clearError: true);
    await ref.read(commonActionProvider.notifier).toggleRunning();
  }

  /// 切换「普通模式」/「虚拟网卡模式」
  void setProxyMode(XuezhangProxyMode mode) {
    _ensureRuleMode();
    switch (mode) {
      case XuezhangProxyMode.normal:
        ref
            .read(patchClashConfigProvider.notifier)
            .update((s) => s.copyWith.tun(enable: false));
        ref
            .read(networkSettingProvider.notifier)
            .update((s) => s.copyWith(systemProxy: true));
      case XuezhangProxyMode.tun:
        ref
            .read(patchClashConfigProvider.notifier)
            .update((s) => s.copyWith.tun(enable: true));
    }
  }

  /// 查找主策略组（优先匹配学长云 / 节点选择）
  Group? resolveMainGroup(List<Group> groups) {
    if (groups.isEmpty) return null;
    final selectable = groups
        .where((g) => g.type == GroupType.Selector && !g.hidden)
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

  /// 查找主策略组内的「自动选择」选项名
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

  /// 手动选择线路（选「自动选择」时恢复自动模式）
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
  }

  /// 测速（「测试线路」按钮）
  Future<void> testGroupDelay(Group group) async {
    if (state.isTestingDelay) return;
    state = state.copyWith(isTestingDelay: true);
    try {
      await ref
          .read(proxiesActionProvider.notifier)
          .delayTest(group.all, group.testUrl);
    } finally {
      state = state.copyWith(isTestingDelay: false);
    }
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

  void _ensureDefaultMode() {
    _ensureRuleMode();
    final tunEnabled = ref.read(patchClashConfigProvider).tun.enable;
    if (!tunEnabled) {
      ref
          .read(networkSettingProvider.notifier)
          .update((s) => s.copyWith(systemProxy: true));
    }
  }

  Future<void> _ensureAutoSelectIfUnpicked() async {
    if (state.hasManualSelection) return;
    // 给内核一点时间完成策略组初始化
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

    final core = ref.read(coreHandlerProvider);
    final fresh = Profile.normal(
      label: XuezhangConfig.defaultProfileLabel,
      url: subscribeUrl,
    ).copyWith(
      autoUpdate: true,
      autoUpdateDuration: XuezhangConfig.autoSyncInterval,
    );
    final downloaded = await fresh.update(
      validate: (path, key) => core.validateProfile(path, key),
    );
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
