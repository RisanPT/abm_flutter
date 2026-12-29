import 'package:abm_madrasa/core/auth/role_permissions.dart';
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/features/settings/presentation/permission_controller.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/widgets/abm_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:go_router/go_router.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    final success = await ref.read(authControllerProvider.notifier).login(
          _usernameController.text.trim(),
          _passwordController.text,
        );

    if (success && mounted) {
      final user = ref.read(authControllerProvider).value;
      if (user != null) {
        final allowedModules = ref.read(permissionControllerProvider.notifier).getPermissionsForRole(user.role);
        context.go(user.role.defaultRoute(allowedModules));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 900) {
              return Row(
                children: [
                  const Expanded(child: _BrandPanel()),
                  Expanded(
                    child: Container(
                      color: AbmTokens.fill,
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(AbmTokens.s32),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: _LoginCard(
                              usernameController: _usernameController,
                              passwordController: _passwordController,
                              onSubmit: _handleLogin,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }
            return Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        Container(
                          width: double.infinity,
                          color: AbmTokens.brand,
                          padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s24, vertical: AbmTokens.s32),
                          child: const _BrandPanel(compact: true),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(AbmTokens.s16),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 440),
                              child: _LoginCard(
                                usernameController: _usernameController,
                                passwordController: _passwordController,
                                onSubmit: _handleLogin,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel({this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AbmTokens.brand,
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(compact ? AbmTokens.s8 : AbmTokens.s32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 104,
                height: 104,
                padding: const EdgeInsets.all(AbmTokens.s12),
                decoration: BoxDecoration(
                  color: AbmTokens.canvas,
                  borderRadius: BorderRadius.circular(AbmTokens.r20),
                ),
                child: Image.asset(
                  'assets/images/abm_logo.png',
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Icon(
                    LucideIcons.bookOpen,
                    size: 44,
                    color: AbmTokens.brand,
                  ),
                ),
              ),
              const SizedBox(height: AbmTokens.s24),
              Text(
                'Anas Bin Malik Centre',
                textAlign: TextAlign.center,
                style: AbmType.title.copyWith(color: AbmTokens.onBrand),
              ),
              const SizedBox(height: AbmTokens.s8),
              Text(
                'Madrassa Management System',
                textAlign: TextAlign.center,
                style: AbmType.secondary.copyWith(color: AbmTokens.gold),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoginCard extends ConsumerWidget {
  const _LoginCard({
    required this.usernameController,
    required this.passwordController,
    required this.onSubmit,
  });

  final TextEditingController usernameController;
  final TextEditingController passwordController;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final errorText = authState.hasError ? authState.error.toString() : null;

    return Container(
      padding: const EdgeInsets.all(AbmTokens.s24),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: BorderRadius.circular(AbmTokens.r20),
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Welcome back', style: AbmType.title),
          const SizedBox(height: AbmTokens.s4),
          Text(
            'Log in to your account to continue.',
            style: AbmType.secondary,
          ),
          const SizedBox(height: AbmTokens.s24),
          if (errorText != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                  horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
              decoration: BoxDecoration(
                color: AbmTokens.dangerSoft,
                borderRadius: AbmTokens.br12,
                border:
                    Border.all(color: AbmTokens.danger.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.alertCircle,
                      size: 18, color: AbmTokens.danger),
                  const SizedBox(width: AbmTokens.s8),
                  Expanded(
                    child: Text(
                      friendlyErrorMessage(errorText),
                      style: AbmType.secondary.copyWith(color: AbmTokens.danger),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AbmTokens.s16),
          ],
          ABMTextField(
            label: 'Username',
            hint: 'Enter your username',
            controller: usernameController,
            prefixIcon: LucideIcons.user,
          ),
          const SizedBox(height: AbmTokens.s16),
          ABMTextField(
            label: 'Password',
            hint: 'Enter your password',
            controller: passwordController,
            prefixIcon: LucideIcons.lock,
            isPassword: true,
          ),
          const SizedBox(height: AbmTokens.s8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Forgot password?'),
                  content: const Text(
                    'For your security, passwords can only be reset by an administrator. '
                    'Please contact your madrasa office or IT admin to have your password reset.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('OK'),
                    ),
                  ],
                ),
              ),
              child: Text(
                'Forgot password?',
                style: AbmType.secondary.copyWith(
                    color: AbmTokens.brand, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          const SizedBox(height: AbmTokens.s16),
          AbmButton(
            label: authState.isLoading ? 'Signing in…' : 'Log in',
            expand: true,
            onPressed: authState.isLoading ? null : onSubmit,
          ),
          const SizedBox(height: AbmTokens.s16),
          Center(
            child: Text(
              '© 2025 Anas Bin Malik Centre',
              style: AbmType.tiny,
            ),
          ),
        ],
      ),
    );
  }
}
