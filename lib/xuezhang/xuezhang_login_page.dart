import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'config.dart';
import 'xuezhang_controller.dart';
import 'xuezhang_theme.dart';

class XuezhangLoginPage extends ConsumerStatefulWidget {
  const XuezhangLoginPage({super.key});

  @override
  ConsumerState<XuezhangLoginPage> createState() => _XuezhangLoginPageState();
}

class _XuezhangLoginPageState extends ConsumerState<XuezhangLoginPage> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final notifier = ref.read(xuezhangProvider.notifier);
    await notifier.login(
      email: _emailController.text,
      password: _passwordController.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    final xz = ref.watch(xuezhangProvider);

    return WarmSunlitBackground(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: WarmGlassCard(
              strong: true,
              borderRadius: 28,
              padding: const EdgeInsets.fromLTRB(32, 34, 32, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 暖阳珊瑚品牌徽章
                  Center(
                    child: Container(
                      width: 66,
                      height: 66,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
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
                              alpha: 0.35,
                            ),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        '学',
                        style: TextStyle(
                          color: Color(0xFFFFFFFF),
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    XuezhangConfig.brandName,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: XuezhangPalette.espresso,
                      fontSize: 25,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '登录您的学长云账号，即刻畅游全球网络',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: XuezhangPalette.inkMuted,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 28),

                  // 邮箱输入
                  _WarmInputBox(
                    label: '学长云账号（邮箱）',
                    child: TextField(
                      controller: _emailController,
                      enabled: !xz.isLoggingIn,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      textInputAction: TextInputAction.next,
                      style: const TextStyle(
                        color: XuezhangPalette.espresso,
                        fontSize: 15,
                      ),
                      decoration: const InputDecoration.collapsed(
                        border: NoInputBorder(),
                        hintText: '请输入注册邮箱',
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 密码输入
                  _WarmInputBox(
                    label: '登录密码',
                    trailing: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                        child: Text(
                          _obscurePassword ? '显示密码' : '隐藏密码',
                          style: const TextStyle(
                            color: XuezhangPalette.coral2,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    child: TextField(
                      controller: _passwordController,
                      enabled: !xz.isLoggingIn,
                      obscureText: _obscurePassword,
                      autocorrect: false,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submit(),
                      style: const TextStyle(
                        color: XuezhangPalette.espresso,
                        fontSize: 15,
                      ),
                      decoration: const InputDecoration.collapsed(
                        border: NoInputBorder(),
                        hintText: '请输入登录密码',
                      ),
                    ),
                  ),

                  // 错误或状态提示
                  if (xz.errorMessage != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: XuezhangPalette.coral2.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: XuezhangPalette.coral2.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        xz.errorMessage!,
                        style: const TextStyle(
                          color: XuezhangPalette.coral3,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ] else if (xz.statusMessage != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      xz.statusMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: XuezhangPalette.teal,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),

                  // 珊瑚红主按钮
                  MouseRegion(
                    cursor: xz.isLoggingIn
                        ? SystemMouseCursors.basic
                        : SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: xz.isLoggingIn ? null : _submit,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        height: 50,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: xz.isLoggingIn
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
                          borderRadius: BorderRadius.circular(15),
                          boxShadow: xz.isLoggingIn
                              ? const <BoxShadow>[]
                              : <BoxShadow>[
                                  BoxShadow(
                                    color: XuezhangPalette.coral1.withValues(
                                      alpha: 0.35,
                                    ),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          xz.isLoggingIn ? '正在登录并同步线路...' : '登录并开始使用',
                          style: const TextStyle(
                            color: Color(0xFFFFFFFF),
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),
                  const Text(
                    XuezhangConfig.brandSubtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: XuezhangPalette.inkMuted,
                      fontSize: 11,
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

class _WarmInputBox extends StatelessWidget {
  const _WarmInputBox({
    required this.label,
    required this.child,
    this.trailing,
  });

  final String label;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: XuezhangPalette.inkSoft,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            ?trailing,
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: const Color(0xF5FFFFFF),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: XuezhangPalette.warmOutline,
            ),
          ),
          child: child,
        ),
      ],
    );
  }
}
